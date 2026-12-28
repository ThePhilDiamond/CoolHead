import Foundation

/// Cool Head watching itself against its own limits (Overhead), from inside the app, and the card it shows about itself.
///
/// Some of Cool Head's own work is meant to be heavy for a while: the first look after launch, a network test, a scan or
/// a clean in Cleaner, the storage scan, reading the hardware report, an update, restarting Chrome, and holding an app to
/// a CPU limit. Each marks itself as it runs (Tasks), so the watch knows rather than guesses which time was such work, and
/// any stretch in which one ran is set aside (a CPU limit held: its CPU alone), as is the stretch after, while Cool Head
/// settles, and any stretch with a window of Cool Head's open: the limits are for Cool Head's background work alone. So a
/// task someone started never shows this card, the card is hidden while one runs, and Restart and Quit wait for it.
extension Overhead {
    /// Cool Head's own tasks that are meant to be heavy, while they run, and its windows while they are open. Safe from
    /// any thread.
    ///
    /// Lifetime: a task is added by `begin` and taken off by `end`, on every path (`during` does both). `take`, called
    /// once a reading by the Watcher, returns the tasks running now and those that ended since, and an ended one is
    /// returned by the next `take` too, so the reading after a task ends, while Cool Head settles, is set aside as well;
    /// then it is forgotten. A task that starts and ends between two readings still sets both aside. A task running over
    /// 30 minutes (`stuckAfter`) is taken to be stuck: from then on it sets nothing aside and holds nothing back, so a
    /// task that never ends cannot hide Cool Head from its own limits. A window's mark (`window: true`) is never stuck, and
    /// never holds back a restart (`busy`): a window open is no work a restart would cut short.
    public final class Tasks: @unchecked Sendable {
        public static let shared = Tasks()
        public static let stuckAfter: Double = 30 * 60
        /// Readings an ended task still sets aside: the one it ended in, and the one after.
        static let settleReadings = 2

        private struct Entry { let name: String; let start: Double; let window: Bool }
        private let lock = NSLock()
        private let clock: () -> Double
        private var running: [Int: Entry] = [:]
        private var ended: [(name: String, left: Int)] = []
        private var stuckSaid: Set<Int> = []
        private var next = 0

        /// `clock`: seconds on a clock that only moves forward (by default the one the Watcher reads by).
        public init(clock: @escaping () -> Double = { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000 }) {
            self.clock = clock
        }

        /// Marks a task as running, by what the watch's Nerdy stuff calls it ("a network test ran"); `end` takes the
        /// token. `window`: a window of Cool Head's open, not work.
        public func begin(_ name: String, window: Bool = false) -> Int {
            let t = clock()
            lock.lock(); defer { lock.unlock() }
            next += 1
            running[next] = Entry(name: name, start: t, window: window)
            return next
        }

        /// Marks the task done. A token already ended, or never given, changes nothing.
        public func end(_ token: Int) {
            lock.lock(); defer { lock.unlock() }
            stuckSaid.remove(token)
            guard let e = running.removeValue(forKey: token) else { return }
            if let i = ended.firstIndex(where: { $0.name == e.name }) { ended[i].left = Tasks.settleReadings } else { ended.append((e.name, Tasks.settleReadings)) }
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

        /// The tasks and windows running now, stuck or not.
        public var now: [String] { lock.lock(); defer { lock.unlock() }; return running.keys.sorted().compactMap { running[$0]?.name } }

        /// The first task running now that a restart would cut short: not a window, and not stuck; nil when there is none.
        public var busy: String? {
            let t = clock()
            lock.lock(); defer { lock.unlock() }
            return running.keys.sorted().compactMap { running[$0] }.first { !$0.window && t - $0.start < Tasks.stuckAfter }?.name
        }

        /// The tasks and windows that set this reading aside, each once: those ended since the reading before (or the one
        /// before that), and those running now, but no stuck task. Each stuck task is logged once.
        public func take() -> [String] {
            let t = clock()
            var stuck: [String] = []
            defer {
                for name in stuck {
                    NSLog("Cool Head: its own task \"%@\" has run over 30 minutes, so it is taken to be stuck: its time now counts toward Cool Head's own limits", name)
                }
            }
            lock.lock(); defer { lock.unlock() }
            var out: [String] = []
            for name in ended.map(\.name) where !out.contains(name) { out.append(name) }
            for key in running.keys.sorted() {
                guard let e = running[key] else { continue }
                if !e.window && t - e.start >= Tasks.stuckAfter {
                    if stuckSaid.insert(key).inserted { stuck.append(e.name) }
                    continue
                }
                if !out.contains(e.name) { out.append(e.name) }
            }
            ended = ended.compactMap { $0.left > 1 ? ($0.name, $0.left - 1) : nil }
            return out
        }
    }

    /// Why Restart Cool Head is not done now, if it is not: one of its own tasks runs (`busy`), which the restart would
    /// cut short; or it runs from a place it cannot open itself again from, not an app bundle, or a hidden copy macOS
    /// made (App Translocation), which `open` would open again instead of the app.
    public enum RestartRefused: Equatable { case busy(String), place }
    public static func restartRefused(busy: String?, path: String) -> RestartRefused? {
        if let b = busy { return .busy(b) }
        if !path.hasSuffix(".app") || path.contains("/AppTranslocation/") { return .place }
        return nil
    }

    /// Cool Head's own figures over the last half hour, judged against its limits with the time set aside left out, and
    /// whether its card shows. Fed one reading at a time by the Watcher (every 10 seconds); every value here lives only
    /// as long as the app runs.
    ///
    /// When it shows (approved 2 December 2026): with at least 10 minutes of counted time in the half hour, CPU on average
    /// at or over 2% of one core over the counted time, or three counted minutes at or over 8%; memory at or over 150 MB
    /// at every counted reading for 5 minutes running (memory Cool Head still holds just after a task of its own does not
    /// show it at once); or graphics-chip time in two counted stretches running. A single busy minute
    /// alone does not show it. It goes once Cool Head has been back under every limit for 10 minutes. It is judged only at
    /// a counted reading, so time set aside never shows it or takes it away.
    public struct SelfCheck {
        public static let window: Double = 30 * 60
        public static let judgeAfter: Double = 10 * 60
        public static let clearAfter: Double = 10 * 60
        public static let busyMinutes = 3
        public static let gpuStretches = 2
        public static let memoryAfter: Double = 5 * 60
        /// Watched this long with under `judgeAfter` counted for CPU (a CPU limit held most of the half hour), Cool Head's
        /// CPU cannot be judged, and the Watcher says so in its log.
        public static let cpuBlindAfter: Double = 20 * 60

        public enum Reason: String { case cpu, memory, graphics }

        /// What Cool Head used between two readings, and why it was set aside, if it was: `aside` sets aside every
        /// figure, `asideCPU` its CPU alone (a CPU limit Cool Head holds on another app costs Cool Head CPU, not memory).
        public struct Stretch: Equatable {
            public let end: Double
            public let seconds: Double
            public let cpu: Double
            /// Graphics-chip time, in nanoseconds; nil when the reading at either end had no figures.
            public let gpu: UInt64?
            public let aside: [String]
            public var asideCPU: [String] = []
            /// Counted for memory and the graphics chip.
            public var counted: Bool { aside.isEmpty }
            /// Counted for CPU.
            public var countsCPU: Bool { aside.isEmpty && asideCPU.isEmpty }
        }

        public private(set) var stretches: [Stretch] = []
        /// Memory at the latest reading.
        public private(set) var footprint: UInt64 = 0
        /// Whether memory was at or over the limit at every counted reading for `memoryAfter` running, from when (nil at a
        /// reading under, or one set aside); and the figure at the latest counted reading at or over it, which the memory
        /// card gives (nil once the card goes).
        var memoryOver = false
        var memorySince: Double?
        public private(set) var overFootprint: UInt64?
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
        /// set the time since the reading before aside (`aside`: a window open, a task of its own; `asideCPU`: its CPU
        /// alone). A reading at the same time as the one before, or earlier, adds nothing.
        public mutating func add(time: Double, cpuSeconds: Double, footprint: UInt64, gpu: [UInt64: UInt64]?, aside: [String],
                                 asideCPU: [String] = []) {
            self.footprint = footprint
            guard let l = last else { last = (time, cpuSeconds); chip = gpu; return }
            guard time > l.time else { return }
            defer { last = (time, cpuSeconds); chip = gpu }
            var used: UInt64?
            if let now = gpu, let before = chip {
                // each connection apart: one that closed takes only its own time with it; one opened since counts whole
                used = now.reduce(0) { sum, c in sum &+ (before[c.key].map { c.value > $0 ? c.value - $0 : 0 } ?? c.value) }
            }
            stretches.append(Stretch(end: time, seconds: time - l.time, cpu: max(0, cpuSeconds - l.cpu), gpu: used, aside: aside,
                                     asideCPU: asideCPU))
            stretches.removeAll { $0.end <= time - SelfCheck.window }
            // judged only at a counted reading: time set aside, and the quiet time that leaves the half hour meanwhile,
            // never show the card or take it away
            guard aside.isEmpty else { memorySince = nil; return }
            if footprint >= Overhead.memoryBytes {
                let since = memorySince ?? time
                memorySince = since
                if time - since >= SelfCheck.memoryAfter { memoryOver = true }
                if memoryOver { overFootprint = footprint }
            } else {
                memorySince = nil; memoryOver = false
            }
            guard watchedSeconds >= SelfCheck.judgeAfter else { return }
            if let r = over {
                showing = r; underSince = nil
            } else if showing != nil {
                // back under since the reading before this one: the start of the first stretch under every limit
                let since = underSince ?? l.time
                underSince = since
                if time - since >= SelfCheck.clearAfter { showing = nil; underSince = nil; overFootprint = nil }
            }
        }

        var counted: [Stretch] { stretches.filter(\.countsCPU) }
        /// Counted time for CPU.
        public var countedSeconds: Double { counted.reduce(0) { $0 + $1.seconds } }
        /// Whether Cool Head's CPU cannot be judged now: watched for `cpuBlindAfter` of the half hour, with under
        /// `judgeAfter` of it counted for CPU (a CPU limit held most of it). A CPU card then goes as any card does, once
        /// nothing it can judge is over for 10 minutes: a card stands only on a figure Cool Head can see.
        public var cpuBlind: Bool { watchedSeconds >= SelfCheck.cpuBlindAfter && countedSeconds < SelfCheck.judgeAfter }
        /// Counted time for memory and the graphics chip.
        public var watchedSeconds: Double { stretches.filter(\.counted).reduce(0) { $0 + $1.seconds } }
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
                while j < stretches.count, stretches[j].countsCPU {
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

        /// The limit Cool Head is past now, if any: CPU first (with 10 counted minutes), then memory, then the graphics chip.
        public var over: Reason? {
            if countedSeconds >= SelfCheck.judgeAfter {
                if let a = average, a >= Overhead.averageCPU { return .cpu }
                if busyMinuteCount >= SelfCheck.busyMinutes { return .cpu }
            }
            if memoryOver { return .memory }
            if graphicsOver { return .graphics }
            return nil
        }

        /// What was set aside, by why, in seconds; a stretch with two reasons counts toward each. A reason that set aside
        /// CPU alone says so.
        public var setAside: [(why: String, seconds: Double)] {
            var out: [(why: String, seconds: Double)] = []
            for st in stretches {
                for why in st.aside + st.asideCPU.map({ $0 + " (its CPU only)" }) {
                    if let i = out.firstIndex(where: { $0.why == why }) { out[i].seconds += st.seconds } else { out.append((why, st.seconds)) }
                }
            }
            return out
        }

        /// The figures, for the card's Nerdy stuff and its case report: each beside its limit, what was set aside, and the rule.
        public var lines: [String] {
            let watched = stretches.reduce(0) { $0 + $1.seconds }
            var out = ["Watched: the last \(Fmt.duration(watched)), \(Fmt.duration(countedSeconds)) of it counted"]
            if countedSeconds < SelfCheck.judgeAfter {
                out.append("CPU is judged once \(Fmt.duration(SelfCheck.judgeAfter)) of the half hour are counted")
            }
            out.append("CPU on average, counted time: " + (average.map { percentText($0) + " of one core" } ?? "not measured") + " (limit \(limit(Overhead.averageCPU)))")
            out.append("Counted minutes at or over \(limit(Overhead.minuteCPU)) of one core: \(busyMinuteCount) (the card shows at \(SelfCheck.busyMinutes))")
            out.append("Memory: \(Fmt.bytes(footprint)) now" + (showing == .memory ? ", \(Fmt.bytes(overFootprint ?? footprint)) at the last counted reading over" : "")
                       + " (limit \(Fmt.bytes(Overhead.memoryBytes)))")
            let graphed = stretches.filter(\.counted)
            let measured = graphed.filter { $0.gpu != nil }
            let gpu = measured.compactMap(\.gpu).reduce(0, &+)
            out.append("Graphics chip, counted time: " + (measured.isEmpty ? "not measured" : (gpu == 0 ? "none" : String(format: "%.1f ms", Double(gpu) / 1e6))
                       + ", measured in \(measured.count) of \(graphed.count) stretches") + " (limit: none)")
            for a in setAside { out.append("Set aside: \(Fmt.duration(a.seconds)) while \(a.why)") }
            out.append("Rule: Cool Head leaves out any time its panel or another of its windows was open, or one of its own tasks ran,"
                       + " so a task you started is never cut short.")
            return out
        }

        /// The card to show now, by its id: none while one of Cool Head's own tasks runs (`busy`), so the card never offers
        /// a restart in the middle of one.
        public func cardID(busy: Bool) -> String? { busy ? nil : showing.map { "self-\($0.rawValue)" } }

        /// Whether the Watcher sets its card again: when it shows, goes, or changes what it is about, and at most once a
        /// minute for its figures, so a card that shows does not redraw the panel at every reading.
        public static func cardDue(id: String?, shown: String?, time: Double, shownAt: Double) -> Bool {
            id != shown || (id != nil && time - shownAt >= 60)
        }

        /// What a reading does with Cool Head's windows on screen (`shown`, the status item's left out): the panel's mark
        /// ends if none is on screen, in case the panel closed without saying so; and a window other than the panel sets
        /// the stretch aside.
        public static func windows(shown: [String], panelMarked: Bool) -> (endPanelMark: Bool, aside: Bool) {
            let end = panelMarked && shown.isEmpty
            return (end, !(panelMarked && !end) && !shown.isEmpty)
        }

        func percentText(_ share: Double) -> String { String(format: "%.2f%%", share * 100) }
        func limit(_ share: Double) -> String { String(format: "%g%%", share * 100) }

        /// What the card is set for: its id and the limits its Restart names, so a limit set or lifted sets it again.
        public static func cardKey(id: String?, limitsEnding: [String]) -> String? {
            id.map { ([$0] + limitsEnding).joined(separator: "\u{1F}") }
        }

        /// What Restart adds when it would end CPU limits Cool Head holds (`names`, the apps held): a restart carries what
        /// is held for now to the copy that opens, so these are only the ones it can't carry (Watcher.limitsLostOnRestart).
        /// Nil for none, which is the usual case.
        public static func limitsEnd(_ names: [String]) -> String? {
            guard !names.isEmpty else { return nil }
            return names.count == 1 ? "The limit you set on \(names[0]) ends." : "The limits you set on \(Fmt.list(names)) end."
        }

        /// The card while it shows: what Cool Head is past, and the options to restart it, quit it, or send the case.
        /// `limitsEnding`: the apps whose CPU limit a restart would end (see `limitsEnd`), named on Restart.
        public func card(version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
                         limitsEnding: [String] = []) -> LiveCard? {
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
                                 evidence: ["Cool Head was using \(Fmt.bytes(overFootprint ?? footprint)) of memory, and its limit is \(Fmt.bytes(Overhead.memoryBytes))."],
                                 effect: ["A restart frees that memory."])
            case .graphics:
                t = CardTemplate("Cool Head", .words("is using the graphics chip while its panel is closed"), .moreThanUsual,
                                 evidence: ["With its panel closed, Cool Head draws nothing, so this is a fault in Cool Head."])
            }
            let fixes = [
                Fix(id: "restart", title: "Restart Cool Head",
                    consequence: "This frees the memory Cool Head holds and ends any work stuck in it. Cool Head opens again at once."
                        + (SelfCheck.limitsEnd(limitsEnding).map { " " + $0 } ?? ""),
                    kind: .restartCoolHead, recommended: true),
                Fix(id: "quit", title: "Quit Cool Head", consequence: "Use this only if you no longer want Cool Head to watch your Mac.", kind: .quitCoolHead),
                Fix(id: "share", title: "Send this case", consequence: "This shows you the figures Cool Head saw, with no names. You choose whether to send them.", kind: .share),
            ]
            var card = Card(state: .unknown, t, fixes: fixes)
            // the processes it names (see Naming): Cool Head, and any app Restart names
            card.names = ["Cool Head"] + limitsEnding.filter { $0 != "an app" }
            var lc = LiveCard(id: "self-\(r.rawValue)", pid: nil, card: card, details: lines)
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
