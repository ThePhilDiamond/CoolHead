import Darwin
import Foundation
import AppKit
import Observation

/// A card on screen, with the facts behind it.
extension Watcher {
    /// What Cool Head reads of a command-line tool's code signature, for its story (see Provenance): not read for a script
    /// (its program is its interpreter) or an app; gone where its file is no longer there, unreadable where macOS gives no answer.
    static func signing(_ e: Evidence) -> Provenance.Signing {
        guard Provenance.applies(e), !e.runsCode, let path = e.path else { return .notRead }
        guard FileManager.default.fileExists(atPath: path) else { return .gone }
        guard let s = Origins.read(e)?.signature else { return .unreadable }
        return .read(s)
    }

    /// A busy process's card with its Nerdy stuff from its slots, as the panel shows it: made here for the watcher and
    /// the selftest alike, so the check runs the app's own code (verbose mode's key readings come from these slots).
    static func busyCard(_ e: Evidence, pid: pid_t, card c: Card, helper: BackgroundAgents.Agent?, buildFolder: BackupFeed?, busySince: Date?, asleep: TimeInterval = 0, now: Date, alsoBusy: [(String, Double)],
                         log: [LogEntry], origin: NerdyStuff.Origin? = nil, warm: Bool = false) -> LiveCard {
        var lc = LiveCard(id: "\(pid)-\(c.state.rawValue)", pid: pid, start: e.start, card: c, details: [])
        lc.carry(helper: helper, buildFolder: buildFolder)
        lc.nerdy = NerdyStuff.busy(e, card: c, busySince: busySince, asleep: asleep, now: now, alsoBusy: alsoBusy, log: log, key: "pid-\(pid)", origin: origin)
        // flagged only when there's something to press, and not within ten minutes of the job's own end (see `addsHeat`)
        // carried only by a card that says it ("Finish at", "It is almost done"): another card for the same process (still
        // adding heat under its limit, a game, a sync) says nothing of an end, so it never gets the grace
        switch c.template?.verdict {
        case .finishAt?, .almostDone?: lc.endsBy = Watcher.endEstimate(e.progress, now: now)
        default: lc.endsBy = nil
        }
        lc.heatCause = Watcher.addsHeat(c, warm: warm, endsBy: lc.endsBy, now: now)
        return lc
    }

    /// A hung process's card with its Nerdy stuff from its slots, made here for the watcher and the selftest alike.
    static func hangCard(_ e: Evidence, pid: pid_t, card: Card, kind: Hang.Kind, since: Date, now: Date, threshold: TimeInterval,
                         waiting: [String], log: [LogEntry], origin: NerdyStuff.Origin? = nil) -> LiveCard {
        var lc = LiveCard(id: "hang-\(kind.rawValue)-\(pid)", pid: pid, start: e.start, card: card, details: [])
        lc.nerdy = NerdyStuff.hang(e, card: card, kind: kind, since: since, now: now, threshold: threshold, waiting: waiting, log: log, origin: origin)
        return lc
    }
}

public struct LiveCard: Identifiable {
    public let id: String
    public let pid: pid_t?
    /// The process's start time, to check it is still the same process before acting on it.
    public var start: Date? = nil
    /// Set once the card is made, and again only where the units add their options (see `Units.addOptions`).
    public internal(set) var card: Card
    public var details: [String]
    /// Nerdy stuff as slots, where the card's details were written from them: setting it writes `details`. Verbose
    /// mode shows its key readings on the card (`NerdyStuff.key`).
    public var nerdy: NerdyStuff? = nil { didSet { if let nerdy { details = nerdy.lines() } } }
    /// The scrambled ID the card record keeps this card as (busy and stuck cards only); set when the card is made, read
    /// when the panel's cards are published (`Watcher.addHistory`).
    public var recordID: String? = nil
    /// What the card's own steps are about, for a unit that can do them: the background helper ("agent") and the build
    /// folder ("backup"). Nil when the card shows no such steps.
    @_spi(CoolHeadEditions) public private(set) var helper: BackgroundAgents.Agent?
    @_spi(CoolHeadEditions) public private(set) var buildFolder: BackupFeed?
    @_spi(CoolHeadEditions) public mutating func carry(helper h: BackgroundAgents.Agent?, buildFolder b: BackupFeed?) {
        helper = card.fixes.contains { $0.id == "agent" } ? h : nil
        buildFolder = card.fixes.contains { $0.id == "backup" } ? b : nil
    }
    /// What the panel calls this card's process ("Your Photo Export job export.py", "WhatsApp").
    public var displaySubject = ""
    /// What a report may call this card's process: anonymised as in the case report.
    public var reportSubject = "the Mac as a whole"
    /// The anonymised case report, for cards that offer "Share this case".
    public var report: (title: String, body: String)? = nil
    /// True for cards that should notify when they last: stalled, or busy with no explanation.
    public var needsLook: Bool { card.state == .stalled || (card.state == .unknown && !trusted) }
    /// What trusting this card would trust (see `Trust`), and the name to show; nil for what can't be trusted.
    public var trustKey: String? = nil
    public var trustName = ""
    /// Trusted and within its limits: shown, but calm.
    public var trusted = false
    /// A line about trust for the card: the promise while it is trusted, or why it is flagged anyway.
    public var trustNote: String? = nil
    /// True while the Mac is warm or hot and this card is a cause: a busy process, fast charging, or the heat itself
    /// when nothing explains it. Heat with a cause turns the badge yellow, so the cause is flagged rather than
    /// left green under "Running warm". It doesn't notify on its own.
    public var heatCause: Bool {
        get { heatCauseSet && !Triage.saysWait(card) }
        set { heatCauseSet = newValue }
    }
    /// True while this card's job drains the battery and there is something to recommend: to act on, like a cause of heat,
    /// but never counted as one, so a cool Mac is not called warm.
    public var draining: Bool { card.drainsBattery && card.recommended != nil && !trusted && !Triage.saysWait(card) }
    /// What the makers set; `heatCause` reads it through the rule that a card saying only to wait is never a cause
    /// (see `Triage.saysWait`), so the title's count and the heat line, which both read `heatCause`, never disagree.
    var heatCauseSet = false
    /// When the job's own log says it ends (the "Finish at" or "Almost done" card), carried with the card so the rule
    /// below needs no guess from the card's words. Nil when the job gives no estimate, or its count started again.
    public var endsBy: Date? = nil
    /// True while this card's cause makes everything on the Mac slower (programs queued for the chip), warm or cool. It
    /// counts in the panel's title and turns the top row to "Everything on your Mac is slower.", as a full memory does,
    /// so a cool Mac's card never sits under "All calm".
    public var slowsMac = false
    /// About the Mac as a whole (warm with no single cause, fast charging), not a program: never counted as a job
    /// running in the panel's title.
    public var aboutTheMac = false
    /// What the card is about, whatever its state: the process, or the Mac-wide condition.
    public var cause: String { causeKey ?? pid.map { "pid-\($0)" } ?? id }
    /// Overrides the cause, so a card keeps one identity as it changes (the memory card, warning or critical).
    public var causeKey: String? = nil
    /// Red: as bad as its cause gets (a hot battery, not a warm one), so a card set aside while it was yellow comes back
    /// at once when it turns red. Set by the card's maker, which knows the level, rather than guessed from its words.
    public var serious = false
    /// A safety matter (a part's own heat): while it's red it can't be set aside, so it stays on the list until it eases.
    public var safety = false
    /// How bad it is, to tell whether a card the person chose to wait on has got meaningfully worse:
    /// 2 for stuck, critical memory, or programs queued for the chip (the snowflake's flames: blocked, as full memory is),
    /// 1 for something that needs a look, 0 otherwise. So a warm card waited on while busy comes back once programs queue.
    public var severity: Int {
        if card.state == .stalled || id.hasPrefix("memory-critical") || serious || slowsMac { return 2 }
        return needsLook || heatCause ? 1 : 0
    }
}

/// Samples every process on a timer and turns sustained load into cards.
/// Nothing is written to disk but spells of tight memory (see PressureHistory), and the number and start time of each
/// process it has slowed, so a crash doesn't leave one slowed (SlowedRecord): what else it needs while running stays in
/// memory and is gone when it quits.
@Observable
public final class Watcher {
    public static let shared = Watcher()

    public private(set) var cards: [LiveCard] = []
    public private(set) var mac = MacState()
    /// True until Cool Head has measured enough to say all is well: its first full reading (the second sample, about 10
    /// seconds after launch), and, when programs were already busy then, until they can be judged (a card needs a minute
    /// of work), at most a minute more. Until then no card isn't a verdict, so the panel says it's taking a first look
    /// rather than "All calm" (24 November 2026: an update relaunch opened the panel 1.5 seconds in, and it said all was
    /// calm while memory was very tight). See `noteSample`; set false once, on the main thread, never true again.
    public private(set) var firstLook = true
    /// During the first look, the programs busy since the first measurement that it's waiting to judge.
    public private(set) var firstLookJudging = 0
    /// When the first full reading was taken, and how many there have been, for the first look; on the sampling queue only.
    @ObservationIgnored private var firstMeasured: Date?
    @ObservationIgnored private var fullReadings = 0
    /// How long a program must be busy before it gets a card.
    static let busyMinute: TimeInterval = 60
    /// Share of the whole Mac that Cool Head itself used between the last two full samples, light ones between included (see `fullEvery`).
    public private(set) var overhead: Double = 0
    public private(set) var dismissed: Set<String> = []
    /// Cards put off until a time, by their cause (a process, or a Mac-wide condition).
    /// Each waited-on cause: until when, and how bad it was when the person chose to wait.
    public private(set) var snoozed: [String: (until: Date, severity: Int)] = [:]
    /// Cool Head's own recent activity, for "Report a problem": which cards appeared and cleared, which buttons
    /// were pressed and what happened. Anonymised as it is written, kept in memory only, never on disk, and
    /// limited to the last 6 hours.
    public private(set) var activity: [LogEntry] = []
    /// `about`: the card it is about (its `cause`), so a card's Nerdy stuff shows only its own lines; nil for the rest.
    public struct LogEntry { public let t: Date; public let text: String; public var about: String? = nil }
    /// Set to open the "Report a problem" form (from the tools along the bottom, or after a fix).
    public var showReport = false
    /// Changes each time the panel closes, so it reopens clean: nothing left expanded, no form left open.
    public private(set) var panelSession = 0
    public func panelClosed() {
        showReport = false; panelSession += 1; notices = []; panelOpen = false; memoryCleared = nil; memoryNote = nil; batteryCardsHidden = nil
        queue.async { [self] in panelSeen = false }
        if let t = panelTask { Overhead.Tasks.shared.end(t); panelTask = nil }
    }
    /// Whether the panel is open now, so memory clearing is said only to someone who saw its card go.
    public private(set) var panelOpen = false
    /// The panel opening: samples are full while it's open, and one is taken now if the last full one is older than
    /// `interval`, so the panel never shows older figures than it did before calm samples.
    public func panelOpened() {
        panelOpen = true
        // the panel open is set aside by Cool Head's watch of itself, like a task: even opened and closed between readings
        if panelTask == nil { panelTask = Overhead.Tasks.shared.begin("its panel was open", window: true) }
        queue.async { [self] in panelSeen = true; freshenForPanel() }
    }
    /// A full sample for the open panel when the last is older than `interval`: now, or once half an interval has passed
    /// since the last sample of any kind, so no program's rate is taken over a moment (a short burst would read as busy).
    private func freshenForPanel() {
        guard timer != nil, panelSeen, let l = lastFull, let t = lastTick else { return }
        let at = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        guard Double(at &- l.awake) / 1e9 >= interval else { return }
        let wait = interval / 2 - Double(at &- t) / 1e9
        if wait <= 0 { tick() } else { queue.asyncAfter(deadline: .now() + wait) { [self] in freshenForPanel() } }
    }
    /// The panel's mark among Cool Head's tasks while it is open (see Overhead.Tasks); main thread only.
    @ObservationIgnored private var panelTask: Int?

    /// Cool Head's watch of itself against its own limits (see Overhead.SelfCheck), on the main thread; and its card, set
    /// only when the card shows, goes, or changes what it is about, and at most once a minute for its figures, so a calm
    /// Cool Head changes nothing the panel watches. Nil while one of its own tasks runs (`Overhead.Tasks.busy`), so the
    /// card never offers a restart in the middle of one.
    @ObservationIgnored public private(set) var selfCheck = Overhead.SelfCheck()
    public private(set) var selfCard: LiveCard?
    /// When `selfCard` was last set to a card, on the clock the readings use; and what it was set for: its id and the
    /// limits its Restart names, so a limit set or lifted sets it again.
    @ObservationIgnored private var selfCardAt: Double = 0
    @ObservationIgnored private var selfCardKey: String?
    /// The kinds of window of Cool Head's that have set its time aside, each logged once, so the Nerdy stuff says which.
    @ObservationIgnored private var asideWindowsSaid: Set<String> = []
    /// The first look is over (see `noteSample`), on the sampling queue: once over, never again.
    @ObservationIgnored private var lookOver = false
    /// Cool Head's own tasks that set the stretch aside, taken at each reading and kept until a reading of Cool Head's own
    /// figures uses them (on the sampling queue).
    @ObservationIgnored private var ownAside: [String] = []
    /// Whether the log last said Cool Head's own CPU cannot be judged (see Overhead.SelfCheck.cpuBlind); main thread.
    @ObservationIgnored private var cpuBlindSaid = false

    /// Memory no longer tight after its card was showing in the open panel: when, and the note of the option last used
    /// on the card. Without it the card went with its note, and the panel turned calm without a word, which a test user
    /// could not account for (a recording, 30 November 2026). Set when the memory card leaves
    /// the open panel because memory is no longer tight; cleared after `memoryClearedFor`, when the panel closes, or when
    /// memory is tight again (memoryClearedNext). Read by the panel only.
    public struct MemoryCleared: Equatable {
        public let at: Date
        /// The memory card's last note, or nil when no option on it was used.
        public let before: String?
        public init(at: Date, before: String?) { self.at = at; self.before = before }
        /// What the panel says: that memory cleared, and what was done on the card before it did. It never says what
        /// freed the memory, which Cool Head cannot know.
        public var lines: [String] {
            let ok = "Memory is OK again at \(Fmt.time(at))."
            guard let b = before, !b.isEmpty else { return [ok + " No option on its card was used."] }
            return [ok, "Before that: " + b]
        }
    }
    public private(set) var memoryCleared: MemoryCleared?
    public static let memoryClearedFor: TimeInterval = 5 * 60
    /// The memory card's last note, written by its view whenever its note changes ("Asked Cool Head for Chrome." while an
    /// answer is on its way, then the answer), or the option's title when a press sets no note, so it can be said once the
    /// card has gone. Cleared at every reading with no memory card in the panel (it went, was put off, or was set aside),
    /// and when the panel closes, as the card's own note is.
    @ObservationIgnored public var memoryNote: String?

    /// The memory card's note kept for the next reading: only while the card is in the panel. A card put off or set aside
    /// leaves the panel at once, so its note is never said for a later spell.
    public static func memoryNoteKept(_ note: String?, cardShown: Bool) -> String? { cardShown ? note : nil }

    /// The next `memoryCleared`, from one reading to the next. `cardWasShown`, `cardShown`: the memory card among the
    /// panel's cards before this reading and now; `tight`: memory tight now (MacState.memoryLevel), so a card the person
    /// put off while memory is still tight never reads as memory clearing.
    public static func memoryClearedNext(_ prior: MemoryCleared?, cardWasShown: Bool, cardShown: Bool, tight: Bool, panelOpen: Bool,
                                         note: String?, now: Date) -> MemoryCleared? {
        guard !cardShown, !tight, panelOpen else { return nil }
        if cardWasShown { return MemoryCleared(at: now, before: note) }
        guard let p = prior, now >= p.at, now.timeIntervalSince(p.at) < memoryClearedFor else { return nil }
        return p
    }
    /// Short notes about something Cool Head noticed on its own (an app put a slowed process back to full speed),
    /// shown at the top of the panel until it next closes.
    public private(set) var notices: [String] = []
    /// Processes put on background priority by "Run it cooler", by process number and start time. Each change is kept
    /// in the record a crash leaves (SlowedRecord, `saveSlowed`).
    public private(set) var cooled: [String: CooledItem] = [:] { didSet { saveSlowed() } }
    /// A process running at background priority because the person chose "Run it cooler": pinned at the top of
    /// the panel until it ends or they set it back.
    public struct CooledItem: Identifiable {
        public var id: String { key }
        public let key: String
        public let pid: pid_t
        public let start: Date?
        public let name: String
        public let reportSubject: String
        public let since: Date
        public let before: Int?
        public let after: Int?
        /// The every-time rule (CoolerRules) slowing it, or nil when it was slowed just this once.
        public var rule: String? = nil
        /// For an app's tools run cooler together (Run <app>'s tools cooler): where the app is installed. `pid` is then
        /// the app's, which stays at full speed; its tools are every program under it outside this folder, now and
        /// later (see ToolsCooler). Nil for one process. Only the panel's own lines carry it: an app's tools are kept in
        /// ToolsCooler, never in `cooled`.
        public var toolsOf: String? = nil
        /// For an app's tools: how many of those Cool Head slowed are still running, and whether they're being set back
        /// (macOS kept some slow, and Cool Head keeps trying).
        public var toolsRunning = 0
        public var toolsReleasing = false
        /// For a line made by "Run the busiest programs cooler": it holds what was slowed, and adds none later.
        public var programsOnly = false
        /// What identifies it for trusting and for rules (Trust.key), so a rule added later can take it over.
        public var trustKey: String? = nil
        /// The CPU limit on it (see CPUCap), or nil when it's only running cooler.
        public var capLevel: CPUCap.Level? = nil
        /// A rule's line while it's at full speed as an exception until it quits (nothing is slowed; the rule stays).
        public var fullSpeed = false
        /// Where its slider sits: Full speed, a limit, or Cooler.
        public var level: CPUCap.Level { fullSpeed ? .full : capLevel ?? .cooler }

        public init(key: String, pid: pid_t, start: Date?, name: String, reportSubject: String, since: Date, before: Int?, after: Int?,
                    rule: String? = nil, trustKey: String? = nil, capLevel: CPUCap.Level? = nil) {
            self.capLevel = capLevel
            self.key = key; self.pid = pid; self.start = start; self.name = name; self.reportSubject = reportSubject
            self.since = since; self.before = before; self.after = after; self.rule = rule; self.trustKey = trustKey
        }
    }
    public var cooledList: [CooledItem] { cooled.values.sorted { $0.since < $1.since } }

    /// A process of yours that an every-time rule covers, found on each sample.
    struct Ruled { let pid: pid_t; let start: Date; let key: String; var id: String { "\(pid)-\(start.timeIntervalSince1970)" } }
    /// The app in front, by its rule key, and when each app with a rule last left the front (on the main thread).
    @ObservationIgnored private var frontKey: String?
    @ObservationIgnored private var leftFront: [String: Date] = [:]
    /// Rules sped up for now from the pinned line: rule → the processes running then. The rule applies again once
    /// they've all ended, so "for now" means until it quits.
    private var spedUp: [String: Set<String>] = [:]
    @ObservationIgnored private var spedUpAt: [String: Date] = [:]
    /// Rules switched from Every time to This once: kept here, not stored, until the processes running then have all
    /// quit, so it runs cooler (at its level) until it quits and not the next time. Rule key → name, level, those
    /// processes, and the rule's dates (RuleDates), put back if it's set to Every time again before then.
    private var onceRules: [String: (name: String, level: CPUCap.Level?, running: Set<String>, dates: RuleDates.Entry?)] = [:]
    /// A rule's stored limit this build doesn't know (a Pro level after a trial ends), kept while it's This once so
    /// Every time puts it back as it was; cleared with its entry in `onceRules`, or when the slider sets a level.
    private var onceStoredNames: [String: String] = [:]
    /// Their names, for the sampling queue.
    @ObservationIgnored private let onceLock = NSLock()
    @ObservationIgnored private var onceNames: [String: String] = [:]
    /// The rules that apply now: stored ones, and ones switched to This once.
    private var activeRules: [String: String] {
        onceLock.lock(); defer { onceLock.unlock() }
        return CoolerRules.working.merging(onceNames) { stored, _ in stored }
    }
    private var activeLevels: [String: CPUCap.Level] {
        CoolerRules.levels.merging(onceRules.compactMapValues(\.level)) { stored, _ in stored }
    }
    private func setOnceRules(_ r: [String: (name: String, level: CPUCap.Level?, running: Set<String>, dates: RuleDates.Entry?)]) {
        onceRules = r
        onceStoredNames = onceStoredNames.filter { r[$0.key] != nil }
        onceLock.lock(); onceNames = r.mapValues(\.name); onceLock.unlock()
        // a rule's lines are This once's now, or a stored rule's again: the record a crash leaves says which
        saveSlowed()
    }
    /// A rule's line that stays while it's at full speed as an exception, so it's one move back.
    public var spedUpItems: [CooledItem] {
        let rules = CoolerRules.working
        return spedUp.keys.compactMap { r in
            rules[r].map { name in
                var i = CooledItem(key: "sped-" + r, pid: 0, start: nil, name: name, reportSubject: "something on Always cooler",
                                   since: spedUpAt[r] ?? Date(), before: nil, after: nil, rule: r, trustKey: r)
                i.fullSpeed = true; i.capLevel = CoolerRules.levels[r]
                return i
            }
        }
    }
    /// Whether a rule is kept for every time (stored), rather than switched to This once.
    public func isEveryTime(_ rule: String) -> Bool { CoolerRules.contains(rule) }
    @ObservationIgnored var lastRuled: [Ruled] = []
    /// Each of your processes' rule key, kept while it runs, so a sample doesn't read every process's location again
    /// (on the sampling queue).
    @ObservationIgnored private var ruleKeys: [pid_t: (start: TimeInterval, scripts: Bool, key: String?)] = [:]
    /// Called on the main thread when a card has needed a look for 10 minutes, once per card.
    @ObservationIgnored public var onAlert: ((LiveCard) -> Void)?
    /// Called on the main thread after every update.
    @ObservationIgnored public var onPublish: (() -> Void)?

    @ObservationIgnored public var interval: TimeInterval = 10

    // MARK: - Calm samples

    /// While nothing could need a card, a sample is light: it measures every program Cool Head can read, the graphics
    /// chip, heat, memory, and the whole chip's load, which costs about 5 ms, and stops there. A full sample also runs ps
    /// for the programs Cool Head can't read and for stuck ones, asks which apps aren't responding, makes the cards, and
    /// hands them to the app, whose panel and icon update; that's most of Cool Head's idle work. A full sample comes the
    /// moment a light one sees a reason (`fullSampleReason`), in the same sample, so a busy program, heat, or tight
    /// memory is seen exactly as soon as before; and at least every `fullEvery` seconds whatever it sees.
    static let fullEvery: TimeInterval = 30
    /// A full sample is due this much short of `fullEvery`: the timer fires up to 2 s after each sample's time (its
    /// leeway), so samples come 8 to 12 s apart, and the third after a full one may come after only 28 s; due from 25 s,
    /// the third is always full and the second never is, so full samples stay at most about 30 s apart.
    static let dueSlack: TimeInterval = 5
    /// From this share of a core or of the graphics chip, a program could become busy (the quiet level, `GPU.quietShare`
    /// and a quarter core, see `tick`), so the samples are full.
    static let calmShare = 0.25

    /// What a sample saw before deciding whether to be full. Everything here is read on the sampling queue.
    struct CalmCheck {
        /// No usage measured yet: the first sample, or one after the Mac's clock went back.
        var first = false
        /// Seconds since the last full sample, in the Mac's awake time, and by its clock (a sleep stops the first).
        var sinceFull: TimeInterval = .infinity
        var clockSinceFull: TimeInterval = .infinity
        /// The most any program but Cool Head used, of a core and of the graphics chip, and whether any is busy already.
        var busiestCores = 0.0
        var busiestGPU = 0.0
        var anyBusy = false
        /// The whole chip's load, in cores, less what the programs Cool Head can read used over the same time: what other
        /// users' programs (macOS's own, run as root or as their own users) used, which only ps can say by program.
        var unreadCores = 0.0
        var warm = false
        var memoryTight = false
        /// Anything Cool Head holds back: running cooler, limited, paused, tools running cooler.
        var holding = false
        /// A stuck program being timed (see `hangCards`).
        var stuckTimed = false
        /// A card on the panel, the panel open, the first look, or a sync reminder still to come.
        var showing = false
        /// A program covered by an Always cooler rule started or ended since the last full sample.
        var ruledChanged = false
        /// Programs queued for the chip long enough for its card (`MacState.heldQueue`), however little each one uses.
        var queued = false
        /// The whole chip's load couldn't be read this sample (the first reading, one after a gap, a failed read, or no
        /// count of cores), so load only ps can place can't be ruled out.
        var loadUnknown = false
        /// The battery's heat level, charging, or power changed since the last full sample (the battery-heat card, the
        /// charging cards, and the icon follow them).
        var powerChanged = false
        /// COOLHEAD_HANG_SECONDS is set: a test of the hang cards, whose seconds are shorter than a full sample's spacing.
        var hangTest = false
    }

    /// The load part of a calm check: the most any program but Cool Head (`me`) used of a core and of the graphics chip,
    /// by its smoothed figure or this sample's own, whether any is busy, and the whole chip's load in cores (`chipShare`
    /// of `cores`) less `readCores`, what the programs Cool Head can read used this sample. `gpuTimes` are this sample's
    /// graphics-chip times, set against each track's from the sample before. Static, so the selftest runs it.
    static func measureLoad(_ c: inout CalmCheck, tracks: [pid_t: Track], me: pid_t, gpuTimes: [pid_t: UInt64], dt: TimeInterval,
                            chipShare: Double?, cores: Int, readCores: Double) {
        for (pid, tr) in tracks where pid != me {
            c.busiestCores = max(c.busiestCores, tr.cores)
            if tr.busySince != nil { c.anyBusy = true }
            let g = gpuTimes[pid].flatMap { t in tr.gpuTime.map { dt > 0 ? GPU.share(from: $0, to: t, seconds: dt) : 0 } } ?? 0
            c.busiestGPU = max(c.busiestGPU, g, tr.gpu)
        }
        if let share = chipShare, cores > 0 { c.unreadCores = share * Double(cores) - readCores } else { c.loadUnknown = true }
    }

    /// Why this sample is full, or nil for a light one (see `fullEvery`). Static, so the selftest checks each reason.
    static func fullSampleReason(_ c: CalmCheck) -> String? {
        if c.first { return "first" }
        if c.showing { return "showing" }
        if c.holding { return "holding" }
        if c.stuckTimed { return "stuck" }
        if c.warm { return "warm" }
        if c.memoryTight { return "memory" }
        if c.anyBusy || c.busiestCores >= calmShare || c.busiestGPU >= calmShare { return "busy" }
        if c.queued { return "queued" }
        if c.unreadCores >= calmShare { return "unread" }
        if c.loadUnknown { return "unknown" }
        if c.ruledChanged { return "ruled" }
        if c.powerChanged { return "power" }
        if c.hangTest { return "test" }
        // a clock set back counts as due, so a full sample is never put off by it
        let due = fullEvery - dueSlack
        if c.sinceFull >= due || c.clockSinceFull >= due || c.clockSinceFull < 0 { return "due" }
        return nil
    }

    /// When the last full sample was taken, in awake time and by the clock; on the sampling queue.
    @ObservationIgnored private var lastFull: (awake: UInt64, clock: Date)?
    /// The rule processes seen at the last full sample, by process and start, so a new one makes the next sample full.
    @ObservationIgnored private var ruledAtFull: Set<String> = []
    /// What the main thread showed after the last full sample, copied for the sampling queue: a card on the panel, the
    /// first look, a sync reminder to come, a job paused or something a unit holds; and whether the panel is open, set at once when it opens or closes.
    @ObservationIgnored private var shownSeen = (cards: false, firstLook: true, syncDue: false, paused: false)
    @ObservationIgnored private var panelSeen = false
    /// The battery's heat level, charging, and power at the last full sample (see `CalmCheck.powerChanged`).
    @ObservationIgnored private var powerAtFull: (heat: Int, charging: Bool, onPower: Bool)?
    /// Cool Head's own CPU time and the awake time at the last full sample, so the figure each full sample publishes is
    /// Cool Head's average since the one before, light samples included, not only the last 10 seconds.
    @ObservationIgnored private var ownAtFull: (cpu: Double, awake: UInt64)?
    /// The launch settings the sample reads, once: reading the environment copies all of it.
    static let env = ProcessInfo.processInfo.environment
    @ObservationIgnored var tracks: [pid_t: Track] = [:]
    /// How long the Mac has slept, for ending busy stretches (see BusyBreak), and the sleep-counting clock at the last tick.
    @ObservationIgnored private var busyBreak = BusyBreak()
    @ObservationIgnored private var lastContinuous: UInt64?
    /// Sleep, pauses, and CPU limits, for leaving them out of how long a job has been quiet. Locked: a pause Cool Head
    /// ends is noted on the main thread.
    @ObservationIgnored let aside = Locked(AsideLog())
    /// When the last sample was taken, in the Mac's awake time: like the CPU time it divides, it stops while the Mac
    /// sleeps, so a rate after waking isn't spread over the whole sleep, and it never goes back, so a change of the
    /// Mac's clock can't make a sample look unmeasurable and clear every card.
    @ObservationIgnored private var lastTick: UInt64?
    @ObservationIgnored private var firstSeen: [String: Date] = [:]
    @ObservationIgnored private var alerted: Set<String> = []
    @ObservationIgnored private var seenIDs: Set<String> = []
    @ObservationIgnored private var lastPriority: [pid_t: Int] = [:]
    /// Processes stuck in one of the ways `Hang` looks for: which way, and since when it has been seen that way.
    @ObservationIgnored private var hangSince: [pid_t: (kind: Hang.Kind, since: Date)] = [:]
    /// When busy and stuck cards appeared, kept 7 days by scrambled ID (see CardRecord).
    @ObservationIgnored public let cardRecord = CardRecord()
    /// Process numbers of the jobs Cool Head paused itself, copied for the sampling queue: those aren't hangs.
    @ObservationIgnored private var ownPauses: Set<pid_t> = []
    /// What's running cooler, as the main thread last published it, for the watcher's queue to read: `cooled` itself is
    /// changed on the main thread (by the panel's buttons) and can't be read from the queue while it is.
    @ObservationIgnored private var cooledSeen: [String: CooledItem] = [:]
    /// Bytes coming in, by process, from the last 30 seconds of nettop readings (see BusyWith). Read once a tick, and
    /// only while something needs it.
    /// How long programs have queued for the chip; updated and read only in `tick`, on the watcher's queue.
    @ObservationIgnored private var queueHold = QueueHold()
    /// Apps and jobs held to a CPU limit (CPUCap, CPULimiting), by the same key as `cooled`, or "rule:" and the rule's key:
    /// a unit's limiter, or in the free build one that holds nothing.
    @ObservationIgnored public let limiter: any CPULimiting = Units.makeLimiter()
    /// What's playing sound and how much each process downloads, read each sample only while something is limited,
    /// so a limited app runs freely while it plays or downloads (on the sampling queue, handed to the main thread).
    @ObservationIgnored private var limitBusy: (playing: Set<pid_t>?, open: Set<pid_t>, samples: [BusyWith.Sample], recording: Set<pid_t>) = (nil, [], [], [])
    @ObservationIgnored private let queue = DispatchQueue(label: "coolhead.watcher", qos: .utility)
    @ObservationIgnored private var timer: DispatchSourceTimer?
    /// The running count of swap-outs over about the last 2 minutes, for `MacState.swappedOutMB`.
    @ObservationIgnored private var swapSamples: [(at: Date, pages: UInt64)] = []
    /// Since when macOS has said memory is tight (warning or critical), for MemoryGate.
    @ObservationIgnored private var tightSince: Date?
    /// Spells of tight memory, kept 30 days (see PressureHistory); saved when a spell starts, changes, ends, and every
    /// 5 minutes while it lasts.
    @ObservationIgnored private var pressure: [PressureHistory.Episode] = {
        var l = PressureHistory.load(); PressureHistory.closeOpen(&l); return l
    }()
    /// Ends a spell left open, at quit (it's also closed at the next launch, if Cool Head didn't get to quit).
    public func closePressureSpell() {
        queue.sync { PressureHistory.closeOpen(&pressure); PressureHistory.save(pressure) }
    }

    struct Track {
        var cpu: Double            // CPU seconds at the last tick
        var written: UInt64
        var cores = 0.0            // smoothed cores in use
        var lastWritten: UInt64 = 0
        var busySince: Date? { didSet { if busySince == nil { asleep = 0; broke = nil } } }
        /// How long the Mac slept during this stretch, and when the stretch would have begun without it: what cards
        /// count "busy for" from, so time asleep is never counted as work.
        var asleep: TimeInterval = 0
        var awakeSince: Date? { busySince?.addingTimeInterval(asleep) }
        /// When the last sleep long enough to end a macOS service's stretch ended, and the sleep counted until then: the
        /// stuck count (BackgroundWork) starts no earlier.
        var broke: (at: Date, asleep: TimeInterval)? = nil
        var serviceSince: Date? { busySince.map { max($0, broke?.at ?? $0) } }
        var serviceAsleep: TimeInterval { asleep - (broke?.asleep ?? 0) }
        var footprint: UInt64 = 0
        var gpuTime: UInt64? = nil  // graphics-chip nanoseconds at the last tick
        var gpu = 0.0              // smoothed share of the graphics chip, 0 to 1
    }

    public init() { wireSecondSetting() }

    /// For the selftest: a watcher that starts with nothing paused and no sync reminders, whatever this Mac has saved,
    /// and never retires a Chrome limit, so a pass it runs (`applyResults`) changes nothing saved.
    static func blank() -> Watcher {
        let w = Watcher()
        w.pausedJobs = []; w.syncPauses = []; w.triedRetiringChromeLimit = true
        return w
    }
    static let launchUptime = ProcessInfo.processInfo.systemUptime

    // MARK: - Paused jobs and sync reminders (saved, see PauseStore)

    public private(set) var pausedJobs: [PausedJob] = PauseStore.load("pausedJobs")
    public private(set) var syncPauses: [SyncPause] = PauseStore.load("syncPauses")
    /// The memory limit an earlier Cool Head set for Chrome, in MB, while it's still in place. It did nothing on a Mac no
    /// organization manages (see ChromeLimit), so it's removed once per launch, and listed at the top of the panel, with
    /// Remove, only if that failed. Chrome's settings are read only when Cool Head has set one.
    public private(set) var chromeLimitMB: Int? = nil
    private var triedRetiringChromeLimit = false
    public func refreshChromeLimit() {
        guard UserDefaults.standard.integer(forKey: ChromeLimit.marker) > 0, case .set(let mb) = ChromeLimit.status() else { chromeLimitMB = nil; return }
        if !triedRetiringChromeLimit {
            triedRetiringChromeLimit = true
            let ok = ChromeLimit.remove()
            log("Removed the Chrome memory limit an earlier Cool Head set: " + (ok ? "done" : "failed"))
            if ok { chromeLimitMB = nil; return }
        }
        chromeLimitMB = mb
    }
    @discardableResult public func removeChromeLimit() -> Bool {
        let ok = ChromeLimit.remove()
        log("Remove Chrome limit pressed: " + (ok ? "removed" : "failed"))
        refreshChromeLimit()
        return ok
    }
    /// Other apps' background helpers that were turned off (by the impostor's card, an earlier version, or a unit), and build
    /// folders left out of Time Machine (by an earlier version or a unit): listed at the top of the panel with their undo,
    /// which every edition has, so nobody is left without a way back. Read only when there is either; helpers at most once a minute,
    /// since that runs launchctl.
    public private(set) var agentsOff: [BackgroundAgents.Agent] = []
    public private(set) var backupExcluded: [String] = []
    /// What the units hold back, as lines in Managed by Cool Head (see EditionUnit): none in the free build. Set on
    /// each publish, after each unit's step, and again after a unit's option or undo, so the panel shows the change at once.
    public private(set) var unitLines: [ManagedLine] = []
    @ObservationIgnored private var agentsReadAt = Date.distantPast
    /// Each open app's memory and windows over the last hours, for spotting a leak (see Leaks).
    @ObservationIgnored let leaks = Leaks.Tracker()
    /// Each program of 500 MB or more over the last days, one record for every rule about a program's past (see
    /// ProgramSeries and MemoryGrowth). In memory only.
    @ObservationIgnored let programSeries = ProgramSeries.Store()
    /// Programs whose memory has kept rising for hours (nothing shows this yet).
    public func growingMemory(now: Date = Date()) -> [(key: ProgramSeries.Key, growth: MemoryGrowth.Growth)] { MemoryGrowth.growing(programSeries, now: now) }
    /// macOS's own busy processes, read at most every 30 seconds each (see BackgroundWork).
    @ObservationIgnored private var backgroundReadings: [pid_t: (at: Date, reading: BackgroundWork.Reading)] = [:]
    public func refreshHeldBack(force: Bool = false) {
        if UserDefaults.standard.data(forKey: BackgroundAgents.marker) == nil { agentsOff = [] }
        else if force || Date().timeIntervalSince(agentsReadAt) >= 60 { agentsOff = BackgroundAgents.turnedOff(); agentsReadAt = Date() }
        backupExcluded = UserDefaults.standard.stringArray(forKey: BackupExclusions.marker) == nil ? [] : BackupExclusions.excludedByCoolHead()
    }
    /// For one of macOS's own processes: its priority, a recent update, and whether it is stuck (see BackgroundWork).
    func background(_ e: Evidence, _ tr: Track, _ state: MacState, _ now: Date) -> BackgroundWork.Reading? {
        guard BackgroundWork.canBeStuck(e) else { return nil }
        if let r = backgroundReadings[e.pid], now.timeIntervalSince(r.at) < 30 { return r.reading }
        let r = BackgroundWork.read(e, busySince: tr.serviceSince, asleep: tr.serviceAsleep, efficiencyCores: state.efficiencyCores, now: now, track: true)
        backgroundReadings = backgroundReadings.filter { now.timeIntervalSince($0.value.at) < 600 }
        backgroundReadings[e.pid] = (now, r)
        return r
    }

    /// Whether a process's busy work is already at background priority, read at most every 30 seconds each.
    @ObservationIgnored private var priorityReadings: [pid_t: (at: Date, value: Bool?)] = [:]
    func isAtBackgroundPriority(_ pid: pid_t, _ now: Date) -> Bool? {
        if let r = priorityReadings[pid], now.timeIntervalSince(r.at) < 30 { return r.value }
        let v = RunCooler.alreadyBackground(pid)
        priorityReadings = priorityReadings.filter { now.timeIntervalSince($0.value.at) < 600 }
        priorityReadings[pid] = (now, v)
        return v
    }

    /// A step of restarting an app, for the log, which names the app only as a report may (see `CaseReport.publicName`).
    public func logRestart(_ what: String, bundle: String, step: String) {
        log("\(what) \(CaseReport.publicName(bundle) ?? "an app") pressed: \(step)")
    }

    /// The selftest swaps in its own, so no helper is really turned on.
    @ObservationIgnored var turnsOn: (BackgroundAgents.Agent) -> Bool = { BackgroundAgents.turnOn($0) }

    @discardableResult public func turnOnAgent(_ a: BackgroundAgents.Agent) -> Bool {
        let ok = turnsOn(a)
        log("Turn back on pressed for \(a.reportName): " + (ok ? "turned on" : "failed"))
        refreshHeldBack(force: true)
        return ok
    }
    @discardableResult public func backUpAgain(_ path: String) -> Bool {
        let ok = BackupExclusions.include(path)
        log("Back it up again pressed: " + (ok ? "included" : "failed"))
        refreshHeldBack()
        return ok
    }
    /// Called on the main thread with a short line to show as a notification (a sync reminder, low battery).
    @ObservationIgnored public var onReminder: ((String) -> Void)?
    private var batteryAlerted: Set<String> = []

    /// Whether a unit may act on this card's process: nil when it may, otherwise what to say (it has gone, or it is one
    /// Cool Head never acts on, see Protected).
    @_spi(CoolHeadEditions) public func refusal(_ c: LiveCard, to what: String) -> Outcome? {
        guard let p = c.pid, sameProcess(c) else { log("\(what) pressed for \(c.reportSubject): it had already gone", about: c.cause); return .gone }
        return refuses(p, what, c)
    }

    /// Keeps a job a unit freezes on the list of paused jobs, and takes its card away. The job goes on the saved list before
    /// `freeze` runs, so even if the app ends in between, it is never left frozen: it carries on when Cool Head quits or next
    /// starts, in any build. `freeze` says whether the job stayed frozen; if not, the list is as it was before. False too when the card's
    /// process is gone, or its start time is unknown, since its number alone could be another program's.
    @_spi(CoolHeadEditions) public func hold(_ c: LiveCard, _ freeze: (pid_t) -> Bool) -> Bool {
        guard let p = c.pid, let start = c.start, sameProcess(c) else { return false }
        let key = Watcher.key(c), before = pausedJobs
        pausedJobs.removeAll { $0.key == key }
        pausedJobs.append(PausedJob(key: key, pid: p, start: start.timeIntervalSince1970,
                                    name: c.displaySubject.isEmpty ? "It" : c.displaySubject, reportSubject: c.reportSubject, since: Date()))
        PauseStore.save(pausedJobs, "pausedJobs")
        guard freeze(p) else {
            pausedJobs = before          // as it was: a job frozen by an earlier press stays listed
            PauseStore.save(pausedJobs, "pausedJobs")
            return false
        }
        cards.removeAll { $0.cause == c.cause }
        log("Paused \(c.reportSubject)", about: c.cause)
        return true
    }

    /// Adds a line to the notes at the top of the panel, for a unit: what it did by itself.
    @_spi(CoolHeadEditions) public func note(_ line: String) { notices.append(line) }

    /// The cards that went when battery cards were turned off in the open panel, for its note and Undo; nil once the panel
    /// closes or they are turned back on.
    public private(set) var batteryCardsHidden: [LiveCard]?

    /// Turns off the cards that show only for the battery: the ones on show go at once, and the panel says so.
    public func stopBatteryCards() {
        BatteryCards.off = true
        batteryCardsHidden = cards.filter(\.card.batteryAlone)
        cards = Watcher.withoutBattery(cards)
        log("Battery cards turned off")
        onPublish?()
    }

    /// Turns them back on, from Undo or Settings: the ones that went come back at once, if their job is still running.
    public func showBatteryCards() {
        BatteryCards.off = false
        let back = (batteryCardsHidden ?? []).filter { c in sameProcess(c) && !cards.contains { $0.cause == c.cause } }
        batteryCardsHidden = nil
        cards += back
        log("Battery cards turned back on")
        onPublish?()
    }

    /// A job's card while battery cards are on or off. Off, one with another reason to show is made again without the battery's
    /// words. One that shows for the battery alone keeps its marks, so `applyResults` can tell it and leave it out on every pass.
    static func cardForBatterySetting(off: Bool, _ make: (_ batteryCards: Bool) -> Card) -> Card {
        let c = make(true)
        return off && c.drainsBattery && !c.batteryAlone ? make(false) : c
    }

    /// The cards without those that show only for the battery, once they are turned off.
    static func withoutBattery(_ live: [LiveCard]) -> [LiveCard] {
        BatteryCards.off ? live.filter { !$0.card.batteryAlone } : live
    }

    /// Lets a paused job carry on. Only the same process is ever resumed (its number and start time match).
    @discardableResult
    public func resumeJob(_ j: PausedJob, why: String) -> Outcome {
        pausedJobs.removeAll { $0.key == j.key }
        PauseStore.save(pausedJobs, "pausedJobs")
        guard let b = Proc.bsd(j.pid), j.start.map({ abs(b.start.timeIntervalSince1970 - $0) < 1 }) ?? true else {
            log("\(j.reportSubject) had gone while paused"); return .gone
        }
        let ok = kill(j.pid, SIGCONT) == 0
        // noted from when Cool Head paused it, which after a restart the process list alone would not show; not if
        // something else had already let it run
        if ok && b.stopped { aside.withLock { $0.recordPause(AsideLog.Who(j.pid, b.start), from: j.since, to: Date()) } }
        log("Resumed \(j.reportSubject) (\(why))" + (ok ? "" : ": failed"))
        return ok ? .done("\(j.name) carries on.") : .failed(String(cString: strerror(errno)))
    }

    /// Resumes every paused job: when Cool Head quits, and when it starts (in case it last quit
    /// without the chance), so nothing is ever left frozen.
    public func resumeAllPaused(why: String) {
        for j in pausedJobs { resumeJob(j, why: why) }
    }

    /// The person paused a sync app from Cool Head; remind them to resume it at `until`.
    public func addSyncPause(name: String, bundle: String, until: Date) {
        syncPauses.removeAll { $0.name == name }
        syncPauses.append(SyncPause(name: name, bundle: bundle, until: until))
        PauseStore.save(syncPauses, "syncPauses")
        log("Sync pause reminder set for \(SyncPause.reportName(bundle)) until \(Fmt.clock(until))")
        onPublish?()
    }

    public func syncResumed(_ name: String) {
        let bundle = syncPauses.first { $0.name == name }?.bundle
        syncPauses.removeAll { $0.name == name }
        PauseStore.save(syncPauses, "syncPauses")
        log("\(SyncPause.reportName(bundle)) marked resumed")
        onPublish?()
    }

    public func start() {
        guard timer == nil else { return }
        resumeAllPaused(why: "Cool Head started")
        // tools left running cooler by a Cool Head that crashed or was force quit: back to full speed, since nothing
        // else would ever undo it (and what they start inherits it)
        if let problem = ToolsCooler.shared.problem {
            log("Tools running cooler: \(problem)")
            notices.append("Cool Head could not read its list of the tools it slowed, so any still slowed stay that way until they finish.")
        }
        if !ToolsCooler.shared.all.isEmpty {
            let r = ToolsCooler.shared.releaseAll(set: { setBackground($0, $1) })
            log("Tools left running cooler from before: \(r.back) set back to full speed, \(r.failed) kept slow by macOS")
            if r.back > 0 || r.failed > 0 {
                notices.append("Cool Head stopped before it could set the tools it slowed back to full speed. It has set back \(r.back) now"
                               + (r.failed > 0 ? ", and macOS kept \(r.failed) slow for now; Cool Head keeps trying." : "."))
            }
        }
        // which app is in front, for every-time rules: an app with one is back to full speed the moment you switch to it
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.frontChanged(app?.bundleURL?.path)
        }
        frontChanged(NSWorkspace.shared.frontmostApplication?.bundleURL?.path)
        // what a crash or a force quit left slowed, set back to full speed unless a rule keeps it; then what the last quit
        // held for now, put back on the same processes (after `recover`, which lets everything run first)
        restoreAtLaunch(CarriedLimits.take())
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: interval, leeway: .seconds(2))
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        t.resume()
    }

    /// The memory card when its biggest user is trusted: never calmed by it (see the memory card in `tick`), with a line
    /// saying the trust was seen.
    static func applyMemoryTrust(_ c: inout LiveCard, critical: Bool) {
        c.trusted = false
        c.trustNote = Trust.contains(c.trustKey) ? Trust.memoryNote(name: c.trustName, critical: critical) : nil
    }

    /// Marks a card trusted, or flagged anyway with the reason, from the trust list and its limits.
    static func applyTrust(_ lc: inout LiveCard, thermal: String, busyFor: TimeInterval) {
        guard Trust.contains(lc.trustKey) else { lc.trusted = false; lc.trustNote = nil; return }
        if let why = Trust.overLimitReason(state: lc.card.state, thermal: thermal, busyFor: busyFor) {
            lc.trusted = false
            lc.trustNote = Trust.flaggedNote(name: lc.trustName, why: why)
        } else {
            lc.trusted = true
            lc.heatCause = false
            lc.trustNote = Trust.promise
        }
    }

    /// Trusts what a card is about, or stops trusting it. Applies at once; the limits are checked again each sample.
    public func setTrusted(_ c: LiveCard, _ on: Bool) {
        guard let k = c.trustKey else { return }
        if on { Trust.add(k, name: c.trustName) } else { Trust.remove(k) }
        log((on ? "Trusted " : "Stopped trusting ") + c.reportSubject, about: c.cause)
        refreshTrust()
    }

    public func untrust(key: String) {
        Trust.remove(key)
        log("Stopped trusting an item from the trusted list")
        refreshTrust()
    }

    /// Trusts an app chosen with the Trusted list's + button. macOS's own apps can't be trusted (they're explained
    /// instead), so this says no to them.
    public func trust(appPath: String) -> Bool {
        // links followed: /Applications/Safari.app is a link to macOS's own copy
        guard !CaseReport.isMacOS(Protected.resolvedPath(appPath)), appPath.hasSuffix(".app") else { return false }
        let name = (FileManager.default.displayName(atPath: appPath) as NSString).deletingPathExtension
        Trust.add(Trust.key(appPath: appPath), name: name)
        log("Trusted an app from the trusted list")
        refreshTrust()
        return true
    }

    /// How long either side of its own estimate a job counts as nearly done: it ends by itself, so a warm Mac's heat from
    /// it is not something to act on. Past it, a job still running is an ordinary one adding heat (stuck is judged apart,
    /// by its log going quiet: `Card.state`).
    static let nearlyDone: TimeInterval = 600

    /// When the job's own log says it ends, as its card says it ("Finish at", "Almost done"): nil with no estimate, or once
    /// its count started again after the estimate ran out (the card then says nothing of an end).
    static func endEstimate(_ p: Progress?, now: Date) -> Date? {
        guard let p, let f = p.finish, f > now || p.aside.restart == nil else { return nil }
        return f
    }

    /// Whether a busy card is a cause of heat: the Mac is warm, the job is working, and there is something to press,
    /// unless it is within `nearlyDone` of its own estimate. The one rule for the scan and for trust changes.
    static func addsHeat(_ c: Card, warm: Bool, endsBy: Date?, now: Date) -> Bool {
        warm && [.working, .starting, .unknown].contains(c.state) && c.hasAction
            && !(endsBy.map { abs($0.timeIntervalSince(now)) <= nearlyDone } ?? false)
    }

    private func refreshTrust() {
        cards = cards.map { c in
            var c = c
            if c.trustKey != nil, c.causeKey != "memory" {
                c.heatCause = Watcher.addsHeat(c.card, warm: mac.thermal != "nominal", endsBy: c.endsBy, now: Date())
                Watcher.applyTrust(&c, thermal: mac.thermal, busyFor: 0)
            } else if c.causeKey == "memory" {
                Watcher.applyMemoryTrust(&c, critical: mac.memoryPressure == "critical")
            }
            return c
        }
        refreshTidy()
        onPublish?()
    }

    public func dismiss(_ id: String) {
        dismissed.insert(id)
        cards.removeAll { $0.id == id }
    }

    /// Hides a card until a time; it comes back then if its cause is still there.
    public func snooze(_ card: LiveCard, until: Date) {
        guard Watcher.canWait(card) else { return }                   // a red safety card stays (see canWait)
        log("Chose to wait on \(card.reportSubject) until \(Fmt.clock(until))", about: card.cause)
        snoozed[card.cause] = (until, card.severity)
        cards.removeAll { $0.cause == card.cause }
    }

    /// Adds to the activity log. `text` must already be anonymised (use `reportSubject`, never paths or names).
    public func log(_ text: String, about: String? = nil) {
        let now = Date()
        let add = { [self] in
            activity.append(LogEntry(t: now, text: text, about: about))
            activity.removeAll { now.timeIntervalSince($0.t) > 6 * 3600 }
            if activity.count > 300 { activity.removeFirst(activity.count - 300) }
        }
        if Thread.isMainThread { add() } else { DispatchQueue.main.async(execute: add) }
    }

    /// The result of acting on a card, to show the person.
    /// The result of acting on a card, with a sentence saying what changed when it worked.
    public enum Outcome { case done(String), gone, failed(String) }

    /// Why a process is on the protected list (Protected.reason), or nil. The selftest swaps in its own, to mark a
    /// child process of its own protected and check it's let go.
    @ObservationIgnored var protects: (pid_t) -> Protected.Reason? = { Protected.reason(pid: $0) }

    /// An action on a process on the protected list (Protected) is refused, whatever offered it: the cards never offer
    /// one, so this only guards against a card that does by mistake. Nil when it may go ahead.
    func refuses(_ p: pid_t, _ what: String, _ c: LiveCard) -> Outcome? {
        guard let r = protects(p) else { return nil }
        log("\(what) pressed for \(c.reportSubject): not done, \(r.why)", about: c.cause)
        return .failed(r.why)
    }

    /// True if this process number still belongs to the process the card was about (numbers are reused).
    func sameProcess(_ c: LiveCard) -> Bool {
        guard let p = c.pid, let b = Proc.bsd(p) else { return false }
        guard let s = c.start else { return true }
        return abs(b.start.timeIntervalSince(s)) < 1
    }

    public func stop(_ c: LiveCard) -> Outcome {
        guard let p = c.pid, sameProcess(c) else { log("Stop pressed for \(c.reportSubject): it had already gone", about: c.cause); return .gone }
        if let no = refuses(p, "Stop", c) { return no }
        let ok = kill(p, SIGTERM) == 0
        // a paused process can't act on the signal until it carries on
        if ok, Proc.bsd(p)?.stopped == true { kill(p, SIGCONT) }
        let why = ok ? "" : String(cString: strerror(errno))
        log("Stop pressed for \(c.reportSubject): " + (ok ? "stopped" : "failed (\(why))"), about: c.cause)
        return ok ? .done("Stopped \(c.displaySubject.isEmpty ? "it" : c.displaySubject).") : .failed(why)
    }

    /// For a program pretending to be macOS's (see Disguise): turns off the Apple-labelled launch item that starts it (yours
    /// only), stops it, and moves its files to the Trash, where they can be put back. Never anything in macOS's own
    /// folders or signed by Apple. Only after the person confirms.
    public func stopAndTrash(_ c: LiveCard, paths: [String], launchItem: String?) -> Outcome {
        guard !Disguise.refusesTrash(paths) else {
            log("Stop and delete pressed for \(c.reportSubject): refused, part of macOS", about: c.cause); return .failed("it is part of macOS after all")
        }
        if let p = c.pid, sameProcess(c), let no = refuses(p, "Stop and delete", c) { return no }
        if let plist = launchItem, let a = BackgroundAgents.disguised(plist: plist) { BackgroundAgents.turnOff(a); refreshHeldBack(force: true) }
        if let p = c.pid, sameProcess(c) { kill(p, SIGTERM) }
        let failed = Disguise.moveToTrash(paths)
        log("Stop and delete pressed for \(c.reportSubject): " + (failed.isEmpty ? "stopped and moved to the Trash" : "stopped; \(failed.count) file(s) not moved"), about: c.cause)
        if failed.isEmpty { cards.removeAll { $0.cause == c.cause } }
        return failed.isEmpty ? .done("Stopped it and moved it to the Trash. You can put it back from there.")
            : .failed("macOS did not let Cool Head move \(failed.joined(separator: " and ")) to the Trash; drag it there in Finder, which asks for your password")
    }

    /// Asks Ollama to unload these models now (see Leftovers). Checked by asking Ollama what is still loaded.
    public func unloadModels(_ names: [String]) -> Outcome {
        let ok = Leftovers.unload(names)
        log("Unload pressed for a local AI model: " + (ok ? "unloaded" : "still loaded or Ollama did not answer"))
        return ok ? .done("Unloaded. Its memory is free; Ollama loads it again the next time it's asked something.")
            : .failed("Ollama did not unload it, or did not answer")
    }

    /// Deletes the contents of Xcode's build data folder (see Leftovers). Only after the person confirms.
    public func deleteBuildData(_ folder: String) -> Outcome {
        let ok = Leftovers.deleteBuildData(folder)
        log("Delete Xcode's build data pressed: " + (ok ? "deleted" : "not all deleted"))
        Leftovers.sizeCache.withLock { $0.read = nil }
        return ok ? .done("Deleted. Xcode rebuilds what it needs on the next build.") : .failed("some of it could not be deleted")
    }

    /// Lets a process carry on that something other than Cool Head paused. Checked by reading back its state.
    public func resumeStopped(_ c: LiveCard) -> Outcome {
        guard let p = c.pid, sameProcess(c) else { log("Resume pressed for \(c.reportSubject): it had already gone", about: c.cause); return .gone }
        guard kill(p, SIGCONT) == 0 else {
            let why = String(cString: strerror(errno)); log("Resume pressed for \(c.reportSubject): failed (\(why))", about: c.cause); return .failed(why)
        }
        usleep(200_000)
        if Proc.bsd(p)?.stopped == true {
            log("Resume pressed for \(c.reportSubject): it was paused again at once", about: c.cause)
            return .failed("it was paused again straight away, so something is pausing it on purpose")
        }
        log("Resumed \(c.reportSubject), which something else had paused", about: c.cause)
        cards.removeAll { $0.cause == c.cause }
        return .done("Resumed \(c.displaySubject.isEmpty ? "it" : c.displaySubject). It carries on from where it stopped.")
    }

    /// Ends an app that isn't responding, as Force Quit in the Apple menu does. Only after the person confirms.
    public func forceQuit(_ c: LiveCard) -> Outcome {
        guard let p = c.pid, sameProcess(c) else { log("Force quit pressed for \(c.reportSubject): it had already gone", about: c.cause); return .gone }
        // an app of macOS's you opened (Safari, Mail) can be force quit, as from the Apple menu; nothing else protected
        if !Protected.allowsForceQuit(protects(p), path: Proc.path(p)), let no = refuses(p, "Force quit", c) { return no }
        let ok = kill(p, SIGKILL) == 0
        let why = ok ? "" : String(cString: strerror(errno))
        log("Force quit pressed for \(c.reportSubject): " + (ok ? "ended" : "failed (\(why))"), about: c.cause)
        if ok { cards.removeAll { $0.cause == c.cause } }
        return ok ? .done("Force quit \(c.displaySubject.isEmpty ? "it" : c.displaySubject). Open it again when you need it.") : .failed(why)
    }

    public func isCooled(_ c: LiveCard) -> Bool { cooled[Watcher.key(c)] != nil }

    /// "Back to full speed" from a pinned item.
    public func restore(_ item: CooledItem) -> Outcome {
        if item.toolsOf != nil {
            let r = ToolsCooler.shared.release(app: item.pid, set: { setBackground($0, $1) }, heldElsewhere: heldElsewhere)
            toolsVersion += 1
            log("\(item.reportSubject) back to full speed: " + (r.map { "\($0.back) set back, \($0.failed) kept slow by macOS" } ?? "no record"))
            guard let r else { return .done("\(item.name) were already back to full speed.") }
            if r.failed > 0 { return .failed("macOS kept \(r.failed) of them slow for now; Cool Head keeps trying every few seconds") }
            return .done("\(item.name) are back to full speed.")
        }
        var c = LiveCard(id: "pinned", pid: item.pid, start: item.start,
                         card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [], reportSubject: item.reportSubject)
        c.displaySubject = item.name
        return setCooler(c, on: false)
    }

    /// Background priority on or off; checks macOS accepted it by reading it back.
    public func setCooler(_ c: LiveCard, on: Bool) -> Outcome {
        let what = on ? "Run it cooler" : "Back to full speed"
        guard let p = c.pid, sameProcess(c) else { log("\(what) pressed for \(c.reportSubject): it had already gone", about: c.cause); return .gone }
        // back to full speed is always allowed: it only lets go
        if on, let no = refuses(p, what, c) { return no }
        if on { toolsStore.willSlow(p) }
        // recorded before it is slowed (and cleared once its line is in `cooled`, or it is refused)
        // when it is slowed, for dating what it starts: before macOS is asked; unknown (so nothing is left alone for starting
        // earlier) when it is slow already (by inheritance, or a slowing whose priority came late), or has a line
        let slowedAtFirst = cooled[Watcher.key(c)]?.since ?? pendingSlow[Watcher.key(c)]?.since
            ?? ((on ? (readPriority(p) ?? 99) <= 4 : false) ? Date.distantPast : Date())
        if on, let s = c.start { pendingSlow[Watcher.key(c)] = .init(key: Watcher.key(c), pid: p, start: s.timeIntervalSince1970, from: .card, rule: nil, since: slowedAtFirst) }
        // kept when macOS accepted it but its priority hasn't moved yet (it may move late): slow with no line is then still recorded
        var keepPending = false
        defer { if on && !keepPending { pendingSlow[Watcher.key(c)] = nil } }
        if on { slowingHook?(p) }
        guard setpriority(4 /* PRIO_DARWIN_PROCESS */, id_t(p), on ? 0x1000 /* PRIO_DARWIN_BG */ : 0) == 0 else {
            let why = String(cString: strerror(errno))
            log("\(what) pressed for \(c.reportSubject): failed (\(why))", about: c.cause)
            return .failed(why)
        }
        // confirm by its scheduling priority: the background band is 4 (getpriority can't report this setting for
        // another process, so it isn't used). macOS may take a moment to move it, so look twice.
        var pri: Int?
        let before = cooled[Watcher.key(c)]?.before ?? lastPriority[p]
        if let first = readPriority(p) {
            var pri0 = first
            defer { pri = pri0 }
            if (pri0 <= 4) != on { usleep(300_000); pri0 = readPriority(p) ?? pri0 }
            guard (pri0 <= 4) == on else {
                keepPending = on
                log("\(what) pressed for \(c.reportSubject): set, but its priority stayed at \(pri0)", about: c.cause)
                return .failed("macOS accepted it, but the process's priority did not change (\(pri0))")
            }
        }
        let name = c.displaySubject.isEmpty ? "It" : c.displaySubject
        log("\(what) pressed for \(c.reportSubject): applied", about: c.cause)
        if on {
            cooled[Watcher.key(c)] = CooledItem(key: Watcher.key(c), pid: p, start: c.start, name: name, reportSubject: c.reportSubject,
                                                since: slowedAtFirst, before: before, after: pri, trustKey: c.trustKey)
            let change = (before != nil && pri != nil) ? " (priority \(before!) → \(pri!))" : ""
            return .done("Slowing \(name)\(change) to keep your Mac cool. It's still working, just more slowly. Speed it up any time from the top of this panel.")
        }
        let slowedSince = slowedAtDates()[p]       // the earliest known: a rule's first slowing, if it had one
        cooled.removeValue(forKey: Watcher.key(c))
        pendingSlow[Watcher.key(c)] = nil
        limiter.remove(Watcher.key(c))
        // one macOS refuses is recorded again by `setBackWithStarted` and tried again at each sample
        guard setBackWithStarted([(p, c.start)], slowedAt: slowedSince.map { [p: $0] } ?? [:]).contains(p) else {
            log("Back to full speed pressed for \(c.reportSubject): macOS kept it slow for now; Cool Head tries again", about: c.cause)
            return .failed("macOS kept it slow for now; Cool Head keeps trying every few seconds")
        }
        ruleFirstSlowed[p] = nil
        return .done("\(name) is back to full speed.")
    }

    static func key(_ c: LiveCard) -> String { "\(c.pid ?? 0)-\(c.start?.timeIntervalSince1970 ?? 0)" }

    // MARK: - CPU limit

    /// The processes a limit covers: an app with all its helpers (by Trust key), else the process with what it started.
    static func groupPIDs(trust: String?, root: pid_t, among pids: [pid_t]? = nil) -> Set<pid_t> {
        let me = getuid(), all = pids ?? Proc.allPIDs()
        if let t = trust, t.hasPrefix("app:") {
            let found = all.filter { p in
                guard let b = Proc.bsd(p), b.uid == me else { return false }
                return Trust.key(path: Proc.path(p), name: b.name, args: [], cwd: nil) == t
            }
            if !found.isEmpty { return Set(found) }
        }
        return Set([root] + Proc.children(of: root, among: all))
    }

    /// Limit it, from a card's slider (on the main thread): it runs cooler first if it isn't already, then its group is
    /// held to the level. Full speed lifts the limit and leaves it running cooler.
    public func limit(_ c: LiveCard, level: CPUCap.Level) -> Outcome {
        guard let p = c.pid, sameProcess(c) else { log("Limit pressed for \(c.reportSubject): it had already gone", about: c.cause); return .gone }
        // here as well as in Run it cooler, which a limit on something already slowed skips
        if level != .full, let no = refuses(p, "Limit", c) { return no }
        let key = Watcher.key(c)
        if cooled[key] == nil, case .failed(let why) = setCooler(c, on: true) { return .failed(why) }
        let name = c.displaySubject.isEmpty ? "It" : c.displaySubject
        if level == .full { return setCooler(c, on: false) }
        if level == .cooler {
            limiter.remove(key)
            cooled[key]?.capLevel = nil
            log("Limit lifted for \(c.reportSubject)", about: c.cause)
            return .done("\(name) has no limit now. It still runs cooler.")
        }
        limiter.set(key, pids: Watcher.groupPIDs(trust: c.trustKey, root: p), trust: c.trustKey, root: p, level: level)
        cooled[key]?.capLevel = level
        log("Limit set for \(c.reportSubject): \(level.rawValue)", about: c.cause)
        return .done("\(name) \(CPUCap.phrase(level)) while you are not using it. Full speed when you switch to it, or while it plays sound, records, or downloads.")
    }

    /// The slider on a Managed by Cool Head line: another level, or Full speed to lift the limit. A rule's line changes
    /// the rule, so it applies every time.
    public func setLimit(_ item: CooledItem, level: CPUCap.Level) -> Outcome {
        if let r = item.rule {
            let kept = level == .cooler ? nil : level
            // switched to This once: its level until it quits; Full speed ends it now
            if onceRules[r] != nil {
                if level == .full {
                    var o = onceRules; o.removeValue(forKey: r); setOnceRules(o)
                    limiter.remove("rule:" + r); liftRule(r)
                    log("This once: back to full speed")
                    onPublish?()
                    return .done("\(item.name) is back to full speed.")
                }
                onceRules[r]?.level = kept
                onceStoredNames[r] = nil
                limiter.remove("rule:" + r)
                for (k, i) in cooled where i.rule == r { cooled[k]?.capLevel = kept }
                onPublish?()
                return .done("\(item.name) \(CPUCap.phrase(level)) until it quits.")
            }
            // every time: Full speed is an exception until it quits; any other stop changes the rule and ends the exception
            if level == .full { return speedUpForNow(item) }
            CoolerRules.setLevel(r, kept)
            limiter.remove("rule:" + r)
            for (k, i) in cooled where i.rule == r { cooled[k]?.capLevel = kept }
            if spedUp.removeValue(forKey: r) != nil { spedUpAt[r] = nil; applyRules(lastRuled, Date()) }
            log("Every time: set to \(level.rawValue)")
            refreshTidy()
            onPublish?()
            return .done("\(item.name) \(CPUCap.phrase(level)) every time now.")
        }
        var c = LiveCard(id: "pinned", pid: item.pid, start: item.start, card: Card(state: .working, headline: "", explanation: "", fixes: []),
                         details: [], reportSubject: item.reportSubject)
        c.displaySubject = item.name; c.trustKey = item.trustKey
        return limit(c, level: level)
    }

    /// Each sample (on the main thread): limited groups pick up new helpers and lose ones that quit, and run freely
    /// while their app is in front or they play sound or download; rules with a level are held to it.
    func applyLimits(_ ruled: [Ruled], _ now: Date) {
        let groups = limiter.snapshot
        for (key, g) in groups where !key.hasPrefix("rule:") {
            guard cooled[key] != nil else { limiter.remove(key); continue }
            let pids = Watcher.groupPIDs(trust: g.trust, root: g.root)
            limiter.update(key, pids: pids)
            let busy = BusyWith.reason(group: pids, playing: limitBusy.playing, soundOpen: limitBusy.open, samples: limitBusy.samples, now: now) != nil
                || !pids.isDisjoint(with: limitBusy.recording)
            limiter.hold(key, busy || (g.trust != nil && g.trust == frontKey))
        }
        // rules with a level: each running rule's processes as one group, held to the level's amount
        let levels = activeLevels
        var byRule: [String: [Ruled]] = [:]
        for r in ruled where levels[r.key] != nil { byRule[r.key, default: []].append(r) }
        for (key, _) in groups where key.hasPrefix("rule:") && byRule[String(key.dropFirst(5))] == nil { limiter.remove(key) }
        for (rule, rs) in byRule {
            guard let level = levels[rule] else { continue }
            let slowing = rs.contains { r in cooled.values.contains { $0.pid == r.pid && $0.rule == rule } }
            let key = "rule:" + rule
            guard slowing else { limiter.remove(key); continue }
            let pids = Set(rs.map(\.pid))
            if let g = groups[key] {
                limiter.update(key, pids: pids)
                let busy = BusyWith.reason(group: pids, playing: limitBusy.playing, soundOpen: limitBusy.open, samples: limitBusy.samples, now: now) != nil
                || !pids.isDisjoint(with: limitBusy.recording)
                limiter.hold(key, busy)
                _ = g
            } else {
                limiter.set(key, pids: pids, trust: rule, root: rs[0].pid, level: level)
            }
            for (k, i) in cooled where i.rule == rule { cooled[k]?.capLevel = level }
        }
    }

    // MARK: - Every time

    /// Run an app's tools cooler (see ToolsCooler): the busy programs it started that the card measured (`members`),
    /// each through `setBackground`, so one on the protected list is left alone. Says how many, and how many were left.
    public func setCoolerGroup(app: pid_t, members: [pid_t]) -> Outcome {
        guard let a = NSRunningApplication(processIdentifier: app), let bundle = a.bundleURL?.path else {
            log("Run its tools cooler pressed: the app had already gone"); return .gone
        }
        let name = a.localizedName ?? ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
        return coolTools(app: app, name: name, bundle: bundle, members: members)
    }

    /// `setCoolerGroup`, once the app is read.
    func coolTools(app: pid_t, name: String, bundle: String, members: [pid_t]) -> Outcome {
        let r = toolsStore.slow(app: app, name: name, bundle: bundle, members: members) { setBackground($0, $1) }
        log("Run \(CaseReport.publicName(bundle) ?? "an app")'s tools cooler pressed: \(r.slowed) of \(r.of) slowed")
        if let problem = toolsStore.problem { log("Tools running cooler: \(problem)") }
        toolsVersion += 1
        guard r.slowed > 0 else {
            return .failed(r.of == 0 ? "Cool Head found none of \(name)'s busy programs to slow; they may have just finished"
                                     : "macOS or Cool Head's list of what it leaves alone kept \(name)'s tools at full speed")
        }
        let left = r.of - r.slowed
        return .done("Slowing \(name)'s busy tools to keep your Mac quick. They are still working, just more slowly, and so is what they start."
                     + (left > 0 ? " Cool Head left \(left == 1 ? "one" : "\(left)") alone, since it may not slow \(left == 1 ? "it" : "them")." : "")
                     + " Speed them up any time from the top of this panel.")
    }

    /// "Run the busiest programs cooler" (see ToolsCooler.slowPrograms): each group's busy programs, `targets` by the
    /// group's key (the app's number, or the program's own). Says which groups, and how many programs were left alone.
    public func setCoolerBusiest(_ targets: [Int32: [Int32]]) -> Outcome {
        var names: [String] = [], reportNames: [String] = [], slowed = 0, of = 0, heldBack = 0
        let playing = BusyWith.playingNow(), recording = BusyWith.recordingNow() ?? []
        let soundOpen = playing == nil ? BusyWith.soundOpenNow() : []
        for (key, members) in targets.sorted(by: { $0.key < $1.key }) {
            let app = NSRunningApplication(processIdentifier: key)
            let bundle = app?.activationPolicy == .regular ? app?.bundleURL?.path : nil
            guard let name = bundle.flatMap({ _ in app?.localizedName }) ?? programPath(key).map({ ($0 as NSString).lastPathComponent }) ?? Proc.bsd(key)?.name else { continue }
            // sound or a call that began since the card was drawn: that group is left as it is
            let parent = ToolsCooler.parents()
            let all = Set([key]).union(ToolsCooler.descendants(of: [key], parent: parent))
            if BusyWith.playingSound(group: all, playing: playing, soundOpen: soundOpen) || !all.isDisjoint(with: recording) { heldBack += 1; continue }
            let r = toolsStore.slowPrograms(key: key, name: name, bundle: bundle ?? "", members: members) { setBackground($0, $1) }
            slowed += r.slowed; of += r.of
            if r.slowed > 0 {
                names.append(name)
                reportNames.append(CaseReport.publicName(bundle ?? programPath(key)) ?? "a program")
            }
        }
        log("Run the busiest programs cooler pressed: \(slowed) of \(of) slowed" + (reportNames.isEmpty ? "" : " (\(reportNames.joined(separator: ", ")))"))
        if let problem = toolsStore.problem { log("Tools running cooler: \(problem)") }
        toolsVersion += 1
        guard slowed > 0 else {
            return .failed(of == 0 ? (heldBack > 0 ? "Cool Head left the busiest programs alone, since one is playing sound or on a call now"
                                              : "Cool Head found none of the busiest programs to slow; they may have just finished")
                                   : "macOS or Cool Head's list of what it leaves alone kept them at full speed")
        }
        let left = of - slowed
        return .done("Slowing \(Fmt.list(names)). They are still working, just more slowly, and so is what they start."
                     + (left > 0 ? " Cool Head left \(left == 1 ? "one" : "\(left)") alone, since it may not slow \(left == 1 ? "it" : "them")." : "")
                     + " Speed them up any time from the top of this panel.")
    }

    /// Changes when an app's tools start or stop running cooler, so the panel's list redraws (ToolsCooler isn't observed).
    public private(set) var toolsVersion = 0

    /// The apps whose tools run cooler, as lines for the top of the panel: each with the app's number, its tools'
    /// bundle, and how many of them are still running.
    public var toolsItems: [CooledItem] {
        _ = toolsVersion
        return toolsStore.all.map { g in
            let what = g.programs ? "busy programs" : "tools"
            var c = CooledItem(key: "tools-\(g.app)", pid: g.app, start: Date(timeIntervalSince1970: g.appStart), name: "\(g.name)'s \(what)",
                               reportSubject: "\(CaseReport.publicName(g.bundle) ?? (g.bundle.isEmpty ? "a program" : "an app"))'s \(what)", since: g.since, before: nil, after: nil)
            c.programsOnly = g.programs
            c.toolsOf = g.bundle
            c.toolsRunning = toolsStore.running(g)
            c.toolsReleasing = g.releasing
            return c
        }
    }

    /// Every app's tools back to full speed (Cool Head quitting), except programs held by something else; and the second
    /// setting back of anything set back a moment ago, since no sample follows.
    public func toolsBackToFullSpeed(why: String) {
        guard !toolsStore.all.isEmpty || toolsStore.settingBackAgain else { return }
        if !toolsStore.all.isEmpty { log("Tools running cooler back to full speed: \(why)") }
        toolsStore.releaseAll(set: { setBackground($0, $1) }, heldElsewhere: heldElsewhere)
        toolsVersion += 1
    }

    /// Told of each program about to be slowed, so a release a moment ago doesn't set it back again (ToolsCooler.willSlow);
    /// replaced in the selftest.
    var toolsStore = ToolsCooler.shared { didSet { wireSecondSetting() } }

    /// What a release set back is set back once more 1.5 seconds on (macOS drops a change made while a program is
    /// starting), on the main thread, where the lines are kept; a sample does it too if this hasn't.
    var secondSettingDelay: TimeInterval = 1.5
    private func wireSecondSetting() {
        toolsStore.needsAgain = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + (self?.secondSettingDelay ?? 1.5)) { self?.finishSettingBack() }
        }
    }
    func finishSettingBack() {
        toolsStore.setBackAgain(set: { setBackground($0, $1) }, heldElsewhere: heldElsewhere, after: secondSettingDelay * 0.66)
    }

    /// Every program held by something other than an app's tools: its own Run it cooler, or a rule (on the main thread).
    var heldElsewhere: Set<pid_t> { Set(cooled.values.map(\.pid)) }

    /// Background priority on or off for one process, as rules and anything slowing several processes at once use it.
    /// It never slows one on the protected list (Protected), process by process, so a rule, or a group of processes,
    /// can't slow one by mistake; full speed is always allowed.
    func setBackground(_ pid: pid_t, _ on: Bool) -> Bool {
        if refuseSetting.contains(pid) { return false }
        if on {
            if protects(pid) != nil { return false }
            toolsStore.willSlow(pid)
        }
        return setpriority(4 /* PRIO_DARWIN_PROCESS */, id_t(pid), on ? 0x1000 /* PRIO_DARWIN_BG */ : 0) == 0
    }

    /// By rule: programs it slowed that were set back alone, for its app in front or sped up for now, with when they
    /// started (the main thread). What they started while slowed stays slow, and nothing else records it; so when the
    /// rule ends for good, or Cool Head quits, it is set back too. Dropped when the rule slows the program again (its
    /// line takes over), and, for one that has gone, the next time one is added for the same rule.
    /// Also written to the record a crash leaves (SlowedRecord, `lifted`), so a quit to open again or a crash doesn't lose it.
    @ObservationIgnored private var setBackAlone: [String: [Int32: Double]] = [:] { didSet { saveSlowed() } }

    /// A program that started under one Cool Head holds slow (a line of its own, or one lifted for now) and inherited the
    /// slower speed, by its number and start time, with the program it started under. Found on each sample
    /// (`noteInherited`), so it is still known, and set back directly, after its parent has ended. Lifetime: set when a
    /// sample finds it slow under a held program; read by `setBackWithStarted` (set back with its root) and `slowedNow`
    /// (the record); cleared when it is set back, when it has ended, when it has a line of its own or an app's tools hold
    /// it, and, at a sample, when its root is no longer held (it is then set back, since nothing else would). Written to
    /// the record (`child`) on every change.
    struct Inherited: Equatable { var start: Double; var root: Int32; var rootStart: Double }
    @ObservationIgnored private(set) var inheritedSlow: [Int32: Inherited] = [:] { didSet { saveSlowed() } }

    /// A slowing about to be done, written to the record before it is, so a crash between the two leaves it recorded
    /// (and set back at the next launch) rather than slowed with no record. Cleared once the line is in `cooled`, or the
    /// slowing was refused. Written to the record as what it will be.
    @ObservationIgnored private var pendingSlow: [String: SlowedRecord.Entry] = [:] { didSet { saveSlowed() } }
    /// Called with the program's number just before it is slowed, once it is recorded; for the selftest, to see the record
    /// (or stop the world) at that moment.
    @ObservationIgnored var slowingHook: ((pid_t) -> Void)?
    /// The selftest's: programs macOS "refuses" to change (`setBackground`), and the priority reader.
    @ObservationIgnored var refuseSetting: Set<pid_t> = []
    @ObservationIgnored var readPriority: (pid_t) -> Int? = { Proc.schedulingPriority($0) }
    /// Ruled programs whose slowing macOS refused, by line key: not recorded again before each try, which would write the
    /// record twice a sample. Cleared when it is slowed, or the program is gone from the samples.
    @ObservationIgnored private var ruleRefused: Set<String> = []

    /// When a program a rule slows was first slowed, kept across its app coming to the front and going again: that lifts
    /// only the program, so what it started while slowed stays slow, and the rule slowing it once more does not make it
    /// newer than that. Set when a rule slows it (unknown, `distantPast`, if it was slow already), dropped when it is set
    /// back for good or ends (a different start time is a different program). On the main thread. A launch after a crash
    /// has only the lines' own `since`, and nothing for a lifted program, so what it does not know sets back everything,
    /// as before.
    @ObservationIgnored var ruleFirstSlowed: [pid_t: (start: Double, at: Date)] = [:]

    /// When each held program was first slowed, for leaving what started before (`slowedAt`): its line's `since` (a rule's
    /// is its first slowing), or for one lifted for now, `ruleFirstSlowed`.
    private func slowedAtDates() -> [pid_t: Date] {
        var m: [pid_t: Date] = [:]
        for (p, f) in ruleFirstSlowed where ToolsCooler.same(p, f.start) { m[p] = f.at }
        // the earliest known: a newer line (Run it cooler on a program a rule had lifted) is not a newer slowing
        for i in cooled.values { m[i.pid] = min(m[i.pid] ?? i.since, i.since) }
        return m
    }

    var hasSetBackAlone: Bool { setBackAlone.values.contains { !$0.isEmpty } }

    private func recordSetBackAlone(_ rule: String, _ pid: pid_t, _ start: Double?) {
        guard let s = start ?? ToolsCooler.startTime(pid) else { return }
        var m = (setBackAlone[rule] ?? [:]).filter { ToolsCooler.same($0.key, $0.value) }
        m[pid] = s
        setBackAlone[rule] = m
    }

    /// What was set back alone for one rule, or (nil) for rules that no longer exist, taken off the list.
    private func takeSetBackAlone(_ key: String?, all: Bool = false) -> [(pid: pid_t, start: Date?, rule: String)] {
        let rules = activeRules, held = heldElsewhere.union(toolsStore.held)
        let keys = setBackAlone.keys.filter { all || (key != nil && $0 == key!) || (key == nil && rules[$0] == nil) }
        // one something else holds slow since (Run it cooler on it, an app's tools) is theirs now, so it is dropped
        return keys.flatMap { k in (setBackAlone.removeValue(forKey: k) ?? [:]).filter { !held.contains($0.key) }.map { (pid: $0.key, start: Date(timeIntervalSince1970: $0.value), rule: k) } }
    }

    /// Back to full speed for good: each of these, and what it started while slowed (macOS passes the slower speed on to
    /// it), except what something else holds slow (a line of its own, an app's tools, or `also`) and what that started.
    /// One an app's tools hold is set back alone, as the rest under it is theirs. Not for a slowing lifted only while an
    /// app is in front: the rule slows the app again after, but not what it had already started. The ones of `these` that
    /// macOS accepted.
    @discardableResult
    func setBackWithStarted(_ these: [(pid: pid_t, start: Date?)], also: Set<pid_t> = [], slowedAt: [pid_t: Date] = [:]) -> Set<pid_t> {
        let tools = toolsStore.held
        var roots: [Int32: Double] = [:], done = Set<pid_t>()
        for t in these {
            if tools.contains(t.pid) { if setBackground(t.pid, false) { done.insert(t.pid) } }
            else if let s = t.start?.timeIntervalSince1970 ?? ToolsCooler.startTime(t.pid) { roots[t.pid] = s }
        }
        // what started under them while they were slow, directly, so one whose parent has ended is not lost
        let skip = heldElsewhere.union(tools).union(also)
        let rootPIDs = Set(these.map(\.pid))
        var kids: [Int32: Double] = [:]
        for (c, k) in inheritedSlow where rootPIDs.contains(k.root) && these.contains(where: { $0.pid == k.root && ($0.start.map { abs($0.timeIntervalSince1970 - k.rootStart) < 1 } ?? true) }) && roots[c] == nil && !skip.contains(c) && ToolsCooler.same(c, k.start) {
            roots[c] = k.start; kids[c] = k.start
        }
        let leave = skip.subtracting(roots.keys)
        let r = toolsStore.setBack(roots, set: { setBackground($0, $1) }, leave: leave, slowedAt: slowedAt.mapValues(\.timeIntervalSince1970))
        // dropped once set back or gone; one macOS kept slow stays recorded, to be tried again
        var left = inheritedSlow
        for (c, st) in kids where r.accepted.contains(c) || !ToolsCooler.same(c, st) { left[c] = nil }
        // one macOS refused is recorded again, with no program held above it, so the next sample tries again (and a crash
        // before then leaves it in the record)
        // one set back that had been refused before is no longer to be tried
        for t in these where r.accepted.contains(t.pid) || done.contains(t.pid) { if left[t.pid]?.root == -1 { left[t.pid] = nil } }
        for t in these where tools.contains(t.pid) == false {
            guard let st = t.start?.timeIntervalSince1970 ?? roots[t.pid], !r.accepted.contains(t.pid), ToolsCooler.same(t.pid, st) else { continue }
            if left[t.pid] == nil { left[t.pid] = Inherited(start: st, root: -1, rootStart: 0) }
        }
        if left != inheritedSlow { inheritedSlow = left }

        // said once: not again for the same programs refused at each sample
        let retrying = !these.isEmpty && these.allSatisfy { inheritedSlow[$0.pid]?.root == -1 }
        if r.kept > 0 && !retrying { log("Back to full speed: macOS kept \(r.kept) of the programs set back, or started by them, slow") }
        return done.union(r.accepted)
    }

    /// Every program Cool Head holds slow or has lifted for now, by number and start time (still running, the same one).
    private func heldRoots() -> [Int32: Double] {
        var m: [Int32: Double] = [:]
        for i in cooled.values { if let s = i.start?.timeIntervalSince1970, ToolsCooler.same(i.pid, s) { m[i.pid] = s } }
        for rule in setBackAlone.values { for (p, s) in rule where ToolsCooler.same(p, s) { m[p] = s } }
        return m
    }

    /// On each sample (on the main thread): finds what started under a held program and inherited its slower speed
    /// (`inheritedSlow`), forgets what has ended or has a line of its own, and sets back one whose root is no longer held
    /// (every way a line ends sets back what it started, so this is a net for a path that doesn't), since nothing else
    /// would. Costs nothing when nothing is held.
    func noteInherited() {
        let roots = heldRoots()
        // a slowing just about to be done, or one whose priority came late, is that line's, not a recorded child
        pendingSlow = pendingSlow.filter { ToolsCooler.same($0.value.pid, $0.value.start) }
        let skip = heldElsewhere.union(toolsStore.held).union(pendingSlow.values.map(\.pid))
        var next = inheritedSlow.filter { ToolsCooler.same($0.key, $0.value.start) && !skip.contains($0.key) }
        // one macOS refused (root -1) is tried again below, and stays recorded; the rest have lost their root
        let retry = next.filter { $0.value.root == -1 }
        let strays = next.filter { kid in kid.value.root != -1 && roots[kid.value.root].map { abs($0 - kid.value.rootStart) < 1 } != true }
        for k in strays.keys { next[k] = nil }
        if !roots.isEmpty {
            let parent = ToolsCooler.parents()
            let cardSince = slowedAtDates().mapValues(\.timeIntervalSince1970)
            // each under the nearest held program above it, so one held under another is never set back with the outer one
            for d in ToolsCooler.descendants(of: Set(roots.keys), parent: parent) where next[d] == nil && !skip.contains(d) && roots[d] == nil
                && (Proc.schedulingPriority(d) ?? 99) <= 4 {
                var chain = [d], q = parent[d] ?? 0, hops = 0
                while q > 1, roots[q] == nil, hops < 64 { chain.append(q); q = parent[q] ?? 0; hops += 1 }
                // what started before a card's slowing can't have inherited it (it was slowed by something else)
                if let at = cardSince[q], chain.contains(where: { (ToolsCooler.startTime($0) ?? .infinity) < at - 1 }) { continue }
                if let rootStart = roots[q], let st = ToolsCooler.startTime(d) { next[d] = Inherited(start: st, root: q, rootStart: rootStart) }
            }
        }
        if next != inheritedSlow { inheritedSlow = next }
        let again = strays.merging(retry) { a, _ in a }
        if !again.isEmpty {
            // one macOS refuses again stays recorded (`setBackWithStarted`), with nothing written or said until that changes
            let back = setBackWithStarted(again.map { ($0.key, Date(timeIntervalSince1970: $0.value.start)) })
            if !back.isEmpty {
                log("Back to full speed: \(back.count) of \(again.count) \(again.count == 1 ? "program" : "programs") started by a slowed program that is no longer held")
            }
        }
    }
    /// Puts back to full speed everything a rule slowed, for one rule or (nil) for rules that no longer exist, with what
    /// each started, unless it is only `forNow`, while its app is in front.
    private func liftRule(_ key: String?, forNow: Bool = false) {
        let rules = activeRules
        let dates = slowedAtDates()
        var lifted: [CooledItem] = []
        for (k, item) in cooled {
            guard let r = item.rule, key.map({ $0 == r }) ?? (rules[r] == nil) else { continue }
            lifted.append(item)
            cooled.removeValue(forKey: k)
        }
        if forNow {
            for i in lifted { _ = setBackground(i.pid, false); if let r = i.rule { recordSetBackAlone(r, i.pid, i.start?.timeIntervalSince1970) } }
        } else {
            // and what was set back alone before, whose app was in front or sped up
            let alone = takeSetBackAlone(key)
            let accepted = setBackWithStarted(lifted.map { ($0.pid, $0.start) } + alone.map { ($0.pid, $0.start) }, slowedAt: dates)
            for p in accepted { ruleFirstSlowed[p] = nil }
            // one macOS refused stays remembered, for the next sample's look
            for a in alone where !accepted.contains(a.pid) { recordSetBackAlone(a.rule, a.pid, a.start?.timeIntervalSince1970) }
        }
    }

    /// The app in front changed (on the main thread): an app with a rule is back to full speed at once; the one you left
    /// is slowed a few seconds later, on a sample.
    func frontChanged(_ appPath: String?) {
        let key = appPath.map { Trust.key(appPath: $0) }
        if let old = frontKey, old != key { leftFront[old] = Date() }
        frontKey = key
        guard let key, activeRules[key] != nil, cooled.values.contains(where: { $0.rule == key }) else { return }
        liftRule(key, forNow: true)
        onPublish?()
    }

    /// Slows or speeds up what rules cover, on each sample (on the main thread). Only your own processes are covered,
    /// and Cool Head never slows the app in front. Internal, not private, so the checks can hand it a sample's processes.
    func applyRules(_ ruled: [Ruled], _ now: Date) {
        lastRuled = ruled
        let running = Set(ruled.map(\.id))
        ruleRefused.formIntersection(running)
        // one that is no longer slow, and not just lifted for its app in front, was set back by something else
        let liftedNow = Set(setBackAlone.values.flatMap { $0.keys })
        ruleFirstSlowed = ruleFirstSlowed.filter {
            ToolsCooler.same($0.key, $0.value.start) && ((Proc.schedulingPriority($0.key) ?? 99) <= 4 || liftedNow.contains($0.key))
        }
        // a rule switched to This once ends when what was running then has all quit
        let once = onceRules.filter { !$0.value.running.isDisjoint(with: running) }
        if once.count != onceRules.count { setOnceRules(once) }
        let rules = activeRules
        liftRule(nil)
        spedUp = spedUp.filter { rules[$0.key] != nil && !$0.value.isDisjoint(with: running) }
        spedUpAt = spedUpAt.filter { spedUp[$0.key] != nil }
        leftFront = leftFront.filter { rules[$0.key] != nil }
        // a process found for a rule that has ended since the sample read it (This once, its processes all quit; a rule
        // removed) isn't slowed: a new copy started as the last one quit would otherwise be slowed until the next sample
        for r in ruled where rules[r.key] != nil {
            let slow = spedUp[r.key] == nil && CoolerRules.slowNow(key: r.key, frontKey: frontKey, leftFrontAt: leftFront[r.key], now: now)
            let existing = cooled.first { $0.value.pid == r.pid }
            if slow, existing == nil {
                // recorded before it is slowed, unless it would be refused (the protected list), which would write and clear
                // it on every sample
                // when it was first slowed: kept if it was lifted for now, unknown if it is slow already
                let startAt = r.start.timeIntervalSince1970
                // one lifted before, and not known now (a launch since, or a line with no start time), has what it started still
                // slow from its first slowing: unknown, so all of it is set back
                let wasLifted = setBackAlone[r.key]?[r.pid] != nil
                let first = ruleFirstSlowed[r.pid].flatMap { abs($0.start - startAt) < 1 ? $0.at : nil }
                    ?? ((Proc.schedulingPriority(r.pid) ?? 99) <= 4 || wasLifted ? Date.distantPast : now)
                if protects(r.pid) == nil && !ruleRefused.contains(r.id) {
                    pendingSlow[r.id] = .init(key: r.id, pid: r.pid, start: startAt,
                                              from: onceRules[r.key] != nil ? .once : .rule, rule: r.key, since: first)
                }
                defer { pendingSlow[r.id] = nil }
                slowingHook?(r.pid)
                guard setBackground(r.pid, true) else { ruleRefused.insert(r.id); continue }
                ruleRefused.remove(r.id)
                setBackAlone[r.key]?[r.pid] = nil
                ruleFirstSlowed[r.pid] = (startAt, first)
                cooled[r.id] = CooledItem(key: r.id, pid: r.pid, start: r.start, name: rules[r.key] ?? "It", reportSubject: "something on Always cooler",
                                          since: first, before: nil, after: nil, rule: r.key, trustKey: r.key)
            } else if !slow, let (k, item) = existing, item.rule != nil {
                _ = setBackground(r.pid, false)
                recordSetBackAlone(r.key, r.pid, r.start.timeIntervalSince1970)
                cooled.removeValue(forKey: k)
            }
        }
    }

    /// Your own processes that a rule covers (on the sampling queue). Only when there are rules; a language runtime's
    /// arguments are read only when a rule is for a script.
    private func ruledProcesses(_ pids: [pid_t], me: pid_t) -> [Ruled] {
        let rules = activeRules
        guard !rules.isEmpty else { ruleKeys = [:]; return [] }
        let scripts = rules.keys.contains { $0.hasPrefix("script:") }
        var keys: [pid_t: (start: TimeInterval, scripts: Bool, key: String?)] = [:]
        var out: [Ruled] = []
        for pid in pids where pid != me {
            guard let b = Proc.bsd(pid), b.uid == getuid() else { continue }
            let st = b.start.timeIntervalSince1970
            let key: String?
            if let k = ruleKeys[pid], k.start == st, k.scripts == scripts { key = k.key } else {
                let path = Proc.path(pid)
                let runtime = scripts && Evidence.isRuntime(path: path, name: b.name)
                key = Trust.key(path: path, name: b.name, args: runtime ? Proc.args(pid) : [], cwd: runtime ? Proc.workingDirectory(pid) : nil)
            }
            keys[pid] = (st, scripts, key)
            // nothing on the protected list is slowed, whatever a rule says (setBackground refuses it)
            if let key, rules[key] != nil { out.append(Ruled(pid: pid, start: b.start, key: key)) }
        }
        ruleKeys = keys
        return out
    }

    /// "Every time" on a card, after Run it cooler worked: a rule for what it's about, which takes over the process
    /// already slowed. Trusting it stops, since the two are opposites.
    @discardableResult public func addRule(_ c: LiveCard) -> Bool {
        guard let k = c.trustKey else { return false }
        let off = CoolerRules.add(k, name: c.trustName)
        // limited when Every time is pressed: the rule carries the level, a fixed amount
        if let level = cooled[Watcher.key(c)]?.capLevel {
            CoolerRules.setLevel(k, level)
            limiter.remove(Watcher.key(c))
        }
        for (id, item) in cooled where item.trustKey == k || item.pid == c.pid {
            var i = item; i.rule = k; cooled[id] = i
            // its first slowing is the card's, which a lift for its app in front must not make newer
            if let st = i.start?.timeIntervalSince1970 {
                let kept = ruleFirstSlowed[i.pid].flatMap { abs($0.start - st) < 1 ? $0.at : nil }
                ruleFirstSlowed[i.pid] = (st, min(kept ?? i.since, i.since))
            }
        }
        log("Every time: \(c.reportSubject) runs cooler whenever it runs", about: c.cause)
        switchedOff(off, chose: c.trustName)
        refreshTrust()
        return true
    }

    /// Always cooler's + button: an app chosen in a file dialog. Nothing on the protected list (Protected) can have a
    /// rule: macOS's own apps, security software, or Cool Head.
    public func addRule(appPath: String) -> Bool {
        guard Protected.reason(appPath: appPath) == nil, appPath.hasSuffix(".app") else { return false }
        let name = (FileManager.default.displayName(atPath: appPath) as NSString).deletingPathExtension
        let off = CoolerRules.add(Trust.key(appPath: appPath), name: name)
        log("Every time: an app added from Always cooler")
        switchedOff(off, chose: name)
        refreshTrust()
        return true
    }

    /// Always cooler's Use this one: a rule switched off works again, in place of the one used longest ago.
    public func useRule(key: String) {
        guard let name = CoolerRules.all[key] else { return }
        let off = CoolerRules.use(key)
        log("Every time: a rule switched off is used again")
        switchedOff(off, chose: name)
        refreshTrust(); refreshTidy()
        onPublish?()
    }

    /// Choosing a rule switched others off (only so many work at once): what they slowed is back to full speed, with
    /// any limit they held lifted, and a notice says so. Their rules and limits stay stored.
    private func switchedOff(_ off: [String: String], chose name: String) {
        guard !off.isEmpty else { return }
        for k in off.keys {
            spedUp[k] = nil; spedUpAt[k] = nil
            limiter.remove("rule:" + k)
        }
        liftRule(nil)
        notices.append(CoolerRules.switchedOffNotice(chose: name, off: Array(off.values)))
        log("Every time: \(off.count) rule\(off.count == 1 ? "" : "s") switched off, since only \(CoolerRules.atOnce) work at once")
    }

    /// "Stop every time", or Always cooler's − button: the rule goes, and what it slowed is back to full speed.
    public func removeRule(key: String) {
        spedUp[key] = nil; spedUpAt[key] = nil
        CoolerRules.remove(key)
        CoolerRules.setLevel(key, nil)
        limiter.remove("rule:" + key)
        liftRule(key)
        log("Every time: a rule removed")
        refreshTidy()
        onPublish?()
    }

    // MARK: - The monthly tidy-up (RuleTidy)

    /// Tidy: the rules the card showed that are still unused now (one needed since the card was drawn, or gone, is
    /// left out), each removed as its list's − button removes it, so what a rule slowed is back to full speed and a
    /// trusted item's cards are judged afresh. Puts the tidy-up away for a month, but only once something was removed.
    /// Returns the names removed.
    public func tidy(_ rules: [RuleTidy.Rule], now: Date = Date()) -> [String] {
        let still = Set(RuleTidy.plan(now: now).unused.map(\.id))
        var removed: [String] = []
        for r in rules where still.contains(r.id) {
            switch r.list {
            case .trusted:
                guard Trust.contains(r.key) else { continue }
                Trust.remove(r.key)
            case .cooler:
                guard CoolerRules.contains(r.key) else { continue }
                removeRule(key: r.key)
            }
            removed.append(r.name)
        }
        if !removed.isEmpty { RuleTidy.recordAnswer(now: now) }
        log("Tidy-up: \(removed.count) rule\(removed.count == 1 ? "" : "s") not needed in 30 days removed")
        refreshTrust()
        return removed
    }

    /// Keep them: the rules stay, and the tidy-up is put away for a month.
    public func keepRules(now: Date = Date()) {
        RuleTidy.recordAnswer(now: now)
        log("Tidy-up: the rules not needed in 30 days kept")
        refreshTidy()
        onPublish?()
    }

    /// Lift the limit, for a limit the tidy-up raised: the rule stays, running cooler with no limit, as Cooler on its
    /// line's slider does. Only the limit the card showed (`level`), and only while it's still raised: false, and
    /// nothing changed, once the rule or its limit has changed since.
    @discardableResult public func liftLimit(rule key: String, level: CPUCap.Level) -> Bool {
        guard stillRaised(key, level) else { refreshTidy(); return false }
        CoolerRules.setLevel(key, nil)
        limiter.remove("rule:" + key)
        for (k, i) in cooled where i.rule == key { cooled[k]?.capLevel = nil }
        log("Tidy-up: a rule's limit lifted")
        refreshTidy()
        onPublish?()
        return true
    }

    /// Keep it, for a limit the tidy-up raised: not raised again until the limit changes. False, and nothing kept,
    /// once the rule or its limit has changed since the card showed it.
    @discardableResult public func keepLimit(rule key: String, level: CPUCap.Level) -> Bool {
        guard stillRaised(key, level) else { refreshTidy(); return false }
        RuleDates.keepLimit(key)
        log("Tidy-up: a rule's limit kept")
        refreshTidy()
        onPublish?()
        return true
    }

    /// Whether the tidy-up would still raise this rule's limit, at this level, now.
    func stillRaised(_ key: String, _ level: CPUCap.Level) -> Bool {
        RuleTidy.plan().limits.contains { $0.rule.key == key && $0.level == level }
    }

    /// Rules and limits applied once, now, from a fresh read of your own processes, outside the 10-second sample (on
    /// the main thread, only while the sample isn't running). For notes/cpu-cap.md's live check, which needs only this,
    /// not the whole sample.
    public func applyRulesNow() {
        let ruled = ruledProcesses(Proc.allPIDs(), me: getpid())
        applyRules(ruled, Date())
        applyLimits(ruled, Date())
    }

    /// The This once | Every time switch on a Managed by Cool Head line. To Every time: a rule, carrying its level. To
    /// This once: the rule isn't kept, and what it slows stays as it is until it quits.
    public func setEveryTime(_ item: CooledItem, _ on: Bool) -> Outcome {
        if on {
            if let r = item.rule, let o = onceRules[r] {
                let before = CoolerRules.working
                CoolerRules.add(r, name: o.name)
                if o.level == nil, let name = onceStoredNames[r] { CoolerRules.setStoredName(r, name) } else { CoolerRules.setLevel(r, o.level) }
                // the same rule back, so its dates too: when it was added, last needed, and its limit's record
                if let d = o.dates { RuleDates.restore(.cooler, r, d) }
                // and chosen now, so it is the one that works where only so many can
                RuleDates.chosen(.cooler, r)
                var all = onceRules; all.removeValue(forKey: r); setOnceRules(all)
                log("Every time: a rule kept again")
                let after = CoolerRules.working
                switchedOff(before.filter { after[$0.key] == nil }, chose: o.name)
                refreshTrust(); onPublish?()
                return .done("\(item.name) runs this way every time now.")
            }
            guard item.rule == nil, let k = item.trustKey else { return .failed("it cannot be set to every time") }
            var c = LiveCard(id: "pinned", pid: item.pid, start: item.start, card: Card(state: .working, headline: "", explanation: "", fixes: []),
                             details: [], reportSubject: item.reportSubject)
            c.trustKey = k; c.trustName = item.name; c.displaySubject = item.name
            _ = addRule(c)
            onPublish?()
            return .done("\(item.name) runs this way every time now.")
        }
        guard let r = item.rule, CoolerRules.contains(r) else { return .done("") }
        let name = CoolerRules.all[r] ?? item.name, level = CoolerRules.levels[r]
        let wasFast = spedUp.removeValue(forKey: r) != nil
        spedUpAt[r] = nil
        let running = Set(lastRuled.filter { $0.key == r }.map(\.id)).union(cooled.values.filter { $0.rule == r }.map(\.key))
        let dates = RuleDates.stored(.cooler)[r], storedName = level == nil ? CoolerRules.storedName(r) : nil
        CoolerRules.remove(r)
        // at full speed for now, there's nothing to keep until it quits
        if !wasFast, !running.isEmpty {
            var all = onceRules; all[r] = (name, level, running, dates); setOnceRules(all)
            onceStoredNames[r] = storedName
        }
        log("Every time: switched to this once")
        refreshTrust(); onPublish?()
        return .done(wasFast ? "\(name) is not slowed any more." : "\(name) runs this way until it quits, not the next time.")
    }

    /// "Speed up for now" on a pinned line: back to full speed until it quits; the rule stays.
    public func speedUpForNow(_ item: CooledItem) -> Outcome {
        guard let r = item.rule else { return restore(item) }
        spedUp[r] = Set(lastRuled.filter { $0.key == r }.map(\.id)).union(cooled.values.filter { $0.rule == r }.map(\.key))
        spedUpAt[r] = Date()
        limiter.remove("rule:" + r)
        liftRule(r)
        log("Every time: sped up for now")
        onPublish?()
        return .done("\(item.name) is back to full speed until it quits. It runs cooler again the next time it starts.")
    }

    // MARK: - Across Cool Head's own restart (CarriedLimits)

    /// What is held for now and kept by no rule, as it would be saved (on the main thread): Run it cooler and limits set
    /// once from a card, rules switched to This once, and rules at full speed for now. A line with no start time is left
    /// out, as it couldn't be told from another process with its number.
    func limitsToCarry() -> CarriedLimits {
        var c = CarriedLimits()
        c.items = Watcher.carriedItems(Array(cooled.values))
        c.once = onceRules.sorted { $0.key < $1.key }.map { r, o in
            .init(rule: r, name: o.name, level: o.level?.rawValue, running: o.running.sorted(), dates: o.dates)
        }
        c.spedUp = spedUp.sorted { $0.key < $1.key }.map { r, running in .init(rule: r, running: running.sorted(), at: spedUpAt[r] ?? Date()) }
        c.ruled = cooled.values.filter { $0.rule != nil }.sorted { $0.key < $1.key }.compactMap { i in
            guard let r = i.rule, let s = i.start else { return nil }
            return .init(key: i.key, pid: i.pid, start: s.timeIntervalSince1970, rule: r, name: i.name, since: i.since)
        }
        return c
    }

    /// Set just before Cool Head quits to open again (an update it installs), so the quit carries what it holds for now
    /// (`beforeQuit`); a plain Quit leaves it false. Set on the main thread, read once at quit.
    @ObservationIgnored public var quittingToReopen = false

    /// The lines set from a card (no rule) as they would be saved, oldest first; one with no start time is left out, as
    /// it couldn't be told from another process with its number. (An app's tools run cooler are never in `cooled`.)
    static func carriedItems(_ lines: [CooledItem]) -> [CarriedLimits.Item] {
        lines.filter { $0.rule == nil }.sorted { $0.since < $1.since }.compactMap { i in
            i.start.map { s in
                .init(key: i.key, pid: i.pid, start: s.timeIntervalSince1970, name: i.name, reportSubject: i.reportSubject, since: i.since,
                      before: i.before, after: i.after, trustKey: i.trustKey, level: i.capLevel?.rawValue)
            }
        }
    }

    /// At quit, before every limit is lifted. When Cool Head is quitting to open again (`quittingToReopen`), what it holds
    /// for now is saved for the next launch to put back (`saveCarried`). A plain Quit carries nothing, and removes what an
    /// earlier quit saved: what it held for now ends here, as it always has, so each line set from a card and each process
    /// a This once rule slowed is set back to full speed, since nothing would undo the background priority it would keep.
    /// A stored rule's lines keep theirs, as the rule slows them again at the next launch, and they alone stay in the
    /// record a crash would leave (SlowedRecord), so the next launch checks the rule still keeps them slowed. A quit to
    /// open again leaves that record as it is, as the copy it saves decides those processes at the next launch.
    public func beforeQuit() {
        noteInherited()      // what started since the last sample is recorded (or set back) too
        if quittingToReopen { saveCarried(); return }
        CarriedLimits.save(CarriedLimits())
        let cards = cooled.values.filter { $0.rule == nil }
        let once = cooled.values.filter { $0.rule.map { onceRules[$0] != nil } ?? false }
        let ended = cards + once
        // a slowing macOS showed late, with no line: set back too, as nothing would at the next launch
        let late = pendingSlow.values.filter { p in !ended.contains { $0.pid == p.pid } }.map { ($0.pid, Optional(Date(timeIntervalSince1970: $0.start))) }
        let accepted = setBackWithStarted(ended.map { ($0.pid, $0.start) } + late + takeSetBackAlone(nil, all: true).map { ($0.pid, $0.start) },
                                          slowedAt: slowedAtDates())
        for p in accepted { ruleFirstSlowed[p] = nil }
        let freed = ended.filter { accepted.contains($0.pid) }.count
        // a stored rule's lines stay slow, and what started under them; everything else was set back just above
        let now = slowedNow()
        let ruleRoots = Set(now.filter { $0.from == .rule }.map(\.pid))
        saveSlowed(now.filter { $0.from == .rule || ($0.from == .child && ($0.root == -1 || $0.root.map(ruleRoots.contains) == true)) })
        if !cards.isEmpty || !once.isEmpty || !onceRules.isEmpty || !spedUp.isEmpty {
            log("Quit, not to open again, so nothing is carried: \(freed) of \(cards.count + once.count) set back to full speed (\(cards.count) set from cards, \(once.count) slowed by This once)")
        }
    }

    /// Saves what `limitsToCarry` holds, for the next launch. A line it leaves out (one with no start time: a card's, or a
    /// rule's that began as a card's and was set to Every time) is set back to full speed now, since nothing would undo
    /// the background priority it would keep.
    func saveCarried() {
        let c = limitsToCarry()
        CarriedLimits.save(c)
        let left = cooled.values.filter { $0.start == nil }
        let accepted = setBackWithStarted(left.map { ($0.pid, $0.start) })
        let freed = left.filter { accepted.contains($0.pid) }.count
        if !c.isEmpty || !left.isEmpty {
            log("Saved for the next launch: \(c.items.count) set from cards, \(c.once.count) This once, \(c.spedUp.count) sped up for now, \(c.ruled.count) slowed by rules"
                + (left.isEmpty ? "" : "; \(left.count) with no start time not saved, \(freed) of them set back to full speed"))
        }
    }

    /// At launch (on the main thread, after the app in front is known): puts back what the last quit saved, only on the
    /// same processes. A line set from a card runs cooler again, and is held to its limit, with the app in front left
    /// free as the next sample would; one on the protected list now isn't put back, and is set back to full speed, since
    /// the background priority it had kept through the quit would otherwise stay with no line to undo it. A rule switched
    /// to This once, or sped up for now, keeps only the processes still running, and ends now if none is; the next sample
    /// slows what the rule covers, as before the restart. What a rule had slowed comes back as the rule's line while the
    /// rule still applies, so the samples after manage it as before (the app in front set back to full speed), and is set
    /// back to full speed when the rule has ended, since nothing else would undo it, or is for the app in front, as the
    /// next sample would. Its level is the rule's now. (A rule sped up for now has no lines.) The samples'
    /// last list of ruled processes is set from what came back, so a change made before the first sample lands (a
    /// limit set on a rule sped up for now, This once, Speed up for now) sees them. A limit whose level this version doesn't know comes back as
    /// running cooler with no limit, so its line still shows and can be set again. What couldn't be read, or put back,
    /// is said in the log; a copy that couldn't be read at all is also said at the top of the panel, since what it held
    /// may still be slowed.
    func restoreCarried(_ c: CarriedLimits) {
        var items = 0, once = 0, fast = 0, ruledBack = 0, ruledEnded = 0, ruledFront = 0, refused = 0, unknownLevel = 0
        func known(_ stored: String?) -> CPUCap.Level? {
            guard let stored else { return nil }
            let l = CPUCap.Level(stored: stored)
            if l == nil { unknownLevel += 1 }
            return l
        }
        // let go for good, once every line that comes back is in place
        var ended: [(pid: pid_t, start: Date?)] = []
        func recordEnded(_ pid: pid_t, _ start: Double) { ended.append((pid, Date(timeIntervalSince1970: start))) }
        for i in c.items where CarriedLimits.same(i.pid, start: i.start) {
            guard setBackground(i.pid, true) else { recordEnded(i.pid, i.start); refused += 1; continue }
            let level = known(i.level)
            cooled[i.key] = CooledItem(key: i.key, pid: i.pid, start: Date(timeIntervalSince1970: i.start), name: i.name,
                                       reportSubject: i.reportSubject, since: i.since, before: i.before, after: i.after,
                                       trustKey: i.trustKey, capLevel: level)
            if let level {
                limiter.set(i.key, pids: Watcher.groupPIDs(trust: i.trustKey, root: i.pid), trust: i.trustKey, root: i.pid, level: level)
                limiter.hold(i.key, i.trustKey != nil && i.trustKey == frontKey)
            }
            items += 1
        }
        var rules = onceRules
        for o in c.once {
            let running = Set(o.running.filter(CarriedLimits.running))
            guard !running.isEmpty else { continue }
            rules[o.rule] = (o.name, known(o.level), running, o.dates)
            once += 1
        }
        setOnceRules(rules)
        for s in c.spedUp {
            let running = Set(s.running.filter(CarriedLimits.running))
            guard !running.isEmpty else { continue }
            spedUp[s.rule] = running; spedUpAt[s.rule] = s.at
            fast += 1
        }
        let active = activeRules
        for l in c.ruled where CarriedLimits.same(l.pid, start: l.start) {
            guard active[l.rule] != nil else { recordEnded(l.pid, l.start); ruledEnded += 1; continue }
            guard l.rule != frontKey else { _ = setBackground(l.pid, false); ruledFront += 1; continue }
            guard setBackground(l.pid, true) else { recordEnded(l.pid, l.start); refused += 1; continue }
            cooled[l.key] = CooledItem(key: l.key, pid: l.pid, start: Date(timeIntervalSince1970: l.start), name: l.name,
                                       reportSubject: "something on Always cooler", since: l.since, before: nil, after: nil,
                                       rule: l.rule, trustKey: l.rule, capLevel: activeLevels[l.rule])
            ruledBack += 1
        }
        setBackWithStarted(ended)
        // what the samples last found, as far as what came back says: until the first sample lands
        var seen = Set<String>()
        lastRuled = (cooled.values.compactMap { i in i.rule.flatMap { r in i.start.map { Ruled(pid: i.pid, start: $0, key: r) } } }
            + onceRules.flatMap { r, o in o.running.compactMap { CarriedLimits.ruled($0, key: r) } }
            + spedUp.flatMap { r, ids in ids.compactMap { CarriedLimits.ruled($0, key: r) } })
            .filter { seen.insert($0.id).inserted }
        if !c.isEmpty {
            let gone = c.items.count - items + c.once.count - once + c.spedUp.count - fast + c.ruled.count - ruledBack - ruledEnded - ruledFront - refused
            log("Put back from before the restart: \(items) of \(c.items.count) set from cards, \(once) of \(c.once.count) This once, "
                + "\(fast) of \(c.spedUp.count) sped up for now, \(ruledBack) of \(c.ruled.count) slowed by rules; \(gone) had quit"
                + (ruledEnded > 0 ? "; \(ruledEnded) slowed by a rule that has ended, set back to full speed" : "")
                + (ruledFront > 0 ? "; \(ruledFront) slowed by a rule for the app in front, set back to full speed" : "")
                + (refused > 0 ? "; \(refused) that could not be slowed again (on the list Cool Head leaves alone, or refused by macOS), set back to full speed" : "")
                + (unknownLevel > 0 ? "; \(unknownLevel) with a limit this version does not know, back with no limit" : ""))
        }
        if c.unread > 0 {
            log("Put back from before the restart: \(c.unread) saved \(c.unread == 1 ? "entry" : "entries") could not be read, and \(c.unread == 1 ? "was" : "were") left out")
            notices.append("Cool Head could not read all the limits it held when it last quit, so an app it slowed may stay that way until it quits.")
        }
    }

    // MARK: - After a crash or a force quit (SlowedRecord)

    /// What was written last, so a change that leaves the record as it was writes nothing (on the main thread).
    @ObservationIgnored private var slowedSaved: [SlowedRecord.Entry]?
    /// True while the launch reads the record and puts lines back (`recoverSlowed` until `restoreAtLaunch` ends): the
    /// record isn't written then, so a crash part way through leaves it whole, with what it held and what the carried
    /// copy holds, rather than only the lines put back so far.
    @ObservationIgnored private var slowedHeld = false

    /// The record as it would be written now: each line with a start time, and where its slowing came from (a card, a
    /// rule switched to This once, or a stored rule). One with no start time is left out, as it couldn't be told from
    /// another process with its number.
    func slowedNow() -> [SlowedRecord.Entry] {
        var out = cooled.values.compactMap { i -> SlowedRecord.Entry? in
            guard let s = i.start else { return nil }
            let from: SlowedRecord.From = i.rule.map { onceRules[$0] != nil ? .once : .rule } ?? .card
            return .init(key: i.key, pid: i.pid, start: s.timeIntervalSince1970, from: from, rule: i.rule, since: i.since)
        }
        // about to be slowed: recorded first, so a crash between leaves it recorded
        out += pendingSlow.filter { cooled[$0.key] == nil }.map(\.value)
        // lifted for now, with what it started while slowed still slow; and what started under a slowed program
        for (rule, m) in setBackAlone { for (p, st) in m {
            out.append(.init(key: "lifted-\(p)-\(st)", pid: p, start: st, from: .lifted, rule: rule, since: Date(timeIntervalSince1970: st)))
        } }
        let lines = Set(out.map(\.pid))
        for (p, k) in inheritedSlow where !lines.contains(p) {
            out.append(.init(key: "child-\(p)-\(k.start)", pid: p, start: k.start, from: .child, rule: nil, since: Date(timeIntervalSince1970: k.start),
                             root: k.root, rootStart: k.rootStart))
        }
        return out.sorted { ($0.pid, $0.start) < ($1.pid, $1.start) }
    }

    /// Writes the record a crash leaves (`entries`, else `slowedNow`), when it differs from what was written last.
    func saveSlowed(_ entries: [SlowedRecord.Entry]? = nil) {
        guard !slowedHeld else { return }
        let e = entries ?? slowedNow()
        guard e != slowedSaved else { return }
        SlowedRecord.save(e)
        slowedSaved = e
    }

    /// At launch (on the main thread, after the app in front is known): what Cool Head had slowed when it last ended is
    /// settled (`recoverSlowed`), then what a quit to open again carried is put back (`restoreCarried`), and only then is
    /// the record written, afresh, from the lines that came back, so nothing in the old one is acted on again, and a crash
    /// before then leaves the old one whole (`slowedHeld`).
    func restoreAtLaunch(_ carried: CarriedLimits) {
        // anything a limiter left stopped is continued first, with or without the unit that stopped it; a carried limit
        // is then set again on its process
        CPULimitRecord.recover()
        // which Every time rules work, as the count may have changed since (a license added, or a trial ended): any
        // switched off now go back to full speed with the rest of what the record holds, and a notice says so
        let off = CoolerRules.settleAtLaunch()
        if !off.isEmpty {
            notices.append(CoolerRules.settledNotice(off: Array(off.values)))
            log("Every time: \(off.count) rule\(off.count == 1 ? "" : "s") switched off at launch, since only \(CoolerRules.atOnce) work at once")
        }
        recoverSlowed(except: carried)
        restoreCarried(carried)
        slowedHeld = false
        saveSlowed()
    }

    /// What the record says Cool Head had at background priority when it last ended, on the same process only (number
    /// and start time), unless the copy a quit to open again saved holds it: that copy decides it (`restoreCarried`).
    /// After a crash or a force quit nothing else would undo it, and its line doesn't come back, so one set from a card,
    /// or slowed by a rule switched to This once (never kept, so ended with Cool Head), is set back to full speed. One a
    /// stored rule slowed comes back as the rule's line, at the rule's level, from when it began, as `restoreCarried`
    /// puts back a rule's carried line: so it is in the record again at once, and the app in front, the samples, and a
    /// change in the panel manage it as before, rather than it waiting, unrecorded and with no line, for the first
    /// sample. Unless the rule wouldn't keep it slowed now: the rule has gone, it's for the app in front, or the process
    /// is on the protected list now (not one that can't be read for a moment, which comes back, and is let go if it is
    /// protected once it can be read); each of those is set back to full speed. Said in the log, counted from what macOS
    /// accepted.
    func recoverSlowed(except carried: CarriedLimits) {
        enum Why { case card, once, ruleGone, ruleFront, ruleProtected, liftedGone, orphan }
        slowedHeld = true
        let (record, unread, readable) = SlowedRecord.load()
        if !readable || unread > 0 { SlowedRecord.keepUnread() }
        if !readable {
            log("At background priority when Cool Head last ended: its record could not be read, so what it had slowed was left as it was")
        } else if unread > 0 {
            log("At background priority when Cool Head last ended: \(unread) \(unread == 1 ? "entry" : "entries") of its record could not be read, "
                + "and \(unread == 1 ? "that process was" : "those processes were") left as \(unread == 1 ? "it was" : "they were")")
        }
        func held(_ e: SlowedRecord.Entry) -> Bool {
            carried.items.contains { $0.pid == e.pid && abs($0.start - e.start) < 1 } || carried.ruled.contains { $0.pid == e.pid && abs($0.start - e.start) < 1 }
        }
        // a rule switched off since (fewer work at once now) is gone for this: what it slowed goes back to full speed
        let rules = CoolerRules.working
        var cards = 0, once = 0, ruleGone = 0, ruleFront = 0, ruleProtected = 0, lines = 0, kept = 0, gone = 0, failed = 0
        var liftedGone = 0, orphans = 0, liftedKept = 0, kidsKept = 0
        // lifted for now, and what started under a slowed program: settled once the lines are known
        var later: [SlowedRecord.Entry] = []
        // to let go for good, once every line that comes back is in place
        var ending: [(entry: SlowedRecord.Entry, why: Why)] = []
        for e in record {
            guard CarriedLimits.same(e.pid, start: e.start) else { gone += 1; continue }
            if e.from == .lifted || e.from == .child { later.append(e); continue }
            if held(e) { kept += 1; continue }
            // a stored rule's, back as its line unless the rule wouldn't keep it slowed now
            let why: Why
            switch e.from {
            case .card: why = .card
            case .once: why = .once
            case .lifted, .child: continue      // settled after the lines (`later`)
            case .rule:
                guard let r = e.rule, let name = rules[r] else { why = .ruleGone; break }
                if r == frontKey { why = .ruleFront }
                else if let p = protects(e.pid), p != .unknown { why = .ruleProtected }
                else if let pr = Proc.schedulingPriority(e.pid), pr > 4 { gone += 1; continue }   // never slowed (a crash before it was): no line
                else {
                    // still at background priority from before: the line only, as `restoreCarried` keeps a rule's
                    cooled[e.key] = CooledItem(key: e.key, pid: e.pid, start: Date(timeIntervalSince1970: e.start), name: name,
                                               reportSubject: "something on Always cooler", since: e.since, before: nil, after: nil,
                                               rule: r, trustKey: r, capLevel: CoolerRules.levels[r])
                    // its first slowing is not known: an earlier build wrote the time of each slowing, which a lift makes newer
                    ruleFirstSlowed[e.pid] = (e.start, Date.distantPast)
                    lines += 1; continue
                }
            }
            ending.append((e, why))
        }
        // lifted for now: remembered again while its rule applies and nothing holds it now (a line of its own takes over),
        // else set back, with what it started
        let carriedPIDs = Set(carried.items.map(\.pid) + carried.ruled.map(\.pid))
        for e in later where e.from == .lifted {
            guard let r = e.rule, rules[r] != nil else { ending.append((e, .liftedGone)); continue }
            if cooled.values.contains(where: { $0.pid == e.pid }) || carriedPIDs.contains(e.pid) { continue }
            recordSetBackAlone(r, e.pid, e.start)
            liftedKept += 1
        }
        // what started under a slowed program: remembered again while that program is held again (a line, or lifted),
        // else set back directly, though its parent may be gone
        var children = inheritedSlow
        for e in later where e.from == .child {
            let held = e.root.flatMap { root in e.rootStart.map { rs in
                CarriedLimits.same(root, start: rs) && (cooled.values.contains { $0.pid == root } || setBackAlone.values.contains { $0[root] != nil }
                    || carried.items.contains { $0.pid == root && abs($0.start - rs) < 1 } || carried.ruled.contains { $0.pid == root && abs($0.start - rs) < 1 })
            } } ?? false
            if held, let root = e.root, let rs = e.rootStart { children[e.pid] = Inherited(start: e.start, root: root, rootStart: rs); kidsKept += 1 }
            else { ending.append((e, .orphan)) }
        }
        if children != inheritedSlow { inheritedSlow = children }
        // one for the app in front is only let go for now, so alone
        var accepted = setBackWithStarted(ending.filter { $0.why != .ruleFront }.map { ($0.entry.pid, Date(timeIntervalSince1970: $0.entry.start)) },
                                          also: Set(carried.items.map(\.pid) + carried.ruled.map(\.pid)),
                                          slowedAt: Dictionary(ending.filter { $0.why == .card }.map { ($0.entry.pid, $0.entry.since) }, uniquingKeysWith: { a, _ in a }))
        for (e, why) in ending where why == .ruleFront && setBackground(e.pid, false) { accepted.insert(e.pid) }
        for (e, why) in ending {
            guard accepted.contains(e.pid) else { failed += 1; continue }
            switch why {
            case .card: cards += 1
            case .once: once += 1
            case .ruleGone: ruleGone += 1
            case .ruleFront: ruleFront += 1
            case .ruleProtected: ruleProtected += 1
            case .liftedGone: liftedGone += 1
            case .orphan: orphans += 1
            }
        }
        // a quit to open again leaves a record that copy holds in full: nothing more to say
        let remembered = liftedKept + kidsKept
        guard record.count - remembered > kept else {
            if remembered > 0 { log("At background priority when Cool Head last ended: \(remembered) remembered again (\(liftedKept) lifted for now, \(kidsKept) started by slowed programs)") }
            return
        }
        let back = cards + once + ruleGone + ruleFront + ruleProtected + liftedGone + orphans
        log("At background priority when Cool Head last ended: \(back) of \(record.count - remembered) set back to full speed (\(cards) set from cards, \(once) slowed by This once"
            + (ruleGone > 0 ? ", \(ruleGone) slowed by a rule that has gone" : "")
            + (ruleFront > 0 ? ", \(ruleFront) slowed by a rule for the app in front" : "")
            + (ruleProtected > 0 ? ", \(ruleProtected) slowed by a rule but on the list Cool Head leaves alone" : "")
            + (liftedGone > 0 ? ", \(liftedGone) lifted for now by a rule that has gone" : "")
            + (orphans > 0 ? ", \(orphans) started by a slowed program that is no longer held" : "")
            + "); \(lines) slowed by rules, back as their lines; \(kept) carried by a quit to open again; \(gone) had quit"
            + (failed > 0 ? "; \(failed) macOS did not set back" : "")
            + (remembered > 0 ? "; \(remembered) remembered again (\(liftedKept) lifted for now, \(kidsKept) started by slowed programs)" : ""))
    }

    // MARK: - Slowed by something (SlowedScan)

    /// Everything Cool Head holds slow or remembers having slowed, by number and start time: its lines, a slowing about
    /// to be done, what started under them, an app's tools, and what the record on disk holds (on the main thread).
    func knownSlowed() -> [(pid: pid_t, start: Double)] {
        var k = slowedNow().map { (pid: $0.pid, start: $0.start) }
        k += SlowedRecord.load().entries.map { (pid: $0.pid, start: $0.start) }
        k += toolsStore.all.flatMap { g in g.slowed.map { (pid: $0.key, start: $0.value) } }
        return k
    }

    /// Where a program is run from; the selftest swaps in its own.
    @ObservationIgnored var programPath: (pid_t) -> String? = { Proc.path($0) }

    /// Programs of yours at background priority that Cool Head has no record of slowing (on the main thread). Report only.
    public func slowedBySomething() -> [SlowedScan.Found] { SlowedScan.find(known: knownSlowed()) }

    /// Undo for one found program: back to full speed, only if it is still the same program, and it alone, never what it
    /// started. Not one Cool Head holds itself (its own line says how to set it back).
    public func undoSlowedBySomething(_ f: SlowedScan.Found) -> Outcome {
        guard ToolsCooler.same(f.pid, f.start) else { return .gone }
        if knownSlowed().contains(where: { $0.pid == f.pid && abs($0.start - f.start) < 1 }) {
            return .failed("Cool Head holds that one itself; set it back from its line")
        }
        guard setBackground(f.pid, false) else { return .failed(String(cString: strerror(errno))) }
        var pri = Proc.schedulingPriority(f.pid)
        if let p = pri, p <= 4 { usleep(300_000); pri = Proc.schedulingPriority(f.pid) }
        guard (pri ?? 99) > 4 else { return .failed("macOS accepted it, but the program is still at background priority") }
        log("Back to full speed for \(CaseReport.publicName(programPath(f.pid)) ?? "a program"): it was slowed by something Cool Head had no record of")
        return .done("\(f.name) is back to full speed.")
    }

    public var needsLook: Bool { level != .good }

    /// The battery's or drive's own heat (see `HardwarePage.Signs.partHeat`): set by the app each time it reads its
    /// hardware report (at launch, on waking, when the panel opens, and every 10 minutes), the same reading the heat
    /// dial and the battery's card use; nil until then.
    public var partHeat: HardwarePage.PartHeat? = nil

    /// Whether a card set aside with Check back in is still hidden: until its time, unless it has got worse since (a
    /// warm battery card set aside comes back the moment it's hot). Every card source and the watcher's own cards use it.
    public func isWaitedOn(_ c: LiveCard, now: Date = Date()) -> Bool {
        snoozed[c.cause].map { $0.until > now && c.severity <= $0.severity } ?? false
    }
    /// Whether a card offers Check back in: not a red safety card (a hot battery), which stays until it eases.
    public static func canWait(_ c: LiveCard) -> Bool { !(c.safety && c.severity >= 2) }

    /// What the menu bar shows, by shape and colour, so it reads without relying on colour alone:
    /// a green circle when all is well, a yellow triangle when something needs a look, a red octagon for a problem.
    public enum Level { case good, warning, issue }
    /// The level of the watcher's own cards. The panel and the menu bar use `level(_:)` with every card on screen.
    public var level: Level { level(cards) }

    /// The level for these cards and this Mac's heat: the same rule as the snowflake at the top of the panel (see
    /// `HardwarePage.running`), so the menu bar icon and the panel always agree.
    public func level(_ cards: [LiveCard], thermal: String? = nil) -> Level {
        [.good, .warning, .issue][HardwarePage.running(thermal: thermal ?? mac.thermal, signs: signs(cards), fans: nil).icon]
    }

    /// What these cards say, for the snowflake. Memory is its own sign; a stuck card or critical memory is severe; a
    /// warm Mac with a cause on screen needs a look, unless that cause is already running cooler.
    public func signs(_ cards: [LiveCard]) -> HardwarePage.Signs {
        func isMemoryCard(_ c: LiveCard) -> Bool { c.id.hasPrefix("memory-") }
        var s = HardwarePage.Signs()
        s.stuck = cards.filter { $0.card.state == .stalled }.count
        s.memoryCritical = cards.contains { isMemoryCard($0) && $0.severity >= 2 }
        s.memoryTight = cards.contains { isMemoryCard($0) && $0.severity < 2 && $0.needsLook }
        s.addingHeat = cards.contains { $0.heatCause && !isCooled($0) }
        s.chipQueued = cards.contains { $0.slowsMac }
        s.toWatch = cards.filter { !isMemoryCard($0) && $0.card.state != .stalled && ($0.needsLook || ($0.draining && !isCooled($0))) }.count
        s.resumeSync = syncPauses.contains { $0.until <= Date() }                       // time to resume syncing
        s.partHeat = partHeat
        return s
    }

    // MARK: - Sampling

    /// `continuous` counts time asleep and `awake` (seconds since the last tick) doesn't, so the difference is sleep.
    /// It is left out of every busy stretch; after over an hour of it, macOS's own services start their stuck count again
    /// (see BusyBreak and BackgroundWork).
    func noteSleep(continuous: UInt64, awake: TimeInterval, now: Date, defaults: UserDefaults) {
        defer { lastContinuous = continuous }
        guard let last = lastContinuous else { return }
        let elapsed = Double(continuous &- last) / 1_000_000_000
        let asleep = BusyBreak.timeAsleep(elapsed: elapsed, awake: awake)
        let ended = busyBreak.add(elapsed: elapsed, awake: awake)
        guard asleep > 0 else { return }
        aside.withLock { $0.recordSleep(asleep, long: ended, woke: now) }
        for pid in Array(tracks.keys) {
            guard var tr = tracks[pid], tr.busySince != nil else { continue }
            tr.asleep += asleep
            if ended { tr.broke = (now, tr.asleep) }
            tracks[pid] = tr
        }
        BackgroundWork.subtractSleep(asleep, ended: ended, defaults)
    }

    /// Evidence for a process as the watcher's cards read it: every one it gathers is marked with sleep.
    func gather(_ pid: pid_t, measured: (cores: Double, written: UInt64), gpu: Double? = nil, readFiles: Bool = true) -> Evidence? {
        var e = Evidence.gather(pid: pid, measured: measured, gpu: gpu, readFiles: readFiles)
        if e != nil { markAside(&e!) }
        return e
    }

    /// Notes on a process's evidence the time since its last progress line and its last output that is not held against
    /// it, so a job is never called stuck for time asleep, paused, or limited.
    func markAside(_ e: inout Evidence, now: Date = Date()) {
        let who = e.start.map { AsideLog.Who(e.pid, $0) }
        let log = aside.value
        if let t = e.progress?.lineTime { e.progress?.aside = log.timeAside(t, who, now: now) }
        if let t = e.lastOutput { e.outputAside = log.timeAside(t, who, now: now) }
    }

    /// macOS's list of every process, noting as it reads who is paused and who Cool Head holds to a CPU limit.
    /// `read`: the selftest gives its own, to start or end a limit while the list is being read.
    func processTableNotingPauses(now: Date, read: () -> [pid_t: Proc.PS] = Proc.psTable) -> [pid_t: Proc.PS] {
        // a limit set aside for now (the app in front, sound, a download) holds nothing. Read on both sides of the list,
        // so a stop by a limit started or ended meanwhile is never taken for a pause
        func limitedPIDs() -> Set<pid_t> { Set(limiter.snapshot.values.filter { !$0.held }.flatMap(\.pids)) }
        let before = limitedPIDs()
        let table = read()
        noteStopped(table, limited: before.union(limitedPIDs()), now: now)
        return table
    }

    /// The limiter's own stops are part of its limit, not pauses.
    func noteStopped(_ table: [pid_t: Proc.PS], limited: Set<pid_t>, now: Date) {
        // ps failing says nothing about anyone, so what was last seen stands
        guard !table.isEmpty else { return }
        func who(_ pid: pid_t) -> AsideLog.Who? { Proc.bsd(pid).map { AsideLog.Who(pid, $0.start) } }
        let paused = table.filter { $0.value.state.hasPrefix("T") && !limited.contains($0.key) }.keys.compactMap(who)
        aside.withLock { $0.recordPausedAndLimited(paused: Set(paused), limited: Set(limited.compactMap(who)), now: now) }
    }

    /// Notes each program of 500 MB or more for MemoryGrowth: every open app (with its helpers; its window count
    /// restarts the record when it changes, as Leaks does), and every other program by itself. Not browsers, macOS's own,
    /// security software, or Cool Head (see MemoryGrowth.tracks and Protected).
    private func noteMemoryGrowth(apps: [(bundle: String, pid: pid_t, bytes: UInt64)], windows: [pid_t: Int], me: pid_t, now: Date) {
        // macOS's window list can fail (it then reads empty); every app's window count would read 0 and restart its record
        for a in apps where !windows.isEmpty {
            let name = ((a.bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            let kind: MemGroup.Kind = MemoryAdvice.browsers.contains(name) ? .browser : .app
            guard MemoryGrowth.tracks(kind, bytes: a.bytes), Protected.reason(pid: a.pid) == nil, let b = Proc.bsd(a.pid) else { continue }
            programSeries.note(.init(name: name, pid: a.pid, start: b.start), .memory, value: Double(a.bytes), tag: windows[a.pid] ?? 0, now: now)
        }
        let inApps = Set(apps.map(\.pid))
        for (pid, tr) in tracks where pid != me && !inApps.contains(pid) && tr.footprint >= MemoryGrowth.floor {
            guard let g = MemoryAdvice.group(pid: pid, path: Proc.path(pid), args: Proc.args(pid), footprint: tr.footprint),
                  g.kind == .job || g.kind == .other, MemoryGrowth.tracks(g.kind, bytes: tr.footprint),
                  Protected.reason(pid: pid) == nil, let b = Proc.bsd(pid) else { continue }
            programSeries.note(.init(name: b.name, pid: pid, start: b.start), .memory, value: Double(tr.footprint), now: now)
        }
    }

    /// The end of each sample, for every process: its share of the graphics chip, whether it is busy, and its reading handed
    /// to the units (see EditionUnit.sampled; none in the free build).
    func settleTracks(gpuTimes: [pid_t: UInt64], dt: Double, me: pid_t, now: Date) {
        // the graphics chip, for every process whoever owns it (macOS's WindowServer draws the screen as another user)
        for pid in Array(tracks.keys) {
            guard var tr = tracks[pid] else { continue }
            if let t = gpuTimes[pid] {
                if dt > 0, let last = tr.gpuTime {
                    let g = GPU.share(from: last, to: t, seconds: dt)
                    tr.gpu = tr.gpu == 0 ? g : 0.5 * tr.gpu + 0.5 * g
                }
                tr.gpuTime = t
            } else { tr.gpuTime = nil; tr.gpu = 0 }
            // busy: half a core, or half the graphics chip; quiet again under a quarter of both
            if tr.cores >= 0.5 || tr.gpu >= GPU.busyShare { tr.busySince = tr.busySince ?? now }
            else if tr.cores < 0.25 && tr.gpu < GPU.quietShare { tr.busySince = nil }
            tracks[pid] = tr
            Units.sampled(ProcessReading(pid: pid, cores: tr.cores, busySince: tr.busySince, isCoolHead: pid == me), now: now)
        }
    }

    private func tick() {
        let now = Date()
        let ticked = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let dt = lastTick.map { Double(ticked &- $0) / 1_000_000_000 } ?? 0
        lastTick = ticked
        noteSleep(continuous: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), awake: dt, now: now, defaults: .standard)
        ChipLoad.shared.sample(now: now)            // the chip's load: read here only, and shown by the dial from MacState
        let me = getpid()
        var seen = Set<pid_t>()
        var own = 0.0, readCores = 0.0, ownUsage: Proc.Usage?
        // what set the stretch since the reading before aside, taken beside Cool Head's own reading below: its tasks
        // (kept until a reading of Cool Head's own uses them, so none is lost if that reading fails), the first look
        // (over or not before this reading), and a CPU limit it holds
        for name in Overhead.Tasks.shared.take() where !ownAside.contains(name) { ownAside.append(name) }
        let lookWasOver = lookOver, limiting = !limiter.isEmpty
        var unreadable: [pid_t] = []
        var readable: [pid_t] = []
        for pid in Proc.allPIDs() {
            guard let u = Proc.usage(pid) else { unreadable.append(pid); continue }
            if pid == me { ownUsage = u }
            seen.insert(pid)
            readable.append(pid)
            var tr = tracks[pid] ?? Track(cpu: u.cpuSeconds, written: u.diskWritten)
            if dt > 0 {
                let c = max(0, u.cpuSeconds - tr.cpu) / dt
                tr.cores = tr.cores == 0 ? c : 0.5 * tr.cores + 0.5 * c
                tr.lastWritten = u.diskWritten &- tr.written
                readCores += c
                if pid == me { own = c }
            }
            tr.cpu = u.cpuSeconds
            tr.written = u.diskWritten
            tr.footprint = u.footprint
            tracks[pid] = tr
        }
        let chip = GPU.reading()
        var gpuTimes: [pid_t: UInt64] = [:]
        for c in chip.connections.values { gpuTimes[c.pid, default: 0] &+= c.time }
        var state = MacState.read()
        state.chipLoad = ChipLoad.shared.value(now: now)
        state.readyNow = ReadyQueue.shared.sample(now: now)
        state.heldQueue = Watcher.holdQueue(state, &queueHold, now: now)
        // for screenshots: COOLHEAD_SNAPSHOT_WARM shows the Mac as warm, so a card shows what it recommends then
        if Watcher.env["COOLHEAD_SNAPSHOT_WARM"] != nil { state.thermal = "fair" }
        // for screenshots and tests: COOLHEAD_TEST_MEMORY shows memory as tight, so the memory card and its options show
        if Watcher.env["COOLHEAD_TEST_MEMORY"] != nil, state.memoryPressure == "normal" { state.memoryPressure = "warning" }
        // memory moved to the disk over about the last 2 minutes, from the running count of swap-outs
        if let pages = state.swapOutPages {
            swapSamples.append((now, pages))
            swapSamples.removeAll { now.timeIntervalSince($0.at) > 125 }
            if let first = swapSamples.first, now.timeIntervalSince(first.at) >= 100, pages >= first.pages {
                state.swappedOutMB = Double(pages - first.pages) * Double(getpagesize()) / 1_048_576
            }
        }
        tightSince = state.memoryPressure == "warning" || state.memoryPressure == "critical" ? (tightSince ?? now) : nil
        let ruled = ruledProcesses(readable, me: me)
        // light or full (see `fullEvery`): from what the programs Cool Head can read used, the graphics chip, the whole
        // chip's load, heat, memory, and what Cool Head itself shows and holds
        var check = CalmCheck(first: dt <= 0)
        if let l = lastFull {
            check.sinceFull = Double(ticked &- l.awake) / 1e9
            check.clockSinceFull = now.timeIntervalSince(l.clock)
        }
        Watcher.measureLoad(&check, tracks: tracks, me: me, gpuTimes: gpuTimes, dt: dt, chipShare: ChipLoad.shared.latest,
                            cores: state.cores, readCores: readCores)
        // as the cards judge them (macCards): heat, and memory tight by macOS's level or by heavy moves to the disk
        check.warm = state.thermal != "nominal"
        check.memoryTight = state.memoryLevel != nil || state.memoryPressure != "normal"
        check.holding = !cooledSeen.isEmpty || !ownPauses.isEmpty || shownSeen.paused || !limiter.isEmpty || !ToolsCooler.shared.all.isEmpty
            || ToolsCooler.shared.settingBackAgain
        check.stuckTimed = !hangSince.isEmpty
        check.showing = shownSeen.cards || shownSeen.firstLook || shownSeen.syncDue || panelSeen
        let ruledNow = Set(ruled.map(\.id))
        check.ruledChanged = ruledNow != ruledAtFull
        check.queued = state.heldQueue != nil
        let power = (heat: state.batteryTempC.map { HardwarePage.batteryHeatLevel($0, charging: state.charging) } ?? 0,
                     charging: state.charging, onPower: state.onPower)
        check.powerChanged = powerAtFull.map { $0 != power } ?? true
        check.hangTest = Watcher.env["COOLHEAD_HANG_SECONDS"] != nil
        let reason = Watcher.fullSampleReason(check), full = reason != nil
        if Watcher.env["COOLHEAD_DEBUG"] != nil, !full {
            FileHandle.standardError.write(String(format: "t+%ds tick light busiest %.2f graphics %.2f unread %.2f\n",
                Int(ProcessInfo.processInfo.systemUptime - Watcher.launchUptime), check.busiestCores, check.busiestGPU, check.unreadCores).data(using: .utf8)!)
        }
        // Cool Head's own share since the last full sample, which this one publishes
        var ownShare = own
        if full, let c = ownUsage?.cpuSeconds {
            if let o = ownAtFull, ticked &- o.awake > 0 { ownShare = max(0, c - o.cpu) / (Double(ticked &- o.awake) / 1e9) }
            ownAtFull = (c, ticked)
        }
        if !full {
            // light: the programs Cool Head can't read keep the figure ps last gave them, until the next full sample
            for pid in unreadable where tracks[pid] != nil { seen.insert(pid) }
        } else {
            lastFull = (ticked, now)
            ruledAtFull = ruledNow
            powerAtFull = power
        }
        // processes owned by other users (root, _mds_stores, _windowserver): macOS doesn't let us read their usage
        // directly, but ps can; its figure is a recent average, which is what a lasting load needs. The same run of ps
        // gives every process's state, for the hang cards. Full samples only.
        let table = full ? processTableNotingPauses(now: now) : [:]
        if full && !unreadable.isEmpty {
            for pid in unreadable {
                guard let pc = table[pid]?.cpu else { continue }
                seen.insert(pid)
                var tr = tracks[pid] ?? Track(cpu: 0, written: 0)
                tr.cores = pc / 100
                tracks[pid] = tr
            }
        }
        tracks = tracks.filter { seen.contains($0.key) }
        settleTracks(gpuTimes: gpuTimes, dt: dt, me: me, now: now)
        // Cool Head's own figures, for its watch of itself, at every sample, light or full: what set this stretch aside is
        // known here (its tasks, the first look, a CPU limit it holds); a window open is known on the main thread. The
        // first look is over before any light sample (it is a reason for a full one), so `lookWasOver` holds for those.
        if let u = ownUsage {
            let aside = ownAside + (lookWasOver ? [] : ["Cool Head took its first look after launch"])
            let asideCPU = limiting ? ["Cool Head held an app to a CPU limit you set"] : []
            ownAside = []
            let mine = chip.connections.isEmpty || chip.skipped > 0 ? nil : chip.connections.filter { $0.value.pid == me }.mapValues(\.time)
            let time = Double(ticked) / 1_000_000_000
            DispatchQueue.main.async { [weak self] in self?.addSelf(time: time, usage: u, gpu: mine, aside: aside, asideCPU: asideCPU) }
        }
        guard full else { return }
        // while anything is limited: what plays sound and what downloads, so a limited app runs freely meanwhile
        if !limiter.isEmpty {
            let playing = BusyWith.playingNow()
            limitBusy = (playing, playing == nil ? BusyWith.soundOpenNow() : [], BusyWith.remember(BusyWith.readDownloads(now: now), in: limitBusy.samples),
                         BusyWith.recordingNow() ?? [])
        }
        let look = noteSample(dt: dt, busySince: Watcher.busySince(tracks, me: me), now: now)
        lookOver = lookOver || look.over
        // the first sample measures no usage, but memory and heat are read at once: their cards show now, with no "nothing
        // is working hard" (explained: true), which can't be known yet
        guard dt > 0 else { publish(state, macCards(state, now: now, explained: true), own: 0, ruled: ruled, look: look); return }
        // an app's tools running cooler: newly busy ones join, and an app that quit has its tools released (ToolsCooler)
        let toolNotes = ToolsCooler.shared.keepUp(busy: tracks.filter { $0.key != me && $0.value.cores >= 0.5 }.map(\.key),
                                                  set: { setBackground($0, $1) }, heldElsewhere: Set(cooledSeen.values.map(\.pid)))
        if !toolNotes.isEmpty { DispatchQueue.main.async { [self] in notices += toolNotes; toolsVersion += 1 } }

        let warm = state.thermal != "nominal"
        // suspects: using half a core or half the graphics chip, for over a minute
        let busy = tracks.filter { $0.key != me && ($0.value.cores >= 0.5 || $0.value.gpu >= GPU.busyShare)
                && now.timeIntervalSince($0.value.awakeSince ?? now) >= Watcher.busyMinute }
            .sorted { max($0.value.cores, $0.value.gpu) > max($1.value.cores, $1.value.gpu) }.prefix(5)
        var live: [LiveCard] = []
        let gathered = busy.compactMap { pid, tr in
            gather(pid, measured: (tr.cores, tr.lastWritten), gpu: gpuTimes[pid] != nil ? tr.gpu : nil).map { e -> (pid_t, Track, Evidence) in
                // your own busy work already at background priority: Run it cooler would do nothing (see RunCooler); not
                // read once Cool Head has slowed it, so "Back to full speed" stays
                var e = e
                if e.mine, e.coresNow >= 0.5, cooledSeen["\(pid)-\(e.start?.timeIntervalSince1970 ?? 0)"] == nil { e.atBackgroundPriority = isAtBackgroundPriority(pid, now) }
                return (pid, tr, e)
            }
        }
        // a game being played comes first: other busy work is offered to run cooler to leave it more room
        let game = gathered.first { $0.2.gameBundle != nil }.flatMap { $0.2.gameBundle }
            .map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension }
        let front = NSWorkspace.shared.frontmostApplication?.bundleURL?.path
        let battery = !state.onPower ? state.batteryPercent : nil       // a desktop has none
        let batteryOff = BatteryCards.off
        // processes writing lots to disk right now (over 100 KB a second), for a busy sync app: a build in a folder it
        // syncs makes it upload every file (see SyncFeed). Read only when a sync app is on the list.
        lazy var writers: [(cwd: String, who: String, bytes: UInt64)] = tracks.compactMap { pid, tr in
            guard pid != me, dt > 0, Double(tr.lastWritten) / dt >= 100_000, let cwd = Proc.workingDirectory(pid), cwd != "/",
                  let b = Proc.bsd(pid), b.uid == getuid(), SyncApps.app(bundle: Evidence.bundle(Proc.path(pid))) == nil else { return nil }
            return (cwd, b.name, tr.lastWritten)
        }
        // the same, with the files each is writing, for a busy Time Machine: a build's output is the cause to fix (see
        // BackupExclusions). Read only when Time Machine is on the list.
        lazy var fileWriters: [(who: String, files: [String], bytes: UInt64)] = tracks.compactMap { pid, tr in
            guard pid != me, dt > 0, Double(tr.lastWritten) / dt >= 100_000, let b = Proc.bsd(pid), b.uid == getuid() else { return nil }
            return (b.name, Proc.openFiles(pid).filter(\.writable).map(\.path), tr.lastWritten)
        }
        // programs whose memory kept growing for hours (see MemoryGrowth), read once for every card of this tick
        lazy var growing = MemoryGrowth.growing(programSeries, now: now)
        for (pid, tr, e) in gathered {
            // matched by process number and start time, as the record is keyed; an app's helper has no record of its own
            let growth = MemoryGrowth.match(growing, pid: pid, start: Proc.bsd(pid)?.start)
            let feed = SyncApps.app(bundle: e.appBundle).flatMap { SyncFeed.find(sync: $0, writers: writers) }
            let backup = Pattern.match(name: e.name, path: e.path, pid: e.pid)?.id == "time-machine" ? BackupExclusions.find(writers: fileWriters) : nil
            // another app's background helper, by its program or a program that started it, up to the first regular app
            // (an app you use is quit, never turned off)
            let programs = ([(pid, e.path)] + e.ancestors.map { ($0.pid, $0.path) })
                .prefix { NSRunningApplication(processIdentifier: $0.0)?.activationPolicy != .regular }.compactMap(\.1)
            let agent = e.mine ? BackgroundAgents.owner(of: Array(programs)) : nil
            let disguise = Disguise.find(e), bg = background(e, tr, state, now)
            let apps = AppBuild.facts(e, isWindowServer: Pattern.match(name: e.name, path: e.path, pid: e.pid)?.id == "windowserver")
            // the program's signature, for a script's or command-line tool's story (read once per file, see Origins)
            let signing = Watcher.signing(e)
            var c = Watcher.cardForBatterySetting(off: batteryOff) { batteryCards in Card.make(e, now: now, busySince: tr.awakeSince, warm: warm, gameRunning: game, frontApp: front, battery: battery,
                          syncFeed: feed, agent: agent, backupFeed: backup, disguise: disguise, background: bg, apps: apps, batteryCards: batteryCards,
                          asleep: tr.asleep, signing: signing, memoryGrowth: growth) }
            guard c.state != .quiet else { continue }
            // something with an every-time rule: the card says so, and doesn't offer Run it cooler again
            if let k = Trust.key(e), CoolerRules.contains(k) { c = c.underRule(app: CoolerRules.isApp(k)) }
            // running cooler wasn't enough: a unit with CPU limits offers one here, and once one is set says where it is;
            // the free build leaves the card as it is
            if let item = cooledSeen["\(pid)-\(e.start?.timeIntervalSince1970 ?? 0)"], item.rule == nil {
                c = c.runningCooler(RunningCooler(subject: Card.subject(e), app: e.appBundle != nil, since: item.since, level: item.capLevel,
                                                  cores: e.coresNow, now: now, path: e.path, trustKey: Trust.key(e),
                                                  virtualMachine: RunCooler.isVirtualMachine(e)))
            }
            // Nerdy stuff, from its slots: the other busiest processes by cores, named, beside this one's readings
            // all of them, so the line for the rest counts every one (the list shows five)
            let others = tracks.filter { $0.key != pid && $0.key != me && $0.value.cores >= 0.1 }.sorted { $0.value.cores > $1.value.cores }
                .compactMap { k, t in Proc.bsd(k).map { ($0.name, t.cores) } }
            var lc = Watcher.busyCard(e, pid: pid, card: c, helper: agent, buildFolder: backup, busySince: tr.busySince, asleep: tr.asleep, now: now, alsoBusy: others, log: activity,
                                      origin: Origins.read(e), warm: warm)
            lc.recordID = cardRecord.id(e, kind: CardRecord.busyKind(e))
            lc.reportSubject = CaseReport.subject(e)
            lc.displaySubject = Card.subject(e)
            lc.trustKey = Trust.key(e)
            lc.trustName = e.browserPart != nil ? (e.app ?? Card.subject(e)) : Card.subject(e)   // trusting a tab trusts the browser
            Watcher.applyTrust(&lc, thermal: state.thermal, busyFor: now.timeIntervalSince(tr.awakeSince ?? now))
            if let pr = Proc.schedulingPriority(pid), pr > 4 { lastPriority[pid] = pr }
            if c.fixes.contains(where: { $0.kind == .share }) {
                lc.report = (CaseReport.title(e, card: c), CaseReport.make(e, card: c, mac: state, busySince: tr.awakeSince, now: now))
            }
            live.append(lc)
        }
        let explained = Watcher.heatExplained(cards: !live.isEmpty, look: look)
        // a stuck process has its own card, in place of a busy one for the same process (an app not responding while busy)
        let hung = hangCards(table, now: now, mac: state)
        live.removeAll { c in hung.contains { $0.pid == c.pid } }
        live += hung
        live += macCards(state, now: now, explained: explained)
        if Watcher.env["COOLHEAD_DEBUG"] != nil {
            let top = tracks.sorted { $0.value.cores > $1.value.cores }.prefix(3)
                .map { "\($0.key):\(String(format: "%.2f", $0.value.cores)) gpu \(String(format: "%.2f", $0.value.gpu)) since \($0.value.awakeSince.map { Int(now.timeIntervalSince($0)) } ?? -1)s" }
            FileHandle.standardError.write("t+\(Int(ProcessInfo.processInfo.systemUptime - Watcher.launchUptime))s tick full=\(reason ?? "") busy=\(busy.count) cards=\(live.map { $0.card.headline.prefix(50) }) top=\(top)\n".data(using: .utf8)!)
        }

        publish(state, live, own: ownShare / Double(max(1, state.cores)), ruled: ruled, look: look)
    }

    /// The cards the panel shows (not dismissed or waited on), each with its history: only these are counted in the card
    /// record. Static, so the selftest runs this same step.
    static func cardsWithHistory(_ live: [LiveCard], hidden: (LiveCard) -> Bool, record: CardRecord, now: Date) -> [LiveCard] {
        var shown = live.filter { !hidden($0) }
        addHistory(&shown, record: record, now: now)
        return shown
    }

    /// A stuck process's origin: none for a process waiting on a drive, whose program may be on that drive.
    static func hangOrigin(_ e: Evidence, kind: Hang.Kind) -> NerdyStuff.Origin? { kind == .diskWait ? nil : Origins.read(e) }

    /// A stuck card's record ID: for a process waiting on a drive, from its path alone, reading no file.
    static func hangRecordID(_ e: Evidence, kind: Hang.Kind, record: CardRecord) -> String {
        record.id(e, kind: "hang-\(kind.rawValue)", readFiles: kind != .diskWait)
    }

    /// Notes the cards about to be shown in the card record, and adds to each its cards like it in the last 7 days.
    /// Done on the cards the panel shows (not dismissed or waited on), after stuck cards replaced busy ones, so only
    /// cards shown are counted. Static, so the selftest runs this same code.
    static func addHistory(_ live: inout [LiveCard], record: CardRecord, now: Date) {
        let ids = live.compactMap(\.recordID)
        let seen = record.note(ids, now: now)
        for i in live.indices {
            guard let id = live[i].recordID, let dates = seen[id], var n = live[i].nerdy else { continue }
            NerdyStuff.add(.init(cards: dates), to: &n)
            live[i].nerdy = n
        }
    }

    /// Cards for processes that are stuck while using almost nothing (see `Hang`), once each has been stuck long enough.
    private func hangCards(_ table: [pid_t: Proc.PS], now: Date, mac: MacState) -> [LiveCard] {
        let me = getpid()
        var current: [pid_t: Hang.Kind] = [:]
        for (pid, row) in table where pid > 1 && pid != me && !ownPauses.contains(pid) {
            if let k = Hang.kind(psState: row.state) { current[pid] = k }
        }
        for pid in Hang.notResponding() where pid != me { current[pid] = .notResponding }
        // keep the time each was first seen stuck, as long as it stays stuck the same way
        hangSince = current.reduce(into: [:]) { out, kv in
            if let was = hangSince[kv.key], was.kind == kv.value { out[kv.key] = was } else { out[kv.key] = (kv.value, now) }
        }
        var out: [LiveCard] = []
        var pids: [pid_t]?
        for (pid, h) in hangSince.sorted(by: { $0.value.since < $1.value.since }).prefix(5) {
            let stuckFor = now.timeIntervalSince(h.since)
            // the first look is cheap: nothing is gathered until it has been stuck at least the shortest threshold
            guard stuckFor >= min(Hang.threshold(h.kind, suspendedInShell: false), Hang.threshold(h.kind, suspendedInShell: true)) else { continue }
            let cores = tracks[pid]?.cores ?? (table[pid]?.cpu ?? 0) / 100
            // touching the files of a process waiting on a drive could leave Cool Head waiting too
            guard let e = gather(pid, measured: (cores, 0), readFiles: h.kind != .diskWait) else { continue }
            let terminal = h.kind == .paused ? Hang.terminalApp(e, pid: pid) : nil
            guard stuckFor >= Hang.threshold(h.kind, suspendedInShell: terminal != nil) else { continue }
            if pids == nil { pids = Proc.allPIDs() }
            let waiting = Proc.children(of: pid, among: pids).compactMap { Proc.bsd($0)?.name }
            let card = Hang.card(h.kind, e, stuckFor: stuckFor, waiting: waiting, volumes: h.kind == .diskWait ? Hang.volumes(pid) : [],
                                  terminal: terminal, now: now)
            var lc = Watcher.hangCard(e, pid: pid, card: card, kind: h.kind, since: h.since, now: now,
                                      threshold: Hang.threshold(h.kind, suspendedInShell: terminal != nil), waiting: waiting, log: activity,
                                      origin: Watcher.hangOrigin(e, kind: h.kind))
            lc.recordID = Watcher.hangRecordID(e, kind: h.kind, record: cardRecord)
            lc.reportSubject = CaseReport.subject(e) + ", " + Hang.words(h.kind)
            lc.displaySubject = Card.subject(e)
            if card.fixes.contains(where: { $0.kind == .share }) {
                lc.report = (CaseReport.title(e, card: card) + ", " + Hang.words(h.kind),
                             CaseReport.make(e, card: card, mac: mac, busySince: h.since, now: now) + "\n**Stuck:** " + Hang.words(h.kind))
            }
            out.append(lc)
        }
        return out
    }

    /// Fast charging while the Mac is warm, at `watts` into the battery. Its own function, so the selftest checks the
    /// same card the panel shows (card-template, figure-once).
    static func chargingCard(watts w: Double, now: Date) -> Card {
        Card(state: .working,
             CardTemplate("Fast charging", .words("adds heat"), .normal,
                          evidence: ["Your Mac charges at about \(Int(w.rounded())) W. Charging slows after 80%."]),
             fixes: [Card.wait(until: nil, now: now, recommended: true),
                     Fix.guide("unplug", "Unplug for a while", "This shows how. Charging stops adding heat until you connect the charger again.",
                               steps: ["Unplug the charger.", "Connect it again when your Mac feels cooler."], recommended: true)])
    }

    /// Programs busy together, each with every program it started, up to the first app you use (see `busyGroups`).
    public struct BusyGroup: Equatable {
        public let name: String
        public let cores: Double
        /// An app you use, counted with the programs it started ("Claude and the programs it started").
        public let started: Bool
        /// One of macOS's own programs, with no app above it ("nehelper, a part of macOS").
        public let macOS: Bool
        /// The app's number and where it is installed, for an option that acts on it; nil for a program with no app.
        public var app: (pid: pid_t, bundle: String)? = nil
        /// Most of its work is programs it started outside its own bundle (builds and tests in Terminal, a session's
        /// tools), rather than the app and its own helpers: those can run cooler, and the app stays as it is.
        public var tools = false
        /// The app in front, which you are using: never offered a quit.
        public var front = false
        /// Playing sound, recording (a call), or downloading (see BusyWith): never offered a quit, never slowed.
        public var busyWith = false
        /// Something Cool Head may not slow: not yours, or security software (see Protected); set for a program with no
        /// app above it, or for an app on the protected list.
        public var held = false
        /// A web browser: tabs, not the whole app, are the first thing to offer.
        public var browser = false
        /// Its processes, for what it is doing now (sound, downloads); not part of what makes two groups the same.
        public var members: Set<pid_t> = []
        public init(name: String, cores: Double, started: Bool = false, macOS: Bool = false) {
            self.name = name; self.cores = cores; self.started = started; self.macOS = macOS
        }
        public static func == (a: BusyGroup, b: BusyGroup) -> Bool {
            a.name == b.name && a.cores == b.cores && a.started == b.started && a.macOS == b.macOS && a.app?.pid == b.app?.pid
                && a.app?.bundle == b.app?.bundle && a.tools == b.tools && a.front == b.front && a.busyWith == b.busyWith && a.browser == b.browser && a.held == b.held
        }
        /// What a record of it is kept under: the app's number, or the program's own when no app is above it.
        var key: pid_t? { app?.pid ?? (macOS ? nil : members.min()) }
        /// What Cool Head can do for this group, or nil when nothing useful (a part of macOS, the app you are using).
        func option() -> Fix? {
            guard !macOS, let a = app else { return nil }
            // the protected list (Protected): never security software or Cool Head, whatever the option; a macOS app
            // (Terminal) may have its tools slowed, each tool checked on its own when it's set (Watcher.setBackground)
            let protected = Protected.reason(appPath: a.bundle)
            if let r = protected, r != .macOS { return nil }
            if tools {
                return Fix(id: "cooler-\(a.pid)", title: "Run \(name)'s tools cooler",
                           consequence: "This slows the busy programs it started, and what they start, so the rest of your Mac stays quick. You can undo this.",
                           kind: .coolerGroup(a.pid, members.sorted()))
            }
            if browser && front {
                switch name {
                case "Google Chrome", "Brave Browser":
                    let page = name == "Brave Browser" ? "brave://settings/system" : "chrome://settings/performance"
                    return Fix(id: "saver", title: "Turn on Memory Saver in \(name == "Brave Browser" ? "Brave" : "Chrome")",
                               consequence: "This opens its settings. With Memory Saver on, tabs you do not use sleep, and reload when you click them.",
                               kind: .openPage(a.bundle, page))
                case "Microsoft Edge":
                    return Fix(id: "saver", title: "Turn on sleeping tabs in Edge",
                               consequence: "This opens its settings. With sleeping tabs on, tabs you do not use sleep, and reload when you click them.",
                               kind: .openPage(a.bundle, "edge://settings/system"))
                default: return nil
                }
            }
            guard !front, !busyWith else { return nil }
            // a macOS app quits only if it's one you open (Safari, Mail, Finder), as the Apple menu's Force Quit lists them
            guard Protected.allowsForceQuit(protected, path: a.bundle + "/Contents/MacOS/" + name) else { return nil }
            var quit = Fix(id: "quit-\(a.pid)", title: "Quit \(name)",
                           consequence: browser ? "This closes all its tabs." : CardTemplate.Loss.asksToSave.sentence, kind: .quitApp(a.bundle))
            if browser { quit = quit.losingWork() }
            return quit
        }
        /// One option for each of the busiest groups that has one, busiest first; the first is recommended when asked.
        /// `cooledApps`: apps whose tools already run cooler, so theirs isn't offered again (the top of the panel undoes it).
        public static func options(_ groups: [BusyGroup], recommendFirst: Bool, cooledApps: Set<pid_t> = []) -> [Fix] {
            var out = groups.prefix(3).filter { g in !(g.tools && g.app.map { cooledApps.contains($0.pid) } ?? false) }
                .compactMap { $0.option() }
            if recommendFirst, !out.isEmpty { out[0].recommended = true }
            return out
        }
        /// "Run the busiest programs cooler" is shown only when the groups it would slow together use at least this many
        /// cores: under it they are too small a share of a queue (a chip's cores are 8 to 24) for slowing them to clear it.
        static let coolerFloorCores = 1.0
        /// At most this many groups, the same three the card looks at.
        static let coolerMost = 3
        /// The groups the one click slows: the busiest that Cool Head may slow, each at least a quarter of a core (the
        /// grouping's own floor), busiest first, up to `coolerMost`; never the app in front, a part of macOS, something
        /// protected or not yours, a group in use (sound, a call, a download), or one already slowed (`cooledApps`).
        static func slowable(_ groups: [BusyGroup], cooledApps: Set<pid_t> = []) -> [BusyGroup] {
            Array(groups.filter { g in
                guard let k = g.key else { return false }
                return !g.front && !g.busyWith && !g.held && !cooledApps.contains(k) && !g.members.isEmpty
            }.prefix(coolerMost))
        }
        /// The one click for a queue: those groups' busy programs at background priority together, or nil when there is
        /// none or they use less than `coolerFloorCores` between them. Recommended: it closes nothing and loses nothing.
        static func cooler(_ groups: [BusyGroup], cooledApps: Set<pid_t> = []) -> Fix? {
            let g = slowable(groups, cooledApps: cooledApps)
            guard g.reduce(0, { $0 + $1.cores }) >= coolerFloorCores else { return nil }
            var targets: [Int32: [Int32]] = [:]
            for x in g { if let k = x.key { targets[k] = x.members.sorted() } }
            return Fix(id: "cooler-busiest", title: "Run the busiest programs cooler",
                       consequence: "They finish later and make less heat. Nothing is closed or lost, and you can undo this.",
                       kind: .coolerBusiest(targets), recommended: true)
        }
        /// The names the card shows: the two in its explanation, and each with an option among the three it looks at.
        static func shownNames(_ groups: [BusyGroup]) -> [String] {
            var seen = Set<String>()
            return (groups.prefix(2).map(\.name) + groups.prefix(3).filter { $0.option() != nil }.map(\.name))
                .filter { seen.insert($0).inserted }
        }
        /// For the effect line: a part of macOS among the two named, which Cool Head leaves alone.
        static func leftAlone(_ groups: [BusyGroup]) -> String? {
            groups.prefix(2).first(where: \.macOS).map { "\($0.name) is a part of macOS, so Cool Head leaves it alone." }
        }
        /// Who it is: "Claude, with the programs it started," or "nehelper, a part of macOS,".
        var who: String { started ? "\(name), with the programs it started," : macOS ? "\(name), a part of macOS," : name }
        /// The card's evidence, the busiest two in one sentence, since a card's explanation keeps three sentences:
        /// "Claude, with the programs it started, uses about 3 cores, and nehelper, a part of macOS, uses about 60% of one core."
        public static func sentence(_ groups: [BusyGroup]) -> String? {
            guard let a = groups.first else { return nil }
            let first = "\(a.who) uses about \(Fmt.cores(a.cores))"
            guard groups.count > 1 else { return first + "." }
            let b = groups[1]
            return first + ", and \(b.who) uses about \(Fmt.cores(b.cores))."
        }
    }

    /// The Mac is warm with no busy process or charging to point to. Which card depends on the chip's load, the same
    /// number the Chip load dial shows (`MacState.chipLoad`), so the card and the dial never disagree:
    /// - Light (under half): nothing works hard, and the heat is the room, the surface, the charger, or work just done.
    ///   Calm: nothing to act on, so it's not counted as a cause of heat.
    /// - Medium or Heavy: many programs together keep the chip busy, each too briefly or too lightly for a card of its
    ///   own. `together` names the busiest groups. A cause of heat, so the title counts it and the snowflake melts.
    /// Neither the one click nor any group's own option exists: nothing Cool Head may do would help the queue.
    static func nothingHelps(_ together: [BusyGroup], cooledApps: Set<pid_t>) -> Bool {
        BusyGroup.cooler(together, cooledApps: cooledApps) == nil
            && BusyGroup.options(together, recommendFirst: false, cooledApps: cooledApps).isEmpty
    }

    /// The queued card's options. With the one click: it first and recommended; each group's own option after it, none
    /// recommended, and one that only slows the same group (its tools cooler) left out as a copy of it. Without: each
    /// group's own option, the busiest's recommended; and when there is none, Activity Monitor (as before). Wait is never
    /// listed: the card's clock does that.
    static func queueFixes(_ together: [BusyGroup], cooledApps: Set<pid_t>, now: Date) -> [Fix] {
        let click = BusyGroup.cooler(together, cooledApps: cooledApps)
        var own = BusyGroup.options(together, recommendFirst: click == nil, cooledApps: cooledApps)
        var slowed = Set<Int32>()
        if let click, case .coolerBusiest(let t) = click.kind { slowed = Set(t.keys) }
        own.removeAll { if case .coolerGroup(let a, _) = $0.kind { return slowed.contains(a) }; return false }
        let nothing = click == nil && own.isEmpty
        return (click.map { [$0] } ?? []) + own
            + [Fix.openApp("busy", "See what's busy", bundle: Fix.activityMonitor,
                           steps: "Click % CPU to put the busiest first. Quit what you do not need now, or let it finish first.", recommended: nothing),
               Card.wait(until: nil, now: now, recommended: false)]
    }

    /// Its own function, so the selftest checks the same card the panel shows.
    /// `warm` false: the Mac is cool but programs queue for the chip (a sluggish Mac); only the queued form applies.
    static func warmCard(busiest: (String, Double)?, memoryFull: Bool, together: [BusyGroup]? = nil, queue: (ready: Double, cores: Int)? = nil,
                         cooledApps: Set<pid_t> = [], warm: Bool = true, now: Date) -> Card {
        // the options as another build's units leave them (see EditionUnit.draft)
        func applyUnitDrafts(_ fixes: [Fix]) -> [Fix] {
            let chrome: CardDraft.ChromePlace = together?.first?.name == "Google Chrome" ? .biggest : together?.contains { $0.name == "Google Chrome" } == true ? .below : .absent
            return Units.applyUnitDrafts(CardDraft(about: .busy, chrome: chrome, fixes: fixes)).fixes
        }
        // on a cool Mac the work, not the heat: nothing says heat to a Mac macOS calls a normal temperature
        let memory = memoryFull ? "Apps and programs also use almost all of its memory, so your Mac moves data between memory and storage, which adds work" + (warm ? " and some heat." : ".") : nil
        // more asked of the chip than it can do: programs wait their turn, so the advice is to find the biggest, not wait
        if let together, let q = queue {
            var card = Card(state: .working,
                        CardTemplate("Your Mac", .words(warm ? "is warm, and many programs together keep its chip fully busy"
                                                             : "is cool, but many programs together keep its chip fully busy"), .everythingSlower,
                                     evidence: [BusyGroup.sentence(together),
                                                "About \(Int(q.ready.rounded())) tasks are ready to run, more than twice what the chip can run at once, so each waits its turn."].compactMap { $0 },
                                     effect: [memory ?? (nothingHelps(together, cooledApps: [])
                                        ? "Cool Head has no program here that it may slow and that would help."
                                        : BusyGroup.leftAlone(together) ?? "None works hard for long enough to have a card of its own, but together they ask more than the chip can do.")]),
                        // the one click first when the busiest programs can be slowed (closes nothing, loses nothing); then one
                        // option per busy group, the busiest's recommended only when there is no such click; Activity Monitor
                        // is recommended only when neither exists
                        fixes: applyUnitDrafts(queueFixes(together, cooledApps: cooledApps, now: now)))
            card.names = BusyGroup.shownNames(together)
            return card
        }
        if let together {
            var card = Card(state: .working,
                        CardTemplate("Your Mac", .words("is warm, and many programs together keep its chip busy"), .normal,
                                     evidence: [BusyGroup.sentence(together), memory].compactMap { $0 },
                                     effect: [BusyGroup.leftAlone(together) ?? "None works hard for long enough to have a card of its own, and the heat eases as they finish."]),
                        fixes: applyUnitDrafts([Card.wait(until: nil, now: now, recommended: true)]
                            + BusyGroup.options(together, recommendFirst: false, cooledApps: cooledApps)
                            + [Fix.openApp("busy", "See what's busy", bundle: Fix.activityMonitor,
                                           steps: "Click % CPU to put the busiest first. Quit what you do not need.")]))
            card.names = BusyGroup.shownNames(together)
            return card
        }
        return Card(state: .working,
             CardTemplate("Your Mac", .words("is warm, but nothing works hard right now"), .letItCool,
                          evidence: [busiest.map { "The busiest program is \($0.0), at about \(Fmt.cores($0.1))." }, memory].compactMap { $0 },
                          // rule 8: with little load, heat is the room, the surface or the charger (Apple 102336: 10 to 35°C)
                          effect: ["Heat can stay after heavy work, or come from a warm room, a soft surface, or charging. Apple says Macs work best between \(Fmt.temperature(10)) and \(Fmt.temperature(35))."]),
             fixes: [Card.wait(until: nil, now: now, recommended: true),
                     Fix.guide("air", "Give it air", "This shows how. A hard surface, out of the sun, helps it cool.",
                               steps: ["Move it onto a hard, flat surface. A bed, sofa, or lap traps heat.", "Keep it out of the sun, with nothing over its vents.", "If you have a stand that lifts it, use it."], recommended: true)])
    }

    /// The warm card as the panel shows it, from the chip's load (`MacState.chipLoad`). A cause of heat only in its busy
    /// form. With no load reading there is no warm card (see `macCards`), so it never guesses the load is light.
    /// Everything it judges comes from one tick's state: the chip's load (`chipLoad`), the queue held for a minute
    /// (`heldQueue`), the cores, and memory. With the dial at Heavy and at least twice as many tasks ready as cores for a
    /// minute, programs wait their turn: the card says everything is slower and recommends finding the biggest, rather
    /// than "This is normal" and waiting. Nil with no load reading, so it never guesses the load is light.
    static func warmLive(_ s: MacState, together: [BusyGroup], busiest: (String, Double)?,
                         cooledApps: Set<pid_t> = [], now: Date) -> LiveCard? {
        guard let load = s.chipLoad else { return nil }
        // on a cool Mac only the queued form: a sluggish Mac gets the card for its causes even when it isn't warm, and it
        // isn't counted as a cause of heat; a cool Mac whose programs don't queue gets none
        let warm = s.thermal != "nominal"
        let busy = load >= ChipLoad.medium, memoryFull = s.memoryLevel != nil
        // the queue once it has lasted a minute, until 30 seconds without one (MacState.heldQueue, QueueHold), with the
        // figure from the last tick it queued; while it's held the card keeps its queued form, even if the load has
        // eased in those 30 seconds, so the card and its flames never disagree
        let queue = s.heldQueue.map { (ready: $0, cores: s.cores) }
        guard warm || queue != nil else { return nil }
        var lc = LiveCard(id: "heat", pid: nil, card: warmCard(busiest: busiest, memoryFull: memoryFull, together: busy || queue != nil ? together : nil,
                                                              queue: queue, cooledApps: cooledApps, warm: warm, now: now),
                          details: [], reportSubject: !warm ? "slow from many programs together" : busy ? "warm from many programs together" : "warm with no single cause")
        lc.heatCause = busy && warm
        lc.slowsMac = queue != nil
        lc.aboutTheMac = true
        return lc
    }

    /// One busy program and who it belongs to, for `busyGroups`: the first app you use above it (itself, or one that
    /// started it), or none.
    struct BusyProgram {
        var pid: pid_t
        var name: String
        var cores: Double
        var app: (pid: pid_t, name: String)?
        var macOS = false
        /// Where the app is installed, and where this program is: a program outside its app's bundle is one of the
        /// app's tools (see `BusyGroup.tools`). Without the app's bundle, every program other than the app counts.
        var bundle: String? = nil
        var path: String? = nil
        /// Not slowable by Cool Head: its app is on the protected list (security software, Cool Head), or, with no app
        /// above it, it is not yours or protected itself (see BusyGroup.held).
        var held = false
    }

    /// Whether an app (with everything under it) is playing sound or downloading, so it isn't offered a quit. When
    /// downloads couldn't be read at all (nettop failed), it counts as downloading: a quit is never offered on a guess. A
    /// quiet network reads fine, with nothing coming in.
    /// `recording`: programs recording from a microphone (a call), which are left alone too.
    static func busyWith(_ all: Set<pid_t>, playing: Set<pid_t>?, soundOpen: Set<pid_t>, incoming: BusyWith.Sample, recording: Set<pid_t> = []) -> Bool {
        BusyWith.playingSound(group: all, playing: playing, soundOpen: soundOpen) || !all.isDisjoint(with: recording)
            || !incoming.read || BusyWith.rate(group: all, in: incoming) >= BusyWith.downloadRate
    }

    /// This tick's `MacState.heldQueue`: the tick's queue test (`queued`) through the watcher's `QueueHold`, so the queue
    /// counts once it has lasted a minute, and until 30 seconds without one.
    static func holdQueue(_ s: MacState, _ hold: inout QueueHold, now: Date) -> Double? {
        let q = s.chipLoad.map { queued(load: $0, ready: s.readyNow, cores: s.cores) } ?? false
        return hold.update(ready: q ? s.readyNow : nil, now: now)
    }

    /// Whether programs wait their turn for the chip: the Chip load dial at Heavy, and at least twice as many tasks ready to
    /// run as the chip has cores, so each gets about half the time it asks for or less.
    static func queued(load: Double, ready: Double?, cores: Int) -> Bool {
        guard let ready, ready.isFinite, cores > 0 else { return false }
        return load >= ChipLoad.heavy && ready >= 2 * Double(cores)
    }

    /// What's busy, grouped by the app you use that started it: each program with every program it started, up to the
    /// first regular app above it (a build in Terminal counts as Terminal's, a session's tools as the app that ran them);
    /// with none above it, the program on its own. Cool Head itself left out. Busiest first, from a quarter of a core.
    static func busyGroups(_ tracks: [pid_t: Track], me: pid_t) -> [BusyGroup] {
        busyGroups(tracks.compactMap { pid, t -> BusyProgram? in
            guard pid != me, t.cores >= 0.05 else { return nil }
            var p = pid, hops = 0, app: (pid_t, String)? = nil, bundle: String? = nil
            while p > 1, hops < 32 {
                if let a = NSRunningApplication(processIdentifier: p), a.activationPolicy == .regular {
                    if let name = a.localizedName ?? Proc.bsd(p)?.name { app = (p, name); bundle = a.bundleURL?.path }
                    break
                }
                guard let b = Proc.bsd(p) else { break }
                p = b.ppid; hops += 1
            }
            // a program with no path or name has exited since it was measured: left out, never "A program"
            let path = Proc.path(pid)
            guard let name = path.map({ ($0 as NSString).lastPathComponent }) ?? Proc.bsd(pid)?.name else { return nil }
            var program = BusyProgram(pid: pid, name: name, cores: t.cores, app: app, macOS: path.map(CaseReport.isMacOS) ?? false, bundle: bundle, path: path)
            if let b = bundle { program.held = Protected.reason(appPath: b).map { $0 != .macOS } ?? false }
            else { program.held = Protected.reason(pid: pid) != nil }
            return program
        }, front: NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
    /// The grouping itself, from programs already traced to their apps (for the selftest: no live processes).
    /// `front`: the app in front, which is never offered a quit.
    static func busyGroups(_ programs: [BusyProgram], front: pid_t? = nil) -> [BusyGroup] {
        var sums: [pid_t: (group: BusyGroup, outside: Double)] = [:]
        for p in programs {
            if let a = p.app {
                // one of the app's tools: a program it started outside its own bundle (its own helpers are the app)
                let outside = p.pid != a.pid && !(p.bundle.map { b in ToolsCooler.isInside(p.path, bundle: b) } ?? false)
                let was = sums[a.pid]
                var g = BusyGroup(name: a.name, cores: (was?.group.cores ?? 0) + p.cores, started: (was?.group.started ?? false) || outside)
                if let b = p.bundle ?? was?.group.app?.bundle { g.app = (a.pid, b) }
                g.members = (was?.group.members ?? []).union([p.pid])
                g.held = (was?.group.held ?? false) || p.held
                g.browser = MemoryAdvice.browsers.contains(a.name)
                g.front = a.pid == front
                sums[a.pid] = (g, (was?.outside ?? 0) + (outside ? p.cores : 0))
            } else {
                var g = BusyGroup(name: p.name, cores: p.cores, macOS: p.macOS)
                g.members = [p.pid]
                g.held = p.held
                // the app in front may be one with no regular app above it (a menu bar utility): never slowed either
                g.front = p.pid == front
                sums[p.pid] = (g, 0)
            }
        }
        // most of its work is tools: they can run cooler while the app stays as it is
        return sums.values.map { s in var g = s.group; g.tools = g.app != nil && s.outside > 0 && s.outside * 2 >= g.cores; return g }
            .filter { $0.cores >= 0.25 }.sorted { $0.cores != $1.cores ? $0.cores > $1.cores : $0.name < $1.name }
    }

    /// Whether `macCards` builds the warm card (`warmLive`, which then picks its form): never while a program's own card
    /// explains the load; on a warm Mac unless fast charging explains the heat; and whenever programs queue for the chip,
    /// warm or cool, charging or not, since neither the temperature nor charging explains a queue.
    /// From the same state `warmLive` reads, so the selftest checks the gate the panel uses.
    static func wantsWarmCard(_ s: MacState, explained: Bool) -> Bool {
        let warm = s.thermal != "nominal"
        // no load reading: warmLive makes no card, so neither the busy groups nor downloads are read for it
        return s.chipLoad != nil && !explained && ((warm && !fastCharging(s)) || s.heldQueue != nil)
    }

    /// More than 15 W into the battery: on a warm Mac, the charging card explains the heat.
    static func fastCharging(_ s: MacState) -> Bool { s.charging && (s.batteryWatts ?? 0) > 15 }

    /// Cards about the Mac as a whole, which no single process explains.
    private func macCards(_ s: MacState, now: Date, explained: Bool) -> [LiveCard] {
        var out: [LiveCard] = []
        let warm = s.thermal != "nominal"
        let fastCharging = Watcher.fastCharging(s)
        if fastCharging, let w = s.batteryWatts, warm {
            var lc = LiveCard(id: "charging", pid: nil, card: Watcher.chargingCard(watts: w, now: now),
                              details: [], reportSubject: "fast charging adding heat")
            lc.nerdy = NerdyStuff.charging(s, card: lc.card, now: now, log: activity, key: lc.cause)
            lc.heatCause = true
            lc.aboutTheMac = true
            out.append(lc)
        }
        // warm, and no busy process or charging to point to: say so, and what explains it, by the chip's load (the dial's
        // own number, from this same state): nothing works hard, or many programs together keep it busy. Not before the
        // load is read (the first 10 seconds, or the first tick after sleep), rather than guess it
        // programs queued for the chip (a sluggish Mac): the same card for its causes, warm or cool, and even beside the
        // charging card, since charging explains heat, never a queue; worded for a cool Mac when it isn't warm
        if Watcher.wantsWarmCard(s, explained: explained) {
            let me = getpid()
            let top = tracks.filter { $0.key != me && $0.value.cores >= 0.25 }.max { $0.value.cores < $1.value.cores }
            let busiest = top.flatMap { t in Proc.path(t.key).map { (($0 as NSString).lastPathComponent, t.value.cores) } }
            // what each group that could be offered Quit is doing now, which the grouping can't see: sound, or a download
            // (see BusyWith). Downloads are read (about a second) only when there is such a group, and judged on that
            // fresh reading, so a download that just started still counts
            var groups = Watcher.busyGroups(tracks, me: me)
            // (also for the groups the one click would slow: any that is not the app in front or a part of macOS)
            if groups.contains(where: { !$0.front && !$0.macOS && ($0.app != nil && !$0.tools || $0.key != nil) }) {
                let playing = BusyWith.playingNow(), soundOpen = playing == nil ? BusyWith.soundOpenNow() : []
                let recording = BusyWith.recordingNow() ?? []
                let incoming = BusyWith.readDownloads(now: now)
                // the app and everything under it, quiet helpers included (a download or sound often runs in one), not
                // just the busy programs the group was measured by; no reading at all (nettop failed) counts as unknown,
                // so no quit is offered on a guess
                let parent = ToolsCooler.parents()
                for i in groups.indices {
                    let all = groups[i].app.map { Set([$0.pid]).union(ToolsCooler.descendants(of: [$0.pid], parent: parent)) } ?? groups[i].members
                    groups[i].busyWith = Watcher.busyWith(all, playing: playing, soundOpen: soundOpen, incoming: incoming, recording: recording)
                }
            }
            let cooledApps = ToolsCooler.shared.apps
            if var lc = Watcher.warmLive(s, together: groups, busiest: busiest,
                                         cooledApps: cooledApps, now: now) {
                let busyList = tracks.filter { $0.key != me && $0.value.cores >= 0.1 }.sorted { $0.value.cores > $1.value.cores }
                    .compactMap { k, t in Proc.bsd(k).map { ($0.name, t.cores) } }
                lc.nerdy = NerdyStuff.warm(s, card: lc.card, busiest: busyList, now: now, log: activity, key: lc.cause)
                out.append(lc)
            }
        }
        // every 5 minutes, each open app's memory (with its helpers) and windows, so a leak can be told from work
        if leaks.due(now) {
            let paths = tracks.keys.reduce(into: [pid_t: String]()) { m, p in if let path = Proc.path(p) { m[p] = path } }
            let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap { a -> (bundle: String, pid: pid_t, bytes: UInt64)? in
                guard let b = a.bundleURL?.path else { return nil }
                let bytes = paths.filter { $0.value.hasPrefix(b + "/") }.reduce(UInt64(0)) { $0 + (tracks[$1.key]?.footprint ?? 0) }
                return (b, a.processIdentifier, bytes)
            }
            let windows = Leaks.windowCounts()
            leaks.note(apps, windows: { windows }, now: now)
            noteMemoryGrowth(apps: apps, windows: windows, me: getpid(), now: now)
        }
        if let level = s.memoryLevel {
            // count memory the way a person thinks of it: each app with all its helpers, each job on its own
            var groups = MemoryAdvice.merge(tracks.compactMap { pid, tr in
                MemoryAdvice.group(pid: pid, path: Proc.path(pid), args: Proc.args(pid), footprint: tr.footprint)
            })
            for i in groups.indices.prefix(3) where groups[i].kind == .job {
                if let p = groups[i].pid { groups[i].evidence = gather(p, measured: (tracks[p]?.cores ?? 0, 0), gpu: tracks[p].flatMap { $0.gpuTime != nil ? $0.gpu : nil }) }
            }
            let models = groups.prefix(3).contains(where: MemoryAdvice.isOllama) ? Leftovers.loadedRecently(now: now) : nil
            // whether memory is what slows the Mac now, kept with this spell; and how often it has this week
            let slowed = MemoryGate.slowed(s, tightSince: tightSince, now: now)
            if PressureHistory.note(&pressure, tight: PressureHistory.Episode.Level(s), slowed: slowed, top: groups.first.map(PressureHistory.Episode.Top.init),
                                    swapOutPages: s.swapOutPages, now: now) { PressureHistory.save(pressure, now: now) }
            // Chrome among the biggest: its memory by part, from each process's priority (see ChromeParts). A tab Cool Head
            // is running cooler sits in the same band and would count as hidden; that's rare while memory is the problem.
            var chromeParts: ChromeParts? = nil
            if let c = groups.prefix(3).first(where: { $0.name == "Google Chrome" && $0.kind == .browser }), let b = c.bundle {
                chromeParts = ChromeParts.read(tracks.compactMap { pid, tr in
                    guard let path = Proc.path(pid), path.hasPrefix(b + "/") else { return nil }
                    let args = Proc.args(pid)
                    let main = !args.contains { $0.hasPrefix("--type=") }
                    return ChromeParts.Process(path: path, args: args, footprint: tr.footprint, priority: Proc.schedulingPriority(pid),
                                               start: main ? Proc.bsd(pid)?.start : nil)
                }, bundle: b)
            }
            let week = PressureHistory.week(pressure, now: now)
            let saver = chromeParts != nil ? ChromeMemorySaver.read() : nil
            let offerSaver = chromeParts != nil && ChromeMemorySaver.shouldOffer(saver, week: week, memoryGB: s.memoryGB,
                                                                                 setAt: UserDefaults.standard.object(forKey: ChromeMemorySaver.setKey) as? Date, now: now)
            // programs whose memory kept growing (see MemoryGrowth), each by the memory group it is counted in
            let growers: [MemoryAdvice.Grower] = growingMemory(now: now).compactMap { k, growth in
                // the record is of this process only if its start time is the same (macOS reuses process numbers)
                guard Proc.bsd(k.pid)?.start == k.start else { return nil }
                return MemoryAdvice.group(pid: k.pid, path: Proc.path(k.pid), args: Proc.args(k.pid), footprint: 1)
                    .map { MemoryAdvice.Grower(groupKey: $0.key, growth: growth) }
            }
            var context = MemoryContext(slowed: slowed, week: week, chrome: chromeParts, memorySaver: saver, offerSaverMaximum: offerSaver,
                                        offersExtension: chromeParts != nil && ChromeCompanion.hasChrome)
            context.growers = growers
            Units.memoryRead(MemoryReading(s, slowed: slowed, groups: groups, chrome: chromeParts))
            let card = MemoryAdvice.card(groups, mac: s, now: now, context: context, leak: groups.first?.bundle.flatMap { leaks.leak($0) }, models: models,
                                         buildData: MemoryAdvice.lowDisk(s) ? Leftovers.buildDataSize(now: now) : nil)
            let top = groups.first
            let subject = top.map { g -> String in
                "memory running short (\(level)); most used by \(Watcher.memoryUser(g))"
            } ?? "memory running short (\(level))"
            var mc = LiveCard(id: "memory-\(level)", pid: top?.kind == .job ? top?.pid : nil,
                              start: top?.kind == .job ? top?.evidence?.start : nil,
                              card: card, details: [],
                              reportSubject: subject)
            mc.nerdy = NerdyStuff.memory(groups, mac: s, card: card, now: now, log: activity, key: "memory",
                                         more: Units.lists(for: .memory, chrome: CardDraft.place(groups, chrome: chromeParts)))
            mc.causeKey = "memory"
            if let e = top?.evidence { mc.displaySubject = Card.subject(e) }
            // trusting the biggest user never calms the memory card: trust is about how one app behaves, and memory running
            // short slows the whole Mac whoever uses the most (a trusted app's tight memory showed green on 23 November
            // 2026 while the Mac was slowed). The card says the trust was seen.
            if let t = top {
                mc.trustKey = t.bundle.map { Trust.key(appPath: $0) } ?? t.evidence.flatMap { Trust.key($0) }
                mc.trustName = t.evidence.map { Card.subject($0) } ?? t.name
                Watcher.applyMemoryTrust(&mc, critical: s.memoryPressure == "critical")
            }
            out.append(mc)
        } else {
            Units.memoryRead(MemoryReading(s, slowed: false, groups: [], chrome: nil))
            if PressureHistory.note(&pressure, tight: nil, slowed: false, top: nil, swapOutPages: s.swapOutPages, now: now) { PressureHistory.save(pressure, now: now) }
        }
        return out
    }

    /// One sample's part in the first look (see `firstLook`), on the sampling queue: whether the first look is over after
    /// it, and how many programs it's waiting to judge. `busySince`: when each program busy now became busy. A sample
    /// that can't measure usage (dt 0, the first) never ends it. A full reading does, unless programs have been busy
    /// since the first measurement and their minute isn't up; programs that get busy later are judged as at any time.
    /// Screenshots end it at once unless COOLHEAD_SNAPSHOT_FIRSTLOOK asks for it.
    func noteSample(dt: TimeInterval, busySince: [Date], now: Date,
                    environment: [String: String] = Watcher.env) -> (over: Bool, judging: Int) {
        if environment["COOLHEAD_SNAPSHOT"] != nil, environment["COOLHEAD_SNAPSHOT_FIRSTLOOK"] == nil { return (true, 0) }
        guard dt > 0 else { return (false, 0) }
        let first = firstMeasured ?? now
        firstMeasured = first
        fullReadings += 1
        let judging = busySince.filter { $0 <= first }.count
        // the minute by the Mac's clock, or by count of readings (one more than a minute's), so setting the clock back
        // can't stretch it
        let minuteUp = now.timeIntervalSince(first) >= Watcher.busyMinute || fullReadings > Int(Watcher.busyMinute / interval) + 1
        return (judging == 0 || minuteUp, judging)
    }

    /// One reading of Cool Head's own figures into its watch of itself (see Overhead.SelfCheck), on the main thread, where
    /// its windows are known: the panel is marked as a task, and any other window of its own on screen (Settings, About)
    /// sets the stretch aside too. The status item's window, which shows the menu bar icon, is not one: it is always there.
    /// The panel's mark ends here if no window is on screen, in case the panel closed without saying so.
    @MainActor
    func addSelf(time: Double, usage u: Proc.Usage, gpu: [UInt64: UInt64]?, aside tasks: [String], asideCPU: [String]) {
        let shown = Watcher.shownWindows()
        let w = Overhead.SelfCheck.windows(shown: shown, panelMarked: panelTask != nil)
        if w.endPanelMark, let t = panelTask { Overhead.Tasks.shared.end(t); panelTask = nil }
        let window = w.aside
        if window {
            for kind in shown where asideWindowsSaid.insert(kind).inserted {
                log("Cool Head's watch of itself set time aside while a window of its own was open (\(kind))")
            }
        }
        selfCheck.add(time: time, cpuSeconds: u.cpuSeconds, footprint: u.footprint, gpu: gpu,
                      aside: tasks + (window ? ["a window of Cool Head's was open"] : []), asideCPU: asideCPU)
        if selfCheck.cpuBlind != cpuBlindSaid {
            cpuBlindSaid.toggle()
            log(cpuBlindSaid ? "Cool Head's watch of itself cannot judge its own CPU now: a CPU limit it holds set aside most of the last half hour"
                             : "Cool Head's watch of itself can judge its own CPU again")
        }
        // hidden while one of its own tasks runs; set when it shows, goes, or changes reason, and once a minute for its figures
        let id = selfCheck.cardID(busy: Overhead.Tasks.shared.busy != nil)
        let ending = limitsLostOnRestart
        let key = Overhead.SelfCheck.cardKey(id: id, limitsEnding: ending)
        if Overhead.SelfCheck.cardDue(id: key, shown: selfCardKey, time: time, shownAt: selfCardAt) {
            selfCard = id == nil ? nil : selfCheck.card(limitsEnding: ending)
            selfCardKey = key
            selfCardAt = time
        }
    }

    /// The apps whose CPU limit a restart of Cool Head would end, by name, each once, oldest first. A restart carries what
    /// is held for now to the copy that opens (`beforeQuit`, CarriedLimits): a line set from a card, This once, and sped
    /// up for now, and what rules slowed. So what it ends is a line set once from a card and held at a level (no rule)
    /// that the save leaves out (`carriedItems`, as `limitsToCarry` saves them): one whose start time wasn't known. Read from
    /// what the save keeps, so the two can't disagree. An app with no name is "an app".
    var limitsLostOnRestart: [String] { Watcher.limitsLostOnRestart(Array(cooled.values)) }
    static func limitsLostOnRestart(_ items: [CooledItem]) -> [String] {
        let carried = Set(carriedItems(items).map(\.key))
        let lost = items.filter { $0.rule == nil && $0.capLevel != nil && !carried.contains($0.key) }.sorted { $0.since < $1.since }.map(\.name)
        var out: [String] = []
        for n in lost.map({ $0 == "It" || $0.isEmpty ? "an app" : $0 }) where !out.contains(n) { out.append(n) }
        return out
    }

    /// The windows of this app's on screen, by kind, other than the status item's (at the menu bar's own level); none
    /// where there is no app, as in the `coolhead` command.
    @MainActor
    static func shownWindows() -> [String] {
        guard let app = NSApp else { return [] }
        return app.windows.filter { $0.isVisible && $0.level != .statusBar }.map { String(describing: type(of: $0)) }
    }

    /// Whether a warm Mac's heat has a cause on screen, so no "nothing is working hard" card: a busy program's card, or,
    /// during the first look, programs it's still watching, which can't have a card yet but are working hard.
    static func heatExplained(cards: Bool, look: (over: Bool, judging: Int)) -> Bool {
        cards || (!look.over && look.judging > 0)
    }

    /// When each program busy now became busy: half a core or half the graphics chip, Cool Head itself left out.
    static func busySince(_ tracks: [pid_t: Track], me: pid_t) -> [Date] {
        tracks.filter { $0.key != me && ($0.value.cores >= 0.5 || $0.value.gpu >= GPU.busyShare) }.compactMap(\.value.busySince)
    }

    /// A sample's part in the first look, on the main thread (see `noteSample`): it ends once, and never comes back.
    func applyLook(_ look: (over: Bool, judging: Int)) {
        if look.over { firstLook = false }
        firstLookJudging = firstLook ? look.judging : 0
    }

    /// `look`: this sample's part in the first look (see `noteSample`).
    private func publish(_ state: MacState, _ found: [LiveCard], own: Double, ruled: [Ruled] = [], look: (over: Bool, judging: Int)) {
        let now = Date()
        DispatchQueue.main.async { [self] in applyResults(state, found, own: own, ruled: ruled, look: look, now: now) }
    }

    /// The low-battery notification: what to open Cool Head for is what this card can do.
    static func lowBatteryNotice(_ c: Card) -> String {
        var does = c.recommended?.kind == .cooler ? "slow it down" : "see what you can do"
        if case .unit(let o)? = c.recommended?.kind, let r = o.reminder { does = r }
        return "Your battery is low and a job is draining it. Open Cool Head to \(does)."
    }

    /// What a pass found, taken in on the main thread: the cards, with the units' options added; what is held back,
    /// kept up to date; and each unit's step. The selftest calls it directly, to run a pass through the units.
    func applyResults(_ state: MacState, _ found: [LiveCard], own: Double, ruled: [Ruled], look: (over: Bool, judging: Int), now: Date) {
        // the units' options join the cards here, on the main thread, as every unit's call is made (see EditionUnit)
        let live = Units.addOptions(Watcher.withoutBattery(found), now: now)
        mac = state
        applyLook(look)
        overhead = own
        let pausedPIDs = Set(pausedJobs.map(\.pid))
        noteInherited()
        let cooledNow = cooled
        queue.async { [self] in ownPauses = pausedPIDs; cooledSeen = cooledNow }
        refreshChromeLimit()
        refreshHeldBack()
        snoozed = snoozed.filter { $0.value.until > now }
        // a waited-on card stays hidden (and the badge green) until its time, unless it gets meaningfully worse
        func waitingOn(_ c: LiveCard) -> Bool { isWaitedOn(c, now: now) }
        let before = Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let after = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (id, c) in after where before[id] == nil && seenIDs.insert(id).inserted {
            log(c.pid == nil ? "Card: \(c.reportSubject)" : "Card: \(c.reportSubject), \(CaseReport.stateWords(c.card.state))", about: c.cause)
        }
        for (id, c) in before where after[id] == nil && !live.contains(where: { $0.cause == c.cause }) {
            log("Cleared: \(c.reportSubject)", about: c.cause); seenIDs.remove(id)
        }
        let hadMemoryCard = cards.contains { $0.causeKey == "memory" }
        cards = Watcher.cardsWithHistory(live, hidden: { dismissed.contains($0.id) || waitingOn($0) }, record: cardRecord, now: now)
        // memory no longer tight while its card was in the open panel: the panel says so (MemoryCleared)
        let hasMemoryCard = cards.contains { $0.causeKey == "memory" }
        let cleared = Watcher.memoryClearedNext(memoryCleared, cardWasShown: hadMemoryCard, cardShown: hasMemoryCard, tight: state.memoryLevel != nil,
                                                panelOpen: panelOpen, note: memoryNote, now: now)
        if cleared != memoryCleared { memoryCleared = cleared }
        memoryNote = Watcher.memoryNoteKept(memoryNote, cardShown: hasMemoryCard)
        // notify once for a card that has needed a look for 10 minutes; forget cards that went away
        let ids = Set(live.filter(\.needsLook).map(\.id))
        for c in live where c.needsLook {
            if firstSeen[c.id] == nil { firstSeen[c.id] = now }
            if !alerted.contains(c.id), now.timeIntervalSince(firstSeen[c.id]!) >= 600, !dismissed.contains(c.id), !waitingOn(c) {
                alerted.insert(c.id)
                onAlert?(c)
            }
        }
        firstSeen = firstSeen.filter { ids.contains($0.key) }
        // battery under 20% while a job drains it: say so once per job
        let low = (state.batteryPercent ?? 100) < 20 && !state.onPower
        let draining = live.filter { c in c.card.drainsBattery && !waitingOn(c) && !c.trusted }
        for c in draining where low && batteryAlerted.insert(c.id).inserted {
            onReminder?(Watcher.lowBatteryNotice(c.card))
        }
        // a job hidden by turning battery cards off was told about already, so turning them back on does not tell it again
        batteryAlerted = batteryAlerted.filter { id in BatteryCards.off || draining.contains { $0.id == id } }
        // paused jobs that have ended are forgotten
        let pausedBefore = pausedJobs.count
        pausedJobs.removeAll { j in Proc.bsd(j.pid).map { b in j.start.map { abs(b.start.timeIntervalSince1970 - $0) >= 1 } ?? false } ?? true }
        if pausedJobs.count != pausedBefore { PauseStore.save(pausedJobs, "pausedJobs") }
        // sync reminders that are due: notify once
        var reminded = false
        for i in syncPauses.indices where syncPauses[i].until <= now && !syncPauses[i].reminded {
            syncPauses[i].reminded = true; reminded = true
            onReminder?("Time to resume \(syncPauses[i].name) syncing.")
        }
        if reminded { PauseStore.save(syncPauses, "syncPauses") }
        alerted = alerted.filter { ids.contains($0) }
        // a pinned (cooled) process that has ended is unpinned; so is one its app put back to full speed (Chrome
        // sets its own tabs' priority, and may when you switch to the tab)
        for (k, item) in cooled {
            let alive = Proc.bsd(item.pid).map { b in item.start.map { abs(b.start.timeIntervalSince($0)) < 1 } ?? true } ?? false
            if !alive { cooled.removeValue(forKey: k); log("\(item.reportSubject) finished while running cooler"); continue }
            if let pri = Proc.schedulingPriority(item.pid), pri > 4 {
                cooled.removeValue(forKey: k)
                // a rule's: slowed again below if it should be, without a note each time its app speeds it up
                if item.rule != nil { continue }
                log("\(item.reportSubject) was put back to full speed by its app (priority \(pri))")
                notices.append("\(item.name) is back to full speed: its app sped it up again, probably because you're using it.")
            }
        }
        releaseProtected()
        applyRules(ruled, now)
        applyLimits(ruled, now)
        noteRulesActed(live, ruled, now)
        // each unit's step on this pass, then what the units hold now
        let lines = Units.pass(now: now)
        if lines != unitLines { unitLines = lines }
        // for calm samples (fullSampleReason): what is on show, as the sampling queue reads it before the next sample; a
        // sync reminder counts once it's due within a full sample's spacing, so it's said on time; and what a unit holds,
        // so its step ends it on time
        let shown = (cards: !cards.isEmpty, firstLook: firstLook, syncDue: syncPauses.contains { !$0.reminded && $0.until.timeIntervalSince(now) <= Watcher.fullEvery },
                     paused: !pausedJobs.isEmpty || !unitLines.isEmpty)
        queue.async { [self] in shownSeen = shown }
        onPublish?()
    }

    /// Carries out a unit's option pressed on this card (see EditionUnit), logs it as the app's own options are, and
    /// shows what the units hold at once. Called on the main thread.
    public func performUnit(_ o: UnitOption, on card: LiveCard, until: Date?) -> Outcome {
        let r = Units.perform(o, on: card, until: until)
        // what the option turned off or left out shows at once, with its undo
        refreshHeldBack(force: true)
        // by the option's id, as the log names no app: a title can (see Protected.Reason.why)
        log("Option unit/\(o.unit)/\(o.action) pressed for \(card.reportSubject): " + Watcher.outcomeText(r), about: card.cause)
        unitLines = Units.lines(now: Date())
        return r
    }

    /// Starts a unit's option that takes a while, and says how it goes (see `EditionUnit.follow`): false when it is one that
    /// `performUnit` carries out. Called on the main thread.
    public func followUnit(_ o: UnitOption, titled title: String, on card: LiveCard, say: @escaping @MainActor (UnitNote) -> Void) -> Bool {
        Units.follow(o, titled: title, on: card, say: say)
    }

    /// Undoes a unit's line in Managed by Cool Head, as `performUnit` carries out an option. Called on the main thread.
    public func releaseUnit(_ line: ManagedLine) -> Outcome {
        let r = Units.release(line)
        log("\(line.undoTitle) pressed for \(line.reportLine): " + Watcher.outcomeText(r))
        unitLines = Units.lines(now: Date())
        return r
    }

    /// Who uses the most memory, as a report may say it.
    static func memoryUser(_ g: MemGroup) -> String {
        if let e = g.evidence { return CaseReport.subject(e) }
        if g.kind == .macOS { return g.name }
        return CaseReport.publicName(g.bundle) ?? "a program (its name is withheld)"
    }

    /// An outcome as the activity log says it.
    static func outcomeText(_ o: Outcome) -> String {
        switch o { case .done: return "done"; case .gone: return "already gone"; case .failed(let why): return "not done, \(why)" }
    }

    /// Dates the rules that changed what Cool Head did this sample, for the monthly tidy-up (RuleDates, RuleTidy), on
    /// the main thread after the rules are applied: a trusted item whose card trust kept calm (not one flagged anyway),
    /// and an Always cooler rule slowing something now. For a rule with a CPU limit, also whether something under it ran
    /// and whether the limit held it back: in force (not set aside while it plays sound or downloads) and running for
    /// less than all of each period. Only rules kept for every time count; RuleDates ignores any other key.
    func noteRulesActed(_ live: [LiveCard], _ ruled: [Ruled], _ now: Date) {
        let a = Watcher.rulesActed(live: live, slowing: cooled.values.compactMap(\.rule), spedUp: Set(spedUp.keys),
                                   running: ruled.map(\.key), levels: CoolerRules.levels, groups: limiter.snapshot)
        RuleDates.recordActed(.trusted, a.trusted, now: now)
        RuleDates.recordActed(.cooler, a.cooler, now: now)
        RuleDates.recordLimitRuns(ran: a.ran, held: a.held, now: now)
        RuleDates.recordWatchedDay(now: now)
        refreshTidy(now)
    }

    /// The monthly tidy-up as things stand (RuleTidy), for the panel: read each sample and whenever a rule is added,
    /// removed, or changed here, so the card never offers a rule that has gone. Changed only when it differs, so the
    /// panel isn't redrawn each sample for nothing.
    public private(set) var tidy = RuleTidy.Plan(unused: [], limits: [], all: [])
    func refreshTidy(_ now: Date = Date()) {
        let t = RuleTidy.plan(now: now)
        if t != tidy { tidy = t }
    }

    /// Which rules acted, from what a sample saw: the trusted items whose cards trust kept calm; the rules slowing
    /// something (`slowing`), less those at full speed for now; and for rules with a limit, those with something running
    /// (`running`, each process's rule) and those whose limit group held it back.
    static func rulesActed(live: [LiveCard], slowing: [String], spedUp: Set<String>, running: [String], levels: [String: CPUCap.Level],
                           groups: [String: CPULimitGroup]) -> (trusted: Set<String>, cooler: Set<String>, ran: Set<String>, held: Set<String>) {
        let trusted = Set(live.filter(\.trusted).compactMap(\.trustKey))
        let cooler = Set(slowing).subtracting(spedUp)
        let ran = Set(running).filter { levels[$0]?.cores != nil }
        let held = ran.filter { k in groups["rule:" + k].map { !$0.held && $0.share < heldBackShare } ?? false }
        return (trusted, cooler, ran, held)
    }

    /// A limited group running for less than this share of each period is being held back by its limit; at its full
    /// share it uses less than the limit allows, so the limit changes nothing.
    static let heldBackShare = 0.95

    /// Lets go of anything on the protected list (Protected) that Cool Head is slowing, limiting, or holding paused,
    /// however it came to be held: back to full speed, out of its limit, carrying on, with a note at the top of the
    /// panel saying why. Each sample, on the main thread, after ended processes are unpinned, so a process number reused
    /// by another process is never touched. Not for a program that can't be read for a moment (.unknown): it was yours
    /// when Cool Head took it on, and letting it go would only slow it again at the next reading.
    func releaseProtected() {
        for (k, item) in cooled {
            guard let r = protects(item.pid), r != .unknown else { continue }
            setBackWithStarted([(item.pid, item.start)])
            cooled.removeValue(forKey: k)
            limiter.remove(k)
            log("Released \(item.reportSubject): \(r.why)")
            notices.append("\(item.name) is back to full speed: \(r.why).")
        }
        for j in pausedJobs {
            guard let r = protects(j.pid), r != .unknown else { continue }
            if case .done = resumeJob(j, why: "released, \(r.why)") { notices.append("\(j.name) carries on: \(r.why).") }
        }
    }
}

extension Evidence {
    /// The facts behind a card, one plain line each, for the card's details.
    public func lines() -> [String] {
        var out: [String] = []
        out.append("Process: \(name), number \(pid)")
        if !args.isEmpty { out.append("Command: \(Redact.command(args))") }
        out.append("Started by: \(startedBy)")
        if let c = launchCommand { out.append("Launched as: \(Redact.text(c))") }
        if let d = cwd, d != "/" { out.append("Folder: \(d)") }
        if let s = start { out.append("Started: \(Fmt.time(s)), \(Fmt.duration(Date().timeIntervalSince(s))) ago") }
        out.append("CPU: \(Fmt.cores(coresNow)) now; memory \(Fmt.bytes(memoryBytes))")
        if let g = gpuShare { out.append("Graphics chip: \(Fmt.share(g)) of it now") }
        for w in writing.prefix(3) { out.append("Writing: \(w)") }
        if let p = progress { out.append("Progress: \(p.line) (written \(Fmt.time(p.lineTime)))") }
        for l in locks.prefix(2) { out.append("Lock: \((l.path as NSString).lastPathComponent)" + (l.note.map { ", \($0)" } ?? "")) }
        return out.map(Redact.text)
    }
}
