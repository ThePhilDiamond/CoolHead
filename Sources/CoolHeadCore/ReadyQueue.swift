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

/// Whether programs have queued for the chip long enough to name it, so a short burst (a 40-second build) or a load
/// hovering at the line doesn't set the snowflake on fire and back: the queue counts once it has lasted a minute, the
/// time a single busy program needs for its own card, and stops counting after 30 seconds without one. A quiet tick
/// inside a run doesn't start it over; 30 seconds without a queue does, and so does a gap that long (sleep). So a queue
/// on and off at the line, with no quiet stretch of 30 seconds, counts once a minute has passed since it began: the
/// Mac is that slow on and off for that long. A minute and 30 seconds are measured on the watcher's ticks, about every
/// 10 seconds, so each can be a couple of seconds longer or shorter.
///
/// Lifetime: one per watcher, updated once a tick on the watcher's queue (`Watcher.tick`), from that tick's queue test;
/// read only through what `update` returns, which the watcher puts on the tick's `MacState.heldQueue`.
public struct QueueHold {
    public static let start: TimeInterval = 60, clear: TimeInterval = 30
    /// The first tick of the current run of queued ticks.
    var since: Date?
    /// The last tick with a queue, and its tasks ready.
    var last: (at: Date, ready: Double)?
    var held = false

    public init() {}

    /// This tick: `ready` is the tasks ready when programs queue (`Watcher.queued`), nil when they don't or it couldn't
    /// be read. Returns the tasks ready at the last queued tick while the queue counts, nil while it doesn't.
    public mutating func update(ready: Double?, now: Date) -> Double? {
        // 30 seconds or more since the last queue (quiet ticks, or a gap such as sleep), or the clock set back: the run
        // is over, since its times can no longer be measured
        if let l = last, now.timeIntervalSince(l.at) >= Self.clear || now < l.at { since = nil; last = nil; held = false }
        if let ready {
            since = since ?? now
            last = (now, ready)
            if let s = since, now.timeIntervalSince(s) >= Self.start { held = true }
        }
        return held ? last?.ready : nil
    }
}

