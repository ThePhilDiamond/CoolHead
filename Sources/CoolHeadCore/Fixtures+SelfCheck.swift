import Foundation

/// Checks for Cool Head's watch of itself and its card about itself (see Overhead+Self.swift): its own tasks set aside,
/// the half hour it judges, when the card shows and when it goes.
extension Fixture {
    static func selfCheckSamples(_ now: Date) -> [(String, Card)] {
        [Overhead.SelfCheck.Reason.cpu, .memory, .graphics].compactMap { r in
            fedSelfCheck(r).card(version: "0.23.0").map { ("self-\(r.rawValue)", $0.card) }
        }
    }

    /// A watch fed so its card shows for `r`: 12 quiet minutes, then the cause.
    static func fedSelfCheck(_ r: Overhead.SelfCheck.Reason) -> Overhead.SelfCheck {
        var f = SelfFeeder()
        f.run(minutes: 12, rate: 0.005)
        switch r {
        case .cpu: f.run(minutes: 5, rate: 0.3)
        case .memory: f.run(minutes: 5.5, rate: 0.005, footprint: 180 * 1_048_576)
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
                          connections: (([UInt64: UInt64]) -> [UInt64: UInt64]?)? = nil, aside: [String] = [], asideCPU: [String] = []) {
            for _ in 0..<Int((minutes * 60 / step).rounded()) {
                if first { check.add(time: time, cpuSeconds: cpu, footprint: footprint, gpu: [7: chip], aside: []); first = false }
                time += step; cpu += rate * step; chip += gpu
                let c: [UInt64: UInt64] = [7: chip]
                check.add(time: time, cpuSeconds: cpu, footprint: footprint, gpu: connections.map { $0(c) } ?? c, aside: aside, asideCPU: asideCPU)
            }
        }
    }

    static func selfCheckChecks(_ now: Date) -> [(String, Bool, String)] {
        // the stand-in unit's stops and limiter (Fixture.LimitUnit), which keeps its groups and stops nothing
        let units = Units.all
        Units.start([LimitUnit()])
        defer { Units.start(units) }
        var review: [(String, Bool, String)] = []
        let mb: UInt64 = 1_048_576

        // Cool Head's own tasks: one begun and ended between two readings sets that reading aside and the one after (while
        // Cool Head settles), then no more; one still running is in every reading until it ends, and two after; one ended
        // by a thrown error ends all the same; a token ended twice, or never given, changes nothing
        var clock = 0.0
        let tasks = Overhead.Tasks(clock: { clock })
        let a = tasks.begin("a network test ran")
        tasks.end(a)
        let long = tasks.begin("Cleaner looked for files to clean")
        let busyRunning = tasks.busy
        let firstTake = tasks.take(), secondTake = tasks.take(), thirdTake = tasks.take()
        tasks.end(long); tasks.end(long); tasks.end(999)
        let afterEnd = tasks.take(), settle = tasks.take(), done = tasks.take()
        struct Stop: Error {}
        try? tasks.during("Cool Head read the hardware report") { throw Stop() }
        let afterThrow = tasks.now, thrownTake = tasks.take(); _ = tasks.take()
        let twice = tasks.begin("x"), again = tasks.begin("x")
        let doubled = tasks.take()
        tasks.end(twice); tasks.end(again)
        let endedOnce = tasks.take(); _ = tasks.take()
        review.append(("self-tasks-marked", firstTake == ["a network test ran", "Cleaner looked for files to clean"]
                       && secondTake == ["a network test ran", "Cleaner looked for files to clean"] && thirdTake == ["Cleaner looked for files to clean"]
                       && afterEnd == ["Cleaner looked for files to clean"] && settle == ["Cleaner looked for files to clean"] && done.isEmpty
                       && afterThrow.isEmpty && thrownTake == ["Cool Head read the hardware report"] && doubled == ["x"] && endedOnce == ["x"]
                       && busyRunning == "Cleaner looked for files to clean" && tasks.now.isEmpty && tasks.busy == nil,
                       "\(firstTake) | \(secondTake) | \(thirdTake) | ended \(afterEnd), \(settle), \(done) | after a throw \(afterThrow), \(thrownTake) | "
                       + "\(doubled), \(endedOnce) | busy \(busyRunning ?? "-")"))

        // a restart waits for a task, never for a window open; a task running over 30 minutes is taken to be stuck: it
        // sets nothing aside and holds nothing back, while a window open for longer still sets its time aside
        let panelMark = tasks.begin("its panel was open", window: true)
        let busyPanel = tasks.busy
        let stuck = tasks.begin("a network test ran")
        clock += Overhead.Tasks.stuckAfter - 1
        let busyLate = tasks.busy, takeLate = tasks.take()
        clock += 1
        let busyStuck = tasks.busy, takeStuck = tasks.take()
        tasks.end(stuck); tasks.end(panelMark)
        review.append(("self-tasks-stuck", busyPanel == nil && busyLate == "a network test ran" && takeLate == ["its panel was open", "a network test ran"]
                       && busyStuck == nil && takeStuck == ["its panel was open"],
                       "panel alone: busy \(busyPanel ?? "-"); 29:59 in: busy \(busyLate ?? "-"), \(takeLate); 30:00: busy \(busyStuck ?? "-"), \(takeStuck)"))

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
        var memEarly = SelfFeeder()
        memEarly.run(minutes: 9, rate: 0.005, footprint: 200 * mb)
        review.append(("self-ten-counted-minutes", before == nil && early.check.showing == .cpu && asideEarly.check.showing == nil && memEarly.check.showing == nil,
                       "9.5 minutes at 30%: \(String(describing: before)); 10: \(String(describing: early.check.showing)); "
                       + "20 set aside then 9.5 counted: \(String(describing: asideEarly.check.showing)); 200 MB for 9 minutes: \(String(describing: memEarly.check.showing))"))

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

        // memory: past the limit at every counted reading for 5 minutes running shows it, and 4.5 minutes, under once,
        // then 4.5 more do not; past it while a task runs does not, nor just after one, until 5 counted minutes have
        // passed; back under for 10 minutes, it goes, and not before; the card gives the figure at the last counted
        // reading over, not the one now
        var mem = SelfFeeder()
        mem.run(minutes: 12, rate: 0.005)
        var memTask = mem
        memTask.run(minutes: 2, rate: 0.005, footprint: 300 * mb, aside: ["Cleaner looked for files to clean"])
        mem.run(minutes: 5.5, rate: 0.005, footprint: 160 * mb)
        let shown = mem.check.showing
        mem.run(minutes: 9.5, rate: 0.005)
        let stillShown = mem.check.showing
        mem.run(minutes: 0.5, rate: 0.005)
        let gone = mem.check.showing
        var memOnce = SelfFeeder()
        memOnce.run(minutes: 12, rate: 0.005)
        memOnce.run(minutes: 4.5, rate: 0.005, footprint: 400 * mb)
        memOnce.run(minutes: 1.0 / 6, rate: 0.005)
        memOnce.run(minutes: 4.5, rate: 0.005, footprint: 400 * mb)
        var memAfterTask = SelfFeeder()
        memAfterTask.run(minutes: 12, rate: 0.005)
        memAfterTask.run(minutes: 1, rate: 0.005, footprint: 190 * mb, aside: ["Cleaner looked for files to clean"])
        memAfterTask.run(minutes: 4.5, rate: 0.005, footprint: 190 * mb)
        let soonAfterTask = memAfterTask.check.showing
        // time set aside in the middle of a run starts it again: 4.5 minutes over, a minute set aside, a minute over
        var memSplit = SelfFeeder()
        memSplit.run(minutes: 12, rate: 0.005)
        memSplit.run(minutes: 4.5, rate: 0.005, footprint: 400 * mb)
        memSplit.run(minutes: 1, rate: 0.005, footprint: 400 * mb, aside: ["a network test ran"])
        memSplit.run(minutes: 1, rate: 0.005, footprint: 400 * mb)
        memAfterTask.run(minutes: 1, rate: 0.005, footprint: 190 * mb)
        var memLate = SelfFeeder()
        memLate.run(minutes: 12, rate: 0.005)
        memLate.run(minutes: 5.5, rate: 0.005, footprint: 200 * mb)
        memLate.run(minutes: 1.0 / 6, rate: 0.005, footprint: 90 * mb)
        let lateWords = memLate.check.card(version: "0.23.0")?.card.explanation ?? ""
        var memAt = SelfFeeder()
        memAt.run(minutes: 12, rate: 0.005, footprint: 150 * mb - 1)
        let justUnder = memAt.check.showing
        memAt.run(minutes: 5.5, rate: 0.005, footprint: 150 * mb)
        review.append(("self-memory-shows-and-goes", shown == .memory && stillShown == .memory && gone == nil && memTask.check.showing == nil
                       && justUnder == nil && memAt.check.showing == .memory && memOnce.check.showing == nil && memLate.check.showing == .memory
                       && soonAfterTask == nil && memAfterTask.check.showing == .memory && memSplit.check.showing == nil
                       && lateWords.hasPrefix("Cool Head was using 200 MB of memory"),
                       "160 MB: \(String(describing: shown)); 9.5 minutes under: \(String(describing: stillShown)); 10: \(String(describing: gone)); "
                       + "300 MB during a task: \(String(describing: memTask.check.showing)); 4.5 minutes twice: \(String(describing: memOnce.check.showing)); "
                       + "after a task, 4.5 minutes: \(String(describing: soonAfterTask)), 5.5: \(String(describing: memAfterTask.check.showing)); "
                       + "a run split by time set aside: \(String(describing: memSplit.check.showing)); "
                       + "after: \(lateWords)"))

        // a CPU limit Cool Head holds on another app sets aside its CPU alone: a spike then shows nothing, but memory past
        // the limit then still shows its card
        var held = quiet, heldMem = quiet
        held.run(minutes: 5, rate: 0.3, asideCPU: ["Cool Head held an app to a CPU limit you set"])
        held.run(minutes: 1, rate: 0.005)
        heldMem.run(minutes: 5.5, rate: 0.3, footprint: 200 * mb, asideCPU: ["Cool Head held an app to a CPU limit you set"])
        // a CPU card goes 10 minutes after a CPU limit held all along leaves nothing to judge, and the watch says CPU
        // cannot be judged then; a card stands only on a figure Cool Head can see
        var heldShown = none
        heldShown.run(minutes: 40, rate: 0.005, asideCPU: ["Cool Head held an app to a CPU limit you set"])
        // nor is CPU judged with under 10 counted minutes, however long memory has been watched
        var heldEarly = SelfFeeder()
        heldEarly.run(minutes: 25, rate: 0.005, asideCPU: ["Cool Head held an app to a CPU limit you set"])
        heldEarly.run(minutes: 5, rate: 0.3)
        review.append(("self-limit-cpu-only", held.check.showing == nil && heldMem.check.showing == .memory && heldShown.check.showing == nil && heldShown.check.cpuBlind && !none.check.cpuBlind && !held.check.cpuBlind
                       && heldEarly.check.showing == nil
                       && held.check.lines.contains("Set aside: 5 minutes while Cool Head held an app to a CPU limit you set (its CPU only)"),
                       "spike while holding a limit: \(String(describing: held.check.showing)); memory then: \(String(describing: heldMem.check.showing)); "
                       + "a CPU card, then 40 minutes holding one: \(String(describing: heldShown.check.showing)), CPU not judged \(heldShown.check.cpuBlind); 25 held then 5 busy: \(String(describing: heldEarly.check.showing)); "
                       + held.check.lines.joined(separator: " | ")))

        // judged only at a counted reading: while the panel is open, quiet time leaving the half hour lifts the average
        // over the limit, and nothing shows until a counted reading; nor does the card go while the panel is open
        var lift = SelfFeeder()
        lift.run(minutes: 20, rate: 0.005); lift.run(minutes: 10, rate: 0.04)
        let liftBefore = lift.check.showing
        lift.run(minutes: 15, rate: 0.005, aside: ["its panel was open"])
        let liftOpen = lift.check.showing, liftOver = lift.check.over
        lift.run(minutes: 1.0 / 6, rate: 0.005)
        var stay = none
        stay.run(minutes: 45, rate: 0.005, aside: ["its panel was open"])
        review.append(("self-judged-at-counted", liftBefore == nil && liftOpen == nil && liftOver == .cpu && lift.check.showing == .cpu
                       && stay.check.showing == .cpu,
                       "before: \(String(describing: liftBefore)); panel open, over: \(String(describing: liftOver)), shown: \(String(describing: liftOpen)); "
                       + "after one counted reading: \(String(describing: lift.check.showing)); card while the panel stays open: \(String(describing: stay.check.showing))"))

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
        var g1 = SelfFeeder(), g2 = SelfFeeder(), gPanel = SelfFeeder(), gClosed = SelfFeeder(), gNew = SelfFeeder(), gNone = SelfFeeder(), gWrap = SelfFeeder()
        var gAfterPanel = SelfFeeder(), gHeld = SelfFeeder()
        for f in [0, 1, 2, 3, 4, 5, 6, 7, 8] {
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
            case 5: x.run(minutes: 2.0 / 6, rate: 0.005, gpu: 1_000_000, connections: { _ in nil }); gNone = x
            // two connections opened at every reading with the most time a figure can hold: the sums wrap round, and nothing stops
            // chip time while the panel is open, then in one counted stretch: the stretch set aside is not one of the two
            case 7: x.run(minutes: 5, rate: 0.005, gpu: 1_000_000, aside: ["its panel was open"]); x.run(minutes: 1.0 / 6, rate: 0.005, gpu: 1_000_000); gAfterPanel = x
            // a CPU limit held sets aside CPU alone: chip time in two stretches then still shows the card
            case 8: x.run(minutes: 2.0 / 6, rate: 0.005, gpu: 1_000_000, asideCPU: ["Cool Head held an app to a CPU limit you set"]); gHeld = x
            default: x.run(minutes: 2.0 / 6, rate: 0.005, gpu: 1, connections: { c in let k = c[7] ?? 0; return [k: .max, k &+ 1_000_000_000: .max] }); gWrap = x
            }
        }
        // after its first stretch, a new connection counts only what it adds
        review.append(("self-graphics", g1.check.showing == nil && g2.check.showing == .graphics && gPanel.check.showing == nil
                       && gClosed.check.showing == nil && gNone.check.showing == nil && gNew.check.stretches.suffix(2).map(\.gpu) == [3_000_000, 0]
                       && gWrap.check.stretches.last?.gpu == UInt64.max &- 1 && gWrap.check.lines.contains { $0.hasPrefix("Graphics chip") }
                       && gAfterPanel.check.showing == nil && gHeld.check.showing == .graphics,
                       "one stretch: \(String(describing: g1.check.showing)); two: \(String(describing: g2.check.showing)); panel: \(String(describing: gPanel.check.showing)); "
                       + "closed: \(String(describing: gClosed.check.showing)); new: \(gNew.check.stretches.suffix(2).map(\.gpu)); "
                       + "panel then one: \(String(describing: gAfterPanel.check.showing)); a CPU limit held: \(String(describing: gHeld.check.showing))"))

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

        // the Watcher's wiring: no card while a task runs; set again when it shows, goes, or changes, and once a minute for
        // its figures; the panel's mark ends when no window is on screen, and a window other than the panel sets time aside
        let showsCPU = none.check
        let w1 = Overhead.SelfCheck.windows(shown: [], panelMarked: true), w2 = Overhead.SelfCheck.windows(shown: ["MenuPanel"], panelMarked: true)
        let w3 = Overhead.SelfCheck.windows(shown: ["NSWindow"], panelMarked: false), w4 = Overhead.SelfCheck.windows(shown: [], panelMarked: false)
        let due = [Overhead.SelfCheck.cardDue(id: "self-cpu", shown: nil, time: 100, shownAt: 0),
                   Overhead.SelfCheck.cardDue(id: "self-cpu", shown: "self-cpu", time: 159, shownAt: 100),
                   Overhead.SelfCheck.cardDue(id: "self-cpu", shown: "self-cpu", time: 160, shownAt: 100),
                   Overhead.SelfCheck.cardDue(id: "self-memory", shown: "self-cpu", time: 101, shownAt: 100),
                   Overhead.SelfCheck.cardDue(id: nil, shown: "self-cpu", time: 101, shownAt: 100),
                   Overhead.SelfCheck.cardDue(id: nil, shown: nil, time: 500, shownAt: 100)]
        let refusals = [Overhead.restartRefused(busy: "a network test ran", path: "/Applications/Cool Head.app"),
                        Overhead.restartRefused(busy: nil, path: "/private/var/folders/x/AppTranslocation/1234/d/Cool Head.app"),
                        Overhead.restartRefused(busy: nil, path: "/Users/x/Cool Head/.build/debug"),
                        Overhead.restartRefused(busy: nil, path: "/Applications/Cool Head.app")]
        review.append(("self-wiring", showsCPU.cardID(busy: true) == nil && showsCPU.cardID(busy: false) == "self-cpu" && Overhead.SelfCheck().cardID(busy: false) == nil
                       && due == [true, false, true, true, true, false]
                       && w1 == (true, false) && w2 == (false, false) && w3 == (false, true) && w4 == (false, false)
                       && refusals == [.busy("a network test ran"), .place, .place, nil],
                       "busy: \(showsCPU.cardID(busy: true) ?? "-"), not: \(showsCPU.cardID(busy: false) ?? "-"); due \(due); windows \([w1, w2, w3, w4].map { "\($0.endPanelMark)/\($0.aside)" }); "
                       + "restart \(refusals.map { String(describing: $0) })"))

        // the Watcher itself, fed as its readings feed it (the checks run on the main thread, as the Watcher's own feed
        // does): its card shows; its figures are set again only after a minute; it goes while a task of Cool Head's own
        // runs and comes back when the task ends; and the panel's mark ends at a reading with no window on screen (this
        // command has none), even if the panel never said it closed
        let watched: (shown: Bool, frozen: Bool, refreshed: Bool, hidden: Bool, back: Bool, marked: Bool, ended: Bool) = MainActor.assumeIsolated {
            let w = Watcher()
            var t = 1_000.0, cpu = 3.0
            @MainActor func read(_ rate: Double) {
                t += 10; cpu += rate * 10
                w.addSelf(time: t, usage: Proc.Usage(cpuSeconds: cpu, pCoreSeconds: 0, footprint: 80 * mb, peakFootprint: 80 * mb, diskWritten: 0, energyNJ: 0),
                          gpu: nil, aside: [], asideCPU: [])
            }
            read(0)
            for _ in 0..<72 { read(0.005) }
            for _ in 0..<30 { read(0.3) }
            let shown = w.selfCard?.id == "self-cpu", first = w.selfCard?.details
            read(0.3)
            let frozen = w.selfCard?.details == first
            for _ in 0..<6 { read(0.3) }
            let refreshed = w.selfCard != nil && w.selfCard?.details != first
            let task = Overhead.Tasks.shared.begin("a network test ran")
            read(0.3)
            let hidden = w.selfCard == nil
            Overhead.Tasks.shared.end(task)
            read(0.3)
            let back = w.selfCard?.id == "self-cpu"
            w.panelOpened()
            let marked = Overhead.Tasks.shared.now.contains("its panel was open")
            read(0.005)
            let ended = !Overhead.Tasks.shared.now.contains("its panel was open")
            w.panelClosed()
            // what these left among Cool Head's marks is cleared, so no other check sees it
            _ = Overhead.Tasks.shared.take(); _ = Overhead.Tasks.shared.take()
            return (shown, frozen, refreshed, hidden, back, marked, ended)
        }
        review.append(("self-watcher", [watched.shown, watched.frozen, watched.refreshed, watched.hidden, watched.back, watched.marked, watched.ended].allSatisfy { $0 },
                       "shown \(watched.shown), figures kept for a minute \(watched.frozen), then set again \(watched.refreshed); hidden during a task \(watched.hidden), "
                       + "back after \(watched.back); panel marked \(watched.marked), mark ended with no window \(watched.ended)"))

        // Restart names the CPU limits a restart would end: only what it can't carry to the copy that opens (Watcher.
        // beforeQuit), as the save itself leaves it out (carriedItems): a line set once from a card and held at a level whose
        // start time wasn't known, oldest first, each app once, an unnamed app as "an app".
        // Not a card line with a start time (carried), a stored rule (it comes back), or Cooler alone (no limit); This once
        // and sped up for now are carried, so never named. The card's Restart says so, with the Oxford comma from three,
        // and the card is set again when the list changes, even within its minute.
        func item(_ name: String, _ at: Double, rule: String? = nil, level: CPUCap.Level? = .slow, start: Bool = false) -> Watcher.CooledItem {
            Watcher.CooledItem(key: name + "\(at)", pid: 1, start: start ? Date(timeIntervalSince1970: at) : nil, name: name, reportSubject: name,
                               since: Date(timeIntervalSince1970: at), before: nil, after: nil, rule: rule, capLevel: level)
        }
        let lost = Watcher.limitsLostOnRestart([item("Zoom", 3), item("Slack", 1), item("Slack", 2), item("It", 4), item("Mail", 5, rule: "app:mail"),
                                                item("Music", 6, start: true), item("Notes", 7, level: nil)])
        let restartWords = { (names: [String]) in fedSelfCheck(.memory).card(version: "0.23.0", limitsEnding: names)?.card.fixes.first?.consequence ?? "" }
        let wordsOne = restartWords(["Slack"]), wordsThree = restartWords(["Slack", "Zoom", "Music"]), wordsNone = restartWords([])
        let keyNone = Overhead.SelfCheck.cardKey(id: "self-memory", limitsEnding: [])
        let keySlack = Overhead.SelfCheck.cardKey(id: "self-memory", limitsEnding: ["Slack"])
        let keyed = keyNone != keySlack && keySlack != Overhead.SelfCheck.cardKey(id: "self-memory", limitsEnding: ["Zoom"])
            && Overhead.SelfCheck.cardKey(id: nil, limitsEnding: ["Slack"]) == nil
            && Overhead.SelfCheck.cardDue(id: keySlack, shown: keyNone, time: 100, shownAt: 90)
            && !Overhead.SelfCheck.cardDue(id: keySlack, shown: keySlack, time: 100, shownAt: 90)
        review.append(("self-restart-names-limits", lost == ["Slack", "Zoom", "an app"] && keyed
                       && wordsOne == "This frees the memory Cool Head holds and ends any work stuck in it. Cool Head opens again at once. The limit you set on Slack ends."
                       && wordsThree.hasSuffix(" The limits you set on Slack, Zoom, and Music end.")
                       && wordsNone == "This frees the memory Cool Head holds and ends any work stuck in it. Cool Head opens again at once."
                       && fedSelfCheck(.memory).card(version: "0.23.0", limitsEnding: ["Slack", "an app"])?.card.names == ["Cool Head", "Slack"],
                       "\(lost) | key set again \(keyed) | \(wordsOne) | \(wordsThree)"))

        // the card, three ways: the approved words, Cool Head's own options, and Nerdy stuff that says what was set aside
        let cards = [Overhead.SelfCheck.Reason.cpu, .memory, .graphics].map { fedSelfCheck($0).card(version: "0.23.0") }
        let kinds = cards.first??.card.fixes.map(\.kind) ?? []
        var spiked = quiet
        spiked.run(minutes: 4, rate: 0.005, aside: ["a network test ran"])
        spiked.run(minutes: 5, rate: 0.3)
        let lines = spiked.check.card(version: "0.23.0")?.details ?? []
        review.append(("self-card", cards[0]?.card.headline == "Cool Head is working harder than its own limit. This is more than usual."
                       && cards[1]?.card.explanation == "Cool Head was using 180 MB of memory, and its limit is 150 MB. A restart frees that memory."
                       && cards[2]?.card.headline == "Cool Head is using the graphics chip while its panel is closed. This is more than usual."
                       && kinds == [.restartCoolHead, .quitCoolHead, .share] && cards[0]?.card.fixes.first?.recommended == true
                       && lines.contains("Set aside: 4 minutes while a network test ran") && cards.allSatisfy { $0?.cause == "coolhead-self" }
                       && Overhead.SelfCheck().card() == nil,
                       lines.joined(separator: " | ")))
        return review
    }
}
