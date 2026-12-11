import Foundation

/// Checks for the "Earlier today" rule (EarlierBursts): macOS's report headers read right (from real headers of 10 December
/// 2026, macOS 27.2.1; third-party program names and ids changed), the files chosen by their name stamp, Cool Head's own
/// record turned into bursts, the two sources told apart, and the Pro gate. Each mechanism has its own check, so taking
/// one out on purpose fails that check and no other hides it.
extension Fixture {
    /// `duetexpertd`, "Event: cpu usage", 90 seconds of CPU over 94 (header as macOS wrote it, lines that are not read cut).
    static let cpuReportHeader = """
    Date/Time:        2026-12-10 14:33:36.005 -0500
    End time:         2026-12-10 14:35:10.075 -0500
    OS Version:       macOS 27.2.1 (Build 26B131)
    Report Version:   73

    Command:          duetexpertd
    Path:             /usr/libexec/duetexpertd
    Resource Coalition: "com.apple.duetexpertd"(810)
    On Behalf Of:     22 samples UNKNOWN [399] (22 samples originated by UNKNOWN [399])
    Parent:           launchd [1]
    PID:              38344

    Event:            cpu usage
    Action taken:     none
    CPU:              90 seconds cpu time over 94 seconds (96% cpu average), exceeding limit of 50% cpu over 180 seconds
    CPU limit:        90s
    Duration:         94.07s
    """

    /// A browser's helper, "Event: disk writes", 2.1 GB over 2 hours 12 minutes.
    static let writesReportHeader = """
    Date/Time:        2026-12-10 01:11:45.409 -0500
    End time:         2026-12-10 03:23:57.254 -0500
    OS Version:       macOS 27.2.1 (Build 26B131)

    Command:          Example Browser Helper (Aperitif)
    Identifier:       com.example.Browser.helper
    PID:              87553

    Event:            disk writes
    Action taken:     none
    Writes:           2147.48 MB of file backed memory dirtied over 7932 seconds (270.74 KB per second average), exceeding limit of 24.86 KB per second over 86400 seconds
    Writes limit:     2147.48 MB
    """

    /// `mediaanalysisd`, "Event: disk writes" "on behalf of" a named program after an unknown one.
    static let behalfReportHeader = """
    Date/Time:        2026-12-09 18:42:03.162 -0500
    End time:         2026-12-10 11:03:04.873 -0500
    Command:          mediaanalysisd
    On Behalf Of:     28 samples spotlightknowledged.updater [8768] (28 samples originated by UNKNOWN [93285]), 22 samples UNKNOWN [2975] (22 samples originated by UNKNOWN [11724])
    Event:            disk writes
    Writes:           8589.94 MB of file backed memory dirtied over 58862 seconds (145.93 KB per second average), exceeding limit of 99.42 KB per second over 86400 seconds
    """

    /// A memory report: the header line, then the document (processes cut to the four that matter; the real one lists 663).
    static let memoryReport = """
    {"bug_type":"298","timestamp":"2026-12-10 16:51:46.00 -0500","os_version":"macOS 27.2.1 (26B131)","incident_id":"4FE25796"}
    {
      "build" : "macOS 27.2.1 (26B131)",
      "date" : "2026-12-10 16:51:46.81 -0500",
      "bug_type" : "298",
      "memoryStatus" : { "compressorSize" : 700000, "pageSize" : 16384 },
      "largestProcess" : "Example Editor Helper (Renderer)",
      "processes" : [
        { "name" : "Example Editor Helper (Renderer)", "pid" : 27777, "rpages" : 186358, "states" : [] },
        { "name" : "Example Editor Helper (Renderer)", "pid" : 24035, "rpages" : 2331, "states" : [] },
        { "name" : "Finder", "pid" : 742, "rpages" : 58926, "states" : [] },
        { "name" : "gamepolicyd", "pid" : 44167, "rpages" : 960, "reason" : "per-process-limit", "states" : [] }
      ]
    }
    """

    /// A time as a report header spells it, in this Mac's own time zone.
    static func headerTime(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS Z"; return f.string(from: d)
    }

    static func isoDate(_ s: String) -> Date { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.date(from: s) ?? .distantPast }

    static func earlierBurstsSamples(_ now: Date) -> [(String, Card)] { [] }

    /// Cool Head's record of one program, noted every 10 seconds from `from` for `seconds`, at `value` cores.
    private static func busy(_ store: ProgramSeries.Store, _ key: ProgramSeries.Key, from: Date, seconds: Double, value: Double = 0.9, peak: Double? = nil) {
        var t = 0.0
        while t < seconds {
            store.note(key, .cpu, value: t == 50 ? (peak ?? value) : value, now: from.addingTimeInterval(t))
            t += 10
        }
    }

    static func earlierBurstsChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let slop = 0.01

        // a CPU report: the program, the span, and the average (96% of a core), from the header; macOS's span is read to the
        // millisecond whatever the Mac's time zone
        let cpu = EarlierBursts.parseDiag(cpuReportHeader)
        review.append(("earlier-reads-cpu-report", cpu?.kind == .cpu && cpu?.source == .macOSReport && cpu?.program == "duetexpertd"
                       && abs((cpu?.start ?? .distantPast).timeIntervalSince(isoDate("2026-12-10T19:33:36.005Z"))) < slop
                       && abs((cpu?.end ?? .distantPast).timeIntervalSince(isoDate("2026-12-10T19:35:10.075Z"))) < slop
                       && cpu?.cores == 0.96 && cpu?.onBehalfOf == nil && cpu?.bytes == nil,
                       "\(cpu.map { "\($0.program) \($0.cores ?? -1) cores over \(Int($0.end.timeIntervalSince($0.start))) s" } ?? "none")"))

        // disk writes: macOS's MB are millions of bytes; a name after "On Behalf Of" counts only after "N samples", and an
        // unknown one first is passed over
        let writes = EarlierBursts.parseDiag(writesReportHeader)
        let behalf = EarlierBursts.parseDiag(behalfReportHeader)
        review.append(("earlier-reads-disk-writes", writes?.kind == .diskWrites && writes?.program == "Example Browser Helper (Aperitif)"
                       && writes?.bytes == 2_147_480_000 && writes?.cores == nil
                       && abs((writes?.start ?? .distantPast).timeIntervalSince(isoDate("2026-12-10T06:11:45.409Z"))) < slop
                       && abs((writes?.end ?? .distantPast).timeIntervalSince(isoDate("2026-12-10T08:23:57.254Z"))) < slop,
                       "\(writes.map { "\($0.program) \($0.bytes ?? 0) bytes" } ?? "none")"))
        review.append(("earlier-reads-on-behalf-of", behalf?.onBehalfOf == "spotlightknowledged.updater" && behalf?.bytes == 8_589_940_000
                       && EarlierBursts.firstNamed("38 samples UNKNOWN [2975, 41647] (38 samples originated by UNKNOWN [742])") == nil
                       && EarlierBursts.firstNamed("") == nil
                       && EarlierBursts.firstNamed("20 samples Google Chrome Helper [333] (20 samples originated by launchd [1]), 5 samples mdworker [12]") == "Google Chrome Helper"
                       && EarlierBursts.firstNamed("20 samples Brave Helper (Renderer) [333] (20 samples originated by UNKNOWN [1])") == "Brave Helper (Renderer)",
                       "on behalf of \(behalf?.onBehalfOf ?? "none")"))

        // anything else is not a burst: another event, a header missing its command or time, an end before its start, text
        // that is not a report
        let wake = cpuReportHeader.replacingOccurrences(of: "Event:            cpu usage", with: "Event:            wakeups")
        let noCommand = cpuReportHeader.replacingOccurrences(of: "Command:", with: "Cmd:")
        let noTime = cpuReportHeader.replacingOccurrences(of: "Date/Time:        2026-12-10 14:33:36.005 -0500", with: "Date/Time:        yesterday")
        let backwards = cpuReportHeader.replacingOccurrences(of: "End time:         2026-12-10 14:35:10.075 -0500", with: "End time:         2026-12-10 13:00:00.000 -0500")
        review.append(("earlier-ignores-what-is-not-a-burst", [wake, noCommand, noTime, backwards, "", "not a report"].allSatisfy { EarlierBursts.parseDiag($0) == nil },
                       "wakeups, no command, no time, end before start, empty, text: all read as none"))

        // a memory report: the largest program (the largest process of that name, in resident pages), what macOS ended and why;
        // a header of another kind, a document that is not JSON, or one with no largest program is not read
        let mem = EarlierBursts.parseMemoryReport(memoryReport)
        review.append(("earlier-reads-memory-report", mem?.kind == .memoryReport && mem?.program == "Example Editor Helper (Renderer)"
                       && mem?.bytes == 186_358 * 16384 && mem?.ended == [.init(name: "gamepolicyd", reason: "per-process-limit")]
                       && abs((mem?.start ?? .distantPast).timeIntervalSince(isoDate("2026-12-10T21:51:46.810Z"))) < slop && mem?.start == mem?.end,
                       "\(mem.map { "\($0.program) \($0.bytes ?? 0) bytes, ended \($0.ended.map(\.name))" } ?? "none")"))
        let otherKind = memoryReport.replacingOccurrences(of: #"{"bug_type":"298""#, with: #"{"bug_type":"309""#)
        let noLargest = memoryReport.replacingOccurrences(of: "largestProcess", with: "largestThing")
        let noBodyDate = memoryReport.replacingOccurrences(of: "\"date\" : \"2026-12-10 16:51:46.81 -0500\"", with: "\"day\" : 1")
        review.append(("earlier-memory-report-only-when-whole", EarlierBursts.parseMemoryReport(otherKind) == nil && EarlierBursts.parseMemoryReport(noLargest) == nil
                       && EarlierBursts.parseMemoryReport("{}\nnot json") == nil && EarlierBursts.parseMemoryReport("one line") == nil
                       && EarlierBursts.parseMemoryReport(noBodyDate)?.start == isoDate("2026-12-10T21:51:46.000Z"),
                       "another bug type, no largest program, not JSON: none; no date in the document falls back to the header's"))

        // numbers a report should never hold are no figure, not a crash: a negative or huge page count, a missing page size, a
        // write total past what a number can hold
        let negative = memoryReport.replacingOccurrences(of: "\"rpages\" : 186358", with: "\"rpages\" : -1")
        let huge = memoryReport.replacingOccurrences(of: "\"rpages\" : 186358", with: "\"rpages\" : 900000000000000000")
        let noPage = memoryReport.replacingOccurrences(of: "\"pageSize\" : 16384", with: "\"other\" : 1")
        let flood = writesReportHeader.replacingOccurrences(of: "2147.48 MB", with: "1" + String(repeating: "0", count: 400) + " MB")
        // (a count that is not one is ignored, so the next process of that name stands; a total past a number is no figure)
        review.append(("earlier-no-trap-on-bad-numbers", EarlierBursts.parseMemoryReport(negative)?.bytes == 2331 * 16384
                       && EarlierBursts.parseMemoryReport(huge)?.bytes == nil && EarlierBursts.parseMemoryReport(huge)?.program == "Example Editor Helper (Renderer)"
                       && EarlierBursts.parseMemoryReport(noPage)?.bytes == nil && EarlierBursts.parseMemoryReport(noPage)?.program == "Example Editor Helper (Renderer)"
                       && EarlierBursts.parseDiag(flood)?.bytes == nil && EarlierBursts.parseDiag(flood)?.kind == .diskWrites,
                       "pages -1, 9e17 (past a number once times the page size), no page size, and 10^400 MB: read with no crash"))

        review += earlierFileChecks(now)
        review += earlierOwnChecks(now)
        review += earlierListChecks(now)
        return review
    }

    /// Reports in a folder: chosen by the stamp in the file name (the folder's modification dates are rewritten overnight),
    /// only the kinds read are opened, and a file or folder that cannot be read is counted, never taken for "none".
    private static func earlierFileChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("coolhead-test-earlier-\(UUID().uuidString)").path
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: dir) }
        let since = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600 - 6 * 3600)
        func name(_ program: String, _ at: Date, _ ext: String) -> String {
            program + "_" + EarlierBursts.nameStamp.string(from: at) + "_Test-Mac." + ext
        }
        func write(_ file: String, _ text: String, modified: Date? = nil) {
            fm.createFile(atPath: dir + "/" + file, contents: text.data(using: .utf8))
            if let m = modified { try? fm.setAttributes([.modificationDate: m], ofItemAtPath: dir + "/" + file) }
        }
        let after = since.addingTimeInterval(3600), before = since.addingTimeInterval(-3 * 86400)
        func report(_ header: String, ends: Date, program: String = "duetexpertd") -> String {
            // a header whose times are the stamp's, so a report is "today" by its own header as well as its name
            header.replacingOccurrences(of: "Command:          duetexpertd", with: "Command:          " + program)
                .replacingOccurrences(of: "2026-12-10 14:35:10.075 -0500", with: headerTime(ends))
                .replacingOccurrences(of: "2026-12-10 14:33:36.005 -0500", with: headerTime(ends.addingTimeInterval(-94)))
        }
        write(name("duetexpertd", after, "cpu_resource.diag"), report(cpuReportHeader, ends: after) + "\n" + String(repeating: "stack sample\n", count: 3000))
        write(name("oldprogram", before, "cpu_resource.diag"), report(cpuReportHeader, ends: before), modified: after)   // old by its name, new by its date
        write(name("Writer", after, "diag"), writesReportHeader.replacingOccurrences(of: "2026-12-10 03:23:57.254 -0500", with: headerTime(after))
            .replacingOccurrences(of: "2026-12-10 01:11:45.409 -0500", with: headerTime(after.addingTimeInterval(-7932))))
        write("JetsamEvent-" + EarlierBursts.nameStamp.string(from: after) + ".ips",
              memoryReport.replacingOccurrences(of: "2026-12-10 16:51:46.81 -0500", with: headerTime(after)))
        write(name("Crashed", after, "ips"), "{\"bug_type\":\"309\"}\n{}")                                  // an app crash: not read here
        write(name("Hung", after, "hang"), "Event: cpu usage")                                          // a kind not read at all
        write(name("garbled", after, "cpu_resource.diag"), "Event:            cpu usage\nCommand:          garbled\n")    // a kind read, unreadable
        write(name("oldgarbled", before, "cpu_resource.diag"), "Event:            cpu usage\nCommand:          oldgarbled\n")   // old by its name: never opened, so never counted
        // stamped half a day before `since` (the Mac changed time zone since it was written) but ended after it: read by its header
        write(name("travelled", since.addingTimeInterval(-12 * 3600), "cpu_resource.diag"), report(cpuReportHeader, ends: since.addingTimeInterval(600), program: "travelled"))
        write("README.diag", "no stamp in the name")
        let read = EarlierBursts.readReports(in: [dir, dir + "/missing"], since: since)
        let programs = Set(read.bursts.map(\.program))
        review.append(("earlier-files-chosen-by-name-stamp", programs == ["duetexpertd", "Example Browser Helper (Aperitif)", "Example Editor Helper (Renderer)", "travelled"]
                       && !programs.contains("oldprogram") && read.bursts.count == 4,
                       "read \(read.bursts.count): \(programs.sorted())"))
        review.append(("earlier-files-unreadable-are-counted", read.skipped == 1 && read.unreadable == [dir + "/missing"],
                       "unreadable files \(read.skipped), unreadable folders \(read.unreadable.count)"))
        // a long report is read from its header only: one with its event past the first 8 KB is counted as unreadable, not guessed at
        let later = since.addingTimeInterval(7200)
        write(name("deep", later, "cpu_resource.diag"), String(repeating: "x", count: 20_000) + "\n" + report(cpuReportHeader, ends: later, program: "deep"))
        let deep = EarlierBursts.readReports(in: [dir], since: since)
        review.append(("earlier-files-header-only", deep.skipped == 2 && !deep.bursts.contains { $0.program == "deep" }, "unreadable files now \(deep.skipped)"))
        // a report stamped after `since` whose header says it ended before is not listed
        let early = since.addingTimeInterval(-7200)
        write(name("stale", since.addingTimeInterval(1800), "cpu_resource.diag"), report(cpuReportHeader, ends: early, program: "stale"))
        review.append(("earlier-files-header-end-must-be-since", !EarlierBursts.readReports(in: [dir], since: since).bursts.contains { $0.program == "stale" }, "a report ended before since is not listed"))
        return review
    }

    private static func earlierOwnChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let top = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        let at = top.addingTimeInterval(1800)
        func key(_ n: String, _ pid: pid_t) -> ProgramSeries.Key { .init(name: n, pid: pid, start: top.addingTimeInterval(-86400)) }
        let store = ProgramSeries.Store()
        // a 20-minute burst that ended 20 minutes ago, highest reading 1.4 cores; its times are 5-minute buckets
        busy(store, key("builder", 100), from: top.addingTimeInterval(-1800), seconds: 1210, peak: 1.4)
        // a spike of 3 readings; a program busy until 30 seconds ago; a burst 8 hours ago that the 5-minute tier no longer holds
        busy(store, key("spike", 101), from: top.addingTimeInterval(-900), seconds: 30)
        busy(store, key("running", 102), from: top.addingTimeInterval(-600), seconds: 2370)
        busy(store, key("old", 103), from: top.addingTimeInterval(-8.5 * 3600), seconds: 1200)
        store.note(key("old", 103), .cpu, value: 0.9, now: top)
        // two bursts of one program 2 hours apart
        busy(store, key("twice", 104), from: top.addingTimeInterval(-3 * 3600), seconds: 900)
        busy(store, key("twice", 104), from: top.addingTimeInterval(-3600), seconds: 900)
        // one missing 5-minute bucket joins; two missing split
        let t0 = top.addingTimeInterval(-5 * 3600)
        busy(store, key("joined", 105), from: t0, seconds: 300); busy(store, key("joined", 105), from: t0.addingTimeInterval(300), seconds: 300)
        busy(store, key("split", 106), from: t0, seconds: 300); busy(store, key("split", 106), from: t0.addingTimeInterval(600), seconds: 300)
        // half-hours of 6 readings each, 13 minutes apart: no 2 minutes of busy time in either, so not a burst by pooling
        busy(store, key("pooled", 107), from: t0, seconds: 60); busy(store, key("pooled", 107), from: t0.addingTimeInterval(840), seconds: 60)
        // an hour at the edge of the 5-minute tier: busy 15 minutes early in it, one reading late in it, the 5-minute buckets
        // before that one gone by the time of the last reading
        let h0 = top.addingTimeInterval(-8 * 3600)
        busy(store, key("edge", 108), from: h0.addingTimeInterval(600), seconds: 900)
        store.note(key("edge", 108), .cpu, value: 0.9, now: h0.addingTimeInterval(3500))
        store.note(key("edge", 108), .cpu, value: 0.9, now: h0.addingTimeInterval(24000))
        let found = EarlierBursts.ownBursts(store, since: top.addingTimeInterval(-24 * 3600), now: at)
        func named(_ n: String) -> [EarlierBursts.Burst] { found.filter { $0.program == n }.sorted { $0.start < $1.start } }
        let b = named("builder").first
        review.append(("earlier-own-burst-span-and-peak", named("builder").count == 1 && b?.start == top.addingTimeInterval(-1800) && b?.end == top.addingTimeInterval(-600)
                       && b?.cores == 1.4 && b?.source == .coolHeadRecord && b?.kind == .cpu,
                       "builder \(b.map { "\(Int($0.start.timeIntervalSince(top))) to \(Int($0.end.timeIntervalSince(top))) s, peak \($0.cores ?? 0)" } ?? "none")"))
        review.append(("earlier-own-needs-readings", named("spike").isEmpty, "3 readings: \(named("spike").count) bursts"))
        review.append(("earlier-own-not-while-running", named("running").isEmpty, "busy until 30 seconds ago: \(named("running").count) bursts"))
        let old = named("old").first
        review.append(("earlier-own-hourly-when-older", named("old").count == 1 && old?.start == top.addingTimeInterval(-9 * 3600) && old?.end == top.addingTimeInterval(-8 * 3600),
                       "8.5 hours ago, to the hour: \(old.map { "\(Int($0.start.timeIntervalSince(top)) / 3600) to \(Int($0.end.timeIntervalSince(top)) / 3600) h" } ?? "none")"))
        review.append(("earlier-own-two-bursts-of-one-program", named("twice").count == 2, "\(named("twice").count) bursts"))
        review.append(("earlier-own-join-only-touching", named("joined").count == 1 && named("split").count == 2 && named("pooled").isEmpty,
                       "touching buckets: \(named("joined").count) burst; one bucket missing: \(named("split").count); 6 and 6 readings 13 minutes apart: \(named("pooled").count)"))
        let edge = named("edge").first
        review.append(("earlier-own-hour-at-the-tier-edge", named("edge").count == 1 && edge?.start == h0 && edge?.end == h0.addingTimeInterval(3600),
                       "edge hour: \(edge.map { "\(Int($0.start.timeIntervalSince(h0))) to \(Int($0.end.timeIntervalSince(h0))) s" } ?? "none")"))
        let since = EarlierBursts.ownBursts(store, since: top.addingTimeInterval(-2 * 3600), now: at)
        review.append(("earlier-own-since", since.map(\.program).sorted() == ["builder", "twice"] && since.filter { $0.program == "twice" }.count == 1,
                       "since 2 hours ago: \(since.map(\.program).sorted())"))
        // what is noted: half a core or more, never Cool Head
        review.append(("earlier-own-floor-settle-and-self", EarlierBursts.tracks(cores: 0.5, busyFor: 30, isCoolHead: false) && !EarlierBursts.tracks(cores: 0.49, busyFor: 30, isCoolHead: false)
                       && !EarlierBursts.tracks(cores: 0.9, busyFor: 29, isCoolHead: false) && !EarlierBursts.tracks(cores: 3, busyFor: 600, isCoolHead: true),
                       "0.5 for 30 s yes; 0.49, or 29 s, no; Cool Head never"))
        // the watcher notes a program's CPU only at half a core or more for 30 seconds, never Cool Head or a program it started,
        // and in a store of its own
        let w = Watcher()
        func bsd(_ pid: pid_t, _ name: String, parent: pid_t = 1) -> (pid_t) -> Proc.BSD? { { _ in Proc.BSD(pid: pid, ppid: parent, uid: 501, name: name, start: top) } }
        let since30 = top.addingTimeInterval(-30)
        w.noteBusyCPU(pid: 500, cores: 0.49, busySince: since30, me: 501, now: top, bsd: bsd(500, "builder"))
        w.noteBusyCPU(pid: 500, cores: 0.9, busySince: top.addingTimeInterval(-29), me: 501, now: top, bsd: bsd(500, "builder"))
        w.noteBusyCPU(pid: 500, cores: 0.9, busySince: nil, me: 501, now: top, bsd: bsd(500, "builder"))
        let quiet = w.cpuSeries.count
        w.noteBusyCPU(pid: 500, cores: 0.5, busySince: since30, me: 501, now: top, bsd: bsd(500, "builder"))
        w.noteBusyCPU(pid: 501, cores: 2, busySince: since30, me: 501, now: top, bsd: bsd(501, "coolhead"))
        w.noteBusyCPU(pid: 502, cores: 2, busySince: since30, me: 501, now: top, bsd: bsd(502, "codesign", parent: 501))
        w.noteBusyCPU(pid: 503, cores: 2, busySince: since30, me: 501, now: top, bsd: { _ in nil })      // a program that has gone
        review.append(("earlier-watcher-notes-busy-programs", quiet == 0 && w.cpuSeries.keys(.cpu).map(\.key.name) == ["builder"] && w.programSeries.count == 0,
                       "below half a core, or busy under 30 seconds: \(quiet) series; then \(w.cpuSeries.keys(.cpu).map(\.key.name)) (not Cool Head, not its children, not one that cannot be read); the memory record untouched"))
        // a flood of programs that were busy once fills the CPU store, never the memory record
        let steady = ProgramSeries.Key(name: "steady", pid: 200, start: top)
        for i in 0..<30 { w.programSeries.note(steady, .memory, value: 1e9, now: top.addingTimeInterval(Double(i - 30) * 10)) }
        for i in 0..<(ProgramSeries.capacity + 10) {
            w.noteBusyCPU(pid: pid_t(1000 + i), cores: 0.9, busySince: since30, me: 501, now: top.addingTimeInterval(Double(i) + 1), bsd: bsd(pid_t(1000 + i), "flash\(i)"))
        }
        review.append(("earlier-cpu-does-not-crowd-out-memory", w.cpuSeries.count == ProgramSeries.capacity && w.programSeries.count == 1 && !w.programSeries.points(steady, .memory).isEmpty,
                       "CPU store \(w.cpuSeries.count) of \(ProgramSeries.capacity) series; the memory record still holds \(w.programSeries.count)"))
        return review
    }

    private static func earlierListChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let top = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        let at = top.addingTimeInterval(1800)
        func key(_ n: String, _ pid: pid_t) -> ProgramSeries.Key { .init(name: n, pid: pid, start: top.addingTimeInterval(-86400)) }
        let store = ProgramSeries.Store()
        busy(store, key("duetexpertd", 1), from: top.addingTimeInterval(-3600), seconds: 600)       // macOS wrote a report of it
        busy(store, key("duetexpertd", 2), from: top.addingTimeInterval(-3 * 3600), seconds: 600)    // the same program, hours apart: kept
        busy(store, key("nehelper", 3), from: top.addingTimeInterval(-1800), seconds: 900)           // no report: kept
        let report = EarlierBursts.Burst(kind: .cpu, source: .macOSReport, program: "duetexpertd", start: top.addingTimeInterval(-3500),
                                         end: top.addingTimeInterval(-3400), cores: 0.96)
        let disk = EarlierBursts.Burst(kind: .diskWrites, source: .macOSReport, program: "nehelper", start: top.addingTimeInterval(-1700),
                                       end: top.addingTimeInterval(-1000), bytes: 2_000_000_000)
        // a CPU report of another program in the same minutes does not cover Cool Head's record of this one
        let other = EarlierBursts.Burst(kind: .cpu, source: .macOSReport, program: "indexer", start: top.addingTimeInterval(-1700),
                                        end: top.addingTimeInterval(-1000), cores: 0.8)
        var asked: [Date] = []
        let reads: (Date) -> EarlierBursts.Read = { s in asked.append(s); return .init(bursts: [report, disk, other], unreadable: ["/x"], skipped: 2) }
        // from a day before, so the checks hold at any hour; the start of today is checked on its own below
        let list = EarlierBursts.today(pro: true, store: store, now: at, since: top.addingTimeInterval(-24 * 3600), read: reads)
        asked = []
        _ = EarlierBursts.today(pro: true, store: store, now: at, read: reads)
        let own = list?.bursts.filter { $0.source == .coolHeadRecord }.map(\.program).sorted() ?? []
        review.append(("earlier-own-left-out-when-macos-has-it", own == ["duetexpertd", "nehelper"] && list?.bursts.filter { $0.source == .coolHeadRecord && $0.program == "duetexpertd" }.first?.start == top.addingTimeInterval(-3 * 3600),
                       "Cool Head's own kept: \(own); the one macOS wrote a report of is left out"))
        // one program's many processes busy together (a browser's helpers) are one line, with the highest reading
        let many = ProgramSeries.Store()
        busy(many, key("helper", 20), from: top.addingTimeInterval(-1800), seconds: 600, peak: 1.2); busy(many, key("helper", 21), from: top.addingTimeInterval(-1700), seconds: 600, peak: 2.5)
        busy(many, key("helper", 22), from: top.addingTimeInterval(-7200), seconds: 600)
        let lines = EarlierBursts.today(pro: true, store: many, now: at, since: top.addingTimeInterval(-24 * 3600)) { _ in .init() }?.bursts.sorted { $0.start < $1.start } ?? []
        review.append(("earlier-same-program-is-one-line", lines.count == 2 && lines[1].cores == 2.5 && lines[1].start == top.addingTimeInterval(-1800) && lines[1].end >= top.addingTimeInterval(-1200),
                       "three helpers, two at once and one hours earlier: \(lines.count) lines, \(lines.last?.cores ?? 0) cores"))
        // a disk-writes report is not a CPU burst: it does not cover Cool Head's own record of the same program
        review.append(("earlier-only-a-cpu-report-covers-cpu", own.contains("nehelper") && list?.bursts.contains(disk) == true, "a disk-writes report beside a CPU burst of the same program: both listed"))
        review.append(("earlier-newest-first", list?.bursts.map(\.end) == list?.bursts.map(\.end).sorted(by: >) && list?.bursts.count == 5, "\(list?.bursts.count ?? 0) lines, newest first"))
        review.append(("earlier-says-what-it-could-not-read", list?.unreadable == ["/x"] && list?.skipped == 2, "unreadable folders and files carried to the list"))
        review.append(("earlier-from-the-start-of-today", asked == [Calendar.current.startOfDay(for: at)], "reports asked since \(asked.first.map { "\($0.timeIntervalSince(Calendar.current.startOfDay(for: at))) s after midnight" } ?? "none")"))
        // the gate: not Pro, nothing is read and nothing is returned; the one set decides, so emptying it opens the list
        var readFree = 0
        let free = EarlierBursts.today(pro: false, store: store, now: at) { _ in readFree += 1; return .init() }
        review.append(("earlier-pro-only", free == nil && readFree == 0 && SlowdownSources.proOnly.contains(.earlierBursts)
                       && !SlowdownSources.available(.earlierBursts, pro: false) && SlowdownSources.available(.earlierBursts, pro: true)
                       && SlowdownSources.available(.earlierBursts, pro: false, proOnly: []),
                       "not Pro: \(free == nil ? "no list" : "a list"), reports read \(readFree) times"))
        return review
    }
}
