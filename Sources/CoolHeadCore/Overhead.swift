import CoreGraphics
import Darwin
import Foundation

/// Cool Head's own limits on the Mac it runs on (approved 1 December 2026), and the watch that checks a running Cool Head
/// against them. DESIGN.md and CONTRIBUTING.md cite these; `coolhead overhead` runs the watch.
///
/// Each CPU limit is a share of one core, so it means the same on every Mac: the same work is a larger share of a Mac with
/// few cores (an Intel MacBook Air has 4 threads), but the same share of one core. Before they were set, the installed
/// 0.22.0 on an 8-core M2, under heavy load with the panel closed, used 1.34% of one core over an hour, about 4% in its
/// busiest minute, 71 MB of memory at most, and no graphics-chip time; the limits leave room for the work Cool Head is
/// being built to do. CPU and the graphics chip are judged with the panel closed; the panel's own limit comes once it has
/// been measured in the running app.
public enum Overhead {
    /// CPU on average with the panel closed, as a share of one core.
    public static let averageCPU = 0.02
    /// CPU in any one minute with the panel closed, as a share of one core.
    public static let minuteCPU = 0.08
    /// Memory at its highest (the physical footprint, what Activity Monitor calls Memory), in MB as Activity Monitor and
    /// the panel count them: 1,048,576 bytes.
    public static let memoryBytes: UInt64 = 150 * 1_048_576
    /// Graphics-chip time with the panel closed: none.
    public static let gpuNanoseconds: UInt64 = 0
    /// Cool Head for Chrome's own process, its resident memory at its highest in the Extension load check (a test Chrome
    /// on Linux with 10 tabs for 5 minutes; Extension/chrome/tools/measure-load.mjs), in MB of 1,048,576 bytes. It read
    /// 162 MB when the check was added (#195). Written as plain digits (no underscores or arithmetic), as the check reads it.
    public static let extensionMemoryMB = 250
    /// The app and Cool Head for Chrome together, in MB as Finder counts them: a million bytes.
    public static let sizeBytes: UInt64 = 50_000_000

    /// How often a watch reads Cool Head's figures, and how often between readings it looks for an open window, in seconds.
    public static let every: Double = 5
    public static let look: Double = 1
    /// A minute, as the busiest minute counts it: readings every 5 seconds can land a little under 60 seconds apart.
    static let minute: Double = 60 - 0.5

    // MARK: finding Cool Head

    /// Where each of Cool Head's programs sits in its app: the app, and the helper Chrome starts for Cool Head for Chrome,
    /// both of which run on their own. Any other program there, such as a command-line tool, runs only when
    /// someone types it, so it is not Cool Head's own load.
    static let app = "/Contents/MacOS/Cool Head"
    static let parts = [app, "/Contents/Helpers/coolhead-chrome-host"]

    /// The app a program belongs to, if it is one of Cool Head's: "/Applications/Cool Head.app".
    public static func bundle(of path: String) -> String? {
        for part in parts where path.hasSuffix(part) {
            let b = String(path.dropLast(part.count))
            if b.hasSuffix(".app") { return b }
        }
        return nil
    }

    /// A path with its links followed, as the kernel reports a running program's path ("/tmp" is "/private/tmp").
    public static func resolvedPath(_ path: String) -> String {
        guard let r = realpath(path, nil) else { return path }
        defer { free(r) }
        return String(cString: r)
    }

    /// Every running program of Cool Head's, by the app it belongs to, leaving out the process that asks (the watch itself).
    public static func running(except me: pid_t = getpid()) -> [String: [pid_t]] {
        var out: [String: [pid_t]] = [:]
        for pid in Proc.allPIDs() where pid != me {
            if let p = Proc.path(pid), let b = bundle(of: p) { out[b, default: []].append(pid) }
        }
        return out
    }

    /// The apps, of those running programs, whose app itself is running (not only its Chrome helper or command).
    public static func apps(_ running: [String: [pid_t]]) -> [String] {
        running.filter { b, pids in pids.contains { Proc.path($0) == b + app } }.keys.sorted()
    }

    // MARK: one reading

    /// One of Cool Head's processes at one moment.
    public struct Part {
        public let pid: pid_t
        public let started: Date
        public let cpuSeconds: Double
        public let footprint: UInt64
        public let peakFootprint: UInt64
        /// Graphics-chip time used through each of its connections to the chip, by connection, in nanoseconds; nil when
        /// this Mac did not say how much each program uses.
        public let gpu: [UInt64: UInt64]?
        /// The app itself, rather than its Chrome helper or command.
        public let isApp: Bool

        public init(pid: pid_t, started: Date, cpuSeconds: Double, footprint: UInt64, peakFootprint: UInt64, gpu: [UInt64: UInt64]?, isApp: Bool) {
            self.pid = pid; self.started = started; self.cpuSeconds = cpuSeconds; self.footprint = footprint
            self.peakFootprint = peakFootprint; self.gpu = gpu; self.isApp = isApp
        }
    }

    /// One reading of the given app's running programs: the figures of each, and the programs still running whose
    /// figures could not be read (said, never dropped as if they had quit). Graphics-chip times come from one reading of
    /// every connection to the chip (see GPU.connections): a Mac whose graphics driver publishes them always has some
    /// (macOS draws the screen), so none at all means this Mac did not say, or could not be asked, this time; and a reading
    /// that left out a connection it could not read (`skipped`, see GPU.reading) is taken as one without figures.
    public static func read(app bundle: String, pids: [pid_t], gpu chip: [UInt64: (pid: pid_t, time: UInt64)], skipped: Int = 0)
        -> (parts: [Part], unread: [pid_t], unreadApp: Bool) {
        var parts: [Part] = [], unread: [pid_t] = [], unreadApp = false, byPID: [pid_t: [UInt64: UInt64]] = [:]
        for (id, c) in chip { byPID[c.pid, default: [:]][id] = c.time }
        for pid in pids {
            guard let u = Proc.usage(pid), let b = Proc.bsd(pid) else {
                // still one of Cool Head's programs: it is running, and could not be read
                if let path = Proc.path(pid), Overhead.bundle(of: path) != nil {
                    unread.append(pid)
                    if path == bundle + app { unreadApp = true }
                }
                continue
            }
            // a graphics connection whose figures could not be read is left out by GPU.connections, so it counts as none
            parts.append(Part(pid: pid, started: b.start, cpuSeconds: u.cpuSeconds, footprint: u.footprint, peakFootprint: u.peakFootprint,
                              gpu: chip.isEmpty || skipped > 0 ? nil : byPID[pid] ?? [:], isApp: Proc.path(pid) == bundle + app))
        }
        return (parts, unread, unreadApp)
    }

    /// Whether any of these processes has a window on screen: for the app, its panel (its status item belongs to macOS,
    /// so it is not counted), or a window opened from it, such as About. Reading the list of windows needs no permission;
    /// only their names would, and they are not read.
    public static func windowOpen(_ pids: Set<pid_t>) -> Bool {
        onScreen().contains { counts($0, pids) }
    }

    /// Every window on screen, as the window list gives it.
    public static func onScreen() -> [[String: Any]] {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    }

    /// Whether a window counts as one of these processes' open windows: theirs, and not at the menu bar's own level, where
    /// on some versions of macOS (15, on CI) the menu bar icon's window belongs to the app itself and is always there.
    public static func counts(_ window: [String: Any], _ pids: Set<pid_t>) -> Bool {
        guard let owner = window[kCGWindowOwnerPID as String] as? Int32, pids.contains(owner) else { return false }
        return (window[kCGWindowLayer as String] as? Int).map { $0 != menuBarLevel } ?? true
    }
    static let menuBarLevel = Int(CGWindowLevelForKey(.statusWindow))

    /// A process's windows on screen, one line each: its level, size, and whether it counts as open (for `coolhead
    /// overhead --windows`, so a CI log shows what the watch saw).
    public static func windowLines(_ pids: Set<pid_t>) -> [String] {
        onScreen().filter { ($0[kCGWindowOwnerPID as String] as? Int32).map(pids.contains) ?? false }.map { w in
            let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
            return "level \(w[kCGWindowLayer as String] as? Int ?? -1), \(b["Width"] ?? "?") by \(b["Height"] ?? "?") points: "
                + (counts(w, pids) ? "counts as open" : "the menu bar icon, not counted")
        }
    }

    // MARK: the watch

    /// Cool Head's figures over a while: what it used between each reading and the next, whether a window was open during
    /// it, and its memory. CPU and graphics-chip time are counted for the panel closed and open apart.
    public struct Watch {
        /// One stretch between two readings.
        public struct Stretch: Equatable {
            public let seconds: Double
            public let cpu: Double
            public let gpu: UInt64
            /// A window of Cool Head's was seen open at some point in it (at either reading, or a look between).
            public let open: Bool
        }

        public private(set) var stretches: [Stretch] = []
        public private(set) var readings = 0
        /// Memory now (all Cool Head's processes together), and the highest it has been: the sum of each process's highest
        /// since it started, the most it can have been at once.
        public private(set) var footprint: UInt64 = 0
        public private(set) var peak: UInt64 = 0
        /// Readings that came with graphics-chip figures. None at all is a Mac that does not say how much of its graphics
        /// chip each program uses: the limit is not checked, and the watch says so. Some without them is a reading that
        /// failed on a Mac that does say: the watch is not judged. Graphics time measured counts either way.
        public private(set) var gpuReadings = 0
        public var gpuRead: Bool { gpuReadings == readings }
        /// Readings in which a program of Cool Head's was running but could not be read, or was missing from the list of
        /// processes and came back. Its figures are kept, so what it used is counted at the next reading that reads it;
        /// any at all and the watch is not judged.
        public private(set) var unreadReadings = 0
        public private(set) var appAtEnd = false
        /// Every app process seen: more than one means Cool Head quit and opened again while watched.
        public private(set) var appPIDs: Set<pid_t> = []
        public private(set) var otherPIDs: Set<pid_t> = []
        /// Every program's latest figures, kept for the whole watch, and the programs in the reading before, read or not.
        var known: [pid_t: Part] = [:]
        var present: Set<pid_t> = []
        /// Each connection to the graphics chip's latest figure, kept for the whole watch, so a connection left out of one
        /// reading counts only what it used since it was last seen; and the processes whose connections have been read
        /// once, so one first read late is not taken for new connections.
        var chipSeen: [UInt64: UInt64] = [:]
        var chipRead: Set<pid_t> = []
        var lastTime: Double?
        var lastWall: Date?

        public init() {}

        /// Adds a reading taken `time` seconds into the watch (on a clock that only moves forward) at `wall`, the time of
        /// day; `open` says whether a window was seen open since the reading before; `unread` are programs running whose
        /// figures could not be read, and `unreadApp` says the app is one of them.
        public mutating func add(_ parts: [Part], unread: [pid_t] = [], unreadApp: Bool = false, time: Double, wall: Date, open: Bool) {
            var cpu = 0.0, gpu: UInt64 = 0, missed = !unread.isEmpty
            for p in parts {
                let seen = known[p.pid]?.started == p.started
                // left out of the reading before and back: what it used meanwhile counts now, and the gap is said
                if seen && !present.contains(p.pid) { missed = true }
                // started since the reading before: everything it used was used while watched
                let new = !seen && lastWall.map { p.started >= $0 } == true
                if seen { cpu += max(0, p.cpuSeconds - (known[p.pid]?.cpuSeconds ?? p.cpuSeconds)) } else if new { cpu += p.cpuSeconds }
                // running at the reading before but first seen now: it was left out of it, so what it used meanwhile is lost
                if !seen && !new { chipRead.remove(p.pid); if readings > 0 { missed = true } }
                // each connection to the chip apart: one that closes takes only its own time with it, and one opened while
                // watched (by a new process, or by one whose connections were read before) counts whole
                if let b = p.gpu {
                    for (id, t) in b {
                        if let old = chipSeen[id] { if t > old { gpu += t - old } } else if new || chipRead.contains(p.pid) { gpu += t }
                        chipSeen[id] = t
                    }
                    chipRead.insert(p.pid)
                }
                if p.isApp { appPIDs.insert(p.pid) } else { otherPIDs.insert(p.pid) }
            }
            if !parts.isEmpty && parts.allSatisfy({ $0.gpu != nil }) { gpuReadings += 1 }
            if let t = lastTime { stretches.append(Stretch(seconds: max(0, time - t), cpu: cpu, gpu: gpu, open: open)) }
            readings += 1
            footprint = parts.reduce(0) { $0 + $1.footprint }
            // the kernel's highest, or what it uses now if that were ever more
            peak = max(peak, parts.reduce(0) { $0 + max($1.peakFootprint, $1.footprint) })
            if missed { unreadReadings += 1 }
            appAtEnd = parts.contains(where: \.isApp) || unreadApp
            for p in parts { known[p.pid] = p }
            present = Set(parts.map(\.pid) + unread)
            lastTime = time
            lastWall = wall
        }

        func total(open: Bool) -> (seconds: Double, cpu: Double, gpu: UInt64) {
            stretches.filter { $0.open == open }.reduce((0, 0, 0)) { ($0.0 + $1.seconds, $0.1 + $1.cpu, $0.2 + $1.gpu) }
        }

        public var seconds: Double { stretches.reduce(0) { $0 + $1.seconds } }
        /// Seconds watched with the panel closed, and open.
        public var closedSeconds: Double { total(open: false).seconds }
        public var openSeconds: Double { total(open: true).seconds }
        /// CPU on average with the panel closed, and open, as a share of one core; nil when it was never so.
        public var averageClosed: Double? { let t = total(open: false); return t.seconds > 0 ? t.cpu / t.seconds : nil }
        public var averageOpen: Double? { let t = total(open: true); return t.seconds > 0 ? t.cpu / t.seconds : nil }
        public var gpuClosed: UInt64 { total(open: false).gpu }
        public var gpuOpen: UInt64 { total(open: true).gpu }

        /// The busiest minute with the panel closed, as a share of one core: of every run of stretches with the panel
        /// closed throughout, starting at each reading and lasting a minute or just over, the highest; nil when the panel
        /// was never closed for a minute together.
        public var busiestMinute: Double? {
            var best: Double?
            for i in stretches.indices {
                var s = 0.0, c = 0.0
                for st in stretches[i...] {
                    if st.open { break }
                    s += st.seconds; c += st.cpu
                    if s >= Overhead.minute { best = max(best ?? 0, c / s); break }
                }
            }
            return best
        }

        /// Why the figures cannot be judged against the limits, if they cannot.
        public var unjudged: String? {
            if unreadReadings > 0 {
                return "In \(unreadReadings) of its \(readings) readings, one of its programs was running but could not be read, so its figures may be short."
            }
            if appPIDs.isEmpty { return "Cool Head was not running." }
            if !appAtEnd { return "Cool Head quit while it was watched." }
            if appPIDs.count > 1 { return "Cool Head quit and opened again while it was watched." }
            if gpuReadings > 0 && !gpuRead {
                return "The graphics chip could not be read in \(readings - gpuReadings) of its \(readings) readings, on a Mac that says how much of it each program uses."
            }
            if seconds < Overhead.minute { return "It was watched for under a minute." }
            if busiestMinute == nil { return "Its panel was never closed for a whole minute, and the limits are for the panel closed." }
            return nil
        }

        /// Each limit the figures are past, in a line; none when every one is kept (or the figures cannot be judged).
        public var over: [String] {
            var out: [String] = []
            if let a = averageClosed, a >= Overhead.averageCPU {
                out.append("CPU on average: \(percentText(a)) of one core, at or over the limit of \(limit(Overhead.averageCPU)).")
            }
            if let m = busiestMinute, m >= Overhead.minuteCPU {
                out.append("CPU in its busiest minute: \(percentText(m)) of one core, at or over the limit of \(limit(Overhead.minuteCPU)).")
            }
            if peak >= Overhead.memoryBytes {
                out.append("Memory at its highest: \(Fmt.bytes(peak)), at or over the limit of \(Fmt.bytes(Overhead.memoryBytes)).")
            }
            // graphics time measured counts even when some readings lacked figures
            if gpuClosed > Overhead.gpuNanoseconds {
                out.append("Graphics chip with the panel closed: \(millisecondsText(gpuClosed)), and the limit is none.")
            }
            return out
        }

        /// What was measured, in lines, each beside its limit.
        public var lines: [String] {
            var out: [String] = []
            let watched = "\(Fmt.duration(seconds)) watched"
                + (openSeconds > 0 ? ", \(Fmt.duration(openSeconds)) of it with a window open (its panel, mostly)" : "")
            out.append(watched)
            out.append("CPU on average, panel closed: " + (averageClosed.map { "\(percentText($0)) of one core" } ?? "not measured")
                       + " (limit \(limit(Overhead.averageCPU)))")
            out.append("CPU in its busiest minute, panel closed: " + (busiestMinute.map { "\(percentText($0)) of one core" } ?? "not measured: closed for under a minute together")
                       + " (limit \(limit(Overhead.minuteCPU)))")
            if let o = averageOpen { out.append("CPU on average, a window open: \(percentText(o)) of one core (no limit yet)") }
            out.append("Memory: \(Fmt.bytes(footprint)) now, \(Fmt.bytes(peak)) at its highest since it started (limit \(Fmt.bytes(Overhead.memoryBytes)))")
            if gpuReadings > 0 {
                out.append("Graphics chip, panel closed: \(gpuClosed == 0 ? "none" : millisecondsText(gpuClosed)) (limit: none)"
                           + (gpuRead ? "" : ", measured in \(gpuReadings) of its \(readings) readings"))
                if openSeconds > 0 { out.append("Graphics chip, a window open: \(gpuOpen == 0 ? "none" : millisecondsText(gpuOpen)) (no limit yet)") }
            } else {
                out.append("Graphics chip: not measured, since this Mac did not say how much of it each program used")
            }
            return out
        }

        /// Whether the watch can be judged and is within every limit it measures.
        public var passes: Bool { unjudged == nil && over.isEmpty }

        /// The verdict, in lines: why it cannot be judged, each limit passed, or the limits it kept, naming any it could not
        /// measure. The size limit is not a watch's to check.
        public var verdict: [String] {
            if let why = unjudged { return ["Not judged: \(why)"] }
            if !over.isEmpty { return ["Past a limit:"] + over.map { "  " + $0 } }
            return [gpuRead ? "Within its limits for CPU, memory, and the graphics chip."
                    : "Within its limits for CPU and memory. The graphics chip was not measured, so its limit was not checked."]
        }

        /// A measured share, to a hundredth of a percent ("1.34%"), and a limit as it was set ("2%").
        func percentText(_ share: Double) -> String { String(format: "%.2f%%", share * 100) }
        func limit(_ share: Double) -> String { String(format: "%g%%", share * 100) }
        func millisecondsText(_ ns: UInt64) -> String { ns < 100_000 ? "under 0.1 ms of its time" : String(format: "%.1f ms of its time", Double(ns) / 1e6) }
    }
}
