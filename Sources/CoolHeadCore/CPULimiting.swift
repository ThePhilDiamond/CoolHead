import Foundation

/// What holds apps and jobs to a CPU limit (CPUCap.Limit), by key: the same key as a Managed line (`Watcher.cooled`), or
/// "rule:" and a rule's key. Each Watcher has its own, made by a unit that adds limits (`EditionUnit.makeLimiter`); the
/// free build's holds nothing (`NoLimiter`), so the watcher's calls to it change nothing there.
///
/// A limiter stops and continues what it holds, so it keeps a record of the processes it may have left stopped
/// (`CPULimitRecord`), which the app continues at its next launch whether or not it has the unit then.
public protocol CPULimiting: AnyObject {
    var isEmpty: Bool { get }
    /// What it holds now, by key.
    var snapshot: [String: CPULimitGroup] { get }
    /// Starts or changes a group's limit. Full speed, Cooler, or a level it doesn't know removes it.
    func set(_ key: String, pids: Set<pid_t>, trust: String?, root: pid_t, level: CPUCap.Level)
    /// New helpers join, ones that quit leave.
    func update(_ key: String, pids: Set<pid_t>)
    /// Runs a group freely while `on` (you're using it, or it plays sound or downloads), and limits it again after.
    func hold(_ key: String, _ on: Bool)
    /// Lets a group go, continuing everything it stopped.
    func remove(_ key: String)
    /// Lets every group go: when Cool Head quits.
    func removeAll()
}

/// One group a limiter holds: an app and its helpers, or a process with what it started.
public struct CPULimitGroup {
    public var pids: Set<pid_t>
    /// What it is, to find its processes again each sample: an app's Trust key (all its helpers), else the process it
    /// started from (with what that started).
    public var trust: String?
    public var root: pid_t
    public var level: CPUCap.Level
    /// The share of each period it runs, from 0.05 to 1.
    public var share: Double
    /// Running freely for now: you're using it, or it plays sound or downloads.
    public var held: Bool
    /// Cores' worth used in the last measured second, for the panel and the checks.
    public var used: Double?

    public init(pids: Set<pid_t>, trust: String?, root: pid_t, level: CPUCap.Level, share: Double = 1, held: Bool = false, used: Double? = nil) {
        self.pids = pids; self.trust = trust; self.root = root; self.level = level; self.share = share; self.held = held; self.used = used
    }
}

/// The free build's limiter: it holds nothing, so nothing is ever limited.
final class NoLimiter: CPULimiting {
    var isEmpty: Bool { true }
    var snapshot: [String: CPULimitGroup] { [:] }
    func set(_ key: String, pids: Set<pid_t>, trust: String?, root: pid_t, level: CPUCap.Level) {}
    func update(_ key: String, pids: Set<pid_t>) {}
    func hold(_ key: String, _ on: Bool) {}
    func remove(_ key: String) {}
    func removeAll() {}
}

/// The processes a limiter may have left stopped, kept on this Mac so the next launch continues them after a crash.
/// Here, not with the limiter, so the app continues them even when it opens without the unit that stopped them (a
/// trial that ended, say).
public enum CPULimitRecord {
    static let defaultsKey = "cpuLimited"
    struct Saved: Codable { let pid: Int32; let start: Double }

    /// Keeps these processes, each with its start time, in place of what was kept.
    public static func save(_ pids: Set<pid_t>) {
        let all = pids.compactMap { p in Proc.bsd(p).map { Saved(pid: p, start: $0.start.timeIntervalSince1970) } }
        PauseStore.save(all, defaultsKey)
    }

    /// On start: continue anything a previous run left stopped (it may have stopped mid-period), only the same process.
    public static func recover() {
        let saved: [Saved] = PauseStore.load(defaultsKey)
        for s in saved {
            if let b = Proc.bsd(s.pid), abs(b.start.timeIntervalSince1970 - s.start) < 1 { kill(s.pid, SIGCONT) }
        }
        PauseStore.save([Saved](), defaultsKey)
    }
}
