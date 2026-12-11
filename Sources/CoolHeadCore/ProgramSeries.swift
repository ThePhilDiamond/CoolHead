import Foundation

/// What one program used, hour by hour: one small record, in memory only, that every rule about a program's past reads
/// (memory growth today; earlier bursts of CPU later), so Cool Head keeps one history of a program, not one per rule.
///
/// A reading is a number noted for a program and a metric. Readings are folded into buckets as they arrive, so a
/// reading every 10 seconds costs no more than one every hour: a bucket keeps its mean and its peak, so a burst that
/// ended within the hour is still there as a peak. Two tiers: 5-minute buckets kept 6 hours, hourly buckets kept 72
/// hours. A program is told apart by name, process number, and start time, so a restarted program, or a number macOS
/// reuses, starts a new series. Nothing is written to disk; quitting Cool Head ends the record.
public enum ProgramSeries {
    public enum Metric: Hashable, Sendable { case memory, cpu }

    public struct Key: Hashable, Sendable {
        public let name: String
        public let pid: pid_t
        public let start: Date
        public init(name: String, pid: pid_t, start: Date) { self.name = name; self.pid = pid; self.start = start }
    }

    /// One bucket: when it began, the mean and the highest reading in it, and how many readings made it.
    public struct Point: Equatable, Sendable {
        public let at: Date
        public let mean: Double
        public let peak: Double
        public let count: Int
        public init(at: Date, mean: Double, peak: Double, count: Int = 1) { self.at = at; self.mean = mean; self.peak = peak; self.count = count }
    }

    public static let fineWidth: TimeInterval = 300
    public static let fineKeep: TimeInterval = 6 * 3600
    public static let coarseWidth: TimeInterval = 3600
    public static let coarseKeep: TimeInterval = 72 * 3600
    /// The most series kept (a program with two metrics is two); when full, the one seen longest ago goes.
    public static let capacity = 64
    /// A program not noted for this long is counted as ended.
    public static let endedAfter: TimeInterval = 60

    struct Bucket {
        var at: Date
        var sum = 0.0, peak = 0.0, count = 0
        mutating func add(_ v: Double) { sum += v; peak = max(peak, v); count += 1 }
        var point: Point { Point(at: at, mean: sum / Double(max(count, 1)), peak: peak, count: count) }
    }

    struct Entry {
        var fine: [Point] = [], coarse: [Point] = []
        var fineOpen: Bucket?, coarseOpen: Bucket?
        var lastSeen: Date
        /// A label the caller changes when what the reading means has changed (windows opened or closed); a change
        /// starts the series afresh.
        var tag: Int?
    }

    public enum Tier { case fine, coarse }

    public final class Store: @unchecked Sendable {
        let lock = NSLock()
        var entries: [Key: [Metric: Entry]] = [:]
        public init() {}

        /// Folds one reading in. `tag` is for a metric whose readings stop being comparable when it changes: the
        /// series starts afresh then. Readings must come in order of time; one at or before the last is ignored.
        public func note(_ key: Key, _ metric: Metric, value: Double, tag: Int? = nil, now: Date) {
            guard value.isFinite, value >= 0 else { return }
            lock.lock(); defer { lock.unlock() }
            var e = entries[key]?[metric] ?? Entry(lastSeen: now, tag: tag)
            if entries[key]?[metric] != nil, now <= e.lastSeen { return }
            if e.tag != tag { e = Entry(lastSeen: now, tag: tag) }
            ProgramSeries.fold(&e.fine, open: &e.fineOpen, width: fineWidth, keep: fineKeep, value: value, now: now)
            ProgramSeries.fold(&e.coarse, open: &e.coarseOpen, width: coarseWidth, keep: coarseKeep, value: value, now: now)
            e.lastSeen = now
            entries[key, default: [:]][metric] = e
            prune(now)
        }

        /// Drops series not noted within the longer tier's keep, then the ones seen longest ago while there are more
        /// than `capacity`.
        func prune(_ now: Date) {
            for (k, var byMetric) in entries {
                for (m, e) in byMetric where now.timeIntervalSince(e.lastSeen) > coarseKeep { byMetric[m] = nil }
                entries[k] = byMetric.isEmpty ? nil : byMetric
            }
            var all = entries.flatMap { k, v in v.map { (k, $0.key, $0.value.lastSeen) } }
            guard all.count > capacity else { return }
            all.sort { $0.2 < $1.2 }
            for (k, m, _) in all.prefix(all.count - capacity) {
                entries[k]?[m] = nil
                if entries[k]?.isEmpty == true { entries[k] = nil }
            }
        }

        /// The buckets of one series, oldest first, the open one last: `.fine` (5 minutes, 6 hours) or `.coarse`
        /// (hourly, 72 hours).
        public func points(_ key: Key, _ metric: Metric, _ tier: Tier = .coarse) -> [Point] {
            lock.lock(); defer { lock.unlock() }
            guard let e = entries[key]?[metric] else { return [] }
            switch tier {
            case .fine: return e.fine + (e.fineOpen.map { [$0.point] } ?? [])
            case .coarse: return e.coarse + (e.coarseOpen.map { [$0.point] } ?? [])
            }
        }

        /// Every program with a series for this metric, with when it was last noted.
        public func keys(_ metric: Metric) -> [(key: Key, lastSeen: Date)] {
            lock.lock(); defer { lock.unlock() }
            return entries.compactMap { k, v in v[metric].map { (k, $0.lastSeen) } }
        }

        /// Programs that reached `peakAtLeast` in some hour and are no longer noted (`endedAfter`): for a list of
        /// what was busy earlier. A program still running and quiet now is not here; its own points say so.
        public func ended(_ metric: Metric, peakAtLeast: Double, now: Date) -> [(key: Key, peak: Double, last: Date)] {
            lock.lock(); defer { lock.unlock() }
            return entries.compactMap { k, v -> (key: Key, peak: Double, last: Date)? in
                guard let e = v[metric], now.timeIntervalSince(e.lastSeen) > endedAfter else { return nil }
                let peak = (e.coarse.map(\.peak) + (e.coarseOpen.map { [$0.peak] } ?? [])).max() ?? 0
                return peak >= peakAtLeast ? (k, peak, e.lastSeen) : nil
            }
        }

        public var count: Int { lock.lock(); defer { lock.unlock() }; return entries.values.reduce(0) { $0 + $1.count } }
    }

    /// Adds a reading to a tier: into the open bucket while the reading is in its span, else the open bucket is
    /// closed into the list and a new one begins. Buckets begin at multiples of the width.
    static func fold(_ list: inout [Point], open: inout Bucket?, width: TimeInterval, keep: TimeInterval, value: Double, now: Date) {
        let begin = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / width).rounded(.down) * width)
        if let o = open, o.at != begin { list.append(o.point); open = nil }
        var b = open ?? Bucket(at: begin)
        b.add(value)
        open = b
        list.removeAll { now.timeIntervalSince($0.at) > keep }
    }
}
