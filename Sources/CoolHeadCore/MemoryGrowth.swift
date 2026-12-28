import Foundation

/// A program whose memory has kept rising for hours, read from ProgramSeries (research of 10 December 2026, notes in the
/// owner's side-session folder, memory-growth-flag.md). It widens what Leaks does: any program, not only an app; days
/// of readings, not 6 hours; and a rise that dips on the way still counts. It says only that memory rose, never why:
/// a leak, a conversation or document growing, and a long job all look the same from outside.
///
/// The thresholds are Cool Head's own, from one real case (Claude's main renderer, 1.88 GB on 8 December and 2.89 GB on
/// 10 December 2026, by macOS's own jetsam reports), not from a source: a program of 500 MB or more; at least 6 hours of
/// hourly readings with no gap over 2 hours (a sleep ends the stretch); the middle reading of the last quarter at least
/// 500 MB and 1.3 times above the middle reading of the first; and the hourly readings, in six equal parts, rising in at
/// least 3 of the 5 steps and in the last. It is shown on a busy-program card (see `Said`), never as a verdict, never as
/// the word leak: Cool Head can say memory grew, from where it read it, and not why.
public enum MemoryGrowth {
    public struct Growth: Equatable {
        public let from: UInt64
        public let to: UInt64
        public let since: Date
        public init(from: UInt64, to: UInt64, since: Date) { self.from = from; self.to = to; self.since = since }
    }

    /// What a card says of a growth: one sentence on the open card, and a shorter line on the closed one. Both give the
    /// figures and the time, from the record, and what it means for the person; neither says why it grew.
    public struct Said: Equatable {
        public let growth: Growth
        public let span: TimeInterval
        public let face: String
        public let closed: String
    }

    /// "19 hours", or "2 days" from 48 hours (hours alone stop being a figure a person counts).
    static func spanWords(_ s: TimeInterval) -> String {
        let hours = max(1, Int((s / 3600).rounded()))
        return hours >= 48 ? "\(Int((s / 86_400).rounded())) days" : hours == 1 ? "1 hour" : "\(hours) hours"
    }

    /// `of`: the program's name, when the card is not already about it (the memory card names the biggest user in its
    /// headline, and a smaller program that grew is named in the line, as "Claude's memory grew ...").
    /// "Claude's", and "Notes'" for a name that ends in s.
    static func possessive(_ name: String) -> String { name.hasSuffix("s") || name.hasSuffix("S") ? name + "'" : name + "'s" }

    public static func describeGrowth(_ g: Growth, now: Date, of name: String? = nil) -> Said {
        let span = max(0, now.timeIntervalSince(g.since))
        let closed = "\(name.map(possessive) ?? "Its") memory grew from \(Fmt.bytes(g.from)) to \(Fmt.bytes(g.to)) in the last \(spanWords(span))."
        return Said(growth: g, span: span, face: String(closed.dropLast()) + ", so less is left for other programs.", closed: closed)
    }

    /// A program is noted only from this size up, so the record holds programs that matter, not every process.
    public static let floor: UInt64 = 500_000_000
    public static let minimumSpan: TimeInterval = 6 * 3600
    public static let largestGap: TimeInterval = 2 * 3600
    public static let minimumRise: Double = 500_000_000
    public static let minimumRatio = 1.3
    public static let parts = 6
    /// An hour counts only with this many readings in it (12 are expected at one every 5 minutes): the hour still open is
    /// a few readings, and one of them must not stand for an hour.
    public static let minimumReadings = 6
    public static let risingSteps = 3

    /// Whether a program of this kind is noted: not a browser (Chrome and the others grow with their tabs, and have
    /// their own cards) and not macOS's own (it grows with use, and is Apple's to manage).
    public static func tracks(_ kind: MemGroup.Kind, bytes: UInt64) -> Bool {
        bytes >= floor && (kind == .app || kind == .job || kind == .other)
    }

    /// Growth in these hourly points (oldest first), or nil. Only the stretch since the last gap over `largestGap` counts.
    public static func judge(_ all: [ProgramSeries.Point]) -> Growth? {
        let points = all.filter { $0.count >= minimumReadings }
        var run = points.suffix(1).map { $0 }
        for p in points.dropLast().reversed() {
            guard let first = run.first, first.at.timeIntervalSince(p.at) <= largestGap else { break }
            run.insert(p, at: 0)
        }
        guard let first = run.first, let last = run.last, run.count >= parts,
              last.at.timeIntervalSince(first.at) >= minimumSpan else { return nil }
        let n = run.count, quarter = max(2, n / 4)
        let early = median(run.prefix(quarter).map(\.mean)), late = median(run.suffix(quarter).map(\.mean))
        guard late >= early + minimumRise, late >= early * minimumRatio else { return nil }
        let means = (0..<parts).map { i -> Double in
            let slice = run[(i * n / parts)..<((i + 1) * n / parts)]
            return slice.map(\.mean).reduce(0, +) / Double(slice.count)
        }
        let steps = zip(means, means.dropFirst()).map { $1 > $0 }
        guard steps.filter({ $0 }).count >= risingSteps, steps.last == true else { return nil }
        return Growth(from: UInt64(early), to: UInt64(late), since: first.at)
    }

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// The growth of the program with this process number and start time, from `growing`, or nil: the record is keyed by
    /// both, so a number macOS reuses, or an app's helper, has none.
    public static func match(_ growing: [(key: ProgramSeries.Key, growth: Growth)], pid: pid_t, start: Date?) -> Growth? {
        guard let start else { return nil }
        return growing.first { $0.key.pid == pid && $0.key.start == start }?.growth
    }

    /// Every program in the record whose memory has grown, noted within the last 10 minutes (one that has ended is not
    /// growing now).
    public static func growing(_ store: ProgramSeries.Store, now: Date) -> [(key: ProgramSeries.Key, growth: Growth)] {
        store.keys(.memory).compactMap { k, seen in
            guard now.timeIntervalSince(seen) <= 600, let g = judge(store.points(k, .memory)) else { return nil }
            return (k, g)
        }.sorted { $0.growth.to - $0.growth.from > $1.growth.to - $1.growth.from }
    }
}
