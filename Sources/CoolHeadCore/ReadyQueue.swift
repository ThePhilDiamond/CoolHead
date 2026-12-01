import Darwin
import Foundation

/// How many tasks are ready to run now: over about the last 10 seconds, not macOS's one-minute load average, which keeps
/// a burst's height for a minute after it ends (a burst of 66 threads still read 24 forty seconds later, while the chip
/// load, over 30 seconds, had moved on). macOS updates that average every 5 seconds as
/// `next = previous × e^(−5/60) + tasks × (1 − e^(−5/60))`; over a gap of `t` seconds the factor is `e^(−t/60)`, so two
/// readings `t` apart give the tasks ready on average between them: `(next − previous × f) / (1 − f)`.
///
/// Only the watcher reads it, once a tick, with the chip's load (`MacState.readyNow`), so the two cover nearly the same
/// time. Nil on the first reading, after a gap longer than a minute (sleep, a stall), or when the reading fails.
public final class ReadyQueue: @unchecked Sendable {
    public static let shared = ReadyQueue()
    private let lock = NSLock()
    private var last: (average: Double, at: Date)?

    public init() {}

    /// Takes a reading now: the tasks ready over the time since the last one.
    public func sample(now: Date = Date()) -> Double? {
        var avg = [0.0, 0.0, 0.0]
        guard getloadavg(&avg, 3) == 3 else { return nil }
        return add(average: avg[0], now: now)
    }

    /// The same, from a given one-minute average (for the selftest: no macOS call).
    public func add(average: Double, now: Date) -> Double? {
        lock.lock(); defer { lock.unlock() }
        defer { last = (average, now) }
        guard average.isFinite, average >= 0, let l = last else { return nil }
        let t = now.timeIntervalSince(l.at)
        // macOS moves the average only every 5 seconds: closer readings, or a gap past a minute, give no figure
        guard t >= 5, t <= 60 else { return nil }
        let f = exp(-t / 60)
        return max((average - l.average * f) / (1 - f), 0)
    }
}
