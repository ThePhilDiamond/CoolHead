import Darwin
import Foundation

/// Checks for calm samples (Watcher.fullSampleReason): a sample is light only while nothing could need a card, and full
/// in the same sample the moment something could.
extension Fixture {
    static func calmSamplesChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        // the reasons, each alone: a calm sample 10 seconds after a full one is light; each reason makes it full, and a
        // figure just under its level doesn't
        var calm = Watcher.CalmCheck()
        calm.sinceFull = 10; calm.clockSinceFull = 10
        func reasonWithChange(_ f: (inout Watcher.CalmCheck) -> Void) -> String? { var c = calm; f(&c); return Watcher.fullSampleReason(c) }
        let level = Watcher.calmShare
        let cases: [(String, String?, String?)] = [
            ("calm", Watcher.fullSampleReason(calm), nil),
            ("first", reasonWithChange { $0.first = true }, "first"),
            ("showing", reasonWithChange { $0.showing = true }, "showing"),
            ("holding", reasonWithChange { $0.holding = true }, "holding"),
            ("stuck", reasonWithChange { $0.stuckTimed = true }, "stuck"),
            ("warm", reasonWithChange { $0.warm = true }, "warm"),
            ("memory", reasonWithChange { $0.memoryTight = true }, "memory"),
            ("busy", reasonWithChange { $0.anyBusy = true }, "busy"),
            ("cores at the level", reasonWithChange { $0.busiestCores = level }, "busy"),
            ("cores under it", reasonWithChange { $0.busiestCores = level - 0.01 }, nil),
            ("chip at the level", reasonWithChange { $0.busiestGPU = level }, "busy"),
            ("chip under it", reasonWithChange { $0.busiestGPU = level - 0.01 }, nil),
            ("unread at the level", reasonWithChange { $0.unreadCores = level }, "unread"),
            ("unread under it", reasonWithChange { $0.unreadCores = level - 0.01 }, nil),
            ("ruled", reasonWithChange { $0.ruledChanged = true }, "ruled"),
            ("queued", reasonWithChange { $0.queued = true }, "queued"),
            ("load unknown", reasonWithChange { $0.loadUnknown = true }, "unknown"),
            ("power changed", reasonWithChange { $0.powerChanged = true }, "power"),
            ("hang test", reasonWithChange { $0.hangTest = true }, "test"),
            // samples come 8 to 12 s apart (10 s, up to 2 s late): the third after a full one is due even 28 s on, the
            // second not even 24 s on
            ("due", reasonWithChange { $0.sinceFull = 28 }, "due"),
            ("not yet due", reasonWithChange { $0.sinceFull = 24; $0.clockSinceFull = 24 }, nil),
            ("due by the clock (a sleep)", reasonWithChange { $0.clockSinceFull = 28 }, "due"),
            ("clock set back", reasonWithChange { $0.clockSinceFull = -5 }, "due"),
            ("never full yet", reasonWithChange { $0.sinceFull = .infinity; $0.clockSinceFull = .infinity }, "due"),
        ]
        let wrong = cases.filter { $0.1 != $0.2 }
        review.append(("calm-sample-reasons", wrong.isEmpty && Watcher.fullEvery == 30 && Watcher.dueSlack == 5 && level == 0.25,
                       wrong.isEmpty ? "\(cases.count) cases: light only when calm, full at once for each reason, at most \(Int(Watcher.fullEvery)) s apart"
                                     : wrong.map { "\($0.0): \($0.1 ?? "light"), wanted \($0.2 ?? "light")" }.joined(separator: "; ")))

        // the load part, from tracks as the sample keeps them: Cool Head's own work never counts; a program's figure counts
        // by its smoothed value or by this sample's graphics-chip use; the whole chip's load less what the readable
        // programs used is what only ps can place
        let me: pid_t = 50
        func track(_ cores: Double, gpuTime: UInt64? = nil, gpu: Double = 0, busy: Date? = nil) -> Watcher.Track {
            var t = Watcher.Track(cpu: 0, written: 0); t.cores = cores; t.gpuTime = gpuTime; t.gpu = gpu; t.busySince = busy; return t
        }
        func calmCheck(_ tracks: [pid_t: Watcher.Track], gpu: [pid_t: UInt64] = [:], dt: Double = 10, share: Double? = 0, cores: Int = 8,
                  read: Double = 0) -> Watcher.CalmCheck {
            var c = calm
            Watcher.measureLoad(&c, tracks: tracks, me: me, gpuTimes: gpu, dt: dt, chipShare: share, cores: cores, readCores: read)
            return c
        }
        let own = calmCheck([me: track(1.0, busy: now)])                                   // Cool Head itself busy: still calm
        let quiet = calmCheck([1: track(0.1), 2: track(0.2)])
        let worker = calmCheck([1: track(0.1), 2: track(0.3)])
        let busyNow = calmCheck([3: track(0.0, busy: now)])
        // 3 s of chip time over 10 s is 30% of it, though the smoothed figure says none yet
        let drawing = calmCheck([4: track(0, gpuTime: 1_000_000_000)], gpu: [4: 4_000_000_000])
        let firstGPU = calmCheck([4: track(0)], gpu: [4: 4_000_000_000])                   // no reading before: nothing to compare
        let smoothedGPU = calmCheck([5: track(0, gpu: 0.3)])                              // its smoothed share alone, no times this sample
        // 8 cores at 10% is 0.8 cores; readable programs used 0.7, so 0.1 is unread; at 0.3 they leave 0.5
        let unreadLow = calmCheck([:], share: 0.1, read: 0.7), unreadHigh = calmCheck([:], share: 0.1, read: 0.3)
        // the chip's load not read, or no count of cores: unknown, so full
        let noShare = calmCheck([:], share: nil, read: 0), noCores = calmCheck([:], share: 0.1, cores: 0, read: 0)
        let l1 = Watcher.fullSampleReason(own) == nil && own.busiestCores == 0 && !own.anyBusy
        let l2 = Watcher.fullSampleReason(quiet) == nil && Watcher.fullSampleReason(worker) == "busy" && Watcher.fullSampleReason(busyNow) == "busy"
        let l3 = abs(drawing.busiestGPU - 0.3) < 1e-9 && Watcher.fullSampleReason(drawing) == "busy" && firstGPU.busiestGPU == 0
            && abs(smoothedGPU.busiestGPU - 0.3) < 1e-9 && Watcher.fullSampleReason(smoothedGPU) == "busy"
        let l4 = abs(unreadLow.unreadCores - 0.1) < 1e-9 && Watcher.fullSampleReason(unreadLow) == nil
            && abs(unreadHigh.unreadCores - 0.5) < 1e-9 && Watcher.fullSampleReason(unreadHigh) == "unread"
            && noShare.unreadCores == 0 && Watcher.fullSampleReason(noShare) == "unknown" && Watcher.fullSampleReason(noCores) == "unknown"
            && !unreadLow.loadUnknown
        review.append(("calm-sample-load", l1 && l2 && l3 && l4,
                       "Cool Head itself left out \(l1), programs \(l2), graphics chip \(l3), unread load \(l4) (\(unreadHigh.unreadCores) cores)"))

        // the whole chip's share between the last two readings, which the unread load is made from: none for a baseline
        // (the first reading, or one after a gap longer than the window), then busy ticks over all ticks of that step
        let t0 = now
        let chip = ChipLoad()
        chip.add(ticks: [100, 100, 800, 0], now: t0)
        let base = chip.latest
        chip.add(ticks: [300, 200, 1300, 0], now: t0.addingTimeInterval(10))         // 300 busy of 800: 37.5%
        let step = chip.latest
        chip.add(ticks: [400, 300, 2000, 0], now: t0.addingTimeInterval(10 + ChipLoad.window + 1))
        let afterGap = chip.latest
        let c1 = base == nil && step.map { abs($0 - 0.375) < 1e-9 } == true && afterGap == nil
        review.append(("calm-sample-chip-share", c1, "baseline \(base.map { "\($0)" } ?? "none"), step \(step.map { "\($0)" } ?? "none"), after a gap \(afterGap.map { "\($0)" } ?? "none")"))
        return review
    }

    static func calmSamplesSamples(_ now: Date) -> [(String, Card)] { [] }
}
