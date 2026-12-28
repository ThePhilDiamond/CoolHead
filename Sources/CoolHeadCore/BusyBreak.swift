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
    static func timeAsleep(elapsed: TimeInterval, awake: TimeInterval) -> TimeInterval { elapsed - awake >= 5 ? elapsed - awake : 0 }

    /// Adds the time since the last look, `elapsed` counting sleep and `awake` not. True when it included sleep that
    /// brings the total over an hour: said again at each further sleep, so a stretch starts at the real wake.
    mutating func add(elapsed: TimeInterval, awake: TimeInterval) -> Bool {
        let asleep = BusyBreak.timeAsleep(elapsed: elapsed, awake: awake)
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

/// The time since a moment, such as when a job wrote its last progress line, that is not held against it (see AsideLog).
public struct TimeAside: Equatable {
    /// All the time it could not run: the Mac asleep, or the process paused.
    var stopped: TimeInterval = 0
    /// When the count last started again, if it did: after a long sleep (see BusyBreak), a pause of over an hour, or a
    /// CPU limit; now, while a limit holds it.
    var restart: Date? = nil
    /// What of `stopped` came after `restart`; all of it without one.
    var after: TimeInterval = 0
    /// A pause is part of `after`.
    var paused = false

    /// How long it has been since `t` in which it could have run. After a restart it is counted from there, so a job has
    /// its whole time to get going again before it is called stuck.
    func runnableTime(since t: Date, now: Date) -> TimeInterval { now.timeIntervalSince(restart ?? t) - after }
}

/// The time the watcher has seen that a job is not to blame for: every sleep, and for each process its pauses (by Cool
/// Head or anything else) and the time Cool Head held it to a CPU limit. Kept while Cool Head runs, a week at most, so
/// what happened before it started is not known.
struct AsideLog {
    static let kept: TimeInterval = 7 * 24 * 3600

    /// A process, told from a later one given the same number by when it started.
    struct Who: Hashable {
        let pid: pid_t
        let start: Int
        init(_ pid: pid_t, _ start: Date) { self.pid = pid; self.start = Int(start.timeIntervalSince1970) }
    }

    private enum Kind { case sleep, pause, limit }
    private struct Span {
        let who: Who?          // nil: the whole Mac
        let from: Date, to: Date
        let kind: Kind
        let restarts: Bool
    }
    private var spans: [Span] = []
    private var pausedSince: [Who: Date] = [:]
    private var limitedSince: [Who: Date] = [:]

    private mutating func add(_ s: Span) {
        spans.removeAll { s.to.timeIntervalSince($0.to) > AsideLog.kept }
        spans.append(s)
    }

    mutating func recordSleep(_ asleep: TimeInterval, long: Bool, woke: Date) {
        add(Span(who: nil, from: woke - asleep, to: woke, kind: .sleep, restarts: long))
    }

    private static func pause(_ who: Who, from: Date, to: Date) -> Span {
        Span(who: who, from: from, to: to, kind: .pause, restarts: to.timeIntervalSince(from) > BackgroundWork.breakEnds)
    }

    /// A pause shorter than this changes no verdict, and something that stops and continues a process again and again
    /// (another limiter) would otherwise fill the log.
    static let shortestPause: TimeInterval = 60

    mutating func recordPause(_ who: Who, from: Date, to: Date) {
        guard to.timeIntervalSince(from) >= AsideLog.shortestPause else { return }
        add(AsideLog.pause(who, from: from, to: to))
    }

    /// What a look at the Mac's processes found: those paused, and those held to a CPU limit. One no longer in a set
    /// was paused or limited until now.
    mutating func recordPausedAndLimited(paused: Set<Who>, limited: Set<Who>, now: Date) {
        for (who, from) in pausedSince where !paused.contains(who) {
            recordPause(who, from: from, to: now)
            pausedSince[who] = nil
        }
        for who in paused where pausedSince[who] == nil { pausedSince[who] = now }
        for (who, from) in limitedSince where !limited.contains(who) {
            add(Span(who: who, from: from, to: now, kind: .limit, restarts: true))
            limitedSince[who] = nil
        }
        for who in limited where limitedSince[who] == nil { limitedSince[who] = now }
    }

    func timeAside(_ t: Date, _ who: Who? = nil, now: Date) -> TimeAside {
        var mine = spans.filter { ($0.who == nil || $0.who == who) && $0.to > t }
        // still paused or limited: up to now
        if let who, let from = pausedSince[who] { mine.append(AsideLog.pause(who, from: from, to: now)) }
        if let who, let from = limitedSince[who] { mine.append(Span(who: who, from: from, to: now, kind: .limit, restarts: true)) }
        var out = TimeAside()
        out.restart = mine.filter(\.restarts).map(\.to).max()
        // sleeps and pauses overlap (a job paused overnight), so each moment is counted once; a limit is not a stop, since
        // the job still ran, only slower
        let stops = mine.filter { $0.kind != .limit }.sorted { $0.from < $1.from }
        let mark = out.restart ?? t
        var counted = t
        for s in stops {
            let from = max(s.from, counted)
            guard s.to > from else { continue }
            out.stopped += s.to.timeIntervalSince(from)
            out.after += max(0, s.to.timeIntervalSince(max(from, mark)))
            counted = s.to
        }
        out.paused = stops.contains { $0.kind == .pause && $0.to > mark }
        return out
    }
}
