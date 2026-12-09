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
        return out
    }
}
