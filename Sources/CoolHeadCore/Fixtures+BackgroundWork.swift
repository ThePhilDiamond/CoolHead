import Foundation

/// Checks for reading macOS's own background work (see BackgroundWork, research rules 13, 16 and 17), and the example
/// cards `coolhead wording` shows for it.
extension Fixture {
    static let spotlightPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/Metadata.framework/Support/mds_stores"
    static let dasdPath = "/usr/libexec/dasd"

    static func macOSProcess(_ name: String, _ path: String, start: Date, cores: Double = 1.5) -> Evidence {
        catalogueProcess(name, path, mine: false, start: start, cores: cores)
    }

    /// The example cards (see Wording).
    static func backgroundWorkSamples(_ now: Date) -> [(String, Card)] {
        let day: TimeInterval = 24 * 3600
        let mds = macOSProcess("mds_stores", spotlightPath, start: now.addingTimeInterval(-3 * day))
        let dasd = macOSProcess("dasd", dasdPath, start: now.addingTimeInterval(-3 * day))
        let update = BackgroundWork.Update(version: "27.2", date: now.addingTimeInterval(-2 * day))
        func make(_ e: Evidence, busy: TimeInterval, _ r: BackgroundWork.Reading) -> Card {
            Card.make(e, now: now, busySince: now.addingTimeInterval(-busy), background: r)
        }
        return [("spotlight-low-priority", make(mds, busy: 40 * 60, .init(cool: true))),
                ("spotlight-after-update", make(mds, busy: 9 * 3600, .init(update: update))),
                ("stuck-macos-service", make(dasd, busy: 30 * 3600, .init(stuck: .init(since: now.addingTimeInterval(-30 * 3600), afterRestart: false)))),
                ("stuck-after-restart", make(dasd, busy: 2 * 3600, .init(stuck: .init(since: now.addingTimeInterval(-3 * day), afterRestart: true))))]
    }

    static func backgroundWorkChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let day: TimeInterval = 24 * 3600
        typealias T = BackgroundWork.Thread

        // rule 13: priority from ps -M, and "runs cool" only when nearly all busy CPU is at background priority
        let text = """
        USER          PID   TT   %CPU STAT PRI     STIME     UTIME COMMAND
        _mds_stores   560   ??   82.0 R    31T   0:00.07   0:00.07 /System/Library/Frameworks/CoreServices.framework/mds_stores 31T
                      560         0.0 S    31T   0:00.00   0:00.00         31T
                      560        80.5 R     4T   0:00.08   0:00.59          4T
                      560         1.5 S     4T   0:00.04   0:00.39          4T
        """
        let parsed = BackgroundWork.parseThreads(text)
        let cool = BackgroundWork.runsCool
        let r1 = parsed.map(\.priority) == [31, 31, 4, 4] && parsed.map(\.cpu) == [82.0, 0.0, 80.5, 1.5]
            && cool(Array(parsed.dropFirst()), 4) == true
            && cool([T(cpu: 60, priority: 4), T(cpu: 40, priority: 31)], 4) == false
            && cool([T(cpu: 1, priority: 4)], 4) == nil
            && cool([T(cpu: 50, priority: 4), T(cpu: 50, priority: 4)], 2) == false        // two E cores clock up
            && cool([T(cpu: 50, priority: 4), T(cpu: 50, priority: 4)], 4) == true
        review.append(("background-priority-read", r1, "threads \(parsed.map { "\($0.priority) at \($0.cpu)%" }); 90% rule and two-E-core exception"))

        // rule 17: the last full macOS update, not security responses or other software
        func entry(_ name: String, _ version: String, _ daysAgo: Double) -> [String: Any] {
            ["displayName": name, "displayVersion": version, "date": now.addingTimeInterval(-daysAgo * day), "processName": "softwareupdated"]
        }
        let history = [entry("macOS 26.6.2", "26.6.2", 60), entry("macOS 27.2", "27.2", 3), entry("macOS Rapid Security Response 27.2 (a)", "27.2 (a)", 1),
                       entry("macOS Background Security Improvement 27.2.1", "27.2.1", 0.5), entry("Safari 27.2", "27.2", 0.2), entry("XProtectPlistConfigData", "5321", 0.1)]
        let last = BackgroundWork.lastUpdate(history: history)
        let r2 = last?.version == "27.2" && BackgroundWork.ago(now.addingTimeInterval(-2 * day - 60), now: now) == "2 days ago"
            && BackgroundWork.ago(now.addingTimeInterval(-30 * 3600), now: now) == "yesterday"
            && BackgroundWork.ago(now.addingTimeInterval(-5 * 3600), now: now) == "5 hours ago"
        review.append(("background-last-update", r2, "last full update \(last?.version ?? "none")"))

        // the card after an update: normal, saying when; not "longer than usual" within a week
        let mds = macOSProcess("mds_stores", spotlightPath, start: now.addingTimeInterval(-3 * day))
        let update = BackgroundWork.Update(version: "27.2", date: now.addingTimeInterval(-2 * day))
        let after = Card.make(mds, now: now, busySince: now.addingTimeInterval(-9 * 3600), background: .init(update: update))
        let without = Card.make(mds, now: now, busySince: now.addingTimeInterval(-9 * 3600))
        let lowCard = Card.make(mds, now: now, busySince: now.addingTimeInterval(-40 * 60), background: .init(cool: true))
        let hotCard = Card.make(mds, now: now, busySince: now.addingTimeInterval(-40 * 60), background: .init(cool: false))
        let r3 = after.state == .working && after.headline == "Spotlight is preparing your files for search. This is normal after an update."
            && after.explanation.hasPrefix("You updated to macOS 27.2 2 days ago. Work like this usually continues for hours or days after an update.")
            && without.state == .unknown && without.headline.contains("longer than usual")
            && lowCard.explanation.contains("It runs at low priority, so it makes little heat.") && !hotCard.explanation.contains("low priority")
        review.append(("background-card-after-update", r3, after.headline + " " + after.explanation + " | " + lowCard.explanation))

        // rule 16: busy a day is stuck; a record from just before this boot carries over, and says a restart didn't help
        let boot = now.addingTimeInterval(-2 * 3600)
        var records: [String: BackgroundWork.Record] = [:]
        let fresh = BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-2 * 3600), now: now, boot: boot, records: &records)
        records = [:]
        let day1 = BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-25 * 3600), now: now, boot: now.addingTimeInterval(-30 * 3600), records: &records)
        records = ["dasd": .init(since: now.addingTimeInterval(-3 * day), last: boot.addingTimeInterval(-600), boot: now.addingTimeInterval(-4 * day), restarted: false)]
        let carried = BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-3600), now: now, boot: boot, records: &records)
        let kept = records["dasd"]?.restarted == true
        let again = BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-3600), now: now.addingTimeInterval(60), boot: boot, records: &records)
        records = ["dasd": .init(since: now.addingTimeInterval(-3 * day), last: boot.addingTimeInterval(-5 * 3600), boot: now.addingTimeInterval(-4 * day), restarted: false),
                   "old": .init(since: now.addingTimeInterval(-9 * day), last: now.addingTimeInterval(-3 * day), boot: now.addingTimeInterval(-9 * day), restarted: false)]
        let quietBefore = BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-3600), now: now, boot: boot, records: &records)
        let r4 = fresh == nil && day1 == .init(since: now.addingTimeInterval(-25 * 3600), afterRestart: false)
            && carried?.afterRestart == true && carried?.since == now.addingTimeInterval(-3 * day) && kept && again?.afterRestart == true
            && quietBefore == nil && records["old"] == nil
        review.append(("background-stuck-across-restart", r4, "fresh \(String(describing: fresh)); a day \(String(describing: day1)); carried over a restart \(String(describing: carried)); quiet before the restart \(String(describing: quietBefore))"))

        // a break of over an hour ends the stretch: quiet or unseen, or quiet after a restart; a shorter one doesn't, and a
        // process Cool Head has timed itself keeps its own start however old the record is
        let longUp = now.addingTimeInterval(-9 * day)
        func quietFor(_ quiet: TimeInterval, timed: TimeInterval = 5 * 60) -> BackgroundWork.Stuck? {
            var r: [String: BackgroundWork.Record] = ["dasd": .init(since: now.addingTimeInterval(-2 * day), last: now.addingTimeInterval(-quiet), boot: longUp, restarted: false)]
            return BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-timed), now: now, boot: longUp, records: &r)
        }
        let carriedOn = quietFor(3600), broken = quietFor(3601), quietDay = quietFor(day)
        // unseen for two hours (the sixth busiest, say) but timed all along: nothing broke
        let timedItself = quietFor(2 * 3600, timed: 25 * 3600)
        let r4a = carriedOn?.since == now.addingTimeInterval(-2 * day) && broken == nil && quietDay == nil
            && timedItself?.since == now.addingTimeInterval(-2 * day)
        review.append(("background-stuck-break", r4a, "quiet an hour \(String(describing: carriedOn)); a second more \(String(describing: broken)); a day \(String(describing: quietDay)); timed itself \(String(describing: timedItself))"))
        let restart = now.addingTimeInterval(-2 * day)
        func stuckAfterResume(_ wait: TimeInterval) -> BackgroundWork.Stuck? {
            var r: [String: BackgroundWork.Record] = ["dasd": .init(since: now.addingTimeInterval(-3 * day), last: restart.addingTimeInterval(-600), boot: longUp, restarted: false)]
            return BackgroundWork.note("dasd", busySince: restart.addingTimeInterval(wait), now: restart.addingTimeInterval(wait + 60), boot: restart, records: &r)
        }
        let soon = stuckAfterResume(3600), late = stuckAfterResume(3601)
        review.append(("background-stuck-resumed-after-restart", soon?.afterRestart == true && late == nil,
                       "busy again an hour after the restart \(String(describing: soon)); a second later \(String(describing: late))"))

        // the Mac asleep counts as a break too, its brief wakes included (BusyBreak); `slept` in minutes, `up` in seconds
        func ends(_ steps: [(slept: Double, up: Double)]) -> [Bool] {
            var b = BusyBreak()
            return steps.map { b.add(elapsed: $0.slept * 60 + $0.up, awake: $0.up) }
        }
        let one = ends([(61, 5)]), short = ends([(59, 5)]), awakeOnly = ends(Array(repeating: (0, 30), count: 200))
        // 15 minutes asleep, 30 seconds awake, as a closed Mac does all night: ends from the fifth sleep, and at each after
        let dark = ends(Array(repeating: [(15.0, 5.0), (0.0, 30.0)], count: 24).flatMap { $0 })
        let used = ends([(40, 5), (0, 300), (40, 5)]), glanced = ends([(40, 5), (0, 200), (40, 5)])
        let darkRight = dark.enumerated().allSatisfy { $0.element == ($0.offset % 2 == 0 && $0.offset >= 8) }
        let r4b = one == [true] && short == [false] && !awakeOnly.contains(true) && darkRight && used == [false, false, false] && glanced == [false, false, true]
        review.append(("busy-break-sleep", r4b, "61 min \(one); 59 \(short); brief wakes \(dark); used between \(used); glanced at \(glanced)"))

        // sleep never counts toward the day: not a record's, not a longer track's
        func service(_ busy: Double, asleep: Double, record: (since: Double, asleep: Double)) -> BackgroundWork.Stuck? {
            var r: [String: BackgroundWork.Record] = ["dasd": .init(since: now.addingTimeInterval(-record.since * 3600), last: now.addingTimeInterval(-60), boot: longUp, restarted: false, asleep: record.asleep * 3600)]
            return BackgroundWork.note("dasd", busySince: now.addingTimeInterval(-busy * 3600), asleep: asleep * 3600, now: now, boot: longUp, records: &r)
        }
        let napped = service(0.5, asleep: 0, record: (25, 2)), enough = service(0.5, asleep: 0, record: (26, 2))
        let longerTrack = service(30, asleep: 7, record: (2, 0))
        let r4c = napped == nil && enough?.since == now.addingTimeInterval(-24 * 3600) && longerTrack == nil
        review.append(("background-stuck-sleep", r4c, "23 hours awake \(String(describing: napped)); 24 \(String(describing: enough)); a longer track 23 \(String(describing: longerTrack))"))

        // the watcher leaves sleep out of every busy stretch, short or long; only a long one drops the services' records
        // and moves their stuck count's start; a stretch that ends forgets its sleep
        let suite = "coolhead-selftest-busy-break"
        let defaults = UserDefaults(suiteName: suite)!
        let record = BackgroundWork.Record(since: now.addingTimeInterval(-3600), last: now, boot: now, restarted: false)
        defaults.set(try? JSONEncoder().encode(["dasd": record]), forKey: BackgroundWork.recordsKey)
        let w = Watcher.blank()
        let began = now.addingTimeInterval(-30 * 3600)
        w.tracks[1] = Watcher.Track(cpu: 0, written: 0, cores: 1, busySince: began)
        w.tracks[2] = Watcher.Track(cpu: 0, written: 0)
        let ns: UInt64 = 1_000_000_000
        var clock: UInt64 = 100
        func pass(_ seconds: UInt64) { clock += seconds; w.noteSleep(continuous: clock * ns, awake: 5, now: now, defaults: defaults) }
        func savedSleep() -> TimeInterval? { BackgroundWork.saved(defaults)?["dasd"]?.asleep }
        // records kept the old way are dropped unread
        defaults.set(try? JSONEncoder().encode(["mds": record]), forKey: BackgroundWork.oldRecordsKey)
        let oldGone = BackgroundWork.saved(defaults)?["mds"] == nil && defaults.object(forKey: BackgroundWork.oldRecordsKey) == nil
        pass(0); pass(7)
        let awakeKept = w.tracks[1]?.awakeSince == began && savedSleep() == 0
        pass(605)
        let nap = w.tracks[1]?.awakeSince == began.addingTimeInterval(600) && w.tracks[2]?.asleep == 0 && savedSleep() == 600
            && w.tracks[1]?.serviceSince == began && w.tracks[1]?.serviceAsleep == 600
        pass(7205)
        let night = w.tracks[1]?.busySince == began && w.tracks[1]?.awakeSince == began.addingTimeInterval(7800)
            && BackgroundWork.saved(defaults) == nil && w.tracks[1]?.serviceSince == now && w.tracks[1]?.serviceAsleep == 0
        for _ in 0..<60 { pass(5) }
        pass(605)
        let later = w.tracks[1]?.serviceSince == now && w.tracks[1]?.serviceAsleep == 600
        w.tracks[1]?.busySince = nil
        let forgotten = w.tracks[1]?.asleep == 0 && w.tracks[1]?.broke == nil
        defaults.removePersistentDomain(forName: suite)
        review.append(("busy-break-watcher", oldGone && awakeKept && nap && night && later && forgotten,
                       "old records gone \(oldGone); awake \(awakeKept); a nap \(nap); a night \(night); a later nap \(later); ended stretch \(forgotten)"))

        // Nerdy stuff keeps the real start and says what it left out
        let service = macOSProcess("dasd", dasdPath, start: now.addingTimeInterval(-3 * day))
        let busyLine = { (asleep: TimeInterval) in
            NerdyStuff.busy(service, card: Card.make(service, now: now), busySince: now.addingTimeInterval(-3 * 3600), asleep: asleep, now: now)
                .saw.first { $0.name == "Busy since" }?.value ?? ""
        }
        let plain = busyLine(0), withSleep = busyLine(2 * 3600)
        review.append(("busy-break-nerdy", plain.hasSuffix(", 3 hours") && withSleep.hasSuffix(", 1 hour, not counting 2 hours your Mac was asleep"), plain + " | " + withSleep))

        // after a sleep, the catalogue's two sentences about how long say it is the Mac's awake time; under a minute, no change
        let said = { (name: String, path: String, hours: Double, asleep: TimeInterval) -> String in
            let c = Card.make(macOSProcess(name, path, start: now.addingTimeInterval(-3 * day)), now: now,
                              busySince: now.addingTimeInterval(-hours * 3600), asleep: asleep)
            return c.explanation + " | " + (c.diagnosis?.saw ?? "")
        }
        let audio = { said("coreaudiod", "/usr/sbin/coreaudiod", 2, $0) }, spot = { said("mds_stores", mds.path ?? "", 9, $0) }
        let stretchAwake = audio(8 * 3600), stretchPlain = audio(59), finiteAwake = spot(8 * 3600), finitePlain = spot(0)
        let r4d = stretchAwake.hasPrefix("It has been working hard for 2 hours while your Mac was awake. It works only while apps play or record sound")
            && stretchAwake.hasSuffix("it has been working for 2 hours while your Mac was awake, longer than it usually works at a time")
            && stretchPlain.hasPrefix("It is still working hard after 2 hours without a break.") && stretchPlain.contains("it is still working after 2 hours without a break")
            && finiteAwake.hasPrefix("It has been busy for 9 hours while your Mac was awake, and it usually takes less than ")
            && finitePlain.hasPrefix("It started 9 hours ago, and it usually takes less than ")
        review.append(("busy-break-words", r4d, [stretchAwake, finiteAwake].joined(separator: " || ")))

        // the stuck cards: a restart first; after a restart, a macOS update or telling Apple (never an action on macOS's own
        // processes); not for work expected after a recent update; not for anything outside macOS's folders, or a script one of
        // macOS's interpreters runs (the interpreter with no script is called stuck, so the script is what spares it)
        let dasd = macOSProcess("dasd", dasdPath, start: now.addingTimeInterval(-3 * day))
        let stuck = BackgroundWork.Stuck(since: now.addingTimeInterval(-30 * 3600), afterRestart: false)
        let stuckRestart = BackgroundWork.Stuck(since: now.addingTimeInterval(-3 * day), afterRestart: true)
        let first = Card.make(dasd, now: now, busySince: now.addingTimeInterval(-30 * 3600), background: .init(stuck: stuck))
        let second = Card.make(dasd, now: now, busySince: now.addingTimeInterval(-3600), background: .init(stuck: stuckRestart))
        let spotlightUpdating = Card.make(mds, now: now, busySince: now.addingTimeInterval(-30 * 3600), background: .init(update: update, stuck: stuck))
        let notMacOS = BackgroundWork.stuckCard(catalogueProcess("dasd", "/Users/x/dasd", start: now, cores: 1), .init(stuck: stuck), now: now)
        let python = { (args: [String]) in Evidence.sample(name: "python3", path: "/usr/bin/python3", args: args, start: now, cores: 1) }
        let script = BackgroundWork.stuckCard(python(["python3", "export.py"]), .init(stuck: stuck), now: now)
        let interpreter = BackgroundWork.stuckCard(python(["python3"]), .init(stuck: stuck), now: now)
        let words = { (c: Card) in (c.headline + " " + c.explanation).split(separator: " ").count }
        let r5 = first.headline == "dasd is still busy after more than a day. It is probably stuck." && first.recommended?.id == "restart"
            && second.headline == "dasd is still busy after 3 days and a restart. It is stuck." && second.recommended?.id == "update"
            && second.explanation.contains("only Apple can fix") && second.fixes.contains { $0.id == "feedback" }
            && ![first, second].contains { c in c.fixes.contains { $0.interrupts } }
            && [first, second].allSatisfy { words($0) <= 45 } && second.explanation.contains("Cool Head does not know the cause")
            && spotlightUpdating.headline.contains("This is normal after an update") && notMacOS == nil
            && script == nil && interpreter != nil
        review.append(("background-stuck-card", r5, first.headline + " / " + second.headline + " " + second.explanation))

        // on this Mac, for real: a busy loop of Cool Head's own, run at background priority with taskpolicy, reads as
        // running cool through ps; this Mac's last update reads from its install history
        var live = "taskpolicy could not start"
        var r6 = false
        if let p = Fixture.busyLoop(background: true) {
            // read every second, for up to 10 seconds, until it has used enough of a busy Mac to judge (see RunCooler's check)
            var threads: [BackgroundWork.Thread] = [], c: Bool?
            for _ in 0..<10 {
                Thread.sleep(forTimeInterval: 1)
                threads = BackgroundWork.threads(p.processIdentifier)
                c = BackgroundWork.runsCool(threads, efficiencyCores: 4)
                if c != nil { break }
            }
            // too little of a busy Mac to judge by (see RunCooler's check): judged by the priority ps shows for its threads
            let byPriority = c == nil && Fixture.readsAsBackground(p.processIdentifier)
            Fixture.end(p)
            r6 = c == true || byPriority
            live = (byPriority ? "too little CPU to judge, every thread at background priority in ps; " : "") + "threads \(threads.map { "\($0.priority) at \($0.cpu)%" }): cool \(String(describing: c))"
        }
        let mine = BackgroundWork.lastUpdate(now: now)
        review.append(("background-priority-this-mac", r6, live + "; last update here: \(mine.map { "\($0.version), \(BackgroundWork.ago($0.date, now: now))" } ?? "none read")"))
        return review
    }
}
