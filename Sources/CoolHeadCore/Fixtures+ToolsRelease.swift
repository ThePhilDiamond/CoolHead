import Darwin
import Foundation

extension Fixture {
    static func toolsReleaseSamples(_ now: Date) -> [(String, Card)] { [] }

    /// Speed up, for a program that is just starting (ToolsCooler.release), live, on this selftest's own processes. macOS
    /// reports one at normal priority for a moment, and drops a change made while it is starting; both are stood in for
    /// here, so the check doesn't depend on timing. A stand-in app runs one tool: a shell with one program running from
    /// before it was slowed, which starts another when told to.
    static func toolsReleaseChecks(_ now: Date) -> [(String, Bool, String)] {
        let dir = NSTemporaryDirectory() + "coolhead-test-tools3-\(getpid())"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        func pri(_ p: pid_t?) -> Int { p.flatMap(Proc.schedulingPriority) ?? -1 }
        let watcher = Watcher()
        let plain: (pid_t, Bool) -> Bool = { watcher.setBackground($0, $1) }
        func tails(_ p: pid_t) -> [pid_t] { Proc.children(of: p).filter { Proc.path($0) == "/usr/bin/tail" } }
        // waited for, never read after a fixed pause
        func wait(_ done: () -> Bool) {
            let deadline = Date().addingTimeInterval(60)
            while !done() && Date() < deadline { usleep(20_000) }
        }
        var runs = 0
        // a stand-in app, its tool, and the program the tool already runs; `go` makes the tool start another
        func standIn(_ body: (_ app: pid_t, _ tool: pid_t, _ early: pid_t, _ go: @escaping () -> pid_t?) -> Void) {
            runs += 1
            let flag = dir + "/go\(runs)"
            let app = Process()
            app.executableURL = URL(fileURLWithPath: "/bin/sh")
            app.arguments = ["-c", "/bin/sh -c '/usr/bin/tail -f /dev/null & while [ ! -f \(flag) ]; do /bin/sleep 0.05; done; /usr/bin/tail -f /dev/null & wait' & wait"]
            guard Fixture.start(app) else { return }
            defer { Fixture.end(app) }
            let a = app.processIdentifier
            var tool: pid_t?, early: pid_t?
            wait { tool = Proc.children(of: a).first { Proc.path($0) != "/usr/bin/tail" }; early = tool.flatMap { tails($0).first }; return early != nil }
            guard let tool, let early else { return }
            body(a, tool, early) {
                FileManager.default.createFile(atPath: flag, contents: nil)
                var late: pid_t?
                wait { late = tails(tool).first { $0 != early }; return (0...4).contains(pri(late)) }
                return late
            }
        }
        func slow(_ s: ToolsCooler, _ app: pid_t, _ tool: pid_t) -> Bool {
            s.slow(app: app, name: "Start", bundle: "/nonexistent.app", members: [tool], set: plain).slowed == 1
        }
        /// Says it set `lost` back the first time, and doesn't, as macOS does for a program that is starting.
        func dropping(_ lost: @escaping () -> pid_t?) -> (pid_t, Bool) -> Bool {
            var dropped = false
            return { p, on in
                if !on, !dropped, p == lost() { dropped = true; return true }
                return plain(p, on)
            }
        }

        // every program the tool started is set back, whatever its priority reads; and one whose setting back macOS drops
        // is set back by the next sample once enough time has passed, though not before, and not while something else
        // holds it
        var oneOK = false, oneNote = "could not start the test shell"
        standIn { app, tool, early, go in
            let s = ToolsCooler(defaults: nil)
            watcher.toolsStore = s
            guard slow(s, app, tool), let late = go() else { return }
            var asked = Set<pid_t>()
            let lose = dropping { late }
            let earlyBefore = pri(early)
            _ = s.release(app: app, set: { p, on in if !on { asked.insert(p) }; return lose(p, on) })
            let stillSlow = pri(late), recordGone = s.all.isEmpty, waiting = s.settingBackAgain
            s.againAfter = 3600
            _ = s.keepUp(busy: [], set: plain)
            let tooSoon = pri(late)
            s.againAfter = 0
            _ = s.keepUp(busy: [], set: plain)
            let after = pri(late)
            oneOK = earlyBefore > 4 && asked.contains(early) && asked.contains(late) && (0...4).contains(stillSlow) && recordGone && waiting
                && (0...4).contains(tooSoon) && after > 4 && !s.settingBackAgain
            // the tool itself, recorded rather than found under another, is set back again too
            guard slow(s, app, tool) else { oneOK = false; return }
            _ = s.release(app: app, set: dropping { tool })
            let rootDropped = pri(tool)
            _ = s.keepUp(busy: [], set: plain)
            oneOK = oneOK && (0...4).contains(rootDropped) && pri(tool) > 4
            oneNote = "tool itself dropped \(rootDropped) then \(pri(tool)); program from before (priority \(earlyBefore)) asked for \(asked.contains(early)); new one: dropped \(stillSlow), record gone \(recordGone), a sample too soon \(tooSoon), a later one \(after), done \(!s.settingBackAgain)"
        }

        // a program the tool starts while Speed up is under way, before the tool itself is set back, is set back too
        var twoOK = false, twoNote = "could not start the test shell"
        standIn { app, tool, _, go in
            let s = ToolsCooler(defaults: nil)
            watcher.toolsStore = s
            guard slow(s, app, tool) else { return }
            var late: pid_t?, lateBefore = -1
            let r = s.release(app: app, set: { p, on in
                if !on, p == tool, late == nil { late = go(); lateBefore = pri(late) }
                return plain(p, on)
            })
            let after = pri(late)
            twoOK = (0...4).contains(lateBefore) && after > 4 && r?.failed == 0
            twoNote = "started during Speed up at \(lateBefore), then \(after)"
        }

        // and one started by a program found under the tool, while that one is being set back
        var deepOK = false, deepNote = "could not start the test shell"
        let first = dir + "/first", second = dir + "/second"
        let nest = Process()
        nest.executableURL = URL(fileURLWithPath: "/bin/sh")
        nest.arguments = ["-c", "/bin/sh -c 'while [ ! -f \(first) ]; do /bin/sleep 0.05; done; /bin/sh -c \"while [ ! -f \(second) ]; do /bin/sleep 0.05; done; /usr/bin/tail -f /dev/null & wait\" & wait' & wait"]
        if Fixture.start(nest) {
            defer { Fixture.end(nest) }
            let a = nest.processIdentifier
            func shell(under p: pid_t) -> pid_t? { Proc.children(of: p).first { Proc.path($0) != "/bin/sleep" && Proc.path($0) != "/usr/bin/tail" } }
            var tool: pid_t?, inner: pid_t?, deep: pid_t?, deepBefore = -1
            wait { tool = shell(under: a); return tool != nil }
            let s = ToolsCooler(defaults: nil)
            watcher.toolsStore = s
            if let tool, slow(s, a, tool) {
                FileManager.default.createFile(atPath: first, contents: nil)
                wait { inner = shell(under: tool); return (0...4).contains(pri(inner)) }
                _ = s.release(app: a, set: { p, on in
                    if !on, p == inner, deep == nil {
                        FileManager.default.createFile(atPath: second, contents: nil)
                        wait { deep = inner.flatMap { tails($0).first }; return (0...4).contains(pri(deep)) }
                        deepBefore = pri(deep)
                    }
                    return plain(p, on)
                })
                deepOK = (0...4).contains(deepBefore) && pri(deep) > 4
                deepNote = "started two deep during Speed up at \(deepBefore), then \(pri(deep))"
            }
        }

        // Cool Head quitting has no later sample, so it sets back again itself; slowing the tools again cancels a pending
        // second setting back; and what a held program is set to stays
        var threeOK = false, threeNote = "could not start the test shell"
        standIn { app, tool, _, go in
            let s = ToolsCooler(defaults: nil)
            watcher.toolsStore = s
            guard slow(s, app, tool), let late = go() else { return }
            let began = Date()
            _ = s.releaseAll(set: dropping { late })
            let waited = Date().timeIntervalSince(began)
            let quit = pri(late), quitDone = !s.settingBackAgain
            // slowed again by these tools before the second setting back: it stays slow
            guard slow(s, app, tool) else { return }
            s.againAfter = 3600
            _ = s.release(app: app, set: plain)
            let slowedAgain = slow(s, app, tool)
            s.againAfter = 0
            _ = s.keepUp(busy: [], set: plain)
            let kept = pri(tool)
            // and by a rule, or Run it cooler, which only tell the store through the watcher
            _ = s.release(app: app, set: plain)
            _ = watcher.setBackground(late, true)
            _ = s.keepUp(busy: [], set: plain)
            let ruled = pri(late)
            _ = plain(late, false)
            _ = slow(s, app, tool)
            _ = s.release(app: app, set: plain)
            var card = LiveCard(id: "start\(late)", pid: late, start: Proc.bsd(late)?.start,
                                card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [], reportSubject: "start-check")
            card.displaySubject = "start-check"
            _ = watcher.setCooler(card, on: true)
            _ = s.keepUp(busy: [], set: plain)
            let cooled = pri(late)
            // slowed by something else before Speed up, which names it as held; the next sample's list may not have it yet
            _ = plain(late, false)
            _ = slow(s, app, tool)
            _ = setpriority(4, id_t(late), 0x1000)
            _ = s.release(app: app, set: plain, heldElsewhere: [late])
            _ = s.keepUp(busy: [], set: plain)
            let heldBefore = pri(late)
            // one the watcher names as held
            _ = plain(late, false)
            _ = slow(s, app, tool)
            _ = s.release(app: app, set: plain)
            _ = setpriority(4, id_t(late), 0x1000)
            _ = s.keepUp(busy: [], set: plain, heldElsewhere: [late], beforeRelock: nil)
            let held = pri(late)
            _ = plain(late, false)
            threeOK = waited >= 0.25 && quit > 4 && quitDone && slowedAgain && (0...4).contains(kept) && (0...4).contains(ruled)
                && (0...4).contains(cooled) && (0...4).contains(held) && (0...4).contains(heldBefore)
            threeNote = "at a quit \(quit) after \(String(format: "%.1f", waited)) s; slowed again stays \(kept); by a rule \(ruled), Run it cooler \(cooled), held \(held), held before Speed up \(heldBefore)"
        }

        // a release in the middle of a sample: what the program that sample slowed started in that moment goes back too
        var fourOK = false, fourNote = "could not start the test shell"
        standIn { app, tool, early, go in
            let s = ToolsCooler(defaults: nil)
            watcher.toolsStore = s
            guard s.slow(app: app, name: "Start", bundle: "/nonexistent.app", members: [early], set: plain).slowed == 1 else { return }
            var late: pid_t?, lateBefore = -1
            _ = s.keepUp(busy: [tool], set: dropping { late }, heldElsewhere: [], beforeRelock: { late = go(); lateBefore = pri(late); _ = s.release(app: app, set: plain) })
            let dropped = pri(late)
            s.againAfter = 0
            _ = s.keepUp(busy: [], set: plain)
            let after = pri(late)
            fourOK = (0...4).contains(lateBefore) && (0...4).contains(dropped) && after > 4 && pri(tool) > 4 && s.all.isEmpty
            fourNote = "started by a tool a released sample had slowed: \(lateBefore), dropped \(dropped), then \(after)"
        }

        return [("tools-speed-up-just-started", oneOK, oneNote), ("tools-speed-up-started-meanwhile", twoOK, twoNote),
                ("tools-speed-up-started-deeper", deepOK, deepNote),
                ("tools-speed-up-again-lifetime", threeOK, threeNote), ("tools-speed-up-mid-sample", fourOK, fourNote)]
    }
}
