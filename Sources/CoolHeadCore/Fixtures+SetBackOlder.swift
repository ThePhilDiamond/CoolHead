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

        func priority(_ p: pid_t) -> Int { Proc.schedulingPriority(p) ?? -1 }
        func isSlowed(_ p: pid_t) -> Bool { (0...4).contains(priority(p)) }
        /// Waits for `done`, and says whether it came true. The default is long because a slowed shell on a busy Mac can take
        /// minutes to start anything (it costs nothing when the check passes); a priority a program inherits at once is
        /// waited for 30 seconds.
        @discardableResult func wait(_ seconds: Double = 240, _ done: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            var ok = done()      // once per look: a `done` that picks a program must not look again after it was true
            while !ok && Date() < deadline { usleep(20_000); ok = done() }
            return ok
        }
        func isFullSpeed(_ p: pid_t) -> Bool { wait(10) { priority(p) > 4 }; return priority(p) > 4 }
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
            let top = sh.processIdentifier
            // it is running its loop, not still starting
            guard wait(240, { !Proc.children(of: top).isEmpty }) else { out.append((id, false, "the test shell never ran its loop")); return }
            var known = Set<pid_t>()
            var why = ""                                                 // which wait gave up, said with the result
            // The program each flag starts, picked by what it is: a program that has only forked, or is about to run `sleep`, shows
            // the shell's own path or arguments for a moment, and on a busy Mac a stray one was taken for it. The first flag
            // starts the inner shell (named by its arguments: its path is bash's on some Macs; its script is the last one); the second starts a `tail`.
            func startChild(_ flag: String, inner: Bool) -> pid_t? {
                FileManager.default.createFile(atPath: flag, contents: nil)
                var found: pid_t?
                wait {
                    found = Proc.children(of: top).first {
                        !known.contains($0) && (inner ? (Proc.args($0).first == "/bin/sh" && Proc.args($0).last?.hasPrefix("while [ ! -f \(base)-3 ]") == true)
                                                      : Proc.path($0) == "/usr/bin/tail")
                    }
                    return found != nil
                }
                if found == nil { why = "\(inner ? "the inner shell" : "the tail") was not found among \(Proc.children(of: top).map { "\($0) \(Proc.path($0) ?? "?")" })" }
                if let found {
                    known.insert(found)
                    // the inner shell is running its loop, not still starting (a priority set on it before then is lost)
                    if inner, !wait(240, { !Proc.children(of: found).isEmpty }) { why = "the inner shell \(found) never ran its loop"; return nil }
                }
                return found
            }
            let (ok, note) = body(top, { startChild(base + "-1", inner: true) }, { startChild(base + "-2", inner: false) }, {
                // what the first one starts, once told to
                FileManager.default.createFile(atPath: base + "-3", contents: nil)
                var found: pid_t?
                wait { found = known.compactMap { k in Proc.children(of: k).first { Proc.path($0) == "/usr/bin/tail" } }.first; return found != nil }
                return found
            })
            out.append((id, ok, ok || why.isEmpty ? note : note + " (" + why + ")"))
        }
        func setBackground(_ p: pid_t, _ on: Bool) { _ = setpriority(4, id_t(p), on ? 0x1000 : 0) }
        /// Someone else slows `p` (`taskpolicy -b -p`), and it stays slow for a second and a bit before anything goes on. macOS
        /// loses a priority set on a program that is still starting (on a busy Mac that can be seconds), so it is set again
        /// whenever it reads normal, and the second and a bit starts over; false if it never held, or ended. The 1.3 seconds is
        /// what puts the program more than a second before the slowing that comes next (the app leaves what started more than
        /// a second before it), so it is not shortened.
        func holdSlow(_ p: pid_t) -> Bool {
            let deadline = Date().addingTimeInterval(240)
            guard Proc.bsd(p) != nil else { return false }
            setBackground(p, true)
            var since = Date()
            while Date().timeIntervalSince(since) < 1.3 && Date() < deadline {
                usleep(20_000)
                if Proc.bsd(p) == nil { return false }              // it ended
                if !isSlowed(p) { setBackground(p, true); since = Date() }
            }
            return isSlowed(p)
        }
        func treePriorities(_ top: pid_t, _ a: pid_t, _ b: pid_t) -> String { "top \(priority(top)), before \(priority(a)), after \(priority(b))" }
        let none = (false, "the test shell started nothing")

        // 1. Back to full speed: what started before the slowing, and was slowed by something else, stays slow; what started
        // after is set back
        check("set-back-older-left") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }   // someone else's: `taskpolicy -b -p`
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            guard wait(30, { isSlowed(b) }) else { return (false, "what started under the slowed program never read slow") }
            let inherited = isSlowed(b)
            _ = w.setCooler(card(top), on: false)
            w.secondSettingDelay = 0.2
            usleep(400_000)
            w.finishSettingBack()                                       // the second setting back must leave it too
            let ok = inherited && isFullSpeed(top) && isFullSpeed(b) && isSlowed(a)
            let line = treePriorities(top, a, b)
            setBackground(a, false)
            return (ok, "inherited \(inherited); after: \(line)")
        }

        // 2. pressing Run it cooler again keeps the first slowing's time, so what started since is still set back
        check("set-back-older-pressed-again") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            guard wait(30, { isSlowed(b) }) else { return (false, "what started under the slowed program never read slow") }
            usleep(1_300_000)
            _ = w.setCooler(card(top), on: true)
            _ = w.setCooler(card(top), on: false)
            return (isFullSpeed(top) && isFullSpeed(b), "after: \(treePriorities(top, a, b))")
        }

        // 3. the same after a crash: the record's time decides at the next launch
        check("set-back-older-after-crash") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            guard wait(30, { isSlowed(b) }) else { return (false, "what started under the slowed program never read slow") }
            w.limiter.removeAll()
            let next = watcher()
            next.restoreAtLaunch(CarriedLimits.take())
            let ok = isFullSpeed(top) && isFullSpeed(b) && isSlowed(a)
            let line = treePriorities(top, a, b)
            setBackground(a, false)
            return (ok, "after the launch: \(line)")
        }

        // 4. what started under a program slowed by something else, after Cool Head slowed the one above it, is that
        // program's: it is left, with the program
        check("set-back-older-subtree-left") { top, first, second, third in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }
            _ = w.setCooler(card(top), on: true)
            guard let b = second(), let c = third() else { return none }
            guard wait(30, { isSlowed(b) && isSlowed(c) }) else { return (false, "what started under the slowed program never read slow") }
            let inherited = isSlowed(b) && isSlowed(c)
            _ = w.setCooler(card(top), on: false)
            let ok = inherited && isFullSpeed(top) && isFullSpeed(b) && isSlowed(a) && isSlowed(c)
            let line = treePriorities(top, a, b) + ", under the older one \(priority(c))"
            setBackground(a, false)
            return (ok, "inherited \(inherited); after: \(line)")
        }

        // 4b. a program already slow by inheritance, then given its own line: what started under it before that is still
        // Cool Head's own, and is set back with it
        check("set-back-older-line-on-inherited") { top, first, _, third in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let a = first() else { return (false, "no first program started") }
            guard let c = third() else { return (false, "no program under the first") }
            guard wait(30, { isSlowed(a) && isSlowed(c) }) else { return (false, "what started under the slowed program never read slow") }
            usleep(1_300_000)
            _ = w.setCooler(card(a), on: true)                             // a is slow already
            _ = w.setCooler(card(a), on: false)
            let ok = isFullSpeed(a) && isFullSpeed(c)
            return (ok, "after: program \(priority(a)), under it \(priority(c)); top \(priority(top))")
        }

        // 5. at a plain Quit, the same: what started before the slowing is left
        check("set-back-older-at-quit") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }
            _ = w.setCooler(card(top), on: true)
            guard let b = second() else { return (false, "no second program started") }
            guard wait(30, { isSlowed(b) }) else { return (false, "what started under the slowed program never read slow") }
            w.beforeQuit()
            let ok = isFullSpeed(top) && isFullSpeed(b) && isSlowed(a)
            let line = treePriorities(top, a, b)
            setBackground(a, false)
            return (ok, "after the quit: \(line)")
        }

        // Rules. `applyRule` has a rule slow `top` (a card set to Every time, as the app does it).
        let path = "/Applications/coolhead-test-older.app", key = Trust.key(appPath: path)
        func applyRule(_ w: Watcher, _ top: pid_t) { w.applyRules([Watcher.Ruled(pid: top, start: Date(timeIntervalSince1970: Proc.bsd(top)?.start.timeIntervalSince1970 ?? 0), key: key)], Date().addingTimeInterval(600)) }

        // 6. a rule ends: what started before it slowed the program is left, what started after is set back
        check("set-back-older-rule") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }
            let line = card(top); var c = line; c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let b = second() else { return (false, "no second program started") }
            guard wait(30, { isSlowed(b) }) else { return (false, "what started under the slowed program never read slow") }
            w.removeRule(key: key)
            let ok = isFullSpeed(top) && isFullSpeed(b) && isSlowed(a)
            let said = treePriorities(top, a, b)
            setBackground(a, false)
            return (ok, "after the rule ended: \(said)")
        }

        // 7. its app comes to the front and goes again: only the program is lifted, so what it started while slowed stays
        // slow, and the rule slowing it once more is not a newer slowing for it; the rule ending sets that back
        check("set-back-older-rule-slowed-again") { top, first, second, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            guard wait(30, { isSlowed(a) }) else { return (false, "what started under the slowed program never read slow") }
            usleep(1_300_000)
            w.frontChanged(path)
            let lifted = isFullSpeed(top) && isSlowed(a)
            w.frontChanged(nil)
            applyRule(w, top)
            let again = isSlowed(top)
            w.removeRule(key: key)
            return (lifted && again && isFullSpeed(top) && isFullSpeed(a), "lifted left it slow \(lifted); slowed again \(again); after the rule ended: top \(priority(top)), started while slowed \(priority(a))")
        }

        // 8. the rule ends while its app is in front: what started before the slowing is still left
        check("set-back-older-rule-lifted") { top, first, second, _ in
            let w = watcher()
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let b = second() else { return (false, "no second program started") }
            guard wait(30, { isSlowed(b) }) else { return (false, "what started under the slowed program never read slow") }
            w.frontChanged(path)
            w.removeRule(key: key)
            let ok = isFullSpeed(top) && isFullSpeed(b) && isSlowed(a)
            let said = treePriorities(top, a, b)
            setBackground(a, false)
            return (ok, "after the rule ended while its app was in front: \(said)")
        }

        // 9. a program slow already when a rule slows it has no known first slowing: what is under it is all set back
        check("set-back-older-rule-already-slow") { top, first, _, _ in
            let w = watcher()
            guard holdSlow(top) else { return (false, "the program would not stay slow") }
            guard let a = first() else { return (false, "no first program started") }
            guard wait(30, { isSlowed(a) }) else { return (false, "what started under the slowed program never read slow") }
            guard holdSlow(top) else { return (false, "the program would not stay slow") }
            var c = card(top); c.trustKey = key
            CoolerRules.add(key, name: "older-check")
            applyRule(w, top)
            w.removeRule(key: key)
            return (isFullSpeed(top) && isFullSpeed(a), "after the rule ended: top \(priority(top)), under it \(priority(a))")
        }

        // 10. set back for good, then slowed by the rule again: the second slowing has its own time
        check("set-back-older-rule-second-time") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            w.removeRule(key: key)
            let back = isFullSpeed(top)
            guard let a = first() else { return (false, "no first program started") }
            guard holdSlow(a) else { return (false, "the first program would not stay slow") }
            CoolerRules.add(key, name: "older-check")
            applyRule(w, top)
            w.removeRule(key: key)
            let ok = back && isFullSpeed(top) && isSlowed(a)
            let said = "top \(priority(top)), the older one \(priority(a))"
            setBackground(a, false)
            return (ok, "set back first \(back); after the second slowing ended: \(said)")
        }

        // 11. memory of the first slowing lost while the program is lifted (a launch since): it is not known, so what it
        // started while slowed is all set back, not left as if it were older
        check("set-back-older-rule-memory-lost") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            guard wait(30, { isSlowed(a) }) else { return (false, "what started under the slowed program never read slow") }
            usleep(1_300_000)
            w.frontChanged(path)
            w.ruleFirstSlowed = [:]
            w.frontChanged(nil)
            applyRule(w, top)
            w.removeRule(key: key)
            return (isFullSpeed(top) && isFullSpeed(a), "after the rule ended: top \(priority(top)), started while slowed \(priority(a))")
        }

        // 12. Run it cooler on a program a rule had lifted is not a newer slowing for what it started before
        check("set-back-older-rule-lifted-then-card") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            guard wait(30, { isSlowed(a) }) else { return (false, "what started under the slowed program never read slow") }
            usleep(1_300_000)
            w.frontChanged(path)
            _ = w.setCooler(card(top), on: true)
            _ = w.setCooler(card(top), on: false)
            return (isFullSpeed(top) && isFullSpeed(a), "after: top \(priority(top)), started while slowed \(priority(a))")
        }

        // 13. a rule's line restored at a launch has no known first slowing (an earlier build wrote the time of each
        // slowing, which a lift makes newer): what it started is all set back
        check("set-back-older-rule-restored") { top, first, _, _ in
            let w = watcher()
            var c = card(top); c.trustKey = key
            _ = w.setCooler(c, on: true); w.addRule(c)
            guard let a = first() else { return (false, "no first program started") }
            guard wait(30, { isSlowed(a) }) else { return (false, "what started under the slowed program never read slow") }
            usleep(1_300_000)
            var entries = SlowedRecord.load().entries
            for i in entries.indices { entries[i].since = Date().addingTimeInterval(600) }   // a record written with a late time
            SlowedRecord.save(entries)
            w.limiter.removeAll()
            let next = watcher()
            next.restoreAtLaunch(CarriedLimits.take())
            let back = next.cooledList.contains { $0.pid == top }
            next.removeRule(key: key)
            return (back && isFullSpeed(top) && isFullSpeed(a), "line restored \(back); after the rule ended: top \(priority(top)), started while slowed \(priority(a))")
        }
        return out
    }
}
