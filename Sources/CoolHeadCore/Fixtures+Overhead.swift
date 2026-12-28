import CoreGraphics
import Darwin
import Foundation

/// Checks for Cool Head's own limits and the watch that measures a running Cool Head against them (see Overhead.swift).
extension Fixture {
    static func overheadSamples(_ now: Date) -> [(String, Card)] { [] }

    static func overheadChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let mb: UInt64 = 1_048_576

        // the limits Phil approved on 1 December 2026, each CPU limit a share of one core
        review.append(("overhead-limits", Overhead.averageCPU == 0.02 && Overhead.minuteCPU == 0.08 && Overhead.memoryBytes == 150 * mb
                       && Overhead.gpuNanoseconds == 0 && Overhead.sizeBytes == 50_000_000 && Overhead.extensionMemoryMB == 250,
                       "2% and 8% of one core, 150 MB of memory, no graphics chip, 50 MB for the app and extension, 250 MB for the extension's process"))

        // which programs are Cool Head's: the app and its Chrome helper, inside an app; not its command, which runs only
        // when someone types it, and nothing else
        let ours = ["/Applications/Cool Head.app/Contents/MacOS/Cool Head",
                    "/Applications/Cool Head.app/Contents/Helpers/coolhead-chrome-host"].allSatisfy { Overhead.bundle(of: $0) == "/Applications/Cool Head.app" }
        let notOurs = ["/Applications/Cool Head.app/Contents/MacOS/coolhead", "/usr/local/bin/coolhead", "/Users/a/CoolHead/.build/release/coolhead", "/Applications/Cool Head.app/Contents/MacOS/Cool Head Helper",
                       "/Applications/Cool Head.app/Contents/Resources/Cool Head", "/Applications/Cool Head/Contents/MacOS/Cool Head"].allSatisfy { Overhead.bundle(of: $0) == nil }
        review.append(("overhead-finds-cool-head", ours && notOurs && Overhead.bundle(of: "/private/tmp/b/Cool Head.app/Contents/MacOS/Cool Head") == "/private/tmp/b/Cool Head.app",
                       "the app and its Chrome helper in any copy of Cool Head.app; its command, a command outside one, or another app's program, is not"))

        // a watch made up of readings every 5 seconds: the app's CPU rate in each stretch, whether a window was open in it,
        // and its graphics-chip time
        let began = now.addingTimeInterval(-3600)
        func part(_ pid: pid_t = 100, started: Date = began, cpu: Double, footprint: UInt64 = 40 * mb, peak: UInt64 = 70 * mb,
                  gpu: UInt64? = 0, connections: [UInt64: UInt64]? = nil, app: Bool = true) -> Overhead.Part {
            Overhead.Part(pid: pid, started: started, cpuSeconds: cpu, footprint: footprint, peakFootprint: peak,
                          gpu: connections ?? gpu.map { [1: $0] }, isApp: app)
        }
        func watch(_ seconds: Int = 300, rate: (Double) -> Double, open: (Double) -> Bool = { _ in false },
                   gpu: (Double) -> UInt64 = { _ in 0 }) -> Overhead.Watch {
            var w = Overhead.Watch(), cpu = 120.0, g: UInt64 = 5_000_000
            for t in stride(from: 0.0, through: Double(seconds), by: 5) {
                if t > 0 { cpu += rate(t) * 5; g += gpu(t) }
                w.add([part(cpu: cpu, gpu: g)], time: t, wall: now.addingTimeInterval(t), open: t > 0 && open(t))
            }
            return w
        }
        func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }
        func burst(_ base: Double, _ high: Double) -> (Double) -> Double { { t in t > 100 && t <= 160 ? high : base } }

        // the average, and the busiest minute found where it is
        let calm = watch(rate: burst(0.01, 0.05))
        review.append(("overhead-average-and-minute", near(calm.averageClosed, 0.018) && near(calm.busiestMinute, 0.05) && calm.over.isEmpty
                       && calm.unjudged == nil && near(calm.seconds, 300),
                       "1% with a minute at 5%: \(calm.averageClosed ?? -1) on average, \(calm.busiestMinute ?? -1) at most, within"))

        // each CPU limit alone: a busy minute that keeps the average under 2%, then an average just over 2% with no busy minute
        let spike = watch(rate: burst(0, 0.09)), steady = watch(rate: { _ in 0.0201 }), under = watch(rate: { _ in 0.0199 })
        review.append(("overhead-cpu-limits", spike.over == ["CPU in its busiest minute: 9.00% of one core, at or over the limit of 8%."]
                       && steady.over == ["CPU on average: 2.01% of one core, at or over the limit of 2%."] && under.over.isEmpty
                       && watch(rate: burst(0, 0.0799)).over.isEmpty,
                       "minute at 9%: \(spike.over); 2.01% steady: \(steady.over); 1.99%, and a minute at 7.99%, within"))

        // readings a little under 5 seconds apart, as a busy Mac gives: 12 of them still make the busiest minute
        var uneven = Overhead.Watch(), c = 120.0
        for i in 0...60 {
            let t = Double(i) * 4.98
            if i > 24 && i <= 36 { c += 0.09 * 4.98 }
            uneven.add([part(cpu: c)], time: t, wall: now.addingTimeInterval(t), open: false)
        }
        review.append(("overhead-minute-from-uneven-readings", near(uneven.busiestMinute, 0.09), "a minute at 9%, read every 4.98 s: \(uneven.busiestMinute ?? -1)"))

        // the panel open: its CPU and graphics-chip time are counted apart, and no minute is measured across it
        let opened = watch(rate: { t in t > 100 && t <= 200 ? 0.3 : 0.01 }, open: { t in t > 100 && t <= 200 }, gpu: { t in t > 100 && t <= 200 ? 2_000_000 : 0 })
        let leak = watch(rate: { _ in 0.01 }, gpu: { t in t == 250 ? 1 : 0 })
        let across = watch(120, rate: { t in t <= 55 ? 0.1 : 0.01 }, open: { t in t > 55 && t <= 60 })
        review.append(("overhead-panel-apart", near(opened.averageClosed, 0.01) && near(opened.averageOpen, 0.3) && near(opened.busiestMinute, 0.01)
                       && opened.gpuClosed == 0 && opened.gpuOpen == 40_000_000 && near(opened.openSeconds, 100) && opened.over.isEmpty
                       && leak.over == ["Graphics chip with the panel closed: under 0.1 ms of its time, and the limit is none."]
                       && near(across.busiestMinute, 0.01),
                       "open 100 s at 30%: closed \(opened.averageClosed ?? -1); 1 ns of chip closed: \(leak.over); a busy 55 s before an open stretch is not a minute: \(across.busiestMinute ?? -1)"))

        // programs that come and go: one started while watched counts whole; one only now seen but started before does not;
        // a number used again by a new process starts again
        var w = Overhead.Watch()
        var app = 120.0
        for t in stride(from: 0.0, through: 300, by: 5) {
            app += 0.01 * 5
            var parts = [part(cpu: app)]
            if t >= 100 && t < 150 { parts.append(part(7, started: now.addingTimeInterval(97), cpu: 2 + (t - 100) / 100, app: false)) }
            if t >= 150 { parts.append(part(7, started: now.addingTimeInterval(148), cpu: 0.5, app: false)) }
            if t >= 100 { parts.append(part(8, started: now.addingTimeInterval(-500), cpu: 50 + t / 1000, app: false)) }
            w.add(parts, time: t, wall: now.addingTimeInterval(t), open: false)
        }
        let used = w.stretches.reduce(0) { $0 + $1.cpu }, expected = 0.01 * 300 + 2.45 + 0.5 + 0.2
        // the one first seen late was left out of a reading: said once, so the watch is not judged
        review.append(("overhead-programs-come-and-go", abs(used - expected) < 1e-9 && w.appPIDs == [100] && w.otherPIDs == [7, 8] && w.unreadReadings == 1,
                       "\(used) CPU seconds counted, \(expected) used while watched; \(w.unreadReadings) reading left something out"))

        // memory: each process's highest since it started, added up; at the limit is over it
        func memory(_ peaks: [UInt64]) -> Overhead.Watch {
            var w = Overhead.Watch()
            for t in stride(from: 0.0, through: 120, by: 5) {
                w.add(peaks.enumerated().map { part(pid_t(100 + $0.offset), cpu: 1 + t / 1000, footprint: 5 * mb, peak: $0.element, app: $0.offset == 0) },
                      time: t, wall: now.addingTimeInterval(t), open: false)
            }
            return w
        }
        let atLimit = memory([140 * mb, 10 * mb]), belowLimit = memory([140 * mb, 10 * mb - 1])
        // a highest figure the kernel left at zero still counts what is used now
        var noPeak = Overhead.Watch()
        for t in stride(from: 0.0, through: 120, by: 5) {
            noPeak.add([part(cpu: 1 + t / 1000, footprint: 400 * mb, peak: 0)], time: t, wall: now.addingTimeInterval(t), open: false)
        }
        // a helper that has quit still counts at its highest: the most there has been at once
        var left = Overhead.Watch()
        for t in stride(from: 0.0, through: 120, by: 5) {
            left.add([part(cpu: 1 + t / 1000, peak: 140 * mb)] + (t < 60 ? [part(9, cpu: 1, footprint: 8 * mb, peak: 10 * mb, app: false)] : []),
                     time: t, wall: now.addingTimeInterval(t), open: false)
        }
        review.append(("overhead-memory", atLimit.peak == 150 * mb && atLimit.over == ["Memory at its highest: 150 MB, at or over the limit of 150 MB."]
                       && belowLimit.over.isEmpty && atLimit.footprint == 10 * mb && left.peak == 150 * mb && left.footprint == 40 * mb && noPeak.peak == 400 * mb && !noPeak.over.isEmpty,
                       "140 MB and 10 MB at most: \(atLimit.over); a byte less: within; after the 10 MB helper quit: \(Fmt.bytes(left.peak)) at most"))

        // a connection to the graphics chip that closes takes its time with it: the fall counts as none, never as a wrap
        var fell = Overhead.Watch()
        for (i, g) in [UInt64(9_000_000), 9_000_000, 1_000_000, 1_000_000].enumerated() {
            fell.add([part(cpu: 1, gpu: g)], time: Double(i) * 5, wall: now.addingTimeInterval(Double(i) * 5), open: false)
        }
        // one connection closing while another opens and works: the new one's time counts, not hidden by the fall
        var swap = Overhead.Watch()
        let readings: [[UInt64: UInt64]] = [[1: 10_000_000], [1: 10_000_000], [2: 6_000_000], [2: 6_000_000]]
        for (i, c) in readings.enumerated() {
            swap.add([part(cpu: 1, connections: c)], time: Double(i) * 5, wall: now.addingTimeInterval(Double(i) * 5), open: false)
        }
        review.append(("overhead-graphics-falls", fell.gpuClosed == 0 && swap.gpuClosed == 6_000_000,
                       "9 ms, then 1 ms after a connection closed: \(fell.gpuClosed) ns counted; one closed at 10 ms as another did 6 ms: \(swap.gpuClosed) ns"))

        // graphics readings that come and go: a connection left out of one reading and back at the same figure counts
        // nothing; a process whose figures are first read late is not taken for new connections; time measured counts
        // even when another reading had no figures, and the verdict says how many had them
        func chip(_ rows: [[UInt64: UInt64]?]) -> Overhead.Watch {
            var w = Overhead.Watch()
            for (i, c) in rows.enumerated() {
                w.add([Overhead.Part(pid: 100, started: began, cpuSeconds: 1 + Double(i) / 1000, footprint: 40 * mb, peakFootprint: 70 * mb, gpu: c, isApp: true)],
                      time: Double(i) * 5, wall: now.addingTimeInterval(Double(i) * 5), open: false)
            }
            return w
        }
        let ms500: UInt64 = 500_000_000
        let skipped = chip([[1: ms500], [:], [1: ms500]] + Array(repeating: [1: ms500], count: 22))
        let late = chip([nil, [1: ms500]] + Array(repeating: [1: ms500], count: 23))
        let growing = chip((0..<25).map { i -> [UInt64: UInt64]? in i == 12 ? nil : [1: UInt64(i) * 5_000_000] })
        let idleGap = chip((0..<25).map { i -> [UInt64: UInt64]? in i == 12 ? nil : [1: ms500] })
        let chipGap = "Not judged: The graphics chip could not be read in 1 of its 25 readings, on a Mac that says how much of it each program uses."
        review.append(("overhead-graphics-gaps", skipped.gpuClosed == 0 && late.gpuClosed == 0 && growing.gpuClosed > 0 && !growing.passes
                       && !growing.over.isEmpty && growing.verdict == [chipGap] && !idleGap.passes && idleGap.verdict == [chipGap] && late.verdict == [chipGap],
                       "left out once: \(skipped.gpuClosed) ns; first read late: \(late.gpuClosed) ns; growing with one reading missing: \(growing.gpuClosed) ns, \(growing.verdict.first ?? ""); idle with one missing: \(idleGap.verdict)"))

        // a Mac that does not say how much of its graphics chip each program uses: said so, never judged as none
        var blind = Overhead.Watch()
        for t in stride(from: 0.0, through: 120, by: 5) { blind.add([part(cpu: 1 + t / 1000, gpu: nil)], time: t, wall: now.addingTimeInterval(t), open: false) }
        review.append(("overhead-graphics-unread", !blind.gpuRead && blind.over.isEmpty
                       && blind.lines.contains("Graphics chip: not measured, since this Mac did not say how much of it each program used")
                       && blind.verdict == ["Within its limits for CPU and memory. The graphics chip was not measured, so its limit was not checked."] && blind.passes
                       && Overhead.read(app: "/nowhere/Cool Head.app", pids: [getpid()], gpu: [:]).parts.first?.gpu == nil
                       && Overhead.read(app: "/nowhere/Cool Head.app", pids: [getpid()], gpu: [7: (1, 5)]).parts.first?.gpu == [:]
                       && Overhead.read(app: "/nowhere/Cool Head.app", pids: [getpid()], gpu: [7: (1, 5)], skipped: 1).parts.first?.gpu == nil,
                       "not measured, and none for a program with no connection to the chip on a Mac that says"))

        // a program running but unreadable at some readings: its last figures are kept, so what it used is counted at the
        // next reading, and the watch is not judged; the app unreadable at the end has not quit
        func gaps(_ unreadAt: (Int) -> Bool) -> Overhead.Watch {
            var w = Overhead.Watch(), cpu = 120.0
            for i in 0...24 {
                let t = Double(i) * 5
                if i > 0 { cpu += 0.1 * 5 }
                if unreadAt(i) { w.add([], unread: [100], unreadApp: true, time: t, wall: now.addingTimeInterval(t), open: false) }
                else { w.add([part(cpu: cpu)], time: t, wall: now.addingTimeInterval(t), open: false) }
            }
            return w
        }
        let odd = gaps { $0 % 2 == 1 }, atEnd = gaps { $0 == 24 }
        // the app unreadable at the very first reading is still running, not gone
        var firstUnread = Overhead.Watch()
        firstUnread.add([], unread: [100], unreadApp: true, time: 0, wall: now, open: false)
        let gapReason = "In 12 of its 25 readings, one of its programs was running but could not be read, so its figures may be short."
        review.append(("overhead-unread-readings", near(odd.averageClosed, 0.1) && odd.unjudged == gapReason && !odd.passes
                       && odd.verdict == ["Not judged: " + gapReason] && atEnd.appAtEnd && atEnd.unjudged?.hasPrefix("In 1 of its 25 readings") == true && firstUnread.appAtEnd
                       && Overhead.read(app: "/nowhere/Cool Head.app", pids: [1], gpu: [:]).unread.isEmpty,
                       "unread at every other reading: \(odd.averageClosed ?? -1) of a true 0.1, \(odd.unjudged ?? "judged"); unread at the end: \(atEnd.unjudged ?? "judged")"))

        // a helper missing from the list of processes at every other reading, and back: what it used meanwhile counts, and
        // the watch is not judged
        var flicker = Overhead.Watch(), helper = 10.0
        for i in 0...24 {
            let t = Double(i) * 5
            if i > 0 { helper += 0.5 * 5 }
            flicker.add([part(cpu: 120 + t / 1000)] + (i % 2 == 0 ? [part(9, cpu: helper, app: false)] : []), time: t, wall: now.addingTimeInterval(t), open: false)
        }
        review.append(("overhead-missing-from-list", abs((flicker.averageClosed ?? 0) - 0.501) < 1e-6 && flicker.unjudged?.hasPrefix("In 12 of its 25 readings") == true && !flicker.passes,
                       "a helper at 50% missing every other reading: \(flicker.averageClosed ?? -1); \(flicker.unjudged ?? "judged")"))

        // the verdict names what it checked
        review.append(("overhead-verdict", calm.verdict == ["Within its limits for CPU, memory, and the graphics chip."] && calm.passes
                       && spike.verdict == ["Past a limit:", "  CPU in its busiest minute: 9.00% of one core, at or over the limit of 8%."] && !spike.passes,
                       calm.verdict.joined(separator: " ") + " | " + spike.verdict.joined(separator: " ")))

        // figures that cannot be judged: not running, quit, opened again, too short, the panel never closed for a minute
        func watchReadings(_ ts: [Double], _ pids: [pid_t?], open: Bool = false) -> Overhead.Watch {
            var w = Overhead.Watch()
            // a second app process is the app opened again, so it started then (just before the reading at 60 seconds)
            for (t, p) in zip(ts, pids) {
                w.add(p.map { [part($0, started: $0 == 101 ? now.addingTimeInterval(58) : began, cpu: 1 + t / 1000)] } ?? [],
                      time: t, wall: now.addingTimeInterval(t), open: open && t > 0)
            }
            return w
        }
        let ts = Array(stride(from: 0.0, through: 120, by: 5))
        let reasons = [watchReadings(ts, ts.map { _ in nil }).unjudged, watchReadings(ts, ts.map { $0 < 100 ? 100 : nil }).unjudged,
                       watchReadings(ts, ts.map { $0 < 60 ? 100 : 101 }).unjudged, watchReadings([0, 5, 10], [100, 100, 100]).unjudged,
                       watchReadings(ts, ts.map { _ in 100 }, open: true).unjudged, Overhead.Watch().unjudged]
        let said = ["Cool Head was not running.", "Cool Head quit while it was watched.", "Cool Head quit and opened again while it was watched.",
                    "It was watched for under a minute.", "Its panel was never closed for a whole minute, and the limits are for the panel closed.",
                    "Cool Head was not running."]
        review.append(("overhead-not-judged", reasons == said && watchReadings(ts, ts.map { _ in 100 }).unjudged == nil,
                       reasons.map { $0 ?? "judged" }.joined(separator: " | ")))

        // which windows count as open: the app's panel (pop-up menu level) and a window (level 0) do; its menu bar icon's
        // window, which macOS 15 gives the app at the menu bar's level, does not; another program's never does
        func window(_ pid: Int32, _ level: Int?) -> [String: Any] {
            var w: [String: Any] = [kCGWindowOwnerPID as String: pid]
            if let level { w[kCGWindowLayer as String] = level }
            return w
        }
        let menuBar = Int(CGWindowLevelForKey(.statusWindow)), popUp = Int(CGWindowLevelForKey(.popUpMenuWindow))
        let counted = [window(100, popUp), window(100, 0), window(100, nil), window(100, menuBar), window(200, popUp)].map { Overhead.counts($0, [100]) }
        review.append(("overhead-window-counts", counted == [true, true, true, false, false],
                       "panel, window, level unknown, menu bar icon, another program's: \(counted)"))

        // a real process, read twice a second apart: a busy loop is read as working, and never as more than the one core it can
        // use (a busy Mac can give it much less); and the kernel's highest memory figure is at least what it uses now
        let mine = Proc.usage(getpid())
        var live = (false, "could not start a busy loop")
        if let loop = busyLoop() {
            defer { end(loop) }
            usleep(300_000)
            var w = Overhead.Watch()
            let t0 = ProcessInfo.processInfo.systemUptime
            w.add(Overhead.read(app: "/nowhere/Cool Head.app", pids: [loop.processIdentifier], gpu: [:]).parts, time: 0, wall: Date(), open: false)
            usleep(1_000_000)
            let parts = Overhead.read(app: "/nowhere/Cool Head.app", pids: [loop.processIdentifier], gpu: [:]).parts
            w.add(parts, time: ProcessInfo.processInfo.systemUptime - t0, wall: Date(), open: false)
            let rate = w.stretches.first.map { $0.cpu / $0.seconds } ?? -1
            live = (rate > 0.05 && rate < 1.3 && parts.first.map { $0.peakFootprint >= $0.footprint && $0.footprint > 0 && !$0.isApp } == true,
                    String(format: "a busy loop read at %.2f core", rate))
        }
        review.append(("overhead-reads-a-process", live.0 && (mine.map { $0.peakFootprint >= $0.footprint && $0.footprint > 0 } ?? false), live.1))
        return review
    }
}
