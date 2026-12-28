import Darwin
import Foundation

/// "Run <app>'s tools cooler": the busy programs an app started outside its own bundle (a session's builds and tests, a
/// shell's commands) at background priority, so the rest of the Mac stays quick; the app itself, its own helpers, and
/// the idle programs it started (a shell waiting for you, an editor) stay as they are.
///
/// Lifetime, one record per app, kept here and not with single processes run cooler (`Watcher.cooled`), so nothing
/// that judges those by process number (rules, the protected list, "its app sped it up") mistakes the app for one:
/// - Set when the option is pressed: the busy programs the card measured, each through `Watcher.setBackground`, which
///   refuses one on the protected list; each one slowed is recorded with when it started.
/// - Each sample: a program under the app that becomes busy is slowed and recorded too; what a slowed program starts
///   inherits the slower speed from it (macOS passes it on), so a build's compiles follow without a sample.
/// - Released, each recorded program still running and everything it started back to full speed, except one held
///   by something else (its own Run it cooler, or a rule): when you press Speed up, when the app quits (its programs
///   outlive it with no app above them), when Cool Head quits, and when Cool Head starts after a crash. Saved as it
///   changes, so that last case has something to release.
/// - What was set back is set back once more a moment later (`again`): macOS drops a change made while a program is
///   starting, so one set back just then would stay slow with no record of it. Kept in memory only; set by a release,
///   cleared by the next sample `againAfter` or more later, or by Cool Head quitting (which waits a moment and does
///   it then). A program anything slows again before that (these tools, a rule, Run it cooler: `willSlow`) is taken
///   off it, with what it starts.
/// - Read by the watcher's queue (which apps to leave off the card, each sample) and the main thread (the panel, the
///   buttons), so every access takes the lock.
public final class ToolsCooler: @unchecked Sendable {
    public struct Group: Codable, Equatable {
        public let app: Int32
        /// When the app started, so a process number reused by another app is never taken for it.
        public let appStart: Double
        public let name: String
        public let bundle: String
        public let since: Date
        /// Each program running cooler for this app, by number, with when it started: the ones Cool Head slowed, and the
        /// ones they started, which inherited it (recorded each sample, so one whose parent ends isn't lost).
        public var slowed: [Int32: Double]
        /// Tools macOS or the protected list wouldn't let Cool Head slow: not tried again.
        public var refused: [Int32: Double] = [:]
        /// Being set back to full speed (Speed up, or the app quitting): no tool joins, and each sample tries again to set
        /// back what macOS kept slow, so a release is never undone by the next sample.
        public var releasing = false
        /// Set by "Run the busiest programs cooler": the record holds the busy programs of a group (an app's own helpers
        /// and tools, or one program with no app: `app` is then its own number, `bundle` empty), not only an app's tools.
        /// Only what was slowed, and what it started, is kept; a program that becomes busy later is not added.
        public var programs = false

        public init(app: Int32, appStart: Double, name: String, bundle: String, since: Date, slowed: [Int32: Double]) {
            self.app = app; self.appStart = appStart; self.name = name; self.bundle = bundle; self.since = since; self.slowed = slowed
        }
        /// A record saved before `refused` and `releasing` existed still reads.
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            app = try c.decode(Int32.self, forKey: .app); appStart = try c.decode(Double.self, forKey: .appStart)
            name = try c.decode(String.self, forKey: .name); bundle = try c.decode(String.self, forKey: .bundle)
            since = try c.decode(Date.self, forKey: .since); slowed = try c.decode([Int32: Double].self, forKey: .slowed)
            refused = try c.decodeIfPresent([Int32: Double].self, forKey: .refused) ?? [:]
            releasing = try c.decodeIfPresent(Bool.self, forKey: .releasing) ?? false
            programs = try c.decodeIfPresent(Bool.self, forKey: .programs) ?? false
        }
    }

    public static let shared = ToolsCooler(defaults: .standard)
    static let key = "toolsRunCooler"
    private let lock = NSLock()
    private let defaults: UserDefaults?
    private var groups: [Int32: Group] = [:]
    /// By app: what a release set back, each with when it started, to set back once more; `leave`: held by something
    /// else at the release, or slowed since.
    private var again: [Int32: (at: Date, programs: [Int32: Double], leave: Set<pid_t>)] = [:]
    /// How long after a release before setting back again: long enough for a program that was starting to have started.
    var againAfter: TimeInterval = 2
    /// Called, off the lock, when something is waiting to be set back again, so the owner can do it a moment later
    /// without waiting for a sample (the Watcher does, 1.5 seconds on).
    var needsAgain: (() -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return wake }
        set { lock.lock(); wake = newValue; lock.unlock() }
    }
    private var wake: (() -> Void)?
    /// Why the saved record couldn't be read or written, for the log; nil when all is well.
    public private(set) var problem: String?

    /// `defaults`: where the record is saved; nil keeps it in memory (the selftest's own).
    public init(defaults: UserDefaults?) {
        self.defaults = defaults
        guard let data = defaults?.data(forKey: Self.key) else { return }
        do { groups = try JSONDecoder().decode([Int32: Group].self, from: data) }
        catch { problem = "the saved list of tools running cooler could not be read (\(error.localizedDescription))" }
    }

    public var all: [Group] { lock.lock(); defer { lock.unlock() }; return Array(groups.values).sorted { $0.since < $1.since } }
    /// Apps whose tools run cooler now, so the card doesn't offer it again.
    public var apps: Set<pid_t> { lock.lock(); defer { lock.unlock() }; return Set(groups.keys) }

    /// Whether something set back is still to be set back once more, so the watcher keeps taking full samples.
    public var settingBackAgain: Bool { lock.lock(); defer { lock.unlock() }; return !again.isEmpty }

    /// `p` is about to be slowed, by anything: the second setting back leaves it, and what it starts, alone. Called
    /// before it is slowed, so a second setting back under way finishes first.
    public func willSlow(_ p: pid_t) {
        lock.lock(); defer { lock.unlock() }
        for app in Array(again.keys) {
            again[app]?.programs[p] = nil
            again[app]?.leave.insert(p)
        }
    }

    /// Under the lock.
    private func save() {
        guard let defaults else { return }
        if groups.isEmpty { defaults.removeObject(forKey: Self.key); return }
        do { defaults.set(try JSONEncoder().encode(groups), forKey: Self.key) }
        catch { problem = "the list of tools running cooler could not be saved (\(error.localizedDescription))" }
    }

    // MARK: - What counts

    /// Whether a program is part of the app itself: inside its bundle, or inside another copy of a bundle of the same
    /// name (Chrome runs from a copy it makes while it updates; /Applications/Safari.app is a link to macOS's copy).
    public static func isInside(_ path: String?, bundle: String) -> Bool {
        guard let path else { return false }
        return path.hasPrefix(bundle + "/") || path.contains("/" + (bundle as NSString).lastPathComponent + "/Contents/")
    }

    /// When a process started, as seconds since 1970; nil when it has gone.
    static func startTime(_ p: pid_t) -> Double? { Proc.bsd(p)?.start.timeIntervalSince1970 }

    /// Whether `p` is one of the app's tools: yours, under the app, and not part of it.
    static func isTool(_ p: pid_t, app: pid_t, bundle: String, parent: [pid_t: pid_t]) -> Bool {
        guard p != app, let b = Proc.bsd(p), b.uid == getuid(), !isInside(Proc.path(p), bundle: bundle) else { return false }
        var q = parent[p] ?? b.ppid, hops = 0
        while q > 1, q != app, hops < 64 { q = parent[q] ?? Proc.bsd(q)?.ppid ?? 0; hops += 1 }
        return q == app
    }

    static func parents(_ pids: [pid_t]? = nil) -> [pid_t: pid_t] {
        (pids ?? Proc.allPIDs()).reduce(into: [pid_t: pid_t]()) { m, p in if let b = Proc.bsd(p) { m[p] = b.ppid } }
    }

    /// Everything started, at any depth, by these programs.
    static func descendants(of roots: Set<pid_t>, parent: [pid_t: pid_t]) -> Set<pid_t> {
        var out = Set<pid_t>(), frontier = roots
        while !frontier.isEmpty {
            let next = Set(parent.filter { frontier.contains($0.value) && !out.contains($0.key) && !roots.contains($0.key) }.keys)
            out.formUnion(next); frontier = next
        }
        return out
    }

    // MARK: - Acting

    static func same(_ p: Int32, _ st: Double) -> Bool { startTime(p).map { abs($0 - st) < 1 } ?? false }

    /// Whether the app has quit: its process is gone (or another took its number). A moment's failed read isn't a quit.
    static func hasQuit(_ g: Group) -> Bool {
        if let s = startTime(g.app) { return abs(s - g.appStart) >= 1 }
        return kill(g.app, 0) != 0 && errno == ESRCH
    }

    /// Slows the app's busy tools (`members`, the programs the card measured), each through `set` (Watcher.setBackground,
    /// which refuses the protected list): how many were slowed, of how many tools there were.
    public func slow(app: pid_t, name: String, bundle: String, members: [pid_t], set: (pid_t, Bool) -> Bool) -> (slowed: Int, of: Int) {
        guard let appStart = Self.startTime(app) else { return (0, 0) }
        let parent = Self.parents()
        let tools = members.filter { Self.isTool($0, app: app, bundle: bundle, parent: parent) }
        var done: [Int32: Double] = [:], refused: [Int32: Double] = [:]
        for p in tools { guard let s = Self.startTime(p) else { continue }; willSlow(p); if set(p, true) { done[p] = s } else { refused[p] = s } }
        guard !done.isEmpty else { return (0, tools.count) }
        lock.lock()
        var g = groups[app] ?? Group(app: app, appStart: appStart, name: name, bundle: bundle, since: Date(), slowed: [:])
        g.slowed.merge(done) { new, _ in new }
        g.refused.merge(refused) { new, _ in new }
        groups[app] = g
        save()
        lock.unlock()
        return (done.count, tools.count)
    }

    /// "Run the busiest programs cooler": the busy programs of one group (`members`: its app's helpers and tools, or the
    /// one program with no app), each through `set` (Watcher.setBackground, which refuses the protected list and what is
    /// not yours), recorded under `key` (the app's number, or the program's own) with the same lifetime as an app's
    /// tools: released by Speed up, by the app quitting, when Cool Head quits, and after a crash. How many were slowed,
    /// of how many were still running. A record already there (the app's tools run cooler) keeps its kind.
    public func slowPrograms(key: pid_t, name: String, bundle: String, members: [pid_t], set: (pid_t, Bool) -> Bool) -> (slowed: Int, of: Int) {
        guard let keyStart = Self.startTime(key) else { return (0, 0) }
        // each still running, and the group's own: the key itself or started by it (a number reused since the card was
        // drawn is someone else's)
        let parent = Self.parents()
        let under = Set([key]).union(Self.descendants(of: [key], parent: parent))
        let running = members.filter { Self.startTime($0) != nil && under.contains($0) }
        var done: [Int32: Double] = [:], refused: [Int32: Double] = [:]
        for p in running { guard let s = Self.startTime(p) else { continue }; willSlow(p); if set(p, true) { done[p] = s } else { refused[p] = s } }
        guard !done.isEmpty else { return (0, running.count) }
        lock.lock()
        var g = groups[key] ?? Group(app: key, appStart: keyStart, name: name, bundle: bundle, since: Date(), slowed: [:])
        if groups[key] == nil { g.programs = true }
        g.slowed.merge(done) { new, _ in new }
        g.refused.merge(refused) { new, _ in new }
        groups[key] = g
        save()
        lock.unlock()
        return (done.count, running.count)
    }

    /// Each sample, on the watcher's queue: what a recorded tool started (it inherited the slower speed) is recorded, so
    /// it isn't lost when its parent ends; a program under the app that became busy (`busy`) is slowed and recorded, or,
    /// if refused, remembered and not tried again; one that ended is forgotten; an app that quit has its tools released.
    /// What to tell you. `beforeRelock`: for the selftest, to release in the middle of a sample.
    public func keepUp(busy: [pid_t], set: (pid_t, Bool) -> Bool, heldElsewhere: Set<pid_t> = []) -> [String] {
        keepUp(busy: busy, set: set, heldElsewhere: heldElsewhere, beforeRelock: nil)
    }
    /// The same, with `beforeRelock` for the selftest: to release in the middle of a sample.
    func keepUp(busy: [pid_t], set: (pid_t, Bool) -> Bool, heldElsewhere: Set<pid_t>, beforeRelock: (() -> Void)?) -> [String] {
        setBackAgain(set: set, heldElsewhere: heldElsewhere, after: againAfter)
        let current = all
        guard !current.isEmpty else { return [] }
        let parent = Self.parents()
        var notes: [String] = []
        for g in current {
            let quit = Self.hasQuit(g)
            // the app quit, or a release macOS partly refused: set back again, and add nothing; the quit is said once, the
            // first time
            if quit || g.releasing {
                let r = release(app: g.app, set: set, heldElsewhere: heldElsewhere)
                if quit, !g.releasing, let r {
                    notes.append(g.programs ? "\(g.name) quit, so the programs Cool Head slowed are back to full speed." : "\(g.name) quit, so the tools it started are back to full speed." + (r.failed > 0 ? " macOS kept \(r.failed) slow for now." : ""))
                }
                continue
            }
            let alive = Set(g.slowed.filter { Self.same($0.key, $0.value) }.keys)
            var inherited: [Int32: Double] = [:], add: [Int32: Double] = [:], refused: [Int32: Double] = [:]
            for p in Self.descendants(of: alive, parent: parent) where g.slowed[p] == nil && (Proc.schedulingPriority(p) ?? 99) <= 4 {
                if let st = Self.startTime(p) { inherited[p] = st }
            }
            for p in busy where g.slowed[p] == nil && inherited[p] == nil && g.refused[p] == nil && (Proc.schedulingPriority(p) ?? 0) > 4
                && !g.programs && Self.isTool(p, app: g.app, bundle: g.bundle, parent: parent) {
                guard let st = Self.startTime(p) else { continue }
                willSlow(p)
                if set(p, true) { add[p] = st } else { refused[p] = st }
            }
            beforeRelock?()
            lock.lock()
            guard var now = groups[g.app], !now.releasing else {
                // released while this sample ran: what it just slowed goes back too, so nothing is left slowed unlisted
                lock.unlock()
                let undone = Self.letGo(add, set: set, heldElsewhere: heldElsewhere)
                lock.lock()
                // unless the app's tools have been slowed again meanwhile
                if groups[g.app]?.releasing != false { note(again: undone.done, app: g.app, leave: heldElsewhere) }
                lock.unlock()
                continue
            }
            let kept = now.slowed.filter { Self.same($0.key, $0.value) }.merging(inherited.merging(add) { a, _ in a }) { a, _ in a }
            // a record of the busiest programs with none of them left running has nothing to undo, and would keep the one
            // click from being offered again for this app (an app's tools stay, as they slow what becomes busy later)
            if now.programs, kept.isEmpty {
                groups.removeValue(forKey: g.app)
                save()
                lock.unlock()
                continue
            }
            let keptRefused = now.refused.filter { Self.same($0.key, $0.value) }.merging(refused) { a, _ in a }
            if kept != now.slowed || keptRefused != now.refused {
                now.slowed = kept; now.refused = keptRefused
                groups[g.app] = now
                save()
            }
            lock.unlock()
        }
        return notes
    }

    /// Sets back `roots` still running, then everything they started, except what `heldElsewhere` names. The roots first,
    /// so what they start from then on is at full speed; then what's under them, looked for again until nothing is new.
    /// Chosen by who started it, never by its priority now: macOS reports a program that is just starting at normal
    /// priority, though it inherited the slower speed. Setting one that was never slowed changes nothing. `done`: what was
    /// set; `back`: how many of those were slow as far as can be told; `failed`: what macOS wouldn't set back. `leave`:
    /// not set, and not looked under.
    /// `slowedAt`: when a root was slowed (seconds since 1970), for a root whose slowing is known and unbroken. What started
    /// under it more than a second before that can't have inherited the slower speed (whoever slowed it, it wasn't this),
    /// so it is not set, and nor is what is under it.
    private static func letGo(_ roots: [Int32: Double], set: (pid_t, Bool) -> Bool, heldElsewhere: Set<pid_t>, leave: Set<pid_t> = [],
                              slowedAt: [Int32: Double] = [:])
        -> (done: [Int32: Double], back: Int, failed: [Int32: Double], skipped: Set<pid_t>) {
        var skipped = Set<pid_t>()
        var done: [Int32: Double] = [:], failed: [Int32: Double] = [:], back = 0
        let alive = roots.filter { same($0.key, $0.value) && !leave.contains($0.key) }
        for (p, st) in alive where !heldElsewhere.contains(p) {
            if set(p, false) { done[p] = st; back += 1 } else { failed[p] = st }
        }
        var seen = Set(alive.keys)
        // a few looks are plenty; a limit, so a tool that never stops starting programs can't hold this up
        for _ in 0..<8 {
            let parent = parents()
            let new = descendants(of: seen, parent: parent.filter { !leave.contains($0.key) }).subtracting(seen).subtracting(skipped)
            if new.isEmpty { break }
            seen.formUnion(new)
            for p in new.subtracting(heldElsewhere) {
                guard let st = startTime(p) else { continue }
                // started before the root it is under was slowed: not inherited, so not ours to set back
                // (or under one that started before: that one isn't slowed by it, so what is under it isn't either)
                if !slowedAt.isEmpty {
                    var chain = [p], q = parent[p] ?? 0, hops = 0
                    while q > 1, alive[q] == nil, hops < 64 { chain.append(q); q = parent[q] ?? 0; hops += 1 }
                    if let at = slowedAt[q], chain.contains(where: { (startTime($0) ?? .infinity) < at - 1 }) { skipped.insert(p); continue }
                }
                let slow = (Proc.schedulingPriority(p) ?? 99) <= 4
                if set(p, false) { done[p] = st; if slow { back += 1 } }
                // refused (another user's program, say) counts only if it is slow
                else if slow { failed[p] = st }
            }
        }
        return (done, back, failed, skipped)
    }

    /// Under the lock.
    private func note(again done: [Int32: Double], app: pid_t, leave: Set<pid_t>) {
        guard !done.isEmpty else { return }
        let before = again[app]
        again[app] = (Date(), (before?.programs ?? [:]).merging(done) { _, new in new }, (before?.leave ?? []).union(leave).subtracting(done.keys))
        let again = wake         // under the lock, as `note` is
        DispatchQueue.global().async { again?() }
    }

    /// Programs run cooler one by one (the watcher's own lines), back for good: `roots` still running and everything they
    /// started, except `leave` (held slow by something else) and what those started; set back once more a moment later,
    /// as a release is (`again`, under the lowest of the roots' numbers). The roots macOS accepted, and how many programs
    /// it kept slow.
    func setBack(_ roots: [Int32: Double], set: (pid_t, Bool) -> Bool, leave: Set<pid_t>, slowedAt: [Int32: Double] = [:]) -> (accepted: Set<pid_t>, kept: Int) {
        guard let first = roots.keys.min() else { return ([], 0) }
        let r = Self.letGo(roots, set: set, heldElsewhere: [], leave: leave, slowedAt: slowedAt)
        lock.lock(); defer { lock.unlock() }
        // what was left alone is left alone the second time too
        note(again: r.done, app: first, leave: leave.union(r.skipped))
        return (Set(r.done.keys).intersection(roots.keys), r.failed.count)
    }

    /// Every program an app's tools hold slow now (not one being set back).
    var held: Set<pid_t> { lock.lock(); defer { lock.unlock() }; return Set(groups.values.filter { !$0.releasing }.flatMap { $0.slowed.keys }) }

    /// The second setting back, for each release `after` or more ago. Under the lock throughout, so tools being slowed
    /// again aren't set back after it; `set(_, false)` must not call back into this store.
    func setBackAgain(set: (pid_t, Bool) -> Bool, heldElsewhere: Set<pid_t>, after: TimeInterval, listIsStale: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        for (app, a) in again where Date().timeIntervalSince(a.at) >= after {
            // at a quit the list still names the lines just set back (kept until then); what is set back here was ours, and
            // anything slowed since was taken off by `willSlow`
            _ = Self.letGo(a.programs, set: set, heldElsewhere: listIsStale ? heldElsewhere.subtracting(a.programs.keys) : heldElsewhere,
                           leave: listIsStale ? a.leave : a.leave.union(heldElsewhere))
            again.removeValue(forKey: app)
        }
    }

    /// Back to full speed: each program in the record still running (the same one: its start time matches) and everything
    /// it started, except what `heldElsewhere` names (its own Run it cooler, or a rule). Set back first; the record keeps
    /// only what macOS wouldn't set back, and goes when that's nothing. How many were set back, and how many macOS kept
    /// slow; nil when there was no record.
    @discardableResult
    public func release(app: pid_t, set: (pid_t, Bool) -> Bool, heldElsewhere: Set<pid_t> = []) -> (back: Int, failed: Int)? {
        // marked first, under the lock, so a sample running now adds nothing it would then miss
        lock.lock()
        groups[app]?.releasing = true
        let found = groups[app]
        if found != nil { save() }
        lock.unlock()
        guard let g = found else { return nil }
        // what a held program started is its own, as is the program
        let r = Self.letGo(g.slowed, set: set, heldElsewhere: heldElsewhere, leave: heldElsewhere)
        lock.lock()
        note(again: r.done, app: app, leave: heldElsewhere)
        if r.failed.isEmpty { groups.removeValue(forKey: app) }
        else if var now = groups[app] { now.slowed = r.failed; groups[app] = now }
        save()
        lock.unlock()
        return (r.back, r.failed.count)
    }

    /// Every app's tools back to full speed: when Cool Head quits, and when it starts after a crash left a record. No
    /// sample may follow, so it waits a moment and sets them back again itself. How many programs were set back.
    @discardableResult
    public func releaseAll(set: (pid_t, Bool) -> Bool, heldElsewhere: Set<pid_t> = []) -> (back: Int, failed: Int) {
        let total = all.reduce((0, 0)) { t, g in
            let r = release(app: g.app, set: set, heldElsewhere: heldElsewhere)
            return (t.0 + (r?.back ?? 0), t.1 + (r?.failed ?? 0))
        }
        if settingBackAgain {
            usleep(300_000)
            setBackAgain(set: set, heldElsewhere: heldElsewhere, after: 0, listIsStale: true)
        }
        return total
    }

    /// How many of the app's recorded tools are still running, for the line at the top of the panel.
    public func running(_ g: Group) -> Int { g.slowed.filter { p, st in Self.startTime(p).map { abs($0 - st) < 1 } ?? false }.count }
}
