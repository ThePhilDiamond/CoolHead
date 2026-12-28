import Foundation

/// Checks for the per-program record (ProgramSeries) and the memory-growth rule that reads it (MemoryGrowth). Each
/// mechanism has its own check, so breaking one on purpose fails that check and no other mechanism hides it.
extension Fixture {
    static func programSeriesSamples(_ now: Date) -> [(String, Card)] { [] }

    /// Notes one reading every `every` seconds from `hours` before `now` until `now`, the value from the fraction through (0 to 1).
    private static func feed(_ store: ProgramSeries.Store, _ key: ProgramSeries.Key, _ metric: ProgramSeries.Metric = .memory, hours: Double,
                             every: TimeInterval = 300, tag: Int? = nil, now: Date, _ value: (Double) -> Double) {
        let n = Int(hours * 3600 / every)
        for i in 0...n {
            let f = Double(i) / Double(n)
            store.note(key, metric, value: value(f), tag: tag, now: now.addingTimeInterval(-hours * 3600 * (1 - f)))
        }
    }

    /// Hourly points for the rule alone, oldest first, ending one hour before `now`.
    private static func hourly(_ now: Date, _ gbs: [Double]) -> [ProgramSeries.Point] {
        gbs.enumerated().map { i, v in
            ProgramSeries.Point(at: now.addingTimeInterval(-Double(gbs.count - i) * 3600), mean: v * gb, peak: v * gb, count: 12)
        }
    }

    static func programSeriesChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        // an hour aligned to the clock, so a run of whole hours lands in whole buckets
        let top = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        let key = ProgramSeries.Key(name: "Claude", pid: 27777, start: top.addingTimeInterval(-6 * 86400))

        // the bucket keeps the mean and the peak: a 2-minute burst to 90% in an hour of 2% is still there as the peak
        let burst = ProgramSeries.Store()
        for i in 0..<360 { burst.note(key, .cpu, value: (i >= 100 && i < 112) ? 0.9 : 0.02, now: top.addingTimeInterval(Double(i) * 10)) }
        let hour = burst.points(key, .cpu)
        let fine = burst.points(key, .cpu, .fine)
        review.append(("series-mean-and-peak", hour.count == 1 && hour[0].peak == 0.9 && hour[0].count == 360 && abs(hour[0].mean - 0.04933) < 0.001
                       && fine.count == 12 && fine.map(\.peak).filter { $0 == 0.9 }.count == 1,
                       "one hour: \(hour.count) point, peak \(hour.first?.peak ?? 0), mean \(String(format: "%.4f", hour.first?.mean ?? 0)); 5-minute buckets \(fine.count)"))

        // buckets begin on the clock, and a new one begins when the reading is past the last one's end
        let across = ProgramSeries.Store()
        feed(across, key, hours: 3, now: top.addingTimeInterval(3 * 3600 + 120)) { _ in 1 * gb }
        let ats = across.points(key, .memory).map { $0.at.timeIntervalSince(top) }
        review.append(("series-buckets-on-the-clock", ats == [0, 3600, 7200, 10800], "hourly buckets begin at \(ats)"))

        // kept 6 hours fine and 72 hours coarse; older goes
        let old = ProgramSeries.Store()
        feed(old, key, hours: 80, every: 600, now: top) { f in f * gb }
        let f6 = old.points(key, .memory, .fine), c72 = old.points(key, .memory)
        let finest = f6.first?.at.timeIntervalSince(top) ?? 0, coarsest = c72.first?.at.timeIntervalSince(top) ?? 0
        review.append(("series-keeps-6-and-72-hours", finest >= -6 * 3600 && finest < -5.9 * 3600 && coarsest >= -72 * 3600 && coarsest < -71 * 3600,
                       "fine from \(finest / 3600) h, hourly from \(coarsest / 3600) h"))

        // a different process number, or the same one started later, is another program
        let who = ProgramSeries.Store()
        who.note(key, .memory, value: 1, now: top)
        who.note(.init(name: "Claude", pid: 27778, start: key.start), .memory, value: 1, now: top)
        who.note(.init(name: "Claude", pid: 27777, start: key.start.addingTimeInterval(5)), .memory, value: 1, now: top)
        who.note(key, .cpu, value: 1, now: top)
        review.append(("series-told-apart", who.keys(.memory).count == 3 && who.keys(.cpu).count == 1 && who.count == 4,
                       "memory series \(who.keys(.memory).count), cpu \(who.keys(.cpu).count)"))

        // a changed tag (the windows) starts that metric's series afresh; an unchanged one does not
        let tag = ProgramSeries.Store()
        for (i, t) in [2, 2, 2, 3, 3].enumerated() { tag.note(key, .memory, value: Double(i + 1), tag: t, now: top.addingTimeInterval(Double(i) * 400)) }
        review.append(("series-tag-restarts", tag.points(key, .memory, .fine).map(\.mean) == [4, 5] && tag.points(key, .memory).map(\.count) == [2],
                       "readings kept after the tag changed: \(tag.points(key, .memory, .fine).map(\.mean))"))

        // out of order, equal, negative, and not-a-number readings are ignored
        let bad = ProgramSeries.Store()
        bad.note(key, .memory, value: 5, now: top)
        bad.note(key, .memory, value: 9, now: top)                                 // same moment
        bad.note(key, .memory, value: 9, now: top.addingTimeInterval(-10))         // earlier
        bad.note(key, .memory, value: -1, now: top.addingTimeInterval(10))
        bad.note(key, .memory, value: .nan, now: top.addingTimeInterval(20))
        bad.note(key, .memory, value: .infinity, now: top.addingTimeInterval(30))
        let kept = bad.points(key, .memory)
        review.append(("series-ignores-bad-readings", kept.count == 1 && kept[0].count == 1 && kept[0].peak == 5, "readings kept: \(kept.first?.count ?? 0), peak \(kept.first?.peak ?? 0)"))

        // at most 64 series: the one seen longest ago goes first
        let full = ProgramSeries.Store()
        for i in 0..<(ProgramSeries.capacity + 6) {
            full.note(.init(name: "p\(i)", pid: pid_t(100 + i), start: top), .memory, value: 1, now: top.addingTimeInterval(Double(i)))
        }
        let names = Set(full.keys(.memory).map(\.key.name))
        review.append(("series-capacity", full.count == ProgramSeries.capacity && !names.contains("p0") && !names.contains("p5") && names.contains("p6") && names.contains("p69"),
                       "kept \(full.count) of \(ProgramSeries.capacity + 6); oldest gone: \(!names.contains("p0"))"))

        // a series not noted for longer than the longest tier is dropped whole
        let aged = ProgramSeries.Store()
        aged.note(key, .memory, value: 1, now: top)
        aged.note(.init(name: "Later", pid: 5, start: top), .memory, value: 1, now: top.addingTimeInterval(ProgramSeries.coarseKeep + 60))
        review.append(("series-ages-out", aged.keys(.memory).map(\.key.name) == ["Later"], "left: \(aged.keys(.memory).map(\.key.name))"))

        // earlier busy programs: those that reached the peak and are no longer noted; not one still running
        let gone = ProgramSeries.Store()
        let ran = ProgramSeries.Key(name: "burst", pid: 1, start: top), still = ProgramSeries.Key(name: "still", pid: 2, start: top), small = ProgramSeries.Key(name: "small", pid: 3, start: top)
        for (k, v) in [(ran, 0.9), (still, 0.9), (small, 0.2)] { gone.note(k, .cpu, value: v, now: top) }
        gone.note(still, .cpu, value: 0.9, now: top.addingTimeInterval(3000))
        let e = gone.endedPrograms(.cpu, peakAtLeast: 0.5, now: top.addingTimeInterval(3030))
        review.append(("series-ended-programs", e.map(\.key.name) == ["burst"] && e.first?.peak == 0.9 && e.first?.last == top,
                       "ended and busy: \(e.map(\.key.name))"))

        review += memoryGrowthChecks(top)
        return review
    }

    private static func memoryGrowthChecks(_ top: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let j = MemoryGrowth.judge
        func line(_ a: Double, _ b: Double, hours: Int) -> [Double] { (0..<hours).map { a + (b - a) * Double($0) / Double(hours - 1) } }

        // steady growth over 12 hours is growth; so is the same with a dip on the way
        let steady = j(hourly(top, line(0.8, 2.6, hours: 12)))
        var dipped = line(0.8, 2.6, hours: 12); dipped[7] = dipped[6] - 0.3
        review.append(("growth-steady-rise", steady?.since == top.addingTimeInterval(-12 * 3600) && steady?.to ?? 0 > 2_200_000_000, "0.8 to 2.6 GB over 12 hours: \(steady.map { "\(Fmt.bytes($0.from)) to \(Fmt.bytes($0.to))" } ?? "none")"))
        review.append(("growth-dip-allowed", j(hourly(top, dipped)) != nil, "the same with a dip of 0.3 GB at hour 8: \(j(hourly(top, dipped)) != nil)"))

        // the real case: Claude's renderer by macOS's reports (1.875 GB on 8 December 10:27am, 2.895 GB on 10 December
        // 1:19pm, 3.053 GB at 4:51pm), the hours between by straight lines
        let t1 = 51.0, t2 = 3.54
        let real = line(1.875, 2.895, hours: Int(t1)) + line(2.895, 3.053, hours: Int(t2) + 1).dropFirst()
        let claude = j(hourly(top, Array(real)))
        review.append(("growth-real-claude-renderer", claude != nil, "\(real.count) hourly points through the three reports: \(claude.map { "\(Fmt.bytes($0.from)) to \(Fmt.bytes($0.to))" } ?? "none")"))

        // not growth: flat, one step up and level (work, not growth), too fast to be 6 hours, too little, rising then falling
        let flat = j(hourly(top, Array(repeating: 2.0, count: 12)))
        let step = j(hourly(top, Array(repeating: 0.6, count: 5) + Array(repeating: 2.4, count: 7)))
        let quick = j(hourly(top, line(0.8, 2.6, hours: 5)))
        let small = j(hourly(top, line(0.8, 1.2, hours: 12)))
        let falling = j(hourly(top, line(0.8, 2.6, hours: 9) + [2.2, 1.6, 1.0]))
        review.append(("growth-not-flat-step-short-small-falling", flat == nil && step == nil && quick == nil && small == nil && falling == nil,
                       "flat \(flat == nil), one step \(step == nil), 5 hours \(quick == nil), +0.4 GB \(small == nil), falling at the end \(falling == nil)"))

        // each test of the rule stops what the others let through: 5 hours of steady rise (enough points, too short); a rise of
        // 4 points over exactly 6 hours (long enough, too few points); +0.8 GB on 5 GB (a rise, not 1.3 times); and a late jump after
        // 10 flat hours (it rose and rose at the end, but not steadily)
        let shortRun = j(hourly(top, line(0.8, 2.6, hours: 6)).enumerated().map { i, p in ProgramSeries.Point(at: top.addingTimeInterval(-Double(5 - i) * 3600), mean: p.mean, peak: p.peak, count: 12) })
        let fewPoints = j([0.8, 1.4, 2.0, 2.6].enumerated().map { i, v in ProgramSeries.Point(at: top.addingTimeInterval(-Double(3 - i) * 7200), mean: v * gb, peak: v * gb, count: 12) })
        let ratioShort = j(hourly(top, line(5.0, 6.0, hours: 12)))
        let lateJump = j(hourly(top, Array(repeating: 0.6, count: 10) + [1.5, 2.4]))
        review.append(("growth-each-test-counts", shortRun == nil && fewPoints == nil && ratioShort == nil && lateJump == nil,
                       "5 hours \(shortRun == nil), 4 points over 6 hours \(fewPoints == nil), +0.8 GB on 5 GB \(ratioShort == nil), a late jump \(lateJump == nil)"))

        // one noisy hour is not growth: a flat program whose last hour is a spike, whether that hour is whole or the few
        // readings of the hour still open
        var spike = hourly(top, [0.6, 0.601, 0.6, 0.602, 0.601, 0.603, 1.2])
        let wholeSpike = j(spike)
        spike[6] = ProgramSeries.Point(at: spike[6].at, mean: 1.2 * gb, peak: 1.2 * gb, count: 1)
        let openSpike = j(spike), openRise = j(hourly(top, line(0.8, 2.6, hours: 12)) + [ProgramSeries.Point(at: top, mean: 9 * gb, peak: 9 * gb, count: 2)])
        // a small steady rise whose open hour has one reading of 3 GB
        let openJump = j(hourly(top, line(0.8, 1.2, hours: 9)) + [ProgramSeries.Point(at: top, mean: 3 * gb, peak: 3 * gb, count: 1)])
        review.append(("growth-one-hour-is-not-growth", wholeSpike == nil && openSpike == nil && openJump == nil && openRise?.to ?? 0 < 3_000_000_000,
                       "a spike in the last hour \(wholeSpike == nil), in the hour still open \(openSpike == nil); an open hour of 2 readings leaves the rise as it was: \(openRise.map { Fmt.bytes($0.to) } ?? "none")"))

        // a sleep ends the stretch: 9 hours of growth, 3 hours' gap, then 3 hours counts only the last 3
        var slept = hourly(top, line(0.8, 2.6, hours: 12))
        for i in 0..<9 { slept[i] = ProgramSeries.Point(at: slept[i].at.addingTimeInterval(-3 * 3600), mean: slept[i].mean, peak: slept[i].peak, count: 12) }
        review.append(("growth-gap-ends-the-stretch", j(slept) == nil, "growth before a 3-hour gap does not count after it: \(j(slept) == nil)"))

        // which programs are noted
        review.append(("growth-which-programs", MemoryGrowth.tracks(.app, bytes: 600_000_000) && MemoryGrowth.tracks(.job, bytes: 2_000_000_000) && MemoryGrowth.tracks(.other, bytes: 600_000_000)
                       && !MemoryGrowth.tracks(.browser, bytes: 3_000_000_000) && !MemoryGrowth.tracks(.macOS, bytes: 3_000_000_000) && !MemoryGrowth.tracks(.app, bytes: 400_000_000),
                       "apps, jobs, and others from 500 MB; never a browser or macOS"))

        // the record and the rule together: listed while noted, biggest rise first, not once it has ended; a changed tag clears it
        let store = ProgramSeries.Store()
        let a = ProgramSeries.Key(name: "Big", pid: 11, start: top), b = ProgramSeries.Key(name: "Small", pid: 12, start: top), c = ProgramSeries.Key(name: "Ended", pid: 13, start: top)
        feed(store, a, hours: 12, tag: 1, now: top) { 0.8 * gb + 2.4 * gb * $0 }
        feed(store, b, hours: 12, tag: 1, now: top) { 0.8 * gb + 1.2 * gb * $0 }
        feed(store, c, hours: 12, tag: 1, now: top.addingTimeInterval(-3600)) { 0.8 * gb + 2.4 * gb * $0 }
        let listed = MemoryGrowth.growing(store, now: top).map(\.key.name)
        let retagged = ProgramSeries.Store()
        feed(retagged, a, hours: 12, tag: 1, now: top.addingTimeInterval(-300)) { 0.8 * gb + 2.4 * gb * $0 }
        retagged.note(a, .memory, value: 3.2 * gb, tag: 2, now: top)
        review.append(("growth-listed", listed == ["Big", "Small"] && MemoryGrowth.growing(retagged, now: top).isEmpty,
                       "growing: \(listed); after a window opened: \(MemoryGrowth.growing(retagged, now: top).count)"))
        return review
    }
}
