import Foundation

/// Whether the Mac has slept long enough that nothing has been busy "without a break" (BackgroundWork.breakEnds). A
/// closed Mac wakes briefly every quarter hour or so (92 such wakes of 41 seconds at most, and no single sleep over 18
/// minutes, in one MacBook's week of `pmset -g log`), so sleep is added up across them, until the Mac has stayed awake
/// long enough to be a real wake.
struct BusyBreak {
    /// Awake this long, the Mac is in use again: sleep is counted from zero.
    static let realWake: TimeInterval = 5 * 60
    private var slept: TimeInterval = 0
    private var up: TimeInterval = 0

    /// Adds the time since the last look, `elapsed` counting sleep and `awake` not. True when it included sleep that
    /// brings the total over an hour: said again at each further sleep, so a stretch starts at the real wake.
    mutating func add(elapsed: TimeInterval, awake: TimeInterval) -> Bool {
        let asleep = elapsed - awake
        if asleep >= 5 {
            slept += asleep
            up = 0
            return slept > BackgroundWork.breakEnds
        }
        up += awake
        if up >= BusyBreak.realWake { slept = 0 }
        return false
    }
}
