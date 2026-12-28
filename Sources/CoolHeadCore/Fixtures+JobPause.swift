import Foundation

extension Fixture {
    static func jobPauseSamples(_ now: Date) -> [(String, Card)] { [] }

    /// A job's quiet time also leaves out time it was paused, and starts again after a CPU limit (see AsideLog).
    static func jobPauseChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let saw = { (c: Card?) in c?.diagnosis?.saw ?? "" }
        let shown = { (c: Card?) in c.map { "[\($0.state.rawValue)] \($0.headline) (\(saw($0)))" } ?? "no card" }
        let minutes = { (a: TimeAside?) in a.map { Int(($0.stopped / 60).rounded()) } }

        // real processes, each with its progress line in a log of its own that no other check writes
        var logs: [URL] = [], jobs: [Process] = []
        defer {
            jobs.forEach { Fixture.end($0) }
            logs.forEach { try? FileManager.default.removeItem(at: $0) }
        }
        func job(_ name: String, written minutesAgo: Double) -> pid_t? {
            let log = FileManager.default.temporaryDirectory.appendingPathComponent("coolhead-test-job-pause-\(getpid())-\(name).log")
            logs.append(log)
            FileManager.default.createFile(atPath: log.path, contents: nil)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", "echo '120/500 epochs'; while kill -0 \(getpid()); do sleep 1; done"]
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = FileHandle(forWritingAtPath: log.path)
            p.standardError = FileHandle.nullDevice
            guard Fixture.start(p, keepOutput: true) else { return nil }
            jobs.append(p)
            for _ in 0..<50 where ((try? Data(contentsOf: log))?.isEmpty ?? true) { Thread.sleep(forTimeInterval: 0.1) }
            try? FileManager.default.setAttributes([.modificationDate: Date() - minutesAgo * 60], ofItemAtPath: log.path)
            return p.processIdentifier
        }
        func read(_ w: Watcher, _ pid: pid_t) -> (e: Evidence, card: Card)? {
            w.gather(pid, measured: (1, 0)).map { ($0, Card.make($0, now: Date(), busySince: Date() - 60)) }
        }
        func resume(_ w: Watcher, _ pid: pid_t, pausedFor minutes: Double) {
            w.resumeJob(PausedJob(key: "coolhead-test-\(pid)", pid: pid, start: Proc.bsd(pid)?.start.timeIntervalSince1970, name: "Model",
                                  reportSubject: "a test job", since: Date() - minutes * 60), why: "a test")
        }
        func stop(_ pid: pid_t) {
            kill(pid, SIGSTOP)
            for _ in 0..<50 where Proc.bsd(pid)?.stopped != true { Thread.sleep(forTimeInterval: 0.02) }
        }

        // paused by Cool Head for 41 of the 46 minutes since its line: 5 minutes quiet, not 46
        if let pid = job("ours", written: 46) {
            let w = Watcher.blank()
            stop(pid); resume(w, pid, pausedFor: 41)
            let r = read(w, pid)
            review.append(("job-pause-cool-head", r?.card.state == .working && minutes(r?.e.progress?.aside) == 41 && r?.e.progress?.aside.restart == nil,
                           shown(r?.card)))
        }

        // over an hour: the count starts again at the resume, though it was already quiet for 45 minutes before
        if let pid = job("long", written: 225) {
            let w = Watcher.blank()
            stop(pid); resume(w, pid, pausedFor: 180)
            let r = read(w, pid)
            review.append(("job-pause-long", r?.card.state == .working && r?.e.progress?.aside.restart != nil, shown(r?.card)))
        }

        // something else had already let it run: the time since Cool Head paused it is not taken as paused
        if let pid = job("ran", written: 46) {
            let w = Watcher.blank()
            resume(w, pid, pausedFor: 41)
            let r = read(w, pid)
            review.append(("job-pause-already-running", r?.card.state == .stalled && minutes(r?.e.progress?.aside) == 0, shown(r?.card)))
        }

        // paused by something else: seen in macOS's list of processes, while paused and after
        if let pid = job("theirs", written: 46) {
            let w = Watcher.blank()
            stop(pid); _ = w.processTableNotingPauses(now: Date() - 41 * 60)
            let during = read(w, pid)
            kill(pid, SIGCONT); _ = w.processTableNotingPauses(now: Date())
            let after = read(w, pid)
            // a list ps could not give says nothing: who was paused stays paused
            stop(pid); _ = w.processTableNotingPauses(now: Date())
            _ = w.processTableNotingPauses(now: Date() + 600, read: { [:] })
            let unknown = w.aside.value.timeAside(Date() - 60, Proc.bsd(pid).map { AsideLog.Who(pid, $0.start) }, now: Date() + 1200)
            kill(pid, SIGCONT)
            review.append(("job-pause-elsewhere", during?.card.state == .working && minutes(during?.e.progress?.aside) == 41
                           && after?.card.state == .working && minutes(after?.e.progress?.aside) == 41,
                           [during?.card, after?.card].map(shown).joined(separator: " || ")))
            review.append(("job-pause-list-unread", unknown.stopped > 1100, "\(Int(unknown.stopped)) seconds"))
        }

        // held to a limit: not stuck while it holds, however long its line is in coming; 30 minutes from the lift
        if let pid = job("limited", written: 35) {
            // the stand-in unit's limiter, which keeps its groups and stops nothing: the table read below is made up
            let units = Units.all
            Units.start([LimitUnit()])
            defer { Units.start(units) }
            let w = Watcher.blank()
            defer { w.limiter.removeAll() }
            let limit = { w.limiter.set("coolhead-test-limit", pids: [pid], trust: nil, root: pid, level: .easy) }
            // the limiter's own stop, which the list shows as any other
            let stopped = [pid: Proc.PS(cpu: 0, state: "T")]
            limit()
            _ = w.processTableNotingPauses(now: Date() - 40 * 60, read: { stopped })
            let held = read(w, pid)
            w.limiter.removeAll(); _ = w.processTableNotingPauses(now: Date())
            let lifted = read(w, pid)
            var later = lifted?.e
            if later != nil { w.markAside(&later!, now: Date() + 31 * 60) }
            let stuck = later.map { Card.make($0, now: Date() + 31 * 60, busySince: Date() - 60) }
            review.append(("job-limit-not-stuck", held?.card.state == .working && lifted?.card.state == .working && stuck?.state == .stalled,
                           [held?.card, lifted?.card, stuck].map(shown).joined(separator: " || ")))

            // a limit that starts, or ends, while the list is read: its stop is not a pause
            // (the time left out would move the job's finish time later, though it ran)
            func paused(_ w: Watcher) -> Bool {
                w.aside.value.timeAside(Date() - 3600, Proc.bsd(pid).map { AsideLog.Who(pid, $0.start) }, now: Date() + 600).stopped > 0
            }
            let starting = Watcher.blank(), ending = Watcher.blank()
            defer { starting.limiter.removeAll(); ending.limiter.removeAll() }
            _ = starting.processTableNotingPauses(now: Date(), read: {
                starting.limiter.set("coolhead-test-limit", pids: [pid], trust: nil, root: pid, level: .easy); return stopped })
            starting.limiter.removeAll()
            ending.limiter.set("coolhead-test-limit", pids: [pid], trust: nil, root: pid, level: .easy)
            _ = ending.processTableNotingPauses(now: Date(), read: { ending.limiter.removeAll(); return stopped })
            review.append(("job-limit-while-read", !paused(starting) && !paused(ending), "starting \(paused(starting)), ending \(paused(ending))"))

            // set aside for now, as while its app is in front: it runs freely, so it is judged as any job
            let aside = Watcher.blank()
            defer { aside.limiter.removeAll() }
            aside.limiter.set("coolhead-test-limit", pids: [pid], trust: nil, root: pid, level: .easy)
            aside.limiter.hold("coolhead-test-limit", true)
            _ = aside.processTableNotingPauses(now: Date() - 40 * 60)
            let free = read(aside, pid)
            review.append(("job-limit-set-aside", free?.card.state == .stalled, shown(free?.card)))
        }

        // the rest on a made-up clock: a script that wrote its line, ran, and was paused, as the list showed it
        let start = now - 3600, who = AsideLog.Who(99999, start)
        func card(_ w: Watcher, line: Date, at: Date, minutesLeft: Double? = nil, output: Date? = nil) -> Card {
            let p = Progress(file: "/tmp/train.log", line: "120/500 epochs", done: 120, total: 500, unit: "epochs",
                             minutesLeft: minutesLeft, lineTime: line)
            var e = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model",
                                    start: start, cores: 1, progress: p, lastOutput: output)
            w.markAside(&e, now: at)
            return Card.make(e, now: at, busySince: at - 60)
        }
        // 20 minutes running, 40 paused, 15 running: 35 without progress, said as time it was running
        let short = Watcher.blank()
        short.aside.withLock { $0.recordPause(who, from: now + 20 * 60, to: now + 60 * 60) }
        let thirtyFive = card(short, line: now, at: now + 75 * 60)
        review.append(("job-pause-words", thirtyFive.state == .stalled && saw(thirtyFive) == "it made no progress in the last 35 minutes while it was running",
                       shown(thirtyFive)))

        // the job's own finish time moves later by the pause, and another file it wrote 15 running minutes ago is recent
        let finishing = card(short, line: now, at: now + 61 * 60, minutesLeft: 50)
        let saving = card(short, line: now, at: now + 75 * 60, output: now + 18 * 60)
        review.append(("job-pause-finish", finishing.headline.contains(Fmt.time(now + 90 * 60)), shown(finishing)))
        review.append(("job-pause-output", saving.state == .working, shown(saving)))

        // stopped for under a minute at a time, as another limiter does: not kept
        var flicker = AsideLog()
        flicker.recordPause(who, from: now, to: now + 59)
        let brief = flicker.timeAside(now - 60, who, now: now + 120)
        review.append(("job-pause-glimpse", brief.stopped == 0 && !brief.paused, "\(Int(brief.stopped)) seconds"))

        // paused 40 minutes, 30 of them with the Mac asleep: 40 left out, not 70; and only for that process
        var overlap = AsideLog()
        overlap.recordSleep(30 * 60, long: false, woke: now + 35 * 60)
        overlap.recordPause(who, from: now, to: now + 40 * 60)
        let own = overlap.timeAside(now, who, now: now + 50 * 60)
        let other = overlap.timeAside(now, AsideLog.Who(99999, start + 5), now: now + 50 * 60)
        review.append(("job-pause-overlap", own.stopped == 40 * 60 && own.after == 40 * 60 && other.stopped == 30 * 60 && !other.paused,
                       "own \(Int(own.stopped / 60)), another process \(Int(other.stopped / 60))"))
        return review
    }
}
