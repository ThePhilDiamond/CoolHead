import Foundation

/// Cool Head watching itself against its own limits (Overhead), from inside the app, and the card it shows about itself.
///
/// Some of Cool Head's own work is meant to be heavy for a while: the first look after launch, a network test, a scan in
/// Cleaner, the storage scan, reading the hardware report, an update, restarting Chrome, and holding an app to a CPU
/// limit. Each marks itself as it runs (Tasks), so the watch knows rather than guesses which time was such work, and any
/// stretch in which one ran is set aside, as is any stretch with a window of Cool Head's open: the limits are for Cool
/// Head's background work alone. So a task someone started never shows this card, and the card never asks for a restart
/// in the middle of one.
extension Overhead {
    /// Cool Head's own tasks that are meant to be heavy, while they run. Safe from any thread.
    ///
    /// Lifetime: a task is added by `begin` and taken off by `end`, on every path (`during` does both); `take`, called once
    /// a reading by the Watcher, returns the tasks running now and those that ended since the last `take`, then forgets
    /// the ended ones. So a task that starts and ends between two readings still sets that stretch aside.
    public final class Tasks: @unchecked Sendable {
        public static let shared = Tasks()
        private let lock = NSLock()
        private var running: [Int: String] = [:]
        private var ended: [String] = []
        private var next = 0

        public init() {}

        /// Marks a task as running, by what the watch's Nerdy stuff calls it ("a network test ran"); `end` takes the token.
        public func begin(_ name: String) -> Int {
            lock.lock(); defer { lock.unlock() }
            next += 1
            running[next] = name
            return next
        }

        /// Marks the task done. A token already ended, or never given, changes nothing.
        public func end(_ token: Int) {
            lock.lock(); defer { lock.unlock() }
            if let name = running.removeValue(forKey: token) { ended.append(name) }
        }

        /// Runs `work` as a task, ending it however `work` ends.
        public func during<T>(_ name: String, _ work: () throws -> T) rethrows -> T {
            let token = begin(name)
            defer { end(token) }
            return try work()
        }

        /// Runs `work` as a task, ending it however `work` ends, after any wait inside it.
        public func during<T>(_ name: String, async work: () async throws -> T) async rethrows -> T {
            let token = begin(name)
            defer { end(token) }
            return try await work()
        }

        /// The tasks running now.
        public var now: [String] { lock.lock(); defer { lock.unlock() }; return running.keys.sorted().compactMap { running[$0] } }

        /// The tasks running now and those that ended since the last call, each once; the ended ones are then forgotten.
        public func take() -> [String] {
            lock.lock(); defer { lock.unlock() }
            var out: [String] = []
            for name in ended + running.keys.sorted().compactMap({ running[$0] }) where !out.contains(name) { out.append(name) }
            ended = []
            return out
        }
    }

    /// Cool Head's own figures over the last half hour, judged against its limits with the time set aside left out, and
    /// whether its card shows. Fed one reading at a time by the Watcher (every 10 seconds); every value here lives only
    /// as long as the app runs.
    ///
    /// When it shows (approved 2 December 2026): with at least 10 minutes of counted time in the half hour, CPU on average
    /// at or over 2% of one core over the counted time, or three counted minutes at or over 8%; memory at or over 150 MB
    /// at a counted reading; or graphics-chip time in two counted stretches running. A single busy minute alone does not
    /// show it. It goes once Cool Head has been back under every limit for 10 minutes.
    public struct SelfCheck {
        public static let window: Double = 30 * 60
        public static let judgeAfter: Double = 10 * 60
        public static let clearAfter: Double = 10 * 60
        public static let busyMinutes = 3
        public static let gpuStretches = 2

        public enum Reason: String { case cpu, memory, graphics }

        /// What Cool Head used between two readings, and why it was set aside, if it was (empty: counted).
        public struct Stretch: Equatable {
            public let end: Double
            public let seconds: Double
            public let cpu: Double
            /// Graphics-chip time, in nanoseconds; nil when the reading at either end had no figures.
            public let gpu: UInt64?
            public let aside: [String]
            public var counted: Bool { aside.isEmpty }
        }

        public private(set) var stretches: [Stretch] = []
        /// Memory at the latest reading, and whether it was at or over the limit at the latest counted reading.
        public private(set) var footprint: UInt64 = 0
        var memoryOver = false
        /// The limit the card is about while it shows; nil while it does not.
        public private(set) var showing: Reason?
        /// When Cool Head was first back under every limit while the card showed.
        var underSince: Double?
        var last: (time: Double, cpu: Double)?
        /// Each of Cool Head's connections to the graphics chip, by its number, with its time at the reading before; nil
        /// when that reading had no figures.
        var chip: [UInt64: UInt64]?

        public init() {}

        /// Adds a reading taken `time` seconds in, on a clock that only moves forward: Cool Head's CPU seconds since it
        /// started, its memory, its connections to the graphics chip (nil when this reading had none to give), and what
        /// set the time since the reading before aside (a window open, a task of its own).
        public mutating func add(time: Double, cpuSeconds: Double, footprint: UInt64, gpu: [UInt64: UInt64]?, aside: [String]) {
            self.footprint = footprint
            defer { last = (time, cpuSeconds); chip = gpu }
            guard let l = last, time > l.time else { return }
            var used: UInt64?
            if let now = gpu, let before = chip {
                // each connection apart: one that closed takes only its own time with it; one opened since counts whole
                used = now.reduce(0) { sum, c in sum + (before[c.key].map { c.value > $0 ? c.value - $0 : 0 } ?? c.value) }
            }
            stretches.append(Stretch(end: time, seconds: time - l.time, cpu: max(0, cpuSeconds - l.cpu), gpu: used, aside: aside))
            stretches.removeAll { $0.end <= time - SelfCheck.window }
            if aside.isEmpty { memoryOver = footprint >= Overhead.memoryBytes }
            guard countedSeconds >= SelfCheck.judgeAfter else { return }
            if let r = over {
                showing = r; underSince = nil
            } else if showing != nil {
                // back under since the reading before this one: the start of the first stretch under every limit
                let since = underSince ?? l.time
                underSince = since
                if time - since >= SelfCheck.clearAfter { showing = nil; underSince = nil }
            }
        }

        var counted: [Stretch] { stretches.filter(\.counted) }
        public var countedSeconds: Double { counted.reduce(0) { $0 + $1.seconds } }
        /// CPU on average over the counted time, as a share of one core.
        public var average: Double? { let s = countedSeconds; return s > 0 ? counted.reduce(0) { $0 + $1.cpu } / s : nil }

        /// Counted minutes at or over the minute limit, none overlapping another: from each reading in turn, the run of
        /// counted stretches lasting a minute or just over (time set aside ends a run), as `Overhead.Watch.busiestMinute`
        /// finds its minute; one over the limit is counted and the next is looked for after it. Wherever the half hour
        /// happens to start, a busy minute is found whole.
        public var busyMinuteCount: Int {
            var i = 0, count = 0
            while i < stretches.count {
                var s = 0.0, c = 0.0, j = i, whole = false
                while j < stretches.count, stretches[j].counted {
                    s += stretches[j].seconds; c += stretches[j].cpu; j += 1
                    if s >= Overhead.minute { whole = true; break }
                }
                if whole && c / s >= Overhead.minuteCPU { count += 1; i = j } else { i += 1 }
            }
            return count
        }

        /// Graphics-chip time in each of the last stretches, counted and running, with no time set aside between them.
        public var graphicsOver: Bool {
            let tail = stretches.suffix(SelfCheck.gpuStretches)
            return tail.count == SelfCheck.gpuStretches && tail.allSatisfy { $0.counted && ($0.gpu ?? 0) > Overhead.gpuNanoseconds }
        }

        /// The limit Cool Head is past now, if any: CPU first, then memory, then the graphics chip.
        public var over: Reason? {
            if let a = average, a >= Overhead.averageCPU { return .cpu }
            if busyMinuteCount >= SelfCheck.busyMinutes { return .cpu }
            if memoryOver { return .memory }
            if graphicsOver { return .graphics }
            return nil
        }

        /// What was set aside, by why, in seconds; a stretch with two reasons counts toward each.
        public var setAside: [(why: String, seconds: Double)] {
            var out: [(why: String, seconds: Double)] = []
            for st in stretches {
                for why in st.aside {
                    if let i = out.firstIndex(where: { $0.why == why }) { out[i].seconds += st.seconds } else { out.append((why, st.seconds)) }
                }
            }
            return out
        }

        /// The figures, for the card's Nerdy stuff and its case report: each beside its limit, what was set aside, and the rule.
        public var lines: [String] {
            let watched = stretches.reduce(0) { $0 + $1.seconds }
            var out = ["Watched: the last \(Fmt.duration(watched)), \(Fmt.duration(countedSeconds)) of it counted"]
            out.append("CPU on average, counted time: " + (average.map { pct($0) + " of one core" } ?? "not measured") + " (limit \(limit(Overhead.averageCPU)))")
            out.append("Counted minutes at or over \(limit(Overhead.minuteCPU)) of one core: \(busyMinuteCount) (the card shows at \(SelfCheck.busyMinutes))")
            out.append("Memory: \(Fmt.bytes(footprint)) now (limit \(Fmt.bytes(Overhead.memoryBytes)))")
            let gpu = counted.compactMap(\.gpu).reduce(0, +)
            out.append("Graphics chip, counted time: " + (counted.contains { $0.gpu != nil } ? (gpu == 0 ? "none" : String(format: "%.1f ms", Double(gpu) / 1e6)) : "not measured")
                       + " (limit: none)")
            for a in setAside { out.append("Set aside: \(Fmt.duration(a.seconds)) while \(a.why)") }
            out.append("Rule: Cool Head leaves out any time its panel or another of its windows was open, or one of its own tasks ran,"
                       + " so a task you started is never cut short.")
            return out
        }

        func pct(_ share: Double) -> String { String(format: "%.2f%%", share * 100) }
        func limit(_ share: Double) -> String { String(format: "%g%%", share * 100) }

        /// The card while it shows: what Cool Head is past, and the options to restart it, quit it, or send the case.
        public func card(version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") -> LiveCard? {
            guard let r = showing else { return nil }
            // the card template (docs/CARD-TEMPLATE.md): subject, reading, and verdict make the headline; how Cool Head
            // knows, then what it means, the explanation
            let t: CardTemplate
            switch r {
            case .cpu:
                t = CardTemplate("Cool Head", .words("is working harder than its own limit"), .moreThanUsual,
                                 evidence: ["Cool Head keeps its own work small, so it does not add heat or use your battery."],
                                 effect: ["In the last 30 minutes it used more than that."])
            case .memory:
                t = CardTemplate("Cool Head", .words("is using more memory than its own limit"), .moreThanUsual,
                                 evidence: ["Cool Head uses \(Fmt.bytes(footprint)) of memory, and its limit is \(Fmt.bytes(Overhead.memoryBytes))."],
                                 effect: ["A restart gives that memory back."])
            case .graphics:
                t = CardTemplate("Cool Head", .words("is using the graphics chip while its panel is closed"), .moreThanUsual,
                                 evidence: ["With its panel closed, Cool Head draws nothing, so this is a fault in Cool Head."])
            }
            let fixes = [
                Fix(id: "restart", title: "Restart Cool Head", consequence: "This frees the memory Cool Head holds and ends any work stuck in it. Cool Head opens again at once.",
                    kind: .restartCoolHead, recommended: true),
                Fix(id: "quit", title: "Quit Cool Head", consequence: "Use this only if you no longer want Cool Head to watch your Mac.", kind: .quitCoolHead),
                Fix(id: "share", title: "Send this case", consequence: "This shows you the figures Cool Head saw, with no names. You choose whether to send them.", kind: .share),
            ]
            var lc = LiveCard(id: "self-\(r.rawValue)", pid: nil, card: Card(state: .unknown, t, fixes: fixes),
                              details: lines)
            lc.causeKey = "coolhead-self"
            lc.displaySubject = "Cool Head"
            lc.reportSubject = "Cool Head"
            let mac = ProcessInfo.processInfo.operatingSystemVersion
            lc.report = ("Cool Head \(version) past its own \(r == .cpu ? "CPU" : r == .memory ? "memory" : "graphics chip") limit",
                         (["Cool Head \(version), macOS \(mac.majorVersion).\(mac.minorVersion).\(mac.patchVersion)", ""] + lines).joined(separator: "\n"))
            return lc
        }
    }
}
