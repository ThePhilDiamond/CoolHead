import Foundation

/// Checks for Cool Head's watch of itself and its card about itself (see Overhead+Self.swift): its own tasks set aside,
/// the half hour it judges, when the card shows and when it goes.
extension Fixture {
    static func selfCheckSamples(_ now: Date) -> [(String, Card)] {
        [Overhead.SelfCheck.Reason.cpu, .memory, .graphics].compactMap { r in
            selfFeed(r).card(version: "0.23.0").map { ("self-\(r.rawValue)", $0.card) }
        }
    }

    /// A watch fed so its card shows for `r`: 12 quiet minutes, then the cause.
    static func selfFeed(_ r: Overhead.SelfCheck.Reason) -> Overhead.SelfCheck {
        var f = SelfFeeder()
        f.run(minutes: 12, rate: 0.005)
        switch r {
        case .cpu: f.run(minutes: 5, rate: 0.3)
        case .memory: f.run(minutes: 1, rate: 0.005, footprint: 180 * 1_048_576)
        case .graphics: f.run(minutes: 1, rate: 0.005, gpu: 2_000_000)
        }
        return f.check
    }

    /// Readings every 10 seconds, as the Watcher takes them, at a steady CPU rate (a share of one core).
    struct SelfFeeder {
        var check = Overhead.SelfCheck()
        var time = 1_000.0, cpu = 3.0, chip: UInt64 = 50_000_000
        var first = true
        /// Seconds between readings: 10, as the Watcher reads; 50 makes a 2% stretch exactly 1 CPU second, for a limit met exactly.
        var step = 10.0

        mutating func run(minutes: Double, rate: Double, footprint: UInt64 = 80 * 1_048_576, gpu: UInt64 = 0,
                          connections: (([UInt64: UInt64]) -> [UInt64: UInt64]?)? = nil, aside: [String] = []) {
            for _ in 0..<Int((minutes * 60 / step).rounded()) {
                if first { check.add(time: time, cpuSeconds: cpu, footprint: footprint, gpu: [7: chip], aside: []); first = false }
                time += step; cpu += rate * step; chip += gpu
                let c: [UInt64: UInt64] = [7: chip]
                check.add(time: time, cpuSeconds: cpu, footprint: footprint, gpu: connections.map { $0(c) } ?? c, aside: aside)
            }
        }
    }

    static func selfCheckChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let mb: UInt64 = 1_048_576

        // Cool Head's own tasks: one begun and ended between two readings still sets that stretch aside, once; one still
        // running is in every reading until it ends; one ended by a thrown error ends all the same; a token ended twice,
        // or never given, changes nothing
        let tasks = Overhead.Tasks()
        let a = tasks.begin("a network test ran")
        tasks.end(a)
        let long = tasks.begin("Cleaner looked for files to clean")
        let firstTake = tasks.take(), secondTake = tasks.take()
        tasks.end(long); tasks.end(long); tasks.end(999)
        let thirdTake = tasks.take(), fourthTake = tasks.take()
        struct Stop: Error {}
        try? tasks.during("Cool Head read the hardware report") { throw Stop() }
        let afterThrow = tasks.now, thrownTake = tasks.take()
        let twice = tasks.begin("x"), again = tasks.begin("x")
        let doubled = tasks.take()
        tasks.end(twice); tasks.end(again)
        review.append(("self-tasks-marked", firstTake == ["a network test ran", "Cleaner looked for files to clean"]
                       && secondTake == ["Cleaner looked for files to clean"] && thirdTake == ["Cleaner looked for files to clean"]
                       && fourthTake.isEmpty && afterThrow.isEmpty && thrownTake == ["Cool Head read the hardware report"] && doubled == ["x"]
                       && tasks.now.isEmpty,
                       "\(firstTake) | \(secondTake) | \(thirdTake) | \(fourthTake) | after a throw \(afterThrow), \(thrownTake) | \(doubled)"))

        // a spike while one of its own tasks runs never shows the card; the same spike with no task does; the panel open
        // is set aside the same way
        var quiet = SelfFeeder()
        quiet.run(minutes: 12, rate: 0.005)
        var task = quiet, none = quiet, panel = quiet
        task.run(minutes: 5, rate: 0.3, aside: ["a network test ran"])
        none.run(minutes: 5, rate: 0.3)
        panel.run(minutes: 5, rate: 0.3, aside: ["its panel was open"])
        task.run(minutes: 2, rate: 0.005); panel.run(minutes: 2, rate: 0.005)
        review.append(("self-task-spike-set-aside", task.check.showing == nil && panel.check.showing == nil && none.check.showing == .cpu,
                       "a network test at 30% for 5 minutes: \(String(describing: task.check.showing)), average \(task.check.average.map { String(format: "%.4f", $0) } ?? "-"); "
                       + "no task: \(String(describing: none.check.showing)); panel open: \(String(describing: panel.check.showing))"))

        // under 10 counted minutes, no verdict, however busy; at 10, the card shows
        var early = SelfFeeder()
        early.run(minutes: 9.5, rate: 0.3)
        let before = early.check.showing
        early.run(minutes: 0.5, rate: 0.3)
        var asideEarly = SelfFeeder()
        asideEarly.run(minutes: 20, rate: 0.3, aside: ["Cool Head took its first look after launch"])
        asideEarly.run(minutes: 9.5, rate: 0.3)
        review.append(("self-ten-counted-minutes", before == nil && early.check.showing == .cpu && asideEarly.check.showing == nil,
                       "9.5 minutes at 30%: \(String(describing: before)); 10: \(String(describing: early.check.showing)); "
                       + "20 set aside then 9.5 counted: \(String(describing: asideEarly.check.showing))"))

        // one busy minute, or two, do not show it; three in the half hour do, even with the average under 2%
        var two = SelfFeeder(), three = SelfFeeder()
        two.run(minutes: 26, rate: 0.005); three.run(minutes: 26, rate: 0.005)
        for _ in 0..<2 { two.run(minutes: 1, rate: 0.09); two.run(minutes: 0.5, rate: 0.005) }
        for _ in 0..<3 { three.run(minutes: 1, rate: 0.09); three.run(minutes: 0.5, rate: 0.005) }
        review.append(("self-busy-minutes", two.check.showing == nil && three.check.showing == .cpu && (three.check.average ?? 1) < Overhead.averageCPU
                       && two.check.busyMinuteCount == 2 && three.check.busyMinuteCount == 3,
                       "two minutes at 9%: \(String(describing: two.check.showing)); three: \(String(describing: three.check.showing)), "
                       + "average \(three.check.average.map { String(format: "%.4f", $0) } ?? "-"), minutes \(three.check.busyMinuteCount)"))

        // the average just under the limit, within; at it, over (as every limit counts)
        var under = SelfFeeder(), at = SelfFeeder()
        under.step = 50; at.step = 50
        under.run(minutes: 20, rate: 0.0199); at.run(minutes: 20, rate: 0.02)
        review.append(("self-average-limit", under.check.showing == nil && at.check.showing == .cpu,
                       "1.99%: \(String(describing: under.check.showing)); 2%: \(String(describing: at.check.showing))"))

        // memory: at a counted reading, past the limit shows it; past it while a task runs does not; back under for 10
        // minutes, it goes, and not before
        var mem = SelfFeeder()
        mem.run(minutes: 12, rate: 0.005)
        var memTask = mem
        memTask.run(minutes: 2, rate: 0.005, footprint: 300 * mb, aside: ["Cleaner looked for files to clean"])
        mem.run(minutes: 1, rate: 0.005, footprint: 160 * mb)
        let shown = mem.check.showing
        mem.run(minutes: 9.5, rate: 0.005)
        let stillShown = mem.check.showing
        mem.run(minutes: 0.5, rate: 0.005)
        let gone = mem.check.showing
        var memAt = SelfFeeder()
        memAt.run(minutes: 12, rate: 0.005, footprint: 150 * mb - 1)
        let justUnder = memAt.check.showing
        memAt.run(minutes: 0.2, rate: 0.005, footprint: 150 * mb)
        review.append(("self-memory-shows-and-goes", shown == .memory && stillShown == .memory && gone == nil && memTask.check.showing == nil
                       && justUnder == nil && memAt.check.showing == .memory,
                       "160 MB: \(String(describing: shown)); 9.5 minutes under: \(String(describing: stillShown)); 10: \(String(describing: gone)); "
                       + "300 MB during a task: \(String(describing: memTask.check.showing))"))

        // back under after a spike: the card stays while the half hour's average is over, and goes 10 minutes after it is under
        // (5 minutes at 30% stay over the average, or three busy minutes, until about 28 minutes after; then 10 under)
        var after = none
        after.run(minutes: 37, rate: 0.005)
        let stays = after.check.showing
        after.run(minutes: 3, rate: 0.005)
        review.append(("self-cpu-goes", stays == .cpu && after.check.showing == nil && none.check.showing == .cpu,
                       "37 quiet minutes after the spike: \(String(describing: stays)); 40: \(String(describing: after.check.showing))"))

        // the graphics chip: time in one counted stretch alone is not enough; in two running, it shows; while the panel
        // is open, never; a connection that closes takes only its own time with it, and one opened since counts whole
        var g1 = SelfFeeder(), g2 = SelfFeeder(), gPanel = SelfFeeder(), gClosed = SelfFeeder(), gNew = SelfFeeder(), gNone = SelfFeeder()
        for f in [0, 1, 2, 3, 4, 5] {
            var x = SelfFeeder()
            x.run(minutes: 12, rate: 0.005)
            switch f {
            case 0: x.run(minutes: 1.0 / 6, rate: 0.005, gpu: 1_000_000); x.run(minutes: 1.0 / 6, rate: 0.005); g1 = x
            case 1: x.run(minutes: 2.0 / 6, rate: 0.005, gpu: 1_000_000); g2 = x
            case 2: x.run(minutes: 5, rate: 0.005, gpu: 1_000_000, aside: ["its panel was open"]); gPanel = x
            // the connection the chip time was on closes and another opens with a little: one stretch with time, so nothing
            // shows, and the closed one's time is not taken away (it would wrap round)
            case 3: x.run(minutes: 2.0 / 6, rate: 0.005, connections: { _ in [8: 400] }); gClosed = x
            // a new connection, opened since, with time already on it
            case 4: x.run(minutes: 2.0 / 6, rate: 0.005, connections: { c in c.merging([9: 3_000_000]) { a, _ in a } }); gNew = x
            // no figures: nothing to judge
            default: x.run(minutes: 2.0 / 6, rate: 0.005, gpu: 1_000_000, connections: { _ in nil }); gNone = x
            }
        }
        // after its first stretch, a new connection counts only what it adds
        review.append(("self-graphics", g1.check.showing == nil && g2.check.showing == .graphics && gPanel.check.showing == nil
                       && gClosed.check.showing == nil && gNone.check.showing == nil && gNew.check.stretches.suffix(2).map(\.gpu) == [3_000_000, 0],
                       "one stretch: \(String(describing: g1.check.showing)); two: \(String(describing: g2.check.showing)); panel: \(String(describing: gPanel.check.showing)); "
                       + "closed: \(String(describing: gClosed.check.showing)); new: \(gNew.check.stretches.suffix(2).map(\.gpu))"))

        // only the last half hour is kept and judged: a busy hour ago is gone
        var old = SelfFeeder()
        old.run(minutes: 15, rate: 0.3)
        let busyThen = old.check.showing
        old.run(minutes: 45, rate: 0.005)
        let kept = old.check.stretches.reduce(0) { $0 + $1.seconds }
        review.append(("self-half-hour", busyThen == .cpu && old.check.showing == nil && kept <= Overhead.SelfCheck.window && kept > Overhead.SelfCheck.window - 11
                       && old.check.stretches.count <= 180,
                       "busy at first: \(String(describing: busyThen)); an hour on: \(String(describing: old.check.showing)), \(Int(kept)) seconds kept"))

        // a reading at the same time as the one before, or earlier, adds nothing
        var same = SelfFeeder()
        same.run(minutes: 1, rate: 0.005)
        let n = same.check.stretches.count
        same.check.add(time: same.time, cpuSeconds: same.cpu + 100, footprint: 0, gpu: nil, aside: [])
        same.check.add(time: same.time - 50, cpuSeconds: same.cpu + 200, footprint: 0, gpu: nil, aside: [])
        review.append(("self-clock", same.check.stretches.count == n, "\(n) stretches, then \(same.check.stretches.count)"))

        // the card, three ways: the approved words, Cool Head's own options, and Nerdy stuff that says what was set aside
        let cards = [Overhead.SelfCheck.Reason.cpu, .memory, .graphics].map { selfFeed($0).card(version: "0.23.0") }
        let kinds = cards.first??.card.fixes.map(\.kind) ?? []
        var spiked = quiet
        spiked.run(minutes: 4, rate: 0.005, aside: ["a network test ran"])
        spiked.run(minutes: 5, rate: 0.3)
        let lines = spiked.check.card(version: "0.23.0")?.details ?? []
        review.append(("self-card", cards[0]?.card.headline == "Cool Head is working harder than its own limit. This is more than usual."
                       && cards[1]?.card.explanation == "Cool Head uses 180 MB of memory, and its limit is 150 MB. A restart gives that memory back."
                       && cards[2]?.card.headline == "Cool Head is using the graphics chip while its panel is closed. This is more than usual."
                       && kinds == [.restartCoolHead, .quitCoolHead, .share] && cards[0]?.card.fixes.first?.recommended == true
                       && lines.contains("Set aside: 4 minutes while a network test ran") && cards.allSatisfy { $0?.cause == "coolhead-self" }
                       && Overhead.SelfCheck().card() == nil,
                       lines.joined(separator: " | ")))
        return review
    }
}
