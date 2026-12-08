import Foundation

/// Whether the Mac has slept long enough to end a macOS service's stretch (BackgroundWork.breakEnds). A
/// closed Mac wakes briefly every quarter hour or so (92 such wakes of 41 seconds at most, and no single sleep over 18
/// minutes, in one MacBook's week of `pmset -g log`), so sleep is added up across them, until the Mac has stayed awake
/// long enough to be a real wake.
struct BusyBreak {
    /// Awake this long, the Mac is in use again: sleep is counted from zero.
    static let realWake: TimeInterval = 5 * 60
    private var slept: TimeInterval = 0
    private var up: TimeInterval = 0

    /// How much of `elapsed` the Mac was asleep; a few seconds' difference is only the two clocks' reading.
    static func asleep(elapsed: TimeInterval, awake: TimeInterval) -> TimeInterval { elapsed - awake >= 5 ? elapsed - awake : 0 }

    /// Adds the time since the last look, `elapsed` counting sleep and `awake` not. True when it included sleep that
    /// brings the total over an hour: said again at each further sleep, so a stretch starts at the real wake.
    mutating func add(elapsed: TimeInterval, awake: TimeInterval) -> Bool {
        let asleep = BusyBreak.asleep(elapsed: elapsed, awake: awake)
        if asleep > 0 {
            slept += asleep
            up = 0
            return slept > BackgroundWork.breakEnds
        }
        up += awake
        if up >= BusyBreak.realWake { slept = 0 }
        return false
    }
}

/// How long the Mac has slept since a moment, such as when a job wrote its last progress line (see SleepLog).
public struct SleptSince: Equatable {
    /// All of it.
    var all: TimeInterval = 0
    /// When the last sleep long enough to start a count again ended (see BusyBreak), if one did since.
    var wake: Date? = nil
    /// What it slept after `wake`; all of it without one.
    var after: TimeInterval = 0

    /// How long it has been since `t` with the Mac awake. After a long sleep it is counted from the wake, so a job has
    /// its whole time to get going again before it is called stuck.
    func awake(since t: Date, now: Date) -> TimeInterval { now.timeIntervalSince(wake ?? t) - after }
}

/// The sleeps the watcher has seen, for leaving them out of how long a job has been quiet. Kept while Cool Head runs, a
/// week at most, so sleep from before it started is not known.
struct SleepLog {
    static let kept: TimeInterval = 7 * 24 * 3600
    private var sleeps: [(woke: Date, asleep: TimeInterval, long: Bool)] = []

    mutating func add(_ asleep: TimeInterval, long: Bool, woke: Date) {
        sleeps.removeAll { woke.timeIntervalSince($0.woke) > SleepLog.kept }
        sleeps.append((woke, asleep, long))
    }

    func since(_ t: Date) -> SleptSince {
        var s = SleptSince()
        for x in sleeps where x.woke > t {
            // `t` can fall just after a wake and before the watcher noticed the sleep: only what came after `t` counts
            let asleep = min(x.asleep, x.woke.timeIntervalSince(t))
            s.all += asleep
            if x.long { s.wake = x.woke; s.after = 0 } else { s.after += asleep }
        }
        return s
    }
}
