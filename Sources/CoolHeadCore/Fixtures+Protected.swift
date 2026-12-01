import Darwin
import Foundation

/// Checks for the protected list (Protected): what's on it, that no card offers to act on what's on it, that the CPU
/// limiter and Always cooler leave it out, that every action refuses it, and that anything held is let go.
extension Fixture {
    static func protectedSamples(_ now: Date) -> [(String, Card)] { [] }

    /// A made-up process: `parent` 1 is launchd (macOS started it), anything else a shell of yours.
    static func protectedProcess(_ name: String, _ path: String?, mine: Bool, parent: pid_t, args: [String]? = nil, cwd: String? = nil,
                                 start: Date, cores: Double = 2) -> Evidence {
        Evidence(pid: 99998, name: name, path: path, args: args ?? [path ?? name], cwd: cwd, start: start, mine: mine, coresNow: cores,
                 coresAverage: cores, performanceShare: nil, memoryBytes: 500_000_000,
                 ancestors: [Evidence.Ancestor(pid: parent, name: parent == 1 ? "launchd" : "zsh", path: parent == 1 ? "/sbin/launchd" : "/bin/zsh", args: [])],
                 writing: [], locks: [], progress: nil, bytesWrittenDuringSample: 0, lastOutput: nil, lastLine: nil,
                 savesAsItGoes: false, workStart: start)
    }

    /// An option that stops, pauses, slows, or limits.
    static func acts(_ f: Fix) -> Bool {
        switch f.kind {
        case .stop, .cooler, .pauseJob, .cpuCap: return true
        default: return false
        }
    }

    static func protectedChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let start = now.addingTimeInterval(-3 * 3600)
        func p(_ name: String, _ path: String?, mine: Bool, parent: pid_t, args: [String]? = nil, cwd: String? = nil) -> Evidence {
            protectedProcess(name, path, mine: mine, parent: parent, args: args, cwd: cwd, start: start)
        }
        let nehelper = p("nehelper", "/usr/libexec/nehelper", mine: false, parent: 1)
        let finder = p("Finder", "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", mine: true, parent: 1)
        let falcon = p("falcond", "/Library/CS/falcond", mine: true, parent: 1)
        let otherUser = p("backupagent", "/Library/PrivilegedHelperTools/com.example.backupagent", mine: false, parent: 1)
        let unreadable = p("mystery", nil, mine: true, parent: 1)
        let shellLoop = p("sh", "/bin/sh", mine: true, parent: 4242, args: ["sh", "-c", "while :; do :; done"])
        let zip = p("zip", "/usr/bin/zip", mine: true, parent: 4242)
        let orphanZsh = p("zsh", "/bin/zsh", mine: true, parent: 1)
        let script = p("python3", "/usr/bin/python3", mine: true, parent: 1, args: ["python3", "export.py"], cwd: "/Users/x/Photos")
        let render = p("render", "/Users/x/bin/render", mine: true, parent: 4242)
        let unreadableScript = p("python3", nil, mine: true, parent: 4242, args: ["python3", "export.py"], cwd: "/Users/x/Photos")
        let app = p("Huddle", "/Applications/Huddle.app/Contents/MacOS/Huddle", mine: true, parent: 1)

        // 1. what's on the list, and why
        let reasons: [(String, Evidence, Protected.Reason?)] = [
            ("nehelper", nehelper, .macOS), ("Finder", finder, .macOS), ("falcond", falcon, .security("CrowdStrike Falcon")),
            ("another user's helper", otherUser, .notYours), ("an unreadable program", unreadable, .unknown),
            ("your shell loop", shellLoop, nil), ("zip you ran", zip, nil), ("a shell launchd adopted", orphanZsh, nil),
            ("a script run by macOS's Python", script, nil), ("a script whose runner cannot be read", unreadableScript, nil), ("your own tool", render, nil), ("an app", app, nil)]
        let wrong = reasons.filter { Protected.reason($0.1) != $0.2 }.map { "\($0.0): \(String(describing: Protected.reason($0.1)))" }
        let me = Protected.reason(pid: getpid()) == .coolHead
        let coolHeadApp = "/Applications/Cool Head.app"
        let inside = Protected.isCoolHead(coolHeadApp + "/Contents/Helpers/coolhead-chrome-host", app: coolHeadApp)
            && !Protected.isCoolHead("/Applications/Cool Head Extra.app/Contents/MacOS/x", app: coolHeadApp)
            // run from a build folder, as this selftest is, nothing beside it counts as Cool Head
            && !Protected.isCoolHead("/Users/x/coolhead/.build/release/coolhead-chrome-host", app: "/Users/x/coolhead/.build/release")
            && Protected.reason(path: coolHeadApp + "/Contents/MacOS/Cool Head", name: "Cool Head", mine: true, startedByMacOS: true, script: false, app: coolHeadApp) == .coolHead
        // launchd runs as root, which macOS doesn't let Cool Head read: not yours
        let launchd = Protected.reason(pid: 1) == .notYours
        let apps = Protected.reason(appPath: "/System/Applications/Mail.app") == .macOS
            && Protected.reason(appPath: "/Applications/GlobalProtect.app") == .security("GlobalProtect")
            && Protected.reason(appPath: "/Applications/Huddle.app") == nil
        review.append(("protected-list-says-why", wrong.isEmpty && me && inside && launchd && apps,
                       wrong.isEmpty ? "every case as expected; this selftest \(me), inside Cool Head's app \(inside), launchd \(launchd), apps \(apps)" : wrong.joined(separator: "; ")))

        // 2. no card offers to stop, pause, slow, or limit what's on it, busy or stuck, on battery or not; your own tool
        // still gets them, so the check isn't empty
        let protectedOnes = [("nehelper", nehelper), ("Finder", finder), ("falcond", falcon), ("another user's helper", otherUser),
                             ("an unreadable program", unreadable)]
        var offered: [String] = []
        for (name, e) in protectedOnes {
            for (when, c) in [("busy", Card.make(e, now: now, busySince: start)), ("warm", Card.make(e, now: now, busySince: start, warm: true)),
                              ("on battery", Card.make(e, now: now, busySince: start, battery: 30))] {
                offered += c.fixes.filter(acts).map { "\(name), \(when): \($0.id)" }
            }
            for kind in [Hang.Kind.paused, .diskWait, .notResponding] {
                let h = Hang.body(kind, e, stuckFor: 3600, who: name, waiting: [], volumes: [], terminal: nil, now: now)
                // force quit stays for an app of macOS's you opened (Finder, Mail), as in the Apple menu
                offered += h.fixes.filter { acts($0) || ($0.kind == .forceQuit && !Protected.offersQuit(e)) }.map { "\(name), \(kind.rawValue): \($0.id)" }
            }
        }
        let own = Card.make(render, now: now, busySince: start, warm: true).fixes.filter(acts).map(\.id)
        let ownOnBattery = Card.make(render, now: now, busySince: start, battery: 30).fixes.filter(acts).map(\.id)
        // force quit: an app of macOS's you opened, as from the Apple menu, but never security software
        let mail = p("Mail", "/System/Applications/Mail.app/Contents/MacOS/Mail", mine: true, parent: 1)
        let gp = p("GlobalProtect", "/Applications/GlobalProtect.app/Contents/MacOS/GlobalProtect", mine: true, parent: 1)
        func forceQuits(_ e: Evidence) -> Bool {
            Hang.body(.notResponding, e, stuckFor: 60, who: e.name, waiting: [], volumes: [], terminal: nil, now: now).fixes.contains { $0.kind == .forceQuit }
        }
        let quitOK = forceQuits(mail) && !forceQuits(gp)
        review.append(("protected-list-cards-offer-nothing", offered.isEmpty && own.contains("stop") && own.contains("cooler")
                       && ownOnBattery.contains("pausejob") && quitOK,
                       offered.isEmpty ? "none offered; your own tool: \(own.joined(separator: ", ")), on battery: \(ownOnBattery.joined(separator: ", ")); force quit Mail \(forceQuits(mail)), GlobalProtect \(forceQuits(gp))"
                                       : offered.joined(separator: "; ")))

        // 3. the CPU limiter never holds one: launchd and this selftest are left out of a group, and a member that
        // becomes protected is let out and continued
        if let loop = busyLoop() {
            let a = loop.processIdentifier
            let limiter = CPULimiter()
            limiter.set("t", pids: [a, 1, getpid()], trust: nil, root: a, level: .slow)
            let onSet = limiter.snapshot["t"]?.pids ?? []
            limiter.update("t", pids: [a, 1, getpid()])
            let onUpdate = limiter.snapshot["t"]?.pids ?? []
            limiter.protects = { $0 == a || Protected.reason(pid: $0) != nil }
            limiter.update("t", pids: [a])
            usleep(300_000)
            let letOut = limiter.snapshot["t"]?.pids ?? [a]
            let running = Proc.bsd(a)?.stopped == false
            limiter.removeAll()
            end(loop)
            review.append(("protected-list-limiter-leaves-them-out", onSet == [a] && onUpdate == [a] && letOut.isEmpty && running,
                           "on set \(onSet.sorted()), on update \(onUpdate.sorted()), once protected \(letOut.sorted()), running \(running)"))
        } else {
            review.append(("protected-list-limiter-leaves-them-out", false, "could not start a busy loop"))
        }

        /// A child process of this selftest that sleeps for 20 seconds.
        func sleeper(_ path: String = "/bin/sleep") -> Process? {
            let s = Process(); s.executableURL = URL(fileURLWithPath: path); s.arguments = ["20"]
            return (try? s.run()) != nil ? s : nil
        }

        // 4. every action refuses it, whatever offered it: launchd (macOS's own) and this selftest (Cool Head)
        let w = Watcher()
        func card(_ pid: pid_t) -> LiveCard {
            LiveCard(id: "p\(pid)", pid: pid, start: Proc.bsd(pid)?.start, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
        }
        func refused(_ o: Watcher.Outcome, _ r: Protected.Reason) -> Bool { if case .failed(let why) = o { return why == r.why }; return false }
        let selfPriority = Proc.schedulingPriority(getpid()) ?? -1
        let coolerSelf = w.setCooler(card(getpid()), on: true)
        let stillFull = (Proc.schedulingPriority(getpid()) ?? -1) == selfPriority
        _ = w.setCooler(card(getpid()), on: false)
        var actions = [("run cooler", refused(coolerSelf, .coolHead) && stillFull),
                       ("limit", refused(w.limit(card(getpid()), level: .slow), .coolHead))]
        // pause and stop: a sleeper of this selftest's stands in for one of macOS's own services that runs as you
        // (Finder, say), since one run as root can't be read or signalled at all
        if let s = sleeper() {
            usleep(200_000)
            let sp = s.processIdentifier
            w.protects = { $0 == sp ? .macOS : Protected.reason(pid: $0) }
            actions.append(("pause", refused(w.pauseJob(card(sp)), .macOS) && Proc.bsd(sp)?.stopped == false))
            actions.append(("stop", refused(w.stop(card(sp)), .macOS) && s.isRunning))
            actions.append(("stop and delete", refused(w.stopAndTrash(card(sp), paths: [], launchItem: nil), .macOS) && s.isRunning))
            w.protects = { Protected.reason(pid: $0) }
            end(s)
        } else {
            actions.append(("pause and stop", false))
        }
        // force quit: refused for security software, allowed for an app of macOS's you opened (a sleeper stands in)
        var quit = (refused: false, allowed: false)
        if let s = sleeper(), let t = sleeper() {
            usleep(200_000)
            w.protects = { $0 == s.processIdentifier ? .security("GlobalProtect") : $0 == t.processIdentifier ? .macOS : Protected.reason(pid: $0) }
            quit.refused = refused(w.forceQuit(card(s.processIdentifier)), .security("GlobalProtect")) && s.isRunning
            quit.allowed = { if case .done = w.forceQuit(card(t.processIdentifier)) { return true }; return false }()
            w.protects = { Protected.reason(pid: $0) }
            end(s); end(t)
        }
        // Always cooler's + button: security software, macOS's own apps, and Cool Head can't have a rule; other apps can
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        let plus = (security: w.addRule(appPath: "/Applications/GlobalProtect.app"), macOS: w.addRule(appPath: "/System/Applications/Mail.app"),
                    app: w.addRule(appPath: "/Applications/Huddle.app"))
        let rules = CoolerRules.all.count
        Trust.defaults = saved
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let all = actions + [("force quit security software", quit.refused), ("force quit macOS's app", quit.allowed),
                             ("+ security software", !plus.security), ("+ macOS's app", !plus.macOS), ("+ another app", plus.app && rules == 1)]
        review.append(("protected-list-actions-refused", all.allSatisfy(\.1) && w.cooled.isEmpty && w.pausedJobs.isEmpty,
                       all.map { "\($0.0) \($0.1 ? "as expected" : "NOT as expected")" }.joined(separator: ", ")))

        // 5. anything held is let go: a child process of this selftest slowed, another paused, and a script under an
        // Always cooler rule, each then marked protected, are back to full speed and carrying on, and the rule doesn't
        // slow it again (a script, since macOS stops a copy of its own sleep run from another folder)
        let folder = NSTemporaryDirectory() + "coolhead-test-protected-\(getpid())"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let scriptFile = folder + "/coolhead-test-sleep.sh"
        try? "sleep 20\n".write(toFile: scriptFile, atomically: true, encoding: .utf8)
        let s3 = Process(); s3.executableURL = URL(fileURLWithPath: "/bin/sh"); s3.arguments = [scriptFile]
        if let s1 = sleeper(), let s2 = sleeper(), (try? s3.run()) != nil {
            usleep(200_000)
            let (p1, p2, p3) = (s1.processIdentifier, s2.processIdentifier, s3.processIdentifier)
            let w = Watcher()
            let slowed = { if case .done = w.setCooler(card(p1), on: true) { return true }; return false }() && (Proc.schedulingPriority(p1) ?? 99) <= 4
            let paused = { if case .done = w.pauseJob(card(p2)) { return true }; return false }() && Proc.bsd(p2)?.stopped == true
            // a rule, in a throwaway set of settings
            let suite = "coolhead.selftest.\(UUID().uuidString)"
            let saved = Trust.defaults
            if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
            // its key as the rules read it (Watcher.ruledProcesses)
            let key = Trust.key(path: Proc.path(p3), name: Proc.bsd(p3)?.name ?? "sh", args: Proc.args(p3), cwd: Proc.cwd(p3))
            if let key { CoolerRules.add(key, name: "coolhead-test-sleep.sh") }
            w.applyRulesNow()
            usleep(400_000)                   // macOS may take a moment to move it (see Watcher.setCooler)
            let ruled = (Proc.schedulingPriority(p3) ?? 99) <= 4
            w.protects = { [p1, p2, p3].contains($0) ? .macOS : nil }
            w.releaseProtected()
            w.applyRulesNow()
            usleep(400_000)
            let parts = (slowed: (Proc.schedulingPriority(p1) ?? 0) > 4, paused: Proc.bsd(p2)?.stopped == false,
                         ruled: (Proc.schedulingPriority(p3) ?? 0) > 4, lists: w.cooled.isEmpty && w.pausedJobs.isEmpty)
            let released = parts.slowed && parts.paused && parts.ruled && parts.lists
            if let key { CoolerRules.remove(key) }
            Trust.defaults = saved
            UserDefaults.standard.removePersistentDomain(forName: suite)
            w.resumeAllPaused(why: "selftest")
            [s1, s2, s3].forEach { end($0) }
            review.append(("protected-list-lets-go", slowed && paused && ruled && released,
                           "slowed \(slowed), paused \(paused), under a rule \(ruled) (\(key ?? "no key")); once protected, all let go \(released) (\(parts))"))
        } else {
            review.append(("protected-list-lets-go", false, "could not start the sleepers"))
        }
        try? FileManager.default.removeItem(atPath: folder)
        return review
    }
}
