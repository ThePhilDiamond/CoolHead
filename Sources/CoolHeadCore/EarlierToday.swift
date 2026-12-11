import Foundation

/// The "Earlier today" section on the This Mac page: what it shows and every word of it, chosen here so the panel and the
/// selftest read the same sentences (the list itself is EarlierBursts). Every sentence says only what its source says: a
/// report macOS wrote, or Cool Head's own readings; none gives a cause, except macOS's own "on behalf of", and none says the
/// Mac ran out of memory, which no report says.
///
/// Who sees what, in one place (`section`): a Pro copy sees the list; a copy that is not Pro sees nothing, or the one line
/// `freeLine` when `showsFreeLine` is on. It is off until Phil decides to show it (11 December 2026), like the stranded
/// program list's Pro row: turning it on is the one change in this file, and `section` takes it as a parameter so a check
/// covers both states.
public enum EarlierToday {
    /// Whether a copy that is not Pro sees `freeLine`. Off: the approved design had a Get Pro button, and there is no Pro page
    /// for it to open yet.
    public static let showsFreeLine = false
    public static let freeLine = "Earlier today (Pro): see which programs were busy earlier today, from macOS's own reports and Cool Head's own readings."

    /// The newest this many are listed; the section says how many there are in all.
    public static let shown = 6

    /// One burst: the program's name (shown bold), what it did, and where the fact came from.
    public struct Row: Equatable, Sendable {
        public let program: String
        public let words: String
        public let source: String
    }

    public struct Page: Equatable, Sendable {
        public let rows: [Row]
        /// "Nothing recorded so far today." when there are no rows.
        public let empty: String?
        /// "Showing the newest 6 of 14." when some are left out.
        public let more: String?
        /// The partial-history line, or what cannot be read.
        public let footer: String
    }

    public enum Section: Equatable, Sendable {
        case hidden
        case freeLine(String)
        /// Pro, before the reports are read.
        case reading
        case page(Page)
    }

    /// What the section shows. `list` is nil until read (and always for a copy that is not Pro, which reads nothing).
    public static func section(pro: Bool, list: EarlierBursts.List?, now: Date = Date(), showFreeLine: Bool = EarlierToday.showsFreeLine) -> Section {
        guard pro else { return showFreeLine ? .freeLine(freeLine) : .hidden }
        guard let list else { return .reading }
        return .page(page(list, now: now))
    }

    public static func page(_ list: EarlierBursts.List, now: Date) -> Page {
        let blind = !list.unreadable.isEmpty
        let rows = list.bursts.prefix(shown).map { row($0, now: now, readable: !blind && list.skipped == 0) }
        let footer: String
        if blind {
            footer = "Cool Head cannot read macOS's reports on this account, so this is only what Cool Head recorded itself."
        } else if list.bursts.isEmpty {
            footer = "macOS writes a report only when a program passes its own limits, and Cool Head records only while it is running, so a busy program can be missing."
        } else {
            footer = "macOS writes a report only when a program passes its own limits, and Cool Head records only while it is running, so this list may be missing some."
        }
        return Page(rows: rows, empty: list.bursts.isEmpty ? "Nothing recorded so far today." : nil,
                    more: list.bursts.count > rows.count ? "Showing the newest \(rows.count) of \(list.bursts.count)." : nil, footer: footer)
    }

    /// One burst as a line. `readable`: macOS's reports could be read, so "macOS wrote no CPU report of it" is something
    /// that was looked for; when they could not be read, it is not said.
    public static func row(_ b: EarlierBursts.Burst, now: Date, readable: Bool = true) -> Row {
        let own = b.source == .coolHeadRecord
        let source = own ? "Cool Head's own readings." + (readable ? " macOS wrote no CPU report of it." : "") : "macOS recorded it."
        let words: String
        switch b.kind {
        case .cpu:
            let pct = b.cores.flatMap { $0.isFinite && $0 < 1_000_000 ? Int(($0 * 100).rounded()) : nil }
            if own {
                words = (pct.map { "used up to \($0)% of one core, " } ?? "was busy, ") + span(b.start, b.end, now: now, about: true) + "."
            } else {
                words = (pct.map { "used \($0)% of one core, " } ?? "was reported for CPU use, ") + span(b.start, b.end, now: now, about: false) + "."
            }
        case .diskWrites:
            let what = b.bytes.map { "wrote \(size($0)) to the disk, " } ?? "was reported for disk writes, "
            words = what + span(b.start, b.end, now: now, about: false) + (b.onBehalfOf.map { ", on behalf of \($0)" } ?? "") + "."
        case .memoryReport:
            var w = "was the largest program when macOS wrote a memory report " + at(b.start, now: now) + (b.bytes.map { ", at \(size($0))" } ?? "") + "."
            if !b.ended.isEmpty { w += " " + ended(b.ended) }
            words = w
        }
        return Row(program: b.program, words: words, source: source)
    }

    /// "macOS ended gamepolicyd (per-process-limit)." The reason is macOS's own word for it; nothing glosses it, since no Apple
    /// page for it has been found.
    static func ended(_ list: [EarlierBursts.Ended]) -> String {
        let reasons = Set(list.map(\.reason))
        if reasons.count == 1, let reason = reasons.first {
            return "macOS ended \(join(list.map(\.name))) (\(reason))."
        }
        return "macOS ended " + join(list.map { "\($0.name) (\($0.reason))" }) + "."
    }

    static func join(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return items[0] + " and " + items[1]
        default: return items.dropLast().joined(separator: ", ") + ", and " + items[items.count - 1]
        }
    }

    // MARK: - times and sizes

    /// "2:33pm": no leading zero, lowercase, no space.
    static func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        let h = c.hour ?? 0, m = c.minute ?? 0
        return String(format: "%d:%02d%@", h % 12 == 0 ? 12 : h % 12, m, h < 12 ? "am" : "pm")
    }

    /// "today", "yesterday", or "Dec 9".
    static func day(_ d: Date, now: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(d, inSameDayAs: now) { return "today" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(d, inSameDayAs: y) { return "yesterday" }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMM d"
        return f.string(from: d)
    }

    /// The day first when it is not today: "yesterday from 11:03pm to 11:27pm"; across days, both: "from 6:42pm yesterday to
    /// 11:03am today". `about`: Cool Head's own readings are to about five minutes.
    static func span(_ a: Date, _ b: Date, now: Date, about: Bool) -> String {
        let from = about ? "from about " : "from "
        if Calendar.current.isDate(a, inSameDayAs: b) {
            let d = day(a, now: now)
            return (d == "today" ? "" : d + " ") + from + clock(a) + " to " + clock(b)
        }
        return from + clock(a) + " " + day(a, now: now) + " to " + clock(b) + " " + day(b, now: now)
    }

    /// "at 4:51pm", or "yesterday at 4:51pm".
    static func at(_ d: Date, now: Date) -> String {
        let day = day(d, now: now)
        return (day == "today" ? "" : day + " ") + "at " + clock(d)
    }

    /// Decimal, as macOS writes sizes: "8.6 GB", "272 MB".
    static func size(_ bytes: UInt64) -> String {
        bytes >= 999_500_000 ? MemoryAdvice.diskGB(bytes) : String(format: "%d MB", Int((Double(bytes) / 1_000_000).rounded()))
    }

    /// Made-up bursts of the four kinds, for screenshots (never this Mac's own).
    public static func sample(now: Date = Date()) -> EarlierBursts.List {
        func ago(_ s: TimeInterval) -> Date { now.addingTimeInterval(-s) }
        return EarlierBursts.List(bursts: [
            .init(kind: .cpu, source: .coolHeadRecord, program: "nehelper", start: ago(3 * 3600 + 300), end: ago(2 * 3600), cores: 0.91),
            .init(kind: .memoryReport, source: .macOSReport, program: "Example Editor Helper (Renderer)", start: ago(3 * 3600 + 900),
                  end: ago(3 * 3600 + 900), bytes: 3_100_000_000, ended: [.init(name: "gamepolicyd", reason: "per-process-limit")]),
            .init(kind: .cpu, source: .macOSReport, program: "duetexpertd", start: ago(5 * 3600), end: ago(5 * 3600 - 120), cores: 0.96),
            .init(kind: .diskWrites, source: .macOSReport, program: "mediaanalysisd", start: ago(18 * 3600), end: ago(9 * 3600),
                  bytes: 8_589_940_000, onBehalfOf: "spotlightknowledged.updater"),
        ], unreadable: [], skipped: 0)
    }
}
