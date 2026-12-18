import Foundation

/// Checks for the record of what Cool Head slows beyond a program's own line (SlowedRecord's `lifted` and `child` kinds,
/// written before a slowing), what the launch does with it, and the scan for programs slowed by something else
/// (SlowedScan). Test programs are a shell that, once told to, starts a shell which starts a `tail` (slowed first, both
/// inherit it), and plain `sleep`s. Stored in a throwaway set, never the app's own settings.
extension Fixture {
    static func slowedScanSamples(_ now: Date) -> [(String, Card)] { [] }

    static func slowedScanChecks(_ now: Date) -> [(String, Bool, String)] {
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        defer { Trust.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }
        var out: [(String, Bool, String)] = []

        func pri(_ p: pid_t) -> Int { Proc.schedulingPriority(p) ?? -1 }
        func slow(_ p: pid_t) -> Bool { (0...4).contains(pri(p)) }
        // waited for, never read after a fixed pause: a program shows its inherited priority late on a busy Mac (#228)
        func wait(_ seconds: Double = 60, _ done: () -> Bool) {
            let deadline = Date().addingTimeInterval(seconds)
            while !done() && Date() < deadline { usleep(20_000) }
        }
        func full(_ p: pid_t) -> Bool { wait(1) { pri(p) > 4 }; return pri(p) > 4 }
        func pri(_ p: Process) -> Int { pri(p.processIdentifier) }
        func slow(_ p: Process) -> Bool { slow(p.processIdentifier) }
        func full(_ p: Process) -> Bool { full(p.processIdentifier) }
        func background(_ p: pid_t, _ on: Bool) { _ = setpriority(4, id_t(p), on ? 0x1000 : 0) }
        func background(_ p: Process, _ on: Bool) { background(p.processIdentifier, on) }
        func watcher() -> Watcher { let w = Watcher(); w.toolsStore = ToolsCooler(defaults: nil); return w }
        /// A crash or a force quit: no `beforeQuit`; what the limiter stopped is continued, as CPULimitRecord.recover does at
        /// the next launch. Then a new launch's Watcher.
        func crashAndLaunch(_ w: Watcher?, front: String? = nil) -> Watcher {
            w?.limiter.removeAll()
            let next = watcher()
            if let front { next.frontChanged(front) }
            next.restoreAtLaunch(CarriedLimits.take())
            return next
        }
        func card(_ p: pid_t, trust: String? = nil) -> LiveCard {
            var c = LiveCard(id: "scan\(p)", pid: p, start: Proc.bsd(p)?.start,
                             card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            c.displaySubject = "scan-check"; c.trustKey = trust; c.trustName = "scan-check"
            return c
        }
        func sleeper() -> Process? {
            let s = Process(); s.executableURL = URL(fileURLWithPath: "/bin/sleep"); s.arguments = ["30"]
            guard Fixture.start(s) else { return nil }
            usleep(200_000)
            return s
        }
        func start(_ p: pid_t) -> Double { Proc.bsd(p)?.start.timeIntervalSince1970 ?? 0 }
        func start(_ p: Process) -> Double { start(p.processIdentifier) }
        func rec() -> [SlowedRecord.Entry] { SlowedRecord.load().entries }
        func kinds() -> Set<String> { Set(rec().map { "\($0.pid)-\($0.from.rawValue)" }) }
        func said(_ w: Watcher) -> String? { w.activity.first { $0.text.hasPrefix("At background priority when Cool Head last ended") }?.text }
        let none = (false, "the test shell started nothing")
        let path = "/Applications/coolhead-test-slowed-scan.app", key = Trust.key(appPath: path)

        /// A check with a fresh test tree: `top` is running (`sh` is its process), and `go` has it start `child`, which
        /// starts `deep`.
        func check(_ id: String, _ body: (_ top: pid_t, _ sh: Process, _ go: () -> (child: pid_t, deep: pid_t)?) -> (Bool, String)) {
            let flag = NSTemporaryDirectory() + "coolhead-test-slowed-scan-\(UUID().uuidString)"
            defer { try? FileManager.default.removeItem(atPath: flag) }
            SlowedRecord.save([]); CoolerRules.remove(key)
            let sh = Process()
            sh.executableURL = URL(fileURLWithPath: "/bin/sh")
            sh.arguments = ["-c", "while [ ! -f \(flag) ]; do /bin/sleep 0.05; done; /bin/sh -c '/usr/bin/tail -f /dev/null & wait' & wait; while :; do /bin/sleep 1; done"]
            guard Fixture.start(sh) else { out.append((id, false, "could not start the test shell")); return }
            defer { Fixture.end(sh); CoolerRules.remove(key); SlowedRecord.save([]) }
            usleep(200_000)
            let top = sh.processIdentifier
            let (ok, note) = body(top, sh) {
                FileManager.default.createFile(atPath: flag, contents: nil)
                var child: pid_t?, deep: pid_t?
                wait {
                    child = Proc.children(of: top).first { Proc.path($0) != "/bin/sleep" }
                    deep = child.flatMap { c in Proc.children(of: c).first { Proc.path($0) == "/usr/bin/tail" } }
                    return deep != nil
                }
                guard let child, let deep else { return nil }
                if slow(top) { wait { slow(child) && slow(deep) } }
                return (child, deep)
            }
            out.append((id, ok, note))
        }
        func told(_ top: pid_t, _ s: (child: pid_t, deep: pid_t)) -> String { "top \(pri(top)), child \(pri(s.child)), its child \(pri(s.deep))" }

        // 1. what started under a slowed program is written to the record, with the program it started under, and taken
        // out when it is set back
        check("slowed-child-recorded-and-removed") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.noteInherited()
            let r = rec().filter { $0.from == .child }
            let written = Set(r.map(\.pid)) == [s.child, s.deep] && r.allSatisfy { $0.root == top && $0.rootStart.map { abs($0 - start(top)) < 1 } == true }
                && kinds().contains("\(top)-card")
            _ = w.setCooler(card(top), on: false)
            let removed = rec().isEmpty && Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil
            return (written && removed && full(top) && full(s.child) && full(s.deep), "written \(written); set back, record empty \(removed); \(told(top, s))")
        }

        // 1b. a sample finds them: the watcher's own pass (`land`) looks, with no call from the check
        check("slowed-child-found-by-sample") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.land(MacState(), [], own: 0, ruled: [], look: (over: false, judging: 0), now: Date())
            let found = Set(w.inheritedSlow.keys) == [s.child, s.deep] && kinds().contains("\(s.deep)-child")
            _ = w.setCooler(card(top), on: false)
            return (found && full(s.deep), "found by a sample \(found); \(told(top, s))")
        }

        // 1c. one held under another: what starts under the inner one is its, so setting back the outer leaves it slow
        check("slowed-child-nearest-held-program") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            _ = w.setCooler(card(s.child), on: true)
            wait { slow(s.deep) }
            w.noteInherited()
            let owner = w.inheritedSlow[s.deep]?.root == s.child
            _ = w.setCooler(card(top), on: false)
            let kept = slow(s.child) && slow(s.deep)
            let line = told(top, s)
            _ = w.setCooler(card(s.child), on: false)
            return (owner && kept && full(s.deep), "its program is the nearest held one \(owner); the outer one set back leaves it \(kept); \(line)")
        }

        // 1d. a Quit between samples: what started since the last one is recorded (or set back) at the quit
        check("slowed-quit-between-samples") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.beforeQuit()
            let recorded = kinds() == ["\(top)-rule", "\(s.child)-child", "\(s.deep)-child"]
            w.removeRule(key: key)
            return (recorded && full(top) && full(s.deep), "recorded at the quit \(recorded); \(told(top, s))")
        }

        // 1e. a set-back macOS refuses is recorded again and tried again at the next sample, not forgotten
        check("slowed-set-back-refused-retried") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard go() != nil else { return none }
            w.refuseSetting = [top]
            w.removeRule(key: key)
            let recorded = kinds().contains("\(top)-child") && slow(top)
            w.refuseSetting = []
            w.noteInherited()
            return (recorded && full(top) && rec().isEmpty, "rule removed, macOS refused: still recorded and slow \(recorded); next sample: \(pri(top)), record \(kinds())")
        }

        // 1e2. a program macOS keeps refusing is tried at each sample, but nothing is written or said again
        check("slowed-refused-stays-quiet") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard go() != nil else { return none }
            w.refuseSetting = [top]
            w.removeRule(key: key)
            w.noteInherited()
            Trust.defaults.set(Data("unchanged".utf8), forKey: SlowedRecord.defaultsKey)
            let lines = w.activity.count
            w.noteInherited(); w.noteInherited()
            let quiet = Trust.defaults.data(forKey: SlowedRecord.defaultsKey) == Data("unchanged".utf8) && w.activity.count == lines && slow(top)
            w.refuseSetting = []
            Trust.defaults.removeObject(forKey: SlowedRecord.defaultsKey)
            w.noteInherited()
            return (quiet && full(top), "three samples with macOS refusing: record and log untouched \(quiet); then accepted: \(pri(top))")
        }

        // 1e3. a retry of a refused set-back never undoes a newer slowing of the same program that has no line yet
        check("slowed-retry-leaves-newer-slowing") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard go() != nil else { return none }
            w.refuseSetting = [top]
            w.removeRule(key: key)
            w.refuseSetting = []
            w.readPriority = { _ in 31 }
            _ = w.setCooler(card(top), on: true)               // slowed again by hand; its priority shows late
            w.noteInherited()
            let left = slow(top)
            w.readPriority = { Proc.schedulingPriority($0) }
            _ = w.setCooler(card(top), on: false)
            return (left && full(top), "the retry left the newer slowing \(left); then set back \(pri(top))")
        }

        // 1f. the same at a launch: what the record says to set back and macOS refuses stays recorded
        if let a = sleeper() {
            let pa = a.processIdentifier
            background(a, true)
            SlowedRecord.save([.init(key: "c", pid: pa, start: start(a), from: .card, rule: nil, since: now)])
            let next = watcher()
            next.refuseSetting = [pa]
            next.restoreAtLaunch(CarriedLimits.take())
            let kept = slow(a) && kinds() == ["\(pa)-child"]
            next.refuseSetting = []
            next.noteInherited()
            out.append(("slowed-launch-set-back-refused-retried", kept && full(a) && rec().isEmpty, "refused at launch, still recorded \(kept); next sample \(pri(a)), record \(kinds())"))
            Fixture.end(a)
        } else { out.append(("slowed-launch-set-back-refused-retried", false, "could not start child processes")) }

        // 1g. macOS shows the new priority late: Run it cooler says it failed, and the program stays recorded (a launch sets
        // it back); setting it back clears the record
        if let a = sleeper() {
            let w = watcher(), pa = a.processIdentifier
            w.readPriority = { _ in 31 }
            var failed = false
            if case .failed = w.setCooler(card(pa), on: true) { failed = true }
            let recorded = kinds() == ["\(pa)-card"] && slow(a)
            w.readPriority = { Proc.schedulingPriority($0) }
            _ = w.setCooler(card(pa), on: false)
            out.append(("slowed-late-priority-recorded", failed && recorded && full(a) && rec().isEmpty, "said it failed \(failed); slow and still recorded \(recorded); then set back: \(pri(a)), record \(kinds())"))
            Fixture.end(a)
        } else { out.append(("slowed-late-priority-recorded", false, "could not start child processes")) }

        // 1g2. a late slowing with no line is set back at a plain Quit (nothing would at the next launch), and a retry
        // never undoes it before then
        if let a = sleeper() {
            let w = watcher(), pa = a.processIdentifier
            w.readPriority = { _ in 31 }
            _ = w.setCooler(card(pa), on: true)
            w.noteInherited()
            let kept = slow(a) && kinds() == ["\(pa)-card"]
            w.beforeQuit()
            out.append(("slowed-late-priority-quit", kept && full(a) && rec().isEmpty, "kept until the quit \(kept); after the quit \(pri(a)), record \(kinds())"))
            Fixture.end(a)
        } else { out.append(("slowed-late-priority-quit", false, "could not start child processes")) }

        // 1h. a ruled program macOS refuses to slow is not written to the record twice at each sample
        if let a = sleeper() {
            let w = watcher(), pa = a.processIdentifier
            let line = card(pa, trust: key)
            _ = w.setCooler(line, on: true); w.addRule(line); _ = w.setCooler(line, on: false)
            SlowedRecord.save([])
            w.refuseSetting = [pa]
            let ruled = [Watcher.Ruled(pid: pa, start: Date(timeIntervalSince1970: start(a)), key: key)]
            w.applyRules(ruled, Date().addingTimeInterval(600))
            Trust.defaults.set(Data("unchanged".utf8), forKey: SlowedRecord.defaultsKey)
            w.applyRules(ruled, Date().addingTimeInterval(700))
            let quiet = Trust.defaults.data(forKey: SlowedRecord.defaultsKey) == Data("unchanged".utf8)
            w.refuseSetting = []
            w.removeRule(key: key); CoolerRules.remove(key)
            out.append(("slowed-refused-rule-no-churn", quiet && w.cooled.isEmpty, "the record untouched by a second sample \(quiet)"))
            Fixture.end(a)
        } else { out.append(("slowed-refused-rule-no-churn", false, "could not start child processes")) }

        // 2. the program that started them has ended while the line is still held: found at the next sample and set back,
        // since nothing could reach them through their parent
        check("slowed-child-parent-ended") { top, sh, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.noteInherited()
            kill(top, SIGKILL); sh.waitUntilExit()
            let stillSlow = slow(s.child) && slow(s.deep)
            w.noteInherited()
            return (stillSlow && full(s.child) && full(s.deep) && rec().filter { $0.from == .child }.isEmpty,
                    "slow after its parent ended \(stillSlow); after a sample \(pri(s.child)), \(pri(s.deep)); record \(kinds())")
        }

        // 3. set back by hand with the program between them gone: the one under it is set back directly (a walk from the
        // program can't reach it)
        check("slowed-child-orphan-set-back") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.noteInherited()
            kill(s.child, SIGKILL)
            wait(5) { Proc.bsd(s.deep)?.ppid != s.child }
            let orphan = slow(s.deep)
            _ = w.setCooler(card(top), on: false)
            return (orphan && full(top) && full(s.deep), "orphan slow \(orphan); after setting back \(pri(top)), \(pri(s.deep))")
        }

        // 4. a program a rule slowed, at full speed while its app is in front, is written to the record with what it
        // started; its rule slowing it again takes it back out (its line is the record then)
        check("slowed-lifted-recorded") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go(), let begun = Proc.bsd(top)?.start else { return none }
            w.frontChanged(path)
            w.noteInherited()
            let lifted = kinds().contains("\(top)-lifted") && !kinds().contains("\(top)-rule") && full(top)
            let kids = Set(rec().filter { $0.from == .child }.map(\.pid)) == [s.child, s.deep] && rec().filter { $0.from == .child }.allSatisfy { $0.root == top }
            w.frontChanged(nil)
            w.applyRules([Watcher.Ruled(pid: top, start: begun, key: key)], Date().addingTimeInterval(600))
            let again = kinds().contains("\(top)-rule") && !kinds().contains("\(top)-lifted") && slow(top)
            w.removeRule(key: key)
            return (lifted && kids && again && full(top) && full(s.child) && full(s.deep) && rec().isEmpty,
                    "lifted recorded \(lifted); its children \(kids); slowed again, lifted entry gone \(again); rule removed: \(told(top, s)), record \(kinds())")
        }

        // 5. a crash while a rule's app is in front: the next launch remembers the lifted program, so when the rule ends
        // what it started while slowed is set back; before, it stayed slow with no record
        check("slowed-lifted-after-crash") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.frontChanged(path)
            w.noteInherited()
            let next = crashAndLaunch(w, front: path)
            let remembered = next.hasSetBackAlone && Set(next.inheritedSlow.keys) == [s.child, s.deep] && kinds() == ["\(top)-lifted", "\(s.child)-child", "\(s.deep)-child"]
            let leftSlow = full(top) && slow(s.child) && slow(s.deep)
            next.removeRule(key: key)
            return (remembered && leftSlow && full(top) && full(s.child) && full(s.deep),
                    "remembered \(remembered), \(kinds()); then rule removed: \(told(top, s))")
        }

        // 6. the same launch when the rule has gone meanwhile: the lifted program is set back with what it started
        check("slowed-lifted-rule-gone-at-launch") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.frontChanged(path)
            w.noteInherited()
            CoolerRules.remove(key)
            let next = crashAndLaunch(w)
            let logged = said(next)?.contains("lifted for now by a rule that has gone") == true
            return (full(s.child) && full(s.deep) && !next.hasSetBackAlone && rec().isEmpty && logged, "\(told(top, s)); said \(logged); record \(kinds())")
        }

        // 7. a quit and a reopen with the line still held (a stored rule stays slow at a plain Quit): the record keeps what
        // started under it, so when the program between ended between the two runs, what is left is still set back with
        // the rule
        check("slowed-two-runs-quit-between") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top, trust: key), on: true); w.addRule(card(top, trust: key))
            guard let s = go() else { return none }
            w.noteInherited()
            w.beforeQuit()
            let kept = kinds() == ["\(top)-rule", "\(s.child)-child", "\(s.deep)-child"] && slow(top) && slow(s.deep)
            kill(s.child, SIGKILL)
            wait(5) { Proc.bsd(s.deep)?.ppid != s.child }
            let next = crashAndLaunch(w)
            let back = next.cooled.values.contains { $0.pid == top } && next.inheritedSlow.keys.contains(s.deep) && slow(top) && slow(s.deep)
                && kinds().contains("\(s.deep)-child")
            next.removeRule(key: key)
            return (kept && back && full(top) && full(s.deep) && rec().isEmpty, "kept at the quit \(kept); back at launch \(back); rule removed: \(pri(top)), \(pri(s.deep)); record \(kinds())")
        }

        // 8. a plain Quit sets back what started under a line set from a card, orphans included, and leaves no record
        check("slowed-quit-card-children") { top, _, go in
            let w = watcher()
            _ = w.setCooler(card(top), on: true)
            guard let s = go() else { return none }
            w.noteInherited()
            kill(s.child, SIGKILL)
            wait(5) { Proc.bsd(s.deep)?.ppid != s.child }
            w.beforeQuit()
            return (full(top) && full(s.deep) && Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil, "after the quit: \(pri(top)), \(pri(s.deep)); record \(kinds())")
        }

        // 9. the record, read at launch: what started under a program no longer held is set back directly, though its
        // parent is gone; the same number with another start time is left alone, in each new kind
        if let orphan = sleeper(), let dead = sleeper(), let other = sleeper(), let lifted = sleeper(), let otherLifted = sleeper() {
            let deadPid = dead.processIdentifier, deadStart = start(dead)
            Fixture.end(dead)
            let rule = "program:/Users/x/bin/slowed-scan-lifted"
            let line = card(lifted.processIdentifier, trust: rule)
            let maker = watcher()
            _ = maker.setCooler(line, on: true); maker.addRule(line); _ = maker.setCooler(line, on: false)
            for p in [orphan, other, lifted, otherLifted] { background(p, true) }
            let (o, x, l, ol) = (orphan.processIdentifier, other.processIdentifier, lifted.processIdentifier, otherLifted.processIdentifier)
            SlowedRecord.save([
                .init(key: "child-\(o)", pid: o, start: start(orphan), from: .child, rule: nil, since: now, root: deadPid, rootStart: deadStart),
                .init(key: "child-\(x)", pid: x, start: start(other) - 100, from: .child, rule: nil, since: now, root: deadPid, rootStart: deadStart),
                .init(key: "lifted-\(l)", pid: l, start: start(lifted), from: .lifted, rule: rule, since: now),
                .init(key: "lifted-\(ol)", pid: ol, start: start(otherLifted) - 100, from: .lifted, rule: rule, since: now)])
            let next = crashAndLaunch(nil)
            let setBack = full(orphan) && slow(other) && slow(lifted) && slow(otherLifted)
            let log = said(next)?.contains("1 started by a slowed program that is no longer held") == true
            let remembered = next.hasSetBackAlone && next.inheritedSlow.isEmpty && kinds() == ["\(l)-lifted"]
            out.append(("slowed-record-read-at-launch", setBack && log && remembered,
                        "orphan set back \(full(orphan)), same number with another start time left \(slow(other)), \(slow(otherLifted)); lifted remembered \(remembered); said \(log); record \(kinds())"))
            next.removeRule(key: rule); CoolerRules.remove(rule)
            for p in [orphan, other, lifted, otherLifted] { background(p, false); Fixture.end(p) }
        } else { out.append(("slowed-record-read-at-launch", false, "could not start child processes")) }

        // 10. what started under a program that comes back as a rule's line stays with it, and is set back when the rule
        // ends; read from the record at the launch, not found again (its parent is gone)
        if let root = sleeper(), let kid = sleeper() {
            let rule = "program:/Users/x/bin/slowed-scan-held"
            let w = watcher()
            let line = card(root.processIdentifier, trust: rule)
            _ = w.setCooler(line, on: true); w.addRule(line)
            background(kid, true)
            let (r, k) = (root.processIdentifier, kid.processIdentifier)
            SlowedRecord.save(rec() + [.init(key: "child-\(k)", pid: k, start: start(kid), from: .child, rule: nil, since: now, root: r, rootStart: start(root))])
            let next = crashAndLaunch(w)
            let held = slow(root) && slow(kid) && next.cooled.values.contains { $0.pid == r } && next.inheritedSlow.keys.contains(k) && kinds() == ["\(r)-rule", "\(k)-child"]
            next.removeRule(key: rule)
            out.append(("slowed-child-held-with-its-root", held && full(root) && full(kid), "held at launch \(held); rule removed: \(pri(root)), \(pri(kid))"))
            for p in [root, kid] { background(p, false); Fixture.end(p) }
        } else { out.append(("slowed-child-held-with-its-root", false, "could not start child processes")) }

        // 11. the record before the slowing: a crash between the two leaves it recorded (a line from a card is set back at
        // the launch; a rule's comes back as its line: either way it is accounted for)
        if let a = sleeper(), let b = sleeper() {
            SlowedRecord.save([])
            let w = watcher()
            let (pa, pb) = (a.processIdentifier, b.processIdentifier)
            var seenCard: Set<String> = [], seenRule: Set<String> = [], crashed: Data?, crashedRule: Data?
            w.slowingHook = { p in if p == pa { seenCard = kinds(); crashed = Trust.defaults.data(forKey: SlowedRecord.defaultsKey) } }
            _ = w.setCooler(card(pa), on: true)
            let ruleLine = card(pb, trust: key)
            _ = w.setCooler(ruleLine, on: true); w.addRule(ruleLine)
            _ = w.setCooler(ruleLine, on: false)
            w.slowingHook = { p in if p == pb { seenRule = kinds(); crashedRule = Trust.defaults.data(forKey: SlowedRecord.defaultsKey) } }
            w.applyRules([Watcher.Ruled(pid: pb, start: Date(timeIntervalSince1970: start(b)), key: key)], Date().addingTimeInterval(600))
            let before = seenCard == ["\(pa)-card"] && seenRule.contains("\(pb)-rule")
            // the crash: the disk as it was just before each slowing, the program slowed
            w.limiter.removeAll()
            background(b, false)
            Trust.defaults.set(crashed, forKey: SlowedRecord.defaultsKey)
            background(a, true)
            let next = crashAndLaunch(nil)
            let cardBack = full(a) && said(next)?.contains("1 set from cards") == true
            Trust.defaults.set(crashedRule, forKey: SlowedRecord.defaultsKey)
            background(b, true)
            let again = crashAndLaunch(nil)
            let ruleBack = slow(b) && again.cooled.values.contains { $0.pid == pb }
            // a crash before the program was slowed: nothing to set back, and no line for a program at full speed
            Trust.defaults.set(crashedRule, forKey: SlowedRecord.defaultsKey)
            background(b, false)
            let unslowed = crashAndLaunch(nil)
            let noLine = full(b) && !unslowed.cooled.values.contains { $0.pid == pb }
            out.append(("slowed-recorded-before-slowing", before && cardBack && ruleBack && noLine,
                        "recorded before slowing: a card's \(seenCard), a rule's \(seenRule); a crash then, the card's set back \(cardBack), the rule's accounted for \(ruleBack); a crash before it was slowed leaves no line \(noLine)"))
            again.removeRule(key: key); CoolerRules.remove(key)
            for p in [a, b] { background(p, false); Fixture.end(p) }
        } else { out.append(("slowed-recorded-before-slowing", false, "could not start child processes")) }

        // 12. a record that is missing, one that can't be read, one with a kind it can't read among ones it can, and one
        // written before the new fields: none is a crash, and each readable entry is still acted on
        if let a = sleeper(), let b = sleeper(), let c = sleeper(), let dead = sleeper() {
            let (pb, pc) = (b.processIdentifier, c.processIdentifier)
            let deadStart = start(dead), deadPid = dead.processIdentifier
            Fixture.end(dead)
            for p in [a, b, c] { background(p, true) }
            SlowedRecord.save([]); Trust.defaults.removeObject(forKey: SlowedRecord.unreadKey)
            let missing = crashAndLaunch(nil)
            let ok1 = slow(a) && said(missing) == nil && Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil
            Trust.defaults.set(Data("not a record".utf8), forKey: SlowedRecord.defaultsKey)
            let broken = crashAndLaunch(nil)
            let kept = Trust.defaults.data(forKey: SlowedRecord.unreadKey) == Data("not a record".utf8)
            let ok2 = slow(a) && said(broken)?.contains("could not be read") == true && kept
            var json = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode([SlowedRecord.Entry(key: "child-\(pb)", pid: pb, start: start(b), from: .child, rule: nil,
                                                                                                          since: now, root: deadPid, rootStart: deadStart)]))) as? [[String: Any]] ?? []
            json.append(["key": "x", "pid": 1, "start": 1, "from": "a-kind-later", "since": 0])
            Trust.defaults.set(try? JSONSerialization.data(withJSONObject: json), forKey: SlowedRecord.defaultsKey)
            let mixed = crashAndLaunch(nil)
            let ok3 = full(b) && slow(a) && said(mixed)?.contains("1 entry of its record could not be read") == true
            let old = #"[{"key":"\#(pc)-x","pid":\#(pc),"start":\#(start(c)),"from":"card","since":0}]"#
            Trust.defaults.set(Data(old.utf8), forKey: SlowedRecord.defaultsKey)
            let older = crashAndLaunch(nil)
            let ok4 = full(c) && said(older)?.contains("1 set from cards") == true
            out.append(("slowed-record-missing-or-corrupt", ok1 && ok2 && ok3 && ok4,
                        "missing: left alone, nothing said \(ok1); unreadable: left alone, said, and a copy kept \(ok2); one unreadable beside a readable one: the readable acted on \(ok3); an entry from before the new fields \(ok4)"))
            for p in [a, b, c] { background(p, false); Fixture.end(p) }
        } else { out.append(("slowed-record-missing-or-corrupt", false, "could not start child processes")) }

        // 13. the scan: reports what is slowed that Cool Head has no record of, changes nothing, and Undo sets back that
        // one program only, never one Cool Head holds, nor one that is not the same program
        check("slowed-scan-report-only") { top, _, go in
            let w = watcher()
            guard let held = sleeper(), let recorded = sleeper(), let plain = sleeper() else { return (false, "could not start child processes") }
            defer { for p in [held, recorded, plain] { background(p, false); Fixture.end(p) } }
            let (ph, pr, pp) = (held.processIdentifier, recorded.processIdentifier, plain.processIdentifier)
            _ = w.setCooler(card(ph), on: true)
            background(recorded, true)
            SlowedRecord.save(rec() + [.init(key: "r", pid: pr, start: start(recorded), from: .card, rule: nil, since: now)])
            background(top, true)
            guard let s = go() else { return none }
            background(plain, true)
            wait { slow(s.child) && slow(s.deep) }
            let found = Dictionary(w.slowedBySomething().map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
            let listed = found[top] != nil && found[s.child] != nil && found[pp] != nil && found[ph] == nil && found[pr] == nil
            let changed = slow(top) && slow(s.child) && slow(plain)
            let words = found[top].map { SlowedScan.words($0) } ?? ""
            let wording = words.contains("slowed by something") && !words.contains("slowed by Cool Head")
            var undoneOK = false
            if let f = found[top], case .done = w.undoSlowedBySomething(f) { undoneOK = true }
            let only = undoneOK && full(top) && slow(s.child) && slow(s.deep)
            var heldRefused = false
            if case .failed = w.undoSlowedBySomething(.init(pid: ph, start: start(held), name: "x")) { heldRefused = slow(held) }
            var otherGone = false
            if case .gone = w.undoSlowedBySomething(.init(pid: pp, start: start(plain) - 100, name: "x")) { otherGone = slow(plain) }
            return (listed && changed && wording && only && heldRefused && otherGone,
                    "listed theirs, not Cool Head's or the record's \(listed); reporting changed nothing \(changed); wording \(wording); Undo set back that program only \(only); "
                    + "refused for Cool Head's own \(heldRefused); a different program with that number left \(otherGone)")
        }

        // the panel's words: every one says "by something", none names Cool Head as the one that slowed it, and none has
        // an em-dash or an exclamation mark
        do {
            let f = SlowedScan.Found(pid: 1, start: 0, name: "Dropbox")
            let all = [SlowedScan.title(f), SlowedScan.detail, SlowedScan.before, SlowedScan.none, SlowedScan.noneDetail]
            let says = SlowedScan.title(f) == "Dropbox is running slowed by something" && SlowedScan.detail.contains("no record of slowing it")
            let never = !all.contains { $0.lowercased().contains("slowed by cool head") || $0.contains("\u{2014}") || $0.contains("!") }
            out.append(("slowed-scan-panel-words", says && never, "says by something \(says); never by Cool Head, no em-dash or exclamation mark \(never)"))
        }
        return out
    }
}
