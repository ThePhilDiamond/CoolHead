import Darwin
import Foundation

/// How busy the chip is: the share of all its cores in use over about the last 30 seconds, from macOS's own tick counts
/// (user, system, and nice time against idle). Only the watcher takes readings, once a tick (every 10 seconds); it puts
/// the value in `MacState.chipLoad` with the cards it makes from it, and the panel's Chip load dial shows that same
/// number, so the warm card never says "nothing works hard" beside a dial that says Heavy.
///
/// The value is weighted by time: the busy ticks over the total ticks of every reading in the window, so a short reading
/// counts for as little time as it covers. A tick counter that wraps (each is 32 bits, so on a Mac awake for weeks) still
/// gives its true count, by wrapping subtraction. A reading after a gap longer than the window (the watcher stalled, or
/// the Mac asleep) is only a new baseline, so a long gap's average never stands for the last 30 seconds.
public final class ChipLoad: @unchecked Sendable {
    public static let shared = ChipLoad()
    /// How far back the value looks.
    public static let window: TimeInterval = 30
    /// From this share up, the dial says Medium and the warm card stops saying nothing works hard (see `HardwarePage.chip`).
    public static let medium = 0.5
    /// From this share up, the dial says Heavy.
    public static let heavy = 0.8

    private let lock = NSLock()
    private var last: (ticks: [UInt32], at: Date)?
    private var readings: [(at: Date, busy: UInt64, total: UInt64)] = []

    public init() {}

    /// Takes a reading now: a few microseconds, read and stored under one lock.
    public func sample(now: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        latestShare = nil                           // a failed read leaves no share, never the one before
        guard let t = Self.ticks() else { return }
        record(t, now: now)
    }

    /// A reading from tick counts given in macOS's order, user, system, idle, and nice (for the selftest: no macOS call).
    public func add(ticks: [UInt32], now: Date) {
        lock.lock(); defer { lock.unlock() }
        record(ticks, now: now)
    }

    private func record(_ t: [UInt32], now: Date) {
        guard t.count == 4 else { return }
        latestShare = nil
        defer {
            last = (t, now)
            readings.removeAll { now.timeIntervalSince($0.at) > Self.window }
        }
        // the first reading, or one after a gap longer than the window: a baseline only
        guard let l = last, now > l.at, now.timeIntervalSince(l.at) <= Self.window else { return }
        let d = zip(t, l.ticks).map { UInt64($0 &- $1) }
        let busy = d[0] + d[1] + d[3], total = busy + d[2]
        guard total > 0 else { return }
        readings.append((now, busy, total))
        latestShare = min(Double(busy) / Double(total), 1)
    }

    /// The share of the chip in use between the reading before and the latest one, 0 to 1; nil when the latest reading
    /// was only a baseline (the first, or one after a gap longer than the window) or could not be read. The Watcher's calm samples compare it
    /// with what the programs it can read used over the same time (see `Watcher.fullSampleReason`).
    public var latest: Double? { lock.lock(); defer { lock.unlock() }; return latestShare }
    private var latestShare: Double?

    /// The share over the window, 0 to 1, weighted by time; nil with no reading in the window.
    public func value(now: Date = Date()) -> Double? {
        lock.lock(); defer { lock.unlock() }
        let recent = readings.filter { now.timeIntervalSince($0.at) <= Self.window }
        let total = recent.reduce(UInt64(0)) { $0 + $1.total }
        guard total > 0 else { return nil }
        return min(Double(recent.reduce(UInt64(0)) { $0 + $1.busy }) / Double(total), 1)
    }

    /// macOS's tick counts for all cores together, in its order: user, system, idle, and nice.
    static func ticks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return [t.0, t.1, t.2, t.3]
    }
}
