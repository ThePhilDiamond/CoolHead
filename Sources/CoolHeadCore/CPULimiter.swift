import Foundation

/// Holds apps and jobs to a CPU limit (CPUCap.Level) by stopping and continuing them: every `period`, a group's
/// processes run for a share of it and are stopped (SIGSTOP) for the rest, then continued (SIGCONT). Once a second the
/// CPU time they actually used is measured and the share moved toward the level's amount, so an app using four cores
/// is held to its target as surely as one using one. A group is an app and its helpers, stopped and continued
/// together so one isn't left waiting on another.
///
/// Only your own processes, as with Run it cooler, and never one on the protected list (Protected): `set` and `update`
/// leave out any such process, and continue it if it was in the group, so no group can hold one. A group can be set aside (`hold(_:_:)`) while you're using the app
/// or it plays sound or downloads: it runs freely until then. Everything stopped is continued when a group is removed,
/// when Cool Head quits (`removeAll`), and, after a crash, when Cool Head next starts (`recover`), since the processes
/// limited are saved with their start times. A limit that no rule keeps is put back at the next launch, on the same
/// processes, by the Watcher (CarriedLimits), which saves it just before `removeAll` when Cool Head quits to open again (an update).
public final class CPULimiter {
    public struct Group {
        public var pids: Set<pid_t>
        /// What it is, to find its processes again each sample: an app's Trust key (all its helpers), else the
        /// process it started from (with what that started).
        public var trust: String?
        public var root: pid_t
        /// Its level, which is a fixed amount of CPU time (CPUCap.Level.cores).
        public var level: CPUCap.Level
        /// The share of each period it runs, from 0.05 to 1.
        public var share: Double = 1
        /// Running freely for now: you're using it, or it plays sound or downloads.
        public var held = false
        var lastCPU: [pid_t: Double] = [:]
        var lastAt: Date?
        /// Cores' worth used in the last measured second, for the panel and the checks.
        public var used: Double?
    }

    public static let period: TimeInterval = 0.1
    static let minShare = 0.05
    /// How long without a cycle counts as running late: one and a half periods.
    static let lateAfter = 1.5 * period
    /// How late a stop can run before it is recorded: a tenth of a period. A stop that runs late leaves the group running
    /// that much longer, while the cycles around it can still come on time: on GitHub's build machines (7 December 2026)
    /// a share of 5% gave 0.24 to 0.34 core and one of about 10% gave 0.5 core, where this Mac needs about 48%, so their
    /// processes ran 20 to 45 ms past each stop, and a half second at 1.00 core showed no cycle overdue. On this Mac a
    /// stop now and then runs 10 ms late; at Barely running's 5% that is three times its time running, so it counts.
    static let lateStopAfter = 0.1 * period
    static let defaultsKey = "cpuLimited"

    private let queue = DispatchQueue(label: "coolhead.cpulimit", qos: .userInitiated)
    private var groups: [String: Group] = [:]
    private var cycle: DispatchSourceTimer?
    private var measure: DispatchSourceTimer?
    private var ticks = 0
    /// When its cycle last ran, and when it was overdue: from when the next cycle was due to when it ran, each time it
    /// came `lateAfter` or more after the last, and from when a stop was due to when it ran, each time it ran
    /// `lateStopAfter` or more late; on the clock that only moves forward (systemUptime), most often because the Mac
    /// didn't run its thread. While overdue a group that was running ran on, and one that was stopped stayed stopped; the
    /// next measured second corrects the share. Kept for 10 seconds and cleared when the cycle stops, for the checks
    /// (overdue).
    private var lastCycle: TimeInterval?
    private var late: [(from: TimeInterval, to: TimeInterval)] = []
    /// Whether a process must never be limited (Protected.reason). One that can't be read for a moment leaves its
    /// group until it can be, when the next update brings it back. The selftest swaps in its own.
    var protects: (pid_t) -> Bool = { Protected.reason(pid: $0) != nil }
    /// Run on the limiter's thread once its groups are continued, before their stops, with how long after the continue
    /// the last stop is due: the selftest makes that thread late with it, as a Mac that doesn't run the thread would
    /// (Fixture.cpuLimitRecordsLateStops). Nil, and never set, in the app.
    var afterContinue: ((TimeInterval) -> Void)?

    public init() {}

    // MARK: Deciding the share

    /// The next share of each period to run: moved toward the target by how far the last second's use was from it,
    /// a step at a time so it settles instead of swinging, and kept between `minShare` and all of it.
    public static func nextShare(_ share: Double, target: Double, used: Double) -> Double {
        guard used > 0.01 else { return min(1, share * 1.5) }
        let ratio = max(0.5, min(2, target / used))
        return max(minShare, min(1, share * ratio))
    }

    // MARK: Groups

    public var isEmpty: Bool { queue.sync { groups.isEmpty } }
    public var snapshot: [String: Group] { queue.sync { groups } }
    /// The times in the last 10 seconds its cycle or a stop was overdue, each stretch once: a late cycle and the stops it
    /// held up cover the same time, as do several groups' stops held up together (merged). One still going on is added
    /// when it ends: at the next cycle, or when the stop runs.
    var overdue: [(from: TimeInterval, to: TimeInterval)] { queue.sync { CPULimiter.merged(late) } }

    /// Windows that overlap or touch, as one.
    static func merged(_ windows: [(from: TimeInterval, to: TimeInterval)]) -> [(from: TimeInterval, to: TimeInterval)] {
        var out: [(from: TimeInterval, to: TimeInterval)] = []
        for w in windows.sorted(by: { $0.from < $1.from }) {
            if let last = out.last, w.from <= last.to { out[out.count - 1].to = max(last.to, w.to) } else { out.append(w) }
        }
        return out
    }

    /// Starts or changes a group's limit. Full speed removes it.
    public func set(_ key: String, pids: Set<pid_t>, trust: String?, root: pid_t, level: CPUCap.Level) {
        guard level != .full else { remove(key); return }
        let pids = pids.filter { !protects($0) }
        // nothing left to limit: no group, so nothing reports a limit that isn't there
        guard !pids.isEmpty else { remove(key); return }
        queue.sync {
            var g = groups[key] ?? Group(pids: pids, trust: trust, root: root, level: level)
            let gone = g.pids.subtracting(pids)
            for p in gone { kill(p, SIGCONT) }
            g.pids = pids; g.level = level
            groups[key] = g
            saveLocked()
            startLocked()
        }
    }

    /// New helpers join, ones that quit leave.
    public func update(_ key: String, pids: Set<pid_t>) {
        let pids = pids.filter { !protects($0) }
        queue.sync {
            guard var g = groups[key] else { return }
            for p in g.pids.subtracting(pids) { kill(p, SIGCONT) }
            g.pids = pids
            groups[key] = g
            saveLocked()
        }
    }

    /// Runs a group freely (continued) while `on`, and limits it again after.
    public func hold(_ key: String, _ on: Bool) {
        queue.sync {
            guard var g = groups[key], g.held != on else { return }
            g.held = on
            if on { for p in g.pids { kill(p, SIGCONT) } }
            groups[key] = g
        }
    }

    public func remove(_ key: String) {
        queue.sync {
            if let g = groups.removeValue(forKey: key) { for p in g.pids { kill(p, SIGCONT) } }
            saveLocked()
            if groups.isEmpty { stopLocked() }
        }
    }

    public func removeAll() {
        queue.sync {
            for g in groups.values { for p in g.pids { kill(p, SIGCONT) } }
            groups = [:]
            saveLocked()
            stopLocked()
        }
    }

    // MARK: The cycle

    private func startLocked() {
        guard cycle == nil else { return }
        let c = DispatchSource.makeTimerSource(queue: queue)
        c.schedule(deadline: .now(), repeating: CPULimiter.period, leeway: .milliseconds(2))
        c.setEventHandler { [weak self] in self?.runCycle() }
        c.resume()
        cycle = c
    }

    private func stopLocked() {
        cycle?.cancel(); cycle = nil
        lastCycle = nil; late = []
    }

    /// Continue every limited group; stop each again after its share of the period. Once a second, measure.
    private func runCycle() {
        let at = ProcessInfo.processInfo.systemUptime
        if let last = lastCycle, at - last >= CPULimiter.lateAfter { late.append((last + CPULimiter.period, at)) }
        late.removeAll { at - $0.to > 10 }
        lastCycle = at
        ticks += 1
        if ticks % Int(1 / CPULimiter.period) == 0 { measureLocked() }
        var stops: [(key: String, due: TimeInterval, after: TimeInterval)] = []
        for (key, g) in groups where !g.held {
            for p in g.pids { kill(p, SIGCONT) }
            guard g.share < 0.995 else { continue }
            let after = CPULimiter.period * g.share
            stops.append((key, ProcessInfo.processInfo.systemUptime + after, after))
        }
        if !stops.isEmpty { afterContinue?(stops.map(\.after).max() ?? 0) }
        for stop in stops {
            queue.asyncAfter(deadline: .now() + max(0, stop.due - ProcessInfo.processInfo.systemUptime)) { [weak self] in
                guard let self, let now = self.groups[stop.key], !now.held else { return }
                for p in now.pids { kill(p, SIGSTOP) }
                // a stop that ran late left the group running for that long: recorded as overdue, as a late cycle is.
                // Read once the stops are sent, since the group ran until then. Lateness after this (macOS delivering
                // the signal late) is not seen here.
                let ran = ProcessInfo.processInfo.systemUptime
                if ran - stop.due >= CPULimiter.lateStopAfter { self.late.append((stop.due, ran)) }
            }
        }
    }

    private func measureLocked() {
        let now = Date()
        var changed = false
        for (key, var g) in groups {
            var cpu: [pid_t: Double] = [:]
            // one that has joined the protected list since the last update (it started another program, or its number
            // went to another process) leaves at once, carrying on, rather than at the next sample
            for p in g.pids {
                if protects(p) { kill(p, SIGCONT); continue }
                if let u = Proc.usage(p) { cpu[p] = u.cpuSeconds }
            }
            // a process that's gone leaves the group; a group with none left is done
            if Set(cpu.keys) != g.pids { changed = true }
            g.pids = Set(cpu.keys)
            if g.pids.isEmpty { groups.removeValue(forKey: key); continue }
            if let at = g.lastAt, !g.held, now.timeIntervalSince(at) > 0.2 {
                let spent = cpu.reduce(0.0) { $0 + max(0, $1.value - (g.lastCPU[$1.key] ?? $1.value)) }
                let used = spent / now.timeIntervalSince(at)
                g.used = used
                if let target = g.level.cores { g.share = CPULimiter.nextShare(g.share, target: target, used: used) }
            }
            g.lastCPU = cpu; g.lastAt = now
            groups[key] = g
        }
        if changed { saveLocked() }
        if groups.isEmpty { stopLocked() }
    }

    // MARK: After a crash

    struct Saved: Codable { let pid: Int32; let start: Double }

    private func saveLocked() {
        let all = groups.values.flatMap(\.pids).compactMap { p in Proc.bsd(p).map { Saved(pid: p, start: $0.start.timeIntervalSince1970) } }
        PauseStore.save(all, CPULimiter.defaultsKey)
    }

    /// On start: continue anything a previous run left limited (it may have stopped mid-period), only the same process.
    public static func recover() {
        let saved: [Saved] = PauseStore.load(defaultsKey)
        for s in saved {
            if let b = Proc.bsd(s.pid), abs(b.start.timeIntervalSince1970 - s.start) < 1 { kill(s.pid, SIGCONT) }
        }
        PauseStore.save([Saved](), defaultsKey)
    }
}
