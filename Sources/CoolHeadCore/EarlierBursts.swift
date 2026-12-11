import Foundation

/// What was busy earlier today and is not now (research of 10 December 2026, row 3, notes in the owner's side-session
/// folder, slowdown-sources.md). Two sources, kept apart so a line can say where it came from:
///
/// - **macOS's own reports** in /Library/Logs/DiagnosticReports: "Event: cpu usage" and "Event: disk writes" (`.diag`),
///   and `JetsamEvent-*.ips` (a memory report). macOS writes one only past its own limits (50% of a core over 180 seconds,
///   for one), so the list is a partial history: a program that was busy and under the limits has no report.
/// - **Cool Head's own record** (ProgramSeries, metric `.cpu`): each program noted while it used at least half a core, so
///   a burst that macOS wrote nothing about is still here, while Cool Head was running. The record's smallest bucket is 5
///   minutes, so a burst's times are to about 5 minutes (about an hour for one older than 6 hours), and its figure is the
///   highest reading (smoothed over two ticks), not an average.
///
/// The list is Pro (`SlowdownSources.Part.earlierBursts`); nothing here is read when it is not. Reports are read-only and
/// never leave the Mac; each is read for the program, the times, and the figures, and nothing is kept.
public enum EarlierBursts {
    public enum Kind: Equatable, Sendable { case cpu, diskWrites, memoryReport }
    public enum Source: Equatable, Sendable { case macOSReport, coolHeadRecord }

    /// A program macOS ended in a memory report, and the reason it gave ("per-process-limit"), as macOS spelled it.
    public struct Ended: Equatable, Sendable {
        public let name: String
        public let reason: String
        public init(name: String, reason: String) { self.name = name; self.reason = reason }
    }

    public struct Burst: Equatable, Sendable {
        public var kind: Kind
        public var source: Source
        /// The program as the report or the record names it: for a memory report, the largest program in it.
        public var program: String
        public var start: Date
        public var end: Date
        /// `.cpu`: the average over the span in a report (0.96 is 96% of one core), the highest (smoothed) reading in Cool Head's record.
        public var cores: Double?
        /// `.diskWrites`: the bytes written. `.memoryReport`: the largest program's memory (resident pages).
        public var bytes: UInt64?
        /// A report's "On Behalf Of": the first program it names, when it names one.
        public var onBehalfOf: String?
        /// `.memoryReport`: the programs macOS ended in it.
        public var ended: [Ended]
        public init(kind: Kind, source: Source, program: String, start: Date, end: Date, cores: Double? = nil, bytes: UInt64? = nil,
                    onBehalfOf: String? = nil, ended: [Ended] = []) {
            self.kind = kind; self.source = source; self.program = program; self.start = start; self.end = end
            self.cores = cores; self.bytes = bytes; self.onBehalfOf = onBehalfOf; self.ended = ended
        }
    }

    // MARK: - macOS's reports

    /// How much of a `.diag` report is read: its header, which holds everything used here. The rest is stack samples.
    static let headerBytes = 8 * 1024
    /// A memory report is one JSON document whose process list is what is read; a larger file is not read.
    static let largestMemoryReport = 4 * 1024 * 1024

    static let headerTime: [DateFormatter] = ["yyyy-MM-dd HH:mm:ss.SSS Z", "yyyy-MM-dd HH:mm:ss.SS Z", "yyyy-MM-dd HH:mm:ss Z"].map { f in
        let d = DateFormatter(); d.locale = Locale(identifier: "en_US_POSIX"); d.dateFormat = f; return d
    }

    static func time(_ s: String) -> Date? { headerTime.lazy.compactMap { $0.date(from: s) }.first }

    /// The first value of a "Key:   value" line in a `.diag` header.
    static func field(_ key: String, in lines: [Substring]) -> String? {
        let prefix = key + ":"
        guard let l = lines.first(where: { $0.hasPrefix(prefix) }) else { return nil }
        let v = l.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? nil : v
    }

    /// "22 samples spotlightknowledged.updater [8768] (...), 38 samples UNKNOWN [2975]": a name counts only after
    /// "N samples" and before " [" and a process number; it may hold spaces ("Brave Browser").
    static let behalf = try! NSRegularExpression(pattern: #"\d+ samples (.+?) \[\d"#)

    static func firstNamed(_ s: String) -> String? {
        // the bracketed "(N samples originated by ...)" parts say where a sample began, not who it was for
        let plain = s.replacingOccurrences(of: #"\(\d+ samples originated by [^)]*\)"#, with: "", options: .regularExpression)
        for m in behalf.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            if let r = Range(m.range(at: 1), in: plain), plain[r] != "UNKNOWN" { return String(plain[r]) }
        }
        return nil
    }

    static func number(_ pattern: String, in s: String) -> Double? {
        guard let re = try? NSRegularExpression(pattern: pattern), let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let r = Range(m.range(at: 1), in: s) else { return nil }
        return Double(s[r])
    }

    static func zip2<A, B>(_ a: A?, _ b: B?) -> (A, B)? { if let a, let b { return (a, b) }; return nil }

    /// A `.diag` report's "Event:" (nil when its header has none).
    static func event(_ text: String) -> String? {
        field("Event", in: text.split(separator: "\n", maxSplits: 80, omittingEmptySubsequences: false).prefix(80).map { Substring($0) })
    }

    /// A `.diag` report's header: "Event: cpu usage" or "Event: disk writes", of the program named by "Command:", from
    /// "Date/Time:" to "End time:". Any other event (wakeups, and so on) reads nil, as does a header missing any of these.
    public static func parseDiag(_ text: String) -> Burst? {
        let lines = text.split(separator: "\n", maxSplits: 80, omittingEmptySubsequences: false).prefix(80).map { Substring($0) }
        guard let event = field("Event", in: lines), let command = field("Command", in: lines),
              let start = field("Date/Time", in: lines).flatMap(time) else { return nil }
        let end = field("End time", in: lines).flatMap(time) ?? start
        guard end >= start else { return nil }
        let behalf = field("On Behalf Of", in: lines).flatMap(firstNamed)
        switch event {
        case "cpu usage":
            // "90 seconds cpu time over 94 seconds (96% cpu average), exceeding limit of 50% cpu over 180 seconds"
            let average = field("CPU", in: lines).flatMap { number(#"\((\d+(?:\.\d+)?)% cpu average\)"#, in: $0) }
            return Burst(kind: .cpu, source: .macOSReport, program: command, start: start, end: end, cores: average.map { $0 / 100 }, onBehalfOf: behalf)
        case "disk writes":
            // "2147.48 MB of file backed memory dirtied over 7932 seconds"; macOS's MB are millions of bytes (2147.48 MB is 2^31)
            let mb = field("Writes", in: lines).flatMap { number(#"^(\d+(?:\.\d+)?) MB"#, in: $0) }
            return Burst(kind: .diskWrites, source: .macOSReport, program: command, start: start, end: end,
                         bytes: mb.flatMap { UInt64(exactly: ($0 * 1_000_000).rounded()) }, onBehalfOf: behalf)
        default:
            return nil
        }
    }

    /// A memory report (`JetsamEvent-*.ips`, bug type 298): a JSON header line, then a JSON document naming the largest
    /// program (`largestProcess`) and listing every process, with a `reason` on each one macOS ended. The largest
    /// program's memory is its largest process of that name (resident pages times the page size). It says what macOS
    /// wrote and when, never that the Mac "ran out": the reasons are as macOS spelled them.
    public static func parseMemoryReport(_ text: String) -> Burst? {
        guard let nl = text.firstIndex(of: "\n"),
              let head = try? JSONSerialization.jsonObject(with: Data(text[..<nl].utf8)) as? [String: Any],
              (head["bug_type"] as? String) == "298",
              let body = try? JSONSerialization.jsonObject(with: Data(text[text.index(after: nl)...].utf8)) as? [String: Any],
              let largest = body["largestProcess"] as? String, !largest.isEmpty,
              let when = ((body["date"] as? String) ?? (head["timestamp"] as? String)).flatMap(time) else { return nil }
        // pages and the page size as macOS wrote them; a missing or impossible one gives no figure, never a guessed one
        func count(_ v: Any?) -> UInt64? { (v as? NSNumber).flatMap { $0.int64Value > 0 && $0.doubleValue < 1e18 ? UInt64(exactly: $0.int64Value) : nil } }
        let page = count((body["memoryStatus"] as? [String: Any])?["pageSize"])
        let processes = (body["processes"] as? [[String: Any]]) ?? []
        let pages = processes.filter { ($0["name"] as? String) == largest }.compactMap { count($0["rpages"]) }.max()
        let size = zip2(pages, page).flatMap { p, g -> UInt64? in let m = p.multipliedReportingOverflow(by: g); return m.overflow ? nil : m.partialValue }
        let ended = processes.compactMap { p -> Ended? in
            guard let r = p["reason"] as? String, !r.isEmpty, let n = p["name"] as? String else { return nil }
            return Ended(name: n, reason: r)
        }
        return Burst(kind: .memoryReport, source: .macOSReport, program: largest, start: when, end: when,
                     bytes: size, ended: ended)
    }

    /// The end time a report's file name carries, "_2026-12-10-143511_" (local time). The folder's modification dates are
    /// rewritten overnight, so they say nothing about when a report was written.
    static let nameStamp: DateFormatter = {
        let d = DateFormatter(); d.locale = Locale(identifier: "en_US_POSIX"); d.dateFormat = "yyyy-MM-dd-HHmmss"; return d
    }()
    static let nameStampPattern = try! NSRegularExpression(pattern: #"\d{4}-\d{2}-\d{2}-\d{6}"#)

    static func stamp(of name: String) -> Date? {
        guard let m = nameStampPattern.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)),
              let r = Range(m.range, in: name) else { return nil }
        return nameStamp.date(from: String(name[r]))
    }

    public struct Read: Equatable, Sendable {
        public var bursts: [Burst] = []
        /// Folders that could not be listed: "no reports" is not known for these.
        public var unreadable: [String] = []
        /// Reports of the types read that could not be opened or understood.
        public var skipped = 0
        public init(bursts: [Burst] = [], unreadable: [String] = [], skipped: Int = 0) { self.bursts = bursts; self.unreadable = unreadable; self.skipped = skipped }
    }

    /// The folder macOS writes system reports to. The person's own ~/Library/Logs/DiagnosticReports holds app crashes and
    /// hangs, which this does not read.
    public static let folder = "/Library/Logs/DiagnosticReports"
    /// A file name's stamp is in the time zone the Mac was in when macOS wrote it, read here in the one it is in now: a
    /// day either way is allowed before a file is opened, and its header's own time decides.
    static let stampSlack: TimeInterval = 86400

    /// Reports that ended at or after `since`, from the folders given, read as the person's own account reads them (no
    /// special access: a folder it cannot list is named in `unreadable`). Only the report types above are opened, and only
    /// those whose file name stamp is within a day of `since` or later.
    public static func readReports(in folders: [String] = [folder], since: Date, fileManager fm: FileManager = .default) -> Read {
        var out = Read()
        for dir in folders {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { out.unreadable.append(dir); continue }
            for name in names.sorted() {
                let memory = name.hasPrefix("JetsamEvent-") && name.hasSuffix(".ips")
                guard memory || name.hasSuffix(".diag"), let stamped = stamp(of: name), stamped >= since.addingTimeInterval(-stampSlack) else { continue }
                guard let h = FileHandle(forReadingAtPath: dir + "/" + name) else { out.skipped += 1; continue }
                defer { try? h.close() }
                let limit = memory ? largestMemoryReport : headerBytes
                // one byte past the limit says a memory report is too large; a header cut mid-character reads with that character replaced
                guard let data = (try? h.read(upToCount: limit + 1)) ?? nil, !data.isEmpty, !(memory && data.count > limit) else { out.skipped += 1; continue }
                let text = String(decoding: data.prefix(limit), as: UTF8.self)
                if let b = memory ? parseMemoryReport(text) : parseDiag(text) {
                    if b.end >= since { out.bursts.append(b) }
                } else if memory || event(text).map({ $0 == "cpu usage" || $0 == "disk writes" }) ?? true {
                    out.skipped += 1       // one of the kinds read (or none can be told), but not readable: counted, not guessed at
                }
            }
        }
        return out
    }

    // MARK: - Cool Head's own record

    /// Cool Head notes a program's CPU only while it uses at least this much of one core: macOS's own limit for a CPU
    /// report is the same figure (50% of a core over 180 seconds), and the watcher's "busy" starts here too. So the
    /// record holds busy readings only, and a program that goes quiet stops being noted.
    public static let cpuFloor = 0.5
    /// A burst needs this many readings (one every 10 seconds: about 2 minutes), so one spike is not a burst.
    public static let minimumReadings = 12
    /// Busy stretches of one program join only when their buckets touch: a bucket with no busy reading is a quiet stretch
    /// of 5 minutes or more, and readings are never pooled across it.
    public static let joinGap: TimeInterval = 0

    /// A program is noted only once it has been busy this long: a build's many short-lived programs would otherwise fill the
    /// record (64 series) and push out the longer ones.
    public static let settle: TimeInterval = 30

    /// Whether a program's reading is noted: using at least `cpuFloor` of one core, busy for `settle`, and neither Cool Head
    /// nor a program it started (its own `ps` and `codesign`).
    public static func tracks(cores: Double, busyFor: TimeInterval, isCoolHead: Bool) -> Bool { !isCoolHead && cores >= cpuFloor && busyFor >= settle }

    struct Span { var start: Date, end: Date, readings: Int, peak: Double }

    /// The busy stretches in one series, oldest first. Each hour's bucket gives way to the 5-minute buckets inside it where
    /// there are any (the fine tier keeps 6 hours); stretches that touch or are one bucket apart are joined. A stretch ends
    /// at its last bucket's end, never later than the series was last noted. The times are as near as the buckets: 5
    /// minutes, or an hour for what is older than 6 hours.
    static func spans(_ store: ProgramSeries.Store, _ key: ProgramSeries.Key, lastSeen: Date) -> [Span] {
        let fine = store.points(key, .cpu, .fine), coarse = store.points(key, .cpu, .coarse)
        var pieces: [Span] = []
        for c in coarse {
            let end = c.at.addingTimeInterval(ProgramSeries.coarseWidth)
            let inside = fine.filter { $0.at >= c.at && $0.at < end }
            let have = inside.reduce(0) { $0 + $1.count }
            if inside.isEmpty { pieces.append(Span(start: c.at, end: min(end, lastSeen), readings: c.count, peak: c.peak)) }
            else {
                // the 5-minute buckets older than 6 hours are gone: what the hour holds beyond them is kept as one piece before them
                if have < c.count, let first = inside.first { pieces.append(Span(start: c.at, end: first.at, readings: c.count - have, peak: c.peak)) }
                for f in inside { pieces.append(Span(start: f.at, end: min(f.at.addingTimeInterval(ProgramSeries.fineWidth), lastSeen), readings: f.count, peak: f.peak)) }
            }
        }
        var out: [Span] = []
        for p in pieces.sorted(by: { $0.start < $1.start }) {
            if var last = out.last, p.start.timeIntervalSince(last.end) <= joinGap {
                last.end = max(last.end, p.end); last.readings += p.readings; last.peak = max(last.peak, p.peak)
                out[out.count - 1] = last
            } else { out.append(p) }
        }
        return out
    }

    /// Bursts in Cool Head's record that ended at least a minute ago and not before `since`, with at least
    /// `minimumReadings` readings. A program busy now is not here (its card is the busy card).
    public static func ownBursts(_ store: ProgramSeries.Store, since: Date, now: Date) -> [Burst] {
        var out: [Burst] = []
        for (key, seen) in store.keys(.cpu) {
            for s in spans(store, key, lastSeen: seen)
            where s.readings >= minimumReadings && s.end >= since && now.timeIntervalSince(s.end) > ProgramSeries.endedAfter {
                out.append(Burst(kind: .cpu, source: .coolHeadRecord, program: key.name, start: s.start, end: s.end, cores: s.peak))
            }
        }
        return out
    }

    // MARK: - The list

    static func same(_ a: String, _ b: String) -> Bool {
        let x = a.lowercased(), y = b.lowercased()
        return x == y || (min(x.count, y.count) >= 15 && (x.hasPrefix(y) || y.hasPrefix(x)))
    }

    /// Cool Head's own burst of a program that a macOS CPU report already covers (the report's span, five minutes either
    /// side) is left out: the report is macOS's own and says the same with its own figures.
    static func covered(_ own: Burst, by reports: [Burst]) -> Bool {
        reports.contains { r in
            r.kind == .cpu && same(r.program, own.program)
                && r.start.addingTimeInterval(-ProgramSeries.fineWidth) <= own.end && own.start <= r.end.addingTimeInterval(ProgramSeries.fineWidth)
        }
    }

    /// Cool Head's bursts of one program name that overlap or touch are one (a browser's ten helpers busy together are one
    /// line, not ten): the earliest start, the latest end, the highest reading.
    static func merged(_ bursts: [Burst]) -> [Burst] {
        var out: [Burst] = []
        for b in bursts.sorted(by: { $0.start < $1.start }) {
            if let i = out.firstIndex(where: { $0.program == b.program && b.start <= $0.end }) {
                out[i].end = max(out[i].end, b.end); out[i].cores = max(out[i].cores ?? 0, b.cores ?? 0)
            } else { out.append(b) }
        }
        return out
    }

    public struct List: Equatable, Sendable {
        /// Newest first.
        public var bursts: [Burst]
        public var unreadable: [String]
        public var skipped: Int
    }

    /// The "Earlier today" list, or nil when this copy is not Pro (`SlowdownSources` decides; nothing is read then).
    /// `read` and `since` are for the checks.
    public static func today(pro: Bool, store: ProgramSeries.Store, now: Date, since: Date? = nil,
                             read: (Date) -> Read = { readReports(since: $0) }) -> List? {
        guard SlowdownSources.available(.earlierBursts, pro: pro) else { return nil }
        let from = since ?? Calendar.current.startOfDay(for: now)
        let reports = read(from)
        let own = merged(ownBursts(store, since: from, now: now)).filter { !covered($0, by: reports.bursts) }
        return List(bursts: (reports.bursts + own).sorted { $0.end > $1.end }, unreadable: reports.unreadable, skipped: reports.skipped)
    }
}
