import Foundation

/// Checks that a process Cool Head sets back to full speed for good takes what it started while slowed with it
/// (Watcher.setBackWithStarted), and that what something else holds slow stays slow. Each uses a test shell that, once
/// told to, starts a shell which starts a `tail`: slowing the first before that, both inherit it.
extension Fixture {
    static func setBackSamples(_ now: Date) -> [(String, Card)] { [] }

    static func setBackChecks(_ now: Date) -> [(String, Bool, String)] {
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        defer { Trust.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }
        var out: [(String, Bool, String)] = []

        func priority(_ p: pid_t) -> Int { Proc.schedulingPriority(p) ?? -1 }
        func isSlowed(_ p: pid_t) -> Bool { (0...4).contains(priority(p)) }
        // waited for, never read after a fixed pause: on a busy Mac a program shows its inherited priority late, and a
        // slowed shell can take over 3 seconds to start anything (#228)
        func wait(_ seconds: Double = 60, _ done: () -> Bool) {
            let deadline = Date().addingTimeInterval(seconds)
            while !done() && Date() < deadline { usleep(20_000) }
        }
        func isFullSpeed(_ p: pid_t) -> Bool { wait(1) { priority(p) > 4 }; return priority(p) > 4 }
        func watcher() -> Watcher { let w = Watcher(); w.toolsStore = ToolsCooler(defaults: nil); return w }
        func card(_ p: pid_t, trust: String? = nil) -> LiveCard {
            var c = LiveCard(id: "setback\(p)", pid: p, start: Proc.bsd(p)?.start,
                             card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            c.displaySubject = "set-back-check"; c.trustKey = trust; c.trustName = "set-back-check"
            return c
        }

        /// A check with a fresh test tree: `top` is running, and `go` has it start `child`, which starts `deep`.
        func check(_ id: String, _ body: (_ top: pid_t, _ go: () -> (child: pid_t, deep: pid_t)?) -> (Bool, String)) {
            let flag = NSTemporaryDirectory() + "coolhead-test-set-back-\(UUID().uuidString)"
            defer { try? FileManager.default.removeItem(atPath: flag) }
            let sh = Process()
            sh.executableURL = URL(fileURLWithPath: "/bin/sh")
            sh.arguments = ["-c", "while [ ! -f \(flag) ]; do /bin/sleep 0.05; done; /bin/sh -c '/usr/bin/tail -f /dev/null & wait' & wait"]
            guard Fixture.start(sh) else { out.append((id, false, "could not start the test shell")); return }
            defer { Fixture.end(sh) }
            usleep(200_000)
            let top = sh.processIdentifier
            let (ok, note) = body(top) {
                FileManager.default.createFile(atPath: flag, contents: nil)
                var child: pid_t?, deep: pid_t?
                wait {
                    child = Proc.children(of: top).first { Proc.path($0) != "/bin/sleep" }
                    deep = child.flatMap { c in Proc.children(of: c).first { Proc.path($0) == "/usr/bin/tail" } }
                    return deep != nil
                }
                guard let child, let deep else { return nil }
                // a slowed top's children inherit it, though they may read normal for a moment
                if isSlowed(top) { wait { isSlowed(child) && isSlowed(deep) } }
                return (child, deep)
            }
            out.append((id, ok, note))
        }
        let none = (false, "the test shell started nothing")
        func treePriorities(_ top: pid_t, _ s: (child: pid_t, deep: pid_t)) -> String { "top \(priority(top)), child \(priority(s.child)), its child \(priority(s.deep))" }

        // Back to full speed on a card's line
        check("set-back-card") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            let before = isSlowed(s.child) && isSlowed(s.deep)
            _ = w.setCooler(card(top), on: false)
            return (before && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), "inherited \(before); then \(treePriorities(top, s))")
        }

        // a rule removed
        check("set-back-rule-removed") { top, go in
            let w = watcher(), key = "program:/Users/x/bin/set-back"
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            let before = isSlowed(s.child) && isSlowed(s.deep)
            w.removeRule(key: key)
            return (before && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), "inherited \(before); then \(treePriorities(top, s))")
        }

        // what has a line of its own stays slow, and so does what it started
        check("set-back-leaves-own-line") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            _ = w.setCooler(card(s.child), on: true)
            _ = w.setCooler(card(top), on: false)
            let kept = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            // nor does the second setting back reach under it
            w.toolsStore.againAfter = 0
            _ = w.toolsStore.keepUp(busy: [], set: { w.setBackground($0, $1) }, heldElsewhere: w.heldElsewhere)
            let still = isSlowed(s.child) && isSlowed(s.deep)
            let line = treePriorities(top, s)
            _ = w.setCooler(card(s.child), on: false)
            return (kept && still && isFullSpeed(s.child) && isFullSpeed(s.deep), "\(line); after the second setting back still \(still); its own Back to full speed \(isFullSpeed(s.deep))")
        }

        // what an app's tools hold stays slow, with what it started
        check("set-back-leaves-tools") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            let held = w.toolsStore.slow(app: top, name: "SetBack", bundle: "/nonexistent.app", members: [s.child], set: { w.setBackground($0, $1) }).slowed == 1
            _ = w.setCooler(card(top), on: false)
            let ok = held && isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            let line = treePriorities(top, s)
            _ = w.toolsStore.release(app: top, set: { w.setBackground($0, $1) })
            return (ok, "held by tools \(held); \(line)")
        }
        // a line whose own process an app's tools hold too (here as this selftest's) is set back alone: the rest is theirs
        check("set-back-line-tools-hold-too") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            let held = w.toolsStore.slow(app: getpid(), name: "SetBack", bundle: "/nonexistent.app", members: [top], set: { w.setBackground($0, $1) }).slowed == 1
            _ = w.setCooler(card(top), on: false)
            let ok = held && isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            let line = treePriorities(top, s)
            _ = w.toolsStore.release(app: getpid(), set: { w.setBackground($0, $1) })
            return (ok, "held by tools \(held); \(line)")
        }

        // a rule's app coming to the front lifts only the app itself, and removing the rule later still reaches the rest
        check("set-back-front-lifts-alone") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go(), let start = Proc.bsd(top)?.start else { return none }
            w.frontChanged(path)
            let front = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            w.frontChanged(nil)
            w.applyRules([Watcher.Ruled(pid: top, start: start, key: key)], Date().addingTimeInterval(600))
            let again = isSlowed(top)
            w.removeRule(key: key)
            return (front && again && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep),
                    "in front, only the app \(front); slowed again \(again); removed: \(treePriorities(top, s))")
        }

        // the same when the sample, not the app coming to the front, lifts the app alone
        check("set-back-front-by-sample") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            w.frontChanged(path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go(), let start = Proc.bsd(top)?.start else { return none }
            w.applyRules([Watcher.Ruled(pid: top, start: start, key: key)], Date().addingTimeInterval(600))
            let lifted = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep) && w.cooled.isEmpty
            w.removeRule(key: key)
            return (lifted && isFullSpeed(s.child) && isFullSpeed(s.deep), "lifted by a sample, only the app \(lifted); rule removed: \(treePriorities(top, s))")
        }

        // a plain Quit
        check("set-back-at-quit") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.beforeQuit()
            w.toolsBackToFullSpeed(why: "Cool Head quit")
            // no sample follows, so the second setting back is done at the quit, and nothing is said about tools
            let settled = !w.toolsStore.settingBackAgain && !w.activity.contains { $0.text.hasPrefix("Tools running cooler back") }
            return (settled && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), "second setting back done, no tools line \(settled); \(treePriorities(top, s))")
        }

        // a change macOS dropped at the quit, on the line's own process too: its line is still listed (beforeQuit leaves it),
        // yet the second setting back reaches it
        check("set-back-at-quit-dropped") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.beforeQuit()
            for p in [top, s.deep] { _ = setpriority(4, id_t(p), 0x1000) }       // as if the first setting back had not held
            let dropped = isSlowed(top) && isSlowed(s.deep)
            w.toolsBackToFullSpeed(why: "Cool Head quit")
            return (dropped && isFullSpeed(top) && isFullSpeed(s.deep), "put back to slow \(dropped); then \(treePriorities(top, s))")
        }

        // a quit to open again, for a line that can't be carried (no start time)
        check("set-back-at-reopen-no-start") { top, go in
            let w = watcher()
            var c = card(top); c.start = nil
            _ = w.setCooler(c, on: true)
            guard let s = go() else { return none }
            w.quittingToReopen = true
            w.beforeQuit()
            return (isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), treePriorities(top, s))
        }

        // after a crash; what the carried copy holds stays slow
        check("set-back-after-crash") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            let next = watcher()
            next.recoverSlowed(except: CarriedLimits())
            return (isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), treePriorities(top, s))
        }
        check("set-back-after-crash-leaves-carried") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            _ = w.setCooler(card(s.child), on: true)
            var carried = CarriedLimits()
            carried.items = Watcher.carriedItems(w.cooled.values.filter { $0.pid == s.child })
            let next = watcher()
            next.recoverSlowed(except: carried)
            return (carried.items.count == 1 && isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep), treePriorities(top, s))
        }
        // a rule for the app in front, found in the record at launch, is let go for now: the app alone
        check("set-back-after-crash-front-alone") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            let next = watcher()
            next.frontChanged(path)
            next.recoverSlowed(except: CarriedLimits())
            let ok = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            let line = treePriorities(top, s)
            CoolerRules.remove(key)
            return (ok, line)
        }

        // what a quit to open again carried, but can't come back: a rule that has ended, and one on the protected list now
        for (id, refused) in [("set-back-carried-rule-ended", false), ("set-back-carried-refused", true)] {
            check(id) { top, go in
                let w = watcher()
                _ = w.setCooler(card(top), on: true)
                guard let s = go(), let start = Proc.bsd(top)?.start.timeIntervalSince1970 else { return none }
                var c = CarriedLimits()
                let next = watcher()
                if refused {
                    c.items = Watcher.carriedItems(Array(w.cooled.values))
                    next.protects = { $0 == top ? .macOS : nil }
                } else {
                    c.ruled = [.init(key: "\(top)-\(start)", pid: top, start: start, rule: "program:/Users/x/bin/set-back-gone", name: "x", since: now)]
                }
                next.restoreCarried(c)
                return (next.cooled.isEmpty && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), treePriorities(top, s))
            }
        }

        // one found to be on the protected list while Cool Head holds it
        check("set-back-protected") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.protects = { $0 == top ? .macOS : nil }
            w.releaseProtected()
            return (w.cooled.isEmpty && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), treePriorities(top, s))
        }

        // macOS drops a change made while a program is starting, so what was set back is set back once more
        check("set-back-again") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go(), let start = Proc.bsd(top)?.start.timeIntervalSince1970 else { return none }
            _ = w.toolsStore.setBack([top: start], set: { p, on in p == s.deep ? true : w.setBackground(p, on) }, leave: [])
            let dropped = isSlowed(s.deep)
            w.toolsStore.againAfter = 0
            _ = w.toolsStore.keepUp(busy: [], set: { w.setBackground($0, $1) })
            return (dropped && isFullSpeed(s.deep), "dropped at first \(dropped), then \(priority(s.deep))")
        }

        // a rule's app in front, then the rule goes: what the app started while slowed is reached from what was left alone
        check("set-back-front-then-rule-removed") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.frontChanged(path)
            let front = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            w.removeRule(key: key)
            return (front && isFullSpeed(top) && isFullSpeed(s.child) && isFullSpeed(s.deep), "in front, only the app \(front); rule removed: \(treePriorities(top, s))")
        }
        // and a quit does the same, with the rule stored
        check("set-back-front-then-quit") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.frontChanged(path)
            let front = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            w.beforeQuit()
            return (front && isFullSpeed(s.child) && isFullSpeed(s.deep), "in front, only the app \(front); after the quit: \(treePriorities(top, s))")
        }
        // slowed again by its rule, the program's own line takes over: the record is dropped, so a Quit doesn't act twice
        check("set-back-front-then-slowed-again") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go(), let start = Proc.bsd(top)?.start else { return none }
            w.frontChanged(path); w.frontChanged(nil)
            w.applyRules([Watcher.Ruled(pid: top, start: start, key: key)], Date().addingTimeInterval(600))
            let again = isSlowed(top) && w.cooled.values.contains { $0.pid == top }
            return (again && isSlowed(s.child) && isSlowed(s.deep) && !w.hasSetBackAlone, "slowed again \(again); \(treePriorities(top, s))")
        }

        // Speed up on an app's tools leaves what a program with a line of its own started
        check("set-back-speed-up-leaves-held-subtree") { top, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            let held = w.toolsStore.slow(app: top, name: "SetBack", bundle: "/nonexistent.app", members: [s.child], set: { w.setBackground($0, $1) }).slowed == 1
            _ = w.setCooler(card(s.child), on: true)
            _ = w.toolsStore.release(app: top, set: { w.setBackground($0, $1) }, heldElsewhere: w.heldElsewhere)
            let ok = held && isSlowed(s.child) && isSlowed(s.deep)
            let line = treePriorities(top, s)
            _ = w.setCooler(card(s.child), on: false)
            return (ok, "held by tools \(held); a line of its own on the child: \(line)")
        }

        // a program a line took over since a rule's app was in front is the line's: the rule ending leaves it, and what it started
        check("set-back-front-then-card-line") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.frontChanged(path)
            _ = w.setCooler(card(top), on: true)                 // Run it cooler on it, by hand
            w.removeRule(key: key)
            let kept = isSlowed(top) && isSlowed(s.child) && isSlowed(s.deep)
            let line = treePriorities(top, s)
            _ = w.setCooler(card(top), on: false)
            return (kept, "rule removed over a line of its own: \(line)")
        }

        // a rule that has gone without being removed from the panel (its record cleared elsewhere) is reached by the next sample
        check("set-back-front-then-rule-gone") { top, go in
            let w = watcher(), path = "/Applications/coolhead-test-set-back.app", key = Trust.key(appPath: path)
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.frontChanged(path)
            let front = isFullSpeed(top) && isSlowed(s.child) && isSlowed(s.deep)
            CoolerRules.remove(key)
            w.applyRules([], Date())
            return (front && isFullSpeed(s.child) && isFullSpeed(s.deep), "in front, only the app \(front); rule gone, then a sample: \(treePriorities(top, s))")
        }

        // the timer itself: the watcher's own hook sets back again on the main thread, with no sample
        check("set-back-timer-fires") { top, go in
            let w = watcher()
            w.secondSettingDelay = 0.05
            _ = w.setCooler(card(top), on: true)
            guard let s = go(), let start = Proc.bsd(top)?.start.timeIntervalSince1970 else { return none }
            guard Thread.isMainThread else { return (false, "the selftest is not on the main thread, where the timer runs") }
            _ = w.toolsStore.setBack([top: start], set: { p, on in p == s.deep ? true : w.setBackground(p, on) }, leave: [])
            let dropped = isSlowed(s.deep)
            let until = Date().addingTimeInterval(10)
            while w.toolsStore.settingBackAgain && Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return (dropped && isFullSpeed(s.deep), "dropped \(dropped), then \(priority(s.deep)) with no sample")
        }

        // the second setting back is done by a timer, not only by a sample: told when something waits, and the watcher
        // does it
        check("set-back-again-by-timer") { top, go in
            let w = watcher()
            let told = DispatchSemaphore(value: 0)
            let wired = w.toolsStore.needsAgain != nil          // as the watcher sets it up
            w.toolsStore.needsAgain = { told.signal() }
            _ = w.setCooler(card(top), on: true)
            guard let s = go(), let start = Proc.bsd(top)?.start.timeIntervalSince1970 else { return none }
            _ = w.toolsStore.setBack([top: start], set: { p, on in p == s.deep ? true : w.setBackground(p, on) }, leave: [])
            let called = told.wait(timeout: .now() + 10) == .success
            let dropped = isSlowed(s.deep)
            // a second after the release, as the timer waits
            usleep(1_100_000)
            w.finishSettingBack()
            return (wired && called && dropped && isFullSpeed(s.deep) && !w.toolsStore.settingBackAgain,
                    "wired \(wired); told \(called); dropped \(dropped), then \(priority(s.deep))")
        }
        return out
    }
}
