import Darwin
import Foundation
import CoolHeadChromeLink

/// Cool Head's end of the link with Cool Head for Chrome (Extension/chrome/PROTOCOL.md). The extension works on its own
/// inside Chrome; linked, it can also ask Cool Head, which knows how much the Mac has free, and the two decide
/// together, following the person's settings. Each works alone or with the other.
///
/// It listens on a socket only this user can open (ChromeLink.listen checks the socket's mode, accept checks the peer).
/// Chrome starts the helper (coolhead-chrome-host) for each Chrome profile that has the extension, and the helper
/// relays each message unchanged, so there may be several connections at once. Cool Head sends its reading of memory
/// every 10 seconds; the extension sends counts only (tabs asleep, held tabs by reason), never an address or a title.
/// If Cool Head quits, the extension carries on alone; when it opens again, the helper links them within 10 seconds.
public final class ChromeLinkServer: @unchecked Sendable {
    public static let shared = ChromeLinkServer()

    /// What the extension last said, for the card and Settings.
    public struct Summary: Equatable, Sendable {
        public var connected = false
        public var report: ChromeLink.Report?
        /// Tabs "Sleep tabs you aren't looking at" would sleep, in every linked profile together (toSleep(of:)).
        public var toSleep: Int?
        /// Tabs open for days the extension's reload card would reload, and Gmail tabs with Chat, in every linked profile
        /// together (total(of:_:)), from 1.4.0.
        public var toReload: Int?
        public var chatTabs: Int?
        /// Every linked profile's last report, nil for one that has not reported yet.
        public var linked: [ChromeLink.Report?] = []
        /// The reports that have come, for what the extension is doing, added up (ChromeLinkServer.together).
        public var reports: [ChromeLink.Report] { linked.compactMap { $0 } }
        public init(connected: Bool = false, report: ChromeLink.Report? = nil, toSleep: Int? = nil, toReload: Int? = nil, chatTabs: Int? = nil,
                    reports: [ChromeLink.Report?] = []) {
            self.connected = connected; self.report = report; self.toSleep = toSleep; self.toReload = toReload; self.chatTabs = chatTabs
            self.linked = reports
        }
        /// Duplicate copies in every linked profile together; nil when any has not reported, as the other totals, so
        /// the card never shows a count for only some profiles.
        public var duplicates: Int? { ChromeLinkServer.total(of: linked) { $0.duplicates } }
        /// The copies among them whose page is loaded (from 1.4.0); nil when any profile has not said.
        public var duplicatesAwake: Int? { ChromeLinkServer.total(of: linked) { $0.duplicatesAwake } }
        /// Tab groups Fold tab groups not used today would change, every profile together (after 1.4.0).
        public var groupsToFold: Int? { ChromeLinkServer.total(of: linked) { $0.groupsToFold } }
        /// Whether every linked profile can see unsent typing and calls: false as soon as one says it can't, since a
        /// press asks them all; nil when none has said (an extension from before) and none said no.
        public var checksTyping: Bool? {
            let said = linked.map { $0?.checksTyping }
            if said.contains(false) { return false }
            return !said.isEmpty && said.allSatisfy { $0 == true } ? true : nil
        }
        /// The level every linked profile reports, or nil when they differ or none has reported.
        public var level: ChromeLink.Level? {
            let levels = Set(reports.map(\.level))
            return levels.count == 1 ? levels.first : nil
        }
    }

    /// What every linked profile's extension is doing, added up, for the memory card's Nerdy stuff: tabs asleep, held by
    /// reason, sessions running and their tabs, duplicate copies, and extensions paused.
    public static func together(_ reports: [ChromeLink.Report]) -> (asleep: Int, held: [String: Int], sessions: Int, sessionTabs: Int, duplicates: Int, resting: Int) {
        var held: [String: Int] = [:]
        for r in reports { for (k, v) in r.held where v > 0 { held[k, default: 0] += v } }
        let on = reports.filter(\.session.active)
        return (reports.reduce(0) { $0 + max(0, $1.asleep) }, held, on.count, on.reduce(0) { $0 + max(0, $1.session.tabs) },
                reports.reduce(0) { $0 + max(0, $1.duplicates) }, reports.reduce(0) { $0 + max(0, $1.extensionsResting) })
    }

    /// Every linked profile's count added up, since a press asks them all; nil when none has reported, or when one
    /// hasn't said (an extension from before the count), so the card never shows a count for only some profiles.
    public static func toSleep(of reports: [ChromeLink.Report?]) -> Int? { total(of: reports, \.toSleep) }

    /// The same for any count in a report; a count below 0 counts as 0.
    public static func total(of reports: [ChromeLink.Report?], _ count: (ChromeLink.Report) -> Int?) -> Int? {
        guard !reports.isEmpty else { return nil }
        var total = 0
        for r in reports { guard let r, let n = count(r) else { return nil }; total += max(0, n) }
        return total
    }

    /// The answers from every profile asked, as one: done if any did it, the counts added up, and the sentence of the
    /// one that did the most (an extension's sentence counts only its own profile; with one profile it's exactly its answer).
    /// With none done, the sentence of the first that has one: a profile with nothing to do answers with no words, so
    /// the one that said why it could not speaks.
    public static func combined(_ answers: [ChromeLink.ActionResult]) -> ChromeLink.ActionResult? {
        guard let first = answers.first else { return nil }
        guard answers.count > 1 else { return first }
        let counts = answers.compactMap(\.count)
        let lead = answers.filter(\.ok).max { ($0.count ?? 0) < ($1.count ?? 0) } ?? answers.first { !$0.done.isEmpty } ?? first
        return ChromeLink.ActionResult(id: first.id, ok: answers.contains { $0.ok }, done: lead.done,
                                       count: counts.isEmpty ? nil : counts.reduce(0) { $0 + max(0, $1) })
    }

    /// The one profile to ask for a press that opens something in Chrome: the linked one that connected first (a
    /// descriptor number can be reused, so the order is kept apart). None while no profile has said hello.
    public static func oneToAsk(_ cs: [(fd: Int32, seq: Int, linked: Bool)]) -> [Int32] {
        cs.filter(\.linked).min { $0.seq < $1.seq }.map { [$0.fd] } ?? []
    }

    /// The note an option of the extension's shows once it has answered: its own sentence; with none, a sentence in
    /// Cool Head's voice, so a press never ends in an empty note. Nil (no answer within 10 seconds) asks whether Chrome
    /// is open.
    public static func note(_ action: ChromeLink.Action, _ answer: ChromeLink.ActionResult?) -> String {
        guard let answer else { return "\(ChromeCompanion.name) did not answer. Is Chrome open?" }
        if !answer.done.isEmpty { return answer.done }
        // opening the extensions list from an extension from before its sentence: Cool Head's own, so the press doesn't
        // end in an empty note
        if answer.ok { return action == .openExtensionsList ? "Opened the list of extensions in \(ChromeCompanion.name)." : answer.done }
        switch action {
        case .openChatSettings: return "No Gmail tab with Chat is open in Chrome."
        default: return "That did not work: \(ChromeCompanion.name) did not say why."
        }
    }

    /// The presses that count what they did: an answer that worked with a count of 0 did nothing, and the card shows it
    /// as information in the text color, not as a success (a test user's recording, 30 November 2026: "No tabs needed to
    /// sleep" showed green with a check, and read as a press that did something). The presses that open something in
    /// Chrome count nothing, so they're left out, and so is Fold tab groups, whose count is the tabs it put to sleep, not
    /// the groups it folded: a fold of groups whose tabs were already asleep answers 0 and did something.
    public static let counting: Set<ChromeLink.Action> = [.sleepHidden, .closeDuplicates, .reloadOld, .restExtensions]
    public static func didNothing(_ action: ChromeLink.Action, _ answer: ChromeLink.ActionResult?) -> Bool {
        guard let answer, answer.ok, counting.contains(action) else { return false }
        return answer.count == 0
    }

    /// What the card says when "Sleep tabs you aren't looking at" slept none, in Cool Head's words from the extension's
    /// own counts, in place of its sentence ("No tabs needed to sleep: the rest are in use or held for a reason."), which
    /// left out the tabs already asleep and said "in use" of tabs the person was not using. The counts are used only when
    /// every linked profile has reported, so they are never only some profiles'. `asleep` counts only the tabs the
    /// extension put to sleep (Chrome's own Memory Saver unloads others it does not count), so with none of its own asleep
    /// the card says what Cool Head knows without a figure. `held` counts awake tabs kept awake for a reason, the
    /// one in front of a window among them.
    public static func nothingSlept(_ s: Summary) -> String {
        let plain = "No tab to sleep now. The tabs out of sight are already asleep or kept awake."
        guard !s.linked.isEmpty, s.linked.allSatisfy({ $0 != nil }) else { return plain }
        let t = together(s.reports)
        guard t.asleep > 0 else { return plain }
        let asleep = "Slept no tabs. \(t.asleep) \(t.asleep == 1 ? "tab" : "tabs") out of sight \(t.asleep == 1 ? "is" : "are") already asleep"
        let held = t.held.values.reduce(0) { $0 + max(0, $1) }
        guard held > 0 else { return asleep + "." }
        // the reason most tabs are held for, as an example; the first in the extension's order when two hold as many
        var top: (reason: String, many: String, one: String)? = nil
        for e in heldExamples where (t.held[e.reason] ?? 0) > (top.map { t.held[$0.reason] ?? 0 } ?? 0) { top = e }
        guard let top else { return asleep + ", and \(held) \(held == 1 ? "is" : "are") kept awake." }
        // the example in the plural only when that reason holds more than one tab
        let example = (t.held[top.reason] ?? 0) > 1 ? top.many : top.one
        return asleep + (held == 1 ? ", and 1 is kept awake: \(top.one)." : ", and \(held) are kept awake, like \(example).")
    }
    /// The extension's reasons a tab stays awake (PROTOCOL.md, `held`), in the order its Protected list shows them, as an
    /// example of the tabs kept awake.
    static let heldExamples: [(reason: String, many: String, one: String)] = [
        ("call", "tabs on a call", "a tab on a call"), ("screen", "tabs sharing the screen", "a tab sharing the screen"),
        ("typing", "tabs with unsent typing", "a tab with unsent typing"), ("sound", "tabs playing sound", "a tab playing sound"),
        ("kept", "tabs you keep", "a tab you keep"), ("pinned", "pinned tabs", "a pinned tab"), ("session", "tabs in a session", "a tab in a session")]

    /// The extension's report for the memory card's Nerdy stuff: only while Cool Head counts the extension as linked
    /// (ChromeCompanion.Status), so a report left from a link that dropped is never shown as now.
    public static func forNerdy(_ s: Summary, companion: ChromeCompanion.Status?) -> Summary? {
        companion == .connected ? s : nil
    }

    private let queue = DispatchQueue(label: "coolhead.chrome-link")
    private var listener: Int32 = -1
    private var listenSource: DispatchSourceRead?
    private final class Connection {
        let fd: Int32
        var reader = ChromeLink.LineReader()
        var source: DispatchSourceRead?
        var hello: ChromeLink.ExtensionHello?
        var report: ChromeLink.Report?
        /// The order it connected in, for asking one profile (oneToAsk).
        var seq = 0
        init(fd: Int32) { self.fd = fd }
    }
    private var connections: [Int32: Connection] = [:]

    /// The connection order of each linked profile, for the selftest's check that each has a place of its own
    /// (oneToAsk asks the first).
    var linkedOrder: [Int] { queue.sync { connections.values.filter { $0.hello != nil }.map(\.seq) } }
    private var connected = 0
    private var lastState: ChromeLink.State?
    /// A request waiting on its answers: the connections asked and not yet answered, and the answers so far.
    private struct Pending {
        var waiting: Set<Int32>
        var answers: [ChromeLink.ActionResult] = []
        let done: @Sendable (ChromeLink.ActionResult?) -> Void
    }
    private var pending: [String: Pending] = [:]
    private let lock = NSLock()
    private var _summary = Summary()

    public init() {}

    /// Whether an extension is linked, and its last report. Safe from any thread.
    public var summary: Summary {
        lock.withLock { _summary }
    }

    /// Starts listening at the socket's path (COOLHEAD_CHROME_LINK_SOCKET in tests), making Cool Head's folder private
    /// first: the folder may already exist, open to others, from older versions' selftests.
    @discardableResult
    public func start(path: String = ChromeLink.socketPath(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory())) -> Bool {
        queue.sync {
            guard listener < 0 else { return true }
            let dir = (path as NSString).deletingLastPathComponent
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            chmod(dir, 0o700)
            guard let fd = ChromeLink.listen(at: path) else { return false }
            listener = fd
            let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            s.setEventHandler { [weak self] in self?.acceptOne() }
            s.resume()
            listenSource = s
            return true
        }
    }

    /// Stops listening and closes every connection (the selftest; Cool Head itself just quits).
    public func stop() {
        queue.sync {
            listenSource?.cancel(); listenSource = nil
            if listener >= 0 { close(listener); listener = -1 }
            for c in connections.values { c.source?.cancel(); close(c.fd) }
            connections = [:]
            update()
        }
    }

    private func acceptOne() {
        guard let fd = ChromeLink.accept(listener) else { return }
        let c = Connection(fd: fd)
        connected += 1; c.seq = connected
        connections[fd] = c
        let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        s.setEventHandler { [weak self] in self?.read(c) }
        s.resume()
        c.source = s
        send(ChromeLink.AppHello(app: CoolHead.version), to: c)
        if let st = lastState { send(st, to: c) }
    }

    private func read(_ c: Connection) {
        var buf = [UInt8](repeating: 0, count: 65_536)
        let n = Darwin.read(c.fd, &buf, buf.count)
        guard n > 0 else { drop(c); return }
        c.reader.append(buf[0 ..< n])
        while let line = c.reader.next() {
            switch ChromeLink.type(of: line) {
            case ChromeLink.ExtensionHello.kind: c.hello = ChromeLink.decode(ChromeLink.ExtensionHello.self, from: line)
            case ChromeLink.Report.kind: c.report = ChromeLink.decode(ChromeLink.Report.self, from: line)
            case ChromeLink.ActionResult.kind:
                if let r = ChromeLink.decode(ChromeLink.ActionResult.self, from: line), var p = pending[r.id], p.waiting.remove(c.fd) != nil {
                    p.answers.append(r); pending[r.id] = p; finishIfAnswered(r.id)
                }
            default: break     // unknown types are ignored, so either side can be newer
            }
        }
        update()
    }

    private func drop(_ c: Connection) {
        c.source?.cancel()
        close(c.fd)
        connections[c.fd] = nil
        // a profile gone before it answered isn't waited for
        for id in Array(pending.keys) { pending[id]?.waiting.remove(c.fd); finishIfAnswered(id) }
        update()
    }

    private func finishIfAnswered(_ id: String) {
        guard let p = pending[id], p.waiting.isEmpty else { return }
        pending[id] = nil
        p.done(ChromeLinkServer.combined(p.answers))
    }

    private func send<M: ChromeLink.Message>(_ m: M, to c: Connection) {
        guard let line = ChromeLink.line(ChromeLink.encode(m)), ChromeLink.writeAll(c.fd, line) else { drop(c); return }
    }

    private func update() {
        let linked = connections.values.filter { $0.hello != nil }
        let reports = linked.map(\.report)
        let s = Summary(connected: !linked.isEmpty, report: linked.compactMap(\.report).first, toSleep: ChromeLinkServer.toSleep(of: reports),
                        toReload: ChromeLinkServer.total(of: reports, \.toReload), chatTabs: ChromeLinkServer.total(of: reports, \.chatTabs),
                        reports: reports)
        lock.withLock { _summary = s }
    }

    /// Cool Head's reading, sent to every linked extension when it changes, and every 10 seconds as the watcher ticks.
    public func publish(_ state: ChromeLink.State) {
        queue.async { [self] in
            lastState = state
            for c in connections.values { send(state, to: c) }
        }
    }

    /// A card's button: asks every connected extension (one per Chrome profile) to do it; `done` gets their answers as
    /// one (combined), once each has answered or gone, or after 10 seconds what had come by then (nil if none had).
    /// `one`: ask only one profile, for a press that opens something in Chrome (the extensions list), so it opens once,
    /// not in every profile's window.
    public func request(_ action: ChromeLink.Action, one: Bool = false, done: @escaping @Sendable (ChromeLink.ActionResult?) -> Void) {
        queue.async { [self] in
            guard !connections.isEmpty else { done(nil); return }
            let id = UUID().uuidString
            let asked = one ? ChromeLinkServer.oneToAsk(connections.values.map { ($0.fd, $0.seq, $0.hello != nil) }).compactMap { connections[$0] } : Array(connections.values)
            guard !asked.isEmpty else { done(nil); return }
            pending[id] = Pending(waiting: Set(asked.map(\.fd)), done: done)
            for c in asked { send(ChromeLink.Request(id: id, action: action), to: c) }
            finishIfAnswered(id)     // every send failed: nothing to wait for
            queue.asyncAfter(deadline: .now() + 10) { [self] in
                guard let p = pending.removeValue(forKey: id) else { return }
                p.done(ChromeLinkServer.combined(p.answers))
            }
        }
    }

    // MARK: - What Cool Head tells the extension

    /// Memory the Mac can hand out now: free, inactive, and purgeable pages.
    public static func freeMB() -> Int {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let pages = UInt64(vm.free_count) + UInt64(vm.inactive_count) + UInt64(vm.purgeable_count)
        return Int(pages * UInt64(getpagesize()) / 1_048_576)
    }

    /// The link's word for the Mac's memory: Cool Head's gate decides "slowed" (see MemoryGate).
    public static func memory(_ s: MacState, slowed: Bool) -> ChromeLink.Memory {
        guard s.memoryLevel != nil else { return .fine }
        if s.memoryPressure == "critical" { return .veryTight }
        return slowed ? .slowed : .tight
    }

    /// Whether the person lets the extension's Auto follow Cool Head (on unless they turn it off in Settings).
    public static let autoKey = "chromeAuto"
    public static var auto: Bool { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }
}
