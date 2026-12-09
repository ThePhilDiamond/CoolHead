import Foundation

/// Checks that setting a program back to full speed leaves what started under it before it was slowed (it can't have
/// inherited the slower speed: whoever slowed it, for example `taskpolicy -b -p` by hand, it wasn't Cool Head), and still sets
/// back what started after (Watcher.setBackWithStarted, `slowedAt`). The test program is a shell that starts a `tail` when
/// told to (`first`), and another when told again (`second`).
extension Fixture {
    static func setBackOlderSamples(_ now: Date) -> [(String, Card)] { [] }

    static func setBackOlderChecks(_ now: Date) -> [(String, Bool, String)] {
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        defer { Trust.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }
        var out: [(String, Bool, String)] = []

        func pri(_ p: pid_t) -> Int { Proc.schedulingPriority(p) ?? -1 }
        func slow(_ p: pid_t) -> Bool { (0...4).contains(pri(p)) }
        func wait(_ seconds: Double = 60, _ done: () -> Bool) {
            let deadline = Date().addingTimeInterval(seconds)
            while !done() && Date() < deadline { usleep(20_000) }
        }
        func full(_ p: pid_t) -> Bool { wait(1) { pri(p) > 4 }; return pri(p) > 4 }
        func watcher() -> Watcher { let w = Watcher(); w.toolsStore = ToolsCooler(defaults: nil); return w }
        func card(_ p: pid_t) -> LiveCard {
            var c = LiveCard(id: "older\(p)", pid: p, start: Proc.bsd(p)?.start,
                             card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            c.displaySubject = "older-check"; c.trustName = "older-check"
            return c
        }

        /// A check with a fresh test shell; `first` and `second` each start a `tail` under it and return its number.
        func check(_ id: String, _ body: (_ top: pid_t, _ first: () -> pid_t?, _ second: () -> pid_t?, _ third: () -> pid_t?) -> (Bool, String)) {
            let base = NSTemporaryDirectory() + "coolhead-test-older-\(UUID().uuidString)"
            defer { try? FileManager.default.removeItem(atPath: base + "-1"); try? FileManager.default.removeItem(atPath: base + "-2"); try? FileManager.default.removeItem(atPath: base + "-3") }
            SlowedRecord.save([])
            let sh = Process()
            sh.executableURL = URL(fileURLWithPath: "/bin/sh")
            sh.arguments = ["-c", "while [ ! -f \(base)-1 ]; do /bin/sleep 0.05; done; /bin/sh -c 'while [ ! -f \(base)-3 ]; do /bin/sleep 0.05; done; /usr/bin/tail -f /dev/null & wait' & while [ ! -f \(base)-2 ]; do /bin/sleep 0.05; done; /usr/bin/tail -f /dev/null & wait"]
            guard Fixture.start(sh) else { out.append((id, false, "could not start the test shell")); return }
            defer { Fixture.end(sh); SlowedRecord.save([]) }
            usleep(200_000)
            let top = sh.processIdentifier
            var known = Set<pid_t>()
            func next(_ flag: String) -> pid_t? {
                FileManager.default.createFile(atPath: flag, contents: nil)
                var found: pid_t?
                wait { found = Proc.children(of: top).first { Proc.path($0) != "/bin/sleep" && !known.contains($0) && Proc.args($0) != Proc.args(top) && !Proc.args($0).isEmpty }; return found != nil }
                if let found { known.insert(found) }
                return found
            }
            let (ok, note) = body(top, { next(base + "-1") }, { next(base + "-2") }, {
                // what the first one starts, once told to
                FileManager.default.createFile(atPath: base + "-3", contents: nil)
                var found: pid_t?
                wait { found = known.compactMap { k in Proc.children(of: k).first { Proc.path($0) == "/usr/bin/tail" } }.first; return found != nil }
                return found
            })
            out.append((id, ok, note))
        }
        func bg(_ p: pid_t, _ on: Bool) { _ = setpriority(4, id_t(p), on ? 0x1000 : 0) }
        func told(_ top: pid_t, _ a: pid_t, _ b: pid_t) -> String { "top \(pri(top)), before \(pri(a)), after \(pri(b))" }
        let none = (false, "the test shell started nothing")

        // 1. Back to full speed: what started before the slowing, and was slowed by something else, stays slow; what started
        // after is set back
        check("set-back-older-left") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)                                                  // someone else's: `taskpolicy -b -p`
            usleep(1_300_000)
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            wait { slow(b) }
            let inherited = slow(b)
            _ = w.setCooler(card(top), on: false)
            w.secondSettingDelay = 0.2
            usleep(400_000)
            w.finishSettingBack()                                       // the second setting back must leave it too
            let ok = inherited && full(top) && full(b) && slow(a)
            let line = told(top, a, b)
            bg(a, false)
            return (ok, "inherited \(inherited); after: \(line)")
        }

        // 2. pressing Run it cooler again keeps the first slowing's time, so what started since is still set back
        check("set-back-older-pressed-again") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            wait { slow(b) }
            usleep(1_300_000)
            _ = w.setCooler(card(top), on: true)
            _ = w.setCooler(card(top), on: false)
            return (full(top) && full(b), "after: \(told(top, a, b))")
        }

        // 3. the same after a crash: the record's time decides at the next launch
        check("set-back-older-after-crash") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)
            usleep(1_300_000)
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            wait { slow(b) }
            w.limiter.removeAll()
            let next = watcher()
            next.restoreAtLaunch(CarriedLimits.take())
            let ok = full(top) && full(b) && slow(a)
            let line = told(top, a, b)
            bg(a, false)
            return (ok, "after the launch: \(line)")
        }

        // 4. what started under a program slowed by something else, after Cool Head slowed the one above it, is that
        // program's: it is left, with the program
        check("set-back-older-subtree-left") { top, first, second, third in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)
            usleep(1_300_000)
            _ = w.setCooler(card(top), on: true)
            guard let b = second(), let c = third() else { return none }
            wait { slow(b) && slow(c) }
            let inherited = slow(b) && slow(c)
            _ = w.setCooler(card(top), on: false)
            let ok = inherited && full(top) && full(b) && slow(a) && slow(c)
            let line = told(top, a, b) + ", under the older one \(pri(c))"
            bg(a, false)
            return (ok, "inherited \(inherited); after: \(line)")
        }

        // 4b. a program already slow by inheritance, then given its own line: what started under it before that is still
        // Cool Head's own, and is set back with it
        check("set-back-older-line-on-inherited") { top, first, _, third in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let a = first() else { return (false, "no first program started") }
            guard let c = third() else { return (false, "no program under the first") }
            wait { slow(a) && slow(c) }
            usleep(1_300_000)
            _ = w.setCooler(card(a), on: true)                             // a is slow already
            _ = w.setCooler(card(a), on: false)
            let ok = full(a) && full(c)
            return (ok, "after: program \(pri(a)), under it \(pri(c)); top \(pri(top))")
        }

        // 5. at a plain Quit, the same: what started before the slowing is left
        check("set-back-older-at-quit") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)
            usleep(1_300_000)
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            wait { slow(b) }
            w.beforeQuit()
            let ok = full(top) && full(b) && slow(a)
            let line = told(top, a, b)
            bg(a, false)
            return (ok, "after the quit: \(line)")
        }

        // Rules. `ruled` has a rule slow `top` (a card set to Every time, as the app does it).
        let path = "/Applications/coolhead-test-older.app", key = Trust.key(appPath: path)
        func ruled(_ w: Watcher, _ top: pid_t) { w.applyRules([Watcher.Ruled(pid: top, start: Date(timeIntervalSince1970: Proc.bsd(top)?.start.timeIntervalSince1970 ?? 0), key: key)], Date().addingTimeInterval(600)) }

        // 6. a rule ends: what started before it slowed the program is left, what started after is set back
        check("set-back-older-rule") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)
            usleep(1_300_000)
            let line = card(top); var c = line; c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let b = second() else { return (false, "no second program started") }
            wait { slow(b) }
            w.removeRule(key: key)
            let ok = full(top) && full(b) && slow(a)
            let said = told(top, a, b)
            bg(a, false)
            return (ok, "after the rule ended: \(said)")
        }

        // 7. its app comes to the front and goes again: only the program is lifted, so what it started while slowed stays
        // slow, and the rule slowing it once more is not a newer slowing for it; the rule ending sets that back
        check("set-back-older-rule-slowed-again") { top, first, second, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            wait { slow(a) }
            usleep(1_300_000)
            w.frontChanged(path)
            let lifted = full(top) && slow(a)
            w.frontChanged(nil)
            ruled(w, top)
            let again = slow(top)
            w.removeRule(key: key)
            return (lifted && again && full(top) && full(a), "lifted left it slow \(lifted); slowed again \(again); after the rule ended: top \(pri(top)), started while slowed \(pri(a))")
        }

        // 8. the rule ends while its app is in front: what started before the slowing is still left
        check("set-back-older-rule-lifted") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)
            usleep(1_300_000)
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let b = second() else { return (false, "no second program started") }
            wait { slow(b) }
            w.frontChanged(path)
            w.removeRule(key: key)
            let ok = full(top) && full(b) && slow(a)
            let said = told(top, a, b)
            bg(a, false)
            return (ok, "after the rule ended while its app was in front: \(said)")
        }

        // 9. a program slow already when a rule slows it has no known first slowing: what is under it is all set back
        check("set-back-older-rule-already-slow") { top, first, _, _ in
            let w = watcher()
            bg(top, true)
            guard let a = first() else { return (false, "no first program started") }
            wait { slow(a) }
            usleep(1_300_000)
            var c = card(top); c.trustKey = key
            CoolerRules.add(key, name: "older-check")
            ruled(w, top)
            w.removeRule(key: key)
            return (full(top) && full(a), "after the rule ended: top \(pri(top)), under it \(pri(a))")
        }

        // 10. set back for good, then slowed by the rule again: the second slowing has its own time
        check("set-back-older-rule-second-time") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            w.removeRule(key: key)
            let back = full(top)
            guard let a = first() else { return (false, "no first program started") }
            bg(a, true)
            usleep(1_300_000)
            CoolerRules.add(key, name: "older-check")
            ruled(w, top)
            w.removeRule(key: key)
            let ok = back && full(top) && slow(a)
            let said = "top \(pri(top)), the older one \(pri(a))"
            bg(a, false)
            return (ok, "set back first \(back); after the second slowing ended: \(said)")
        }

        // 11. memory of the first slowing lost while the program is lifted (a launch since): it is not known, so what it
        // started while slowed is all set back, not left as if it were older
        check("set-back-older-rule-memory-lost") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            wait { slow(a) }
            usleep(1_300_000)
            w.frontChanged(path)
            w.ruleFirstSlowed = [:]
            w.frontChanged(nil)
            ruled(w, top)
            w.removeRule(key: key)
            return (full(top) && full(a), "after the rule ended: top \(pri(top)), started while slowed \(pri(a))")
        }

        // 12. Run it cooler on a program a rule had lifted is not a newer slowing for what it started before
        check("set-back-older-rule-lifted-then-card") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            wait { slow(a) }
            usleep(1_300_000)
            w.frontChanged(path)
            _ = w.setCooler(card(top), on: true)
            _ = w.setCooler(card(top), on: false)
            return (full(top) && full(a), "after: top \(pri(top)), started while slowed \(pri(a))")
        }

        // 13. a rule's line restored at a launch has no known first slowing (an earlier build wrote the time of each
        // slowing, which a lift makes newer): what it started is all set back
        check("set-back-older-rule-restored") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            wait { slow(a) }
            usleep(1_300_000)
            var entries = SlowedRecord.load().entries
            for i in entries.indices { entries[i].since = Date().addingTimeInterval(600) }   // a record written with a late time
            SlowedRecord.save(entries)
            w.limiter.removeAll()
            let next = watcher()
            next.restoreAtLaunch(CarriedLimits.take())
            let back = next.cooledList.contains { $0.pid == top }
            next.removeRule(key: key)
            return (back && full(top) && full(a), "line restored \(back); after the rule ended: top \(pri(top)), started while slowed \(pri(a))")
        }
        return out
    }
}
