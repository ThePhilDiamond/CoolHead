import Foundation

extension Fixture {
    static func jobSleepSamples(_ now: Date) -> [(String, Card)] { [] }

    /// A job's quiet time leaves out time the Mac was asleep (see AsideLog).
    static func jobSleepChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        // a job's own clock leaves sleep out, as the watcher saw it: each day below starts with a progress line, then
        // minutes awake and asleep, and reads the card the watcher would make
        let jobSuite = "coolhead-selftest-job-sleep"
        let jobDefaults = UserDefaults(suiteName: jobSuite)!
        final class Day {
            let w = Watcher.blank(), defaults: UserDefaults
            var now: Date, clock: UInt64 = 1000
            init(_ now: Date, _ defaults: UserDefaults) { self.now = now; self.defaults = defaults; pass(0, awake: 0) }
            func pass(_ seconds: Double, awake: Double) {
                clock += UInt64(seconds); now += seconds
                w.noteSleep(continuous: clock * 1_000_000_000, awake: awake, now: now, defaults: defaults)
            }
            func stayAwake(_ minutes: Double) { pass(minutes * 60, awake: minutes * 60) }
            func sleep(_ minutes: Double) { pass(minutes * 60 + 5, awake: 5) }
            func card(line: Date, minutesLeft: Double? = nil, output: Date? = nil) -> Card {
                let p = Progress(file: "/tmp/train.log", line: "120/500 epochs", done: 120, total: 500, unit: "epochs",
                                 minutesLeft: minutesLeft, lineTime: line)
                var e = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model",
                                        start: line - 3600, cores: 1, progress: p, lastOutput: output)
                w.markAside(&e, now: now)
                return Card.make(e, now: now, busySince: line)
            }
        }
        let saw = { (c: Card) in c.diagnosis?.saw ?? "" }
        let shown = { (c: Card) in "[\(c.state.rawValue)] \(c.headline) (\(saw(c)))" }

        // a night: not stuck on waking, nor 25 minutes after (the 10 minutes before it do not count); stuck after 31
        let night = Day(now, jobDefaults)
        let nightLine = night.now
        night.stayAwake(10); night.sleep(8 * 60)
        let onWake = night.card(line: nightLine)
        night.stayAwake(25); let soon = night.card(line: nightLine)
        night.stayAwake(6); let late = night.card(line: nightLine)
        review.append(("job-sleep-night", onWake.state == .working && soon.state == .working && late.state == .stalled
                       && saw(late) == "it made no progress in the last 31 minutes", [onWake, soon, late].map(shown).joined(separator: " || ")))

        // a line written after the night owes it nothing
        let nextLine = night.now
        night.stayAwake(31)
        let next = night.card(line: nextLine)
        review.append(("job-sleep-next-line", next.state == .stalled && saw(next) == "it made no progress in the last 31 minutes", shown(next)))

        // a nap under an hour is only left out: 20 minutes awake before it and 15 after are 35, and the card says so
        let nap = Day(now, jobDefaults)
        let napLine = nap.now
        nap.stayAwake(20); nap.sleep(40); nap.stayAwake(5)
        let napping = nap.card(line: napLine)
        nap.stayAwake(10); let napped = nap.card(line: napLine)
        review.append(("job-sleep-nap", napping.state == .working && napped.state == .stalled
                       && saw(napped) == "it made no progress in the last 35 minutes while your Mac was awake", [napping, napped].map(shown).joined(separator: " || ")))

        // two sleeps with a brief wake between add up to a long one; a nap after real use is left out of the count from it
        let two = Day(now, jobDefaults)
        let twoLine = two.now
        two.stayAwake(20); two.sleep(40); two.stayAwake(2); two.sleep(40); two.stayAwake(20)
        let brief = two.card(line: twoLine)
        two.sleep(30); two.stayAwake(5); let after = two.card(line: twoLine)
        two.stayAwake(6); let both = two.card(line: twoLine)
        review.append(("job-sleep-wakes", brief.state == .working && after.state == .working && both.state == .stalled
                       && saw(both) == "it made no progress in the last 31 minutes while your Mac was awake", [brief, after, both].map(shown).joined(separator: " || ")))

        // a line written just after a wake, before the watcher noticed it, loses nothing to that sleep
        let woke = Day(now, jobDefaults)
        woke.stayAwake(5); woke.sleep(40)
        let wokeLine = woke.now - 2
        woke.stayAwake(31)
        let justAfter = woke.card(line: wokeLine)
        review.append(("job-sleep-just-after", justAfter.state == .stalled && saw(justAfter) == "it made no progress in the last 31 minutes", shown(justAfter)))

        // the job's own finish time moves later by all the time asleep, a long sleep or not
        let eta = Day(now, jobDefaults)
        let etaLine = eta.now
        eta.stayAwake(10); eta.sleep(8 * 60); eta.stayAwake(1); eta.sleep(10)
        let finishing = eta.card(line: etaLine, minutesLeft: 40)
        let finish = etaLine + (40 + 8 * 60 + 10) * 60
        review.append(("job-sleep-finish", finishing.headline.contains(Fmt.time(finish)) && !finishing.headline.contains("almost done"),
                       "wanted \(Fmt.time(finish)): " + shown(finishing)))

        // an estimate that ran out hours before the night is not "almost done" on waking
        let out = Day(now, jobDefaults)
        let outLine = out.now
        out.stayAwake(6 * 60); out.sleep(8 * 60); out.stayAwake(1)
        let ranOut = out.card(line: outLine, minutesLeft: 40)
        review.append(("job-sleep-estimate-over", ranOut.state == .working && ranOut.headline == "Model is 24% done. This is normal.", shown(ranOut)))

        // evidence the watcher gathers is marked: a real process with a progress line, then a night
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("coolhead-test-job-sleep-\(getpid()).log")
        defer { try? FileManager.default.removeItem(at: log) }
        let job = Process()
        job.executableURL = URL(fileURLWithPath: "/bin/sh")
        job.arguments = ["-c", "echo '120/500 epochs'; sleep 4; echo '121/500 epochs'; exec sleep 30"]
        FileManager.default.createFile(atPath: log.path, contents: nil)
        job.standardOutput = FileHandle(forWritingAtPath: log.path); job.standardError = FileHandle.nullDevice
        var gathered: Evidence?
        if Fixture.start(job, keepOutput: true) {
            // the second line is written after the start's own moment, so it is output (see Evidence.outputSlack)
            for _ in 0..<200 where ((try? String(contentsOf: log, encoding: .utf8))?.contains("121/500") ?? false) == false { Thread.sleep(forTimeInterval: 0.1) }
            let live = Day(Date(), jobDefaults)
            live.sleep(8 * 60)
            gathered = live.w.gather(job.processIdentifier, measured: (0, 0))
            Fixture.end(job)
        }
        review.append(("job-sleep-gather", gathered?.progress?.aside.restart != nil && gathered?.outputAside.restart != nil,
                       "line \(String(describing: gathered?.progress?.aside)); output \(String(describing: gathered?.outputAside))"))

        // another file written 15 minutes ago, awake, is still recent after a nap, though 55 minutes ago on the clock
        let saving = Day(now, jobDefaults)
        let savingLine = saving.now
        saving.stayAwake(20); let output = saving.now
        saving.stayAwake(10); saving.sleep(40); saving.stayAwake(5)
        let stillSaving = saving.card(line: savingLine, output: output)
        let silent = saving.card(line: savingLine)
        review.append(("job-sleep-output", stillSaving.state == .working && silent.state == .stalled, [stillSaving, silent].map(shown).joined(separator: " || ")))
        jobDefaults.removePersistentDomain(forName: jobSuite)

        // sleeps are kept a week
        var kept = AsideLog()
        kept.recordSleep(600, long: false, woke: now - 8 * 24 * 3600)
        let before = kept.timeAside(now - 9 * 24 * 3600, now: now).stopped
        kept.recordSleep(300, long: false, woke: now)
        let week = kept.timeAside(now - 9 * 24 * 3600, now: now).stopped
        review.append(("job-sleep-week", before == 600 && week == 300, "\(before) then \(week)"))
        return review
    }
}
