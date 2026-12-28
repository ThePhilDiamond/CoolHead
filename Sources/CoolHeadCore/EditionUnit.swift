import Foundation

/// A part of Cool Head that another build adds when it is compiled, such as Cool Head Pro's: it joins the app only at
/// the points below, each with a default that does nothing, so a unit implements only the ones it uses. The free build
/// starts with no unit, so it behaves exactly as Cool Head always has (see `Units`).
///
/// Built in, never loaded: a unit is compiled into the app by the build that starts it (CoolHeadLaunch.run). The app
/// never loads code from outside its own signed bundle, and nothing here is part of Cool Head's documented interface
/// (`@_spi(CoolHeadEditions)`): it is for Cool Head's own editions.
///
/// `sampled`, `memoryRead`, `draft`, and `lists` are called on the watcher's own queue (the last two on the main thread
/// too, for a screenshot), so what they share with the rest needs a lock. Every other call is made on the main thread:
/// options as the watcher publishes its cards, the step and the lines as it publishes each pass, and carrying out an
/// option or a line's undo when the person presses it. None may block:
/// options, the step, and the lines are asked for every card on every pass, and must answer from what the unit already
/// knows; anything slow (tmutil, launchctl) goes on a queue of its own, with the result read on a later pass.
///
/// The protocol and starting the units are `@_spi`; the values they pass (`UnitOption`, `ManagedLine`, `Fix.unit`) are
/// public, since the app shows them, but only a unit makes them.
@_spi(CoolHeadEditions) public protocol EditionUnit: AnyObject {
    /// Stable and unique among the units, in lowercase words joined by hyphens ("pause-backups"): it routes a pressed
    /// option or line back to this unit, and names the unit in the activity log.
    var id: String { get }
    /// Options to add to this card, made with `Fix.unit`; none by default. Asked each time the watcher publishes its
    /// cards, so an option can come and go with what the card shows.
    func options(for card: LiveCard, now: Date) -> [Fix]
    /// A sentence to add to this card, such as why an option of its own is not there now; nil by default. Asked with
    /// `options`, on the same card.
    func note(for card: LiveCard, now: Date) -> String?
    /// Carries out one of its own options, pressed on this card: `until` is the time the person chose, when the option
    /// offers `UnitOption.choices`. What it returns is said under the option, as every option's outcome is.
    func perform(_ option: UnitOption, on card: LiveCard, until: Date?) -> Watcher.Outcome
    /// A step on each watcher pass: ending what has reached its time, checking what it holds is still held.
    func step(now: Date)
    /// One process's CPU, handed over on every sample the watcher takes, for a unit that keeps a record of its own. Called
    /// on the watcher's own queue, never the main thread, once for each process: so it must be quick, and what it writes
    /// needs a lock if the main thread reads it. It must never call back into the watcher, whose queue it is on.
    func sampled(_ reading: ProcessReading, now: Date)
    /// What it is holding back now, as lines in Managed by Cool Head, each with its undo; asked on each pass after
    /// `step`, and again after one of its options or undos.
    func managed(now: Date) -> [ManagedLine]
    /// Undoes one of its lines: Resume now, say. What it returns is said on the line when it fails.
    func release(_ line: ManagedLine) -> Watcher.Outcome
    /// The app has started and watches this Mac: called once, on the main thread, and never while screenshots are drawn.
    func started()
    /// The Mac's memory, on each of the watcher's full looks, for a unit that tells another program of it. Called on the
    /// watcher's own queue, as `sampled` is, and as quick.
    func memoryRead(_ reading: MemoryReading)
    /// Changes the options of one of the cards about the whole Mac while the app makes it, before they are put in order and
    /// one is recommended: for a unit that does in one click what the card shows how to do. Called wherever the card is
    /// made (the watcher's queue, or the main thread for a screenshot), so it must be quick and answer from what it knows.
    func draft(_ card: inout CardDraft)
    /// Lists to add to that card's Nerdy stuff, once the card is made; called as `draft` is.
    func lists(for about: CardDraft.About, chrome: CardDraft.ChromePlace) -> [NerdyStuff.List]
    /// Carries out an option that takes a while, in place of `perform`: true when it does, and it then says how it goes
    /// with `say`, on the main thread, as often as it likes, the first time before it returns, so a second press finds the
    /// first. False, the default, leaves the option to `perform`.
    func follow(_ option: UnitOption, titled title: String, on card: LiveCard, say: @escaping @MainActor (UnitNote) -> Void) -> Bool
    /// CPU limits to add to the slider for something running cooler, slowest first (see CPUCap); none by default. Read
    /// wherever a level is named or stored, so it must be fixed for as long as the unit runs.
    var limits: [CPUCap.Limit] { get }
    /// A limiter to hold what the slider limits, one for each Watcher; nil by default, and only the first unit's counts.
    func makeLimiter() -> (any CPULimiting)?
    /// The card for something Run it cooler is already slowing, as this unit changes it (offering a limit, say); nil,
    /// the default, leaves it. Called as the watcher makes its cards, on its own queue, so it must be quick.
    func runningCooler(_ card: Card, _ about: RunningCooler) -> Card?
    /// How many Every time rules work at once with this unit (CoolerRules.atOnce); nil to leave it. The most any unit
    /// gives counts, and one without any.
    var everyTimeRules: Int? { get }
}

@_spi(CoolHeadEditions) extension EditionUnit {
    public func options(for card: LiveCard, now: Date) -> [Fix] { [] }
    public func note(for card: LiveCard, now: Date) -> String? { nil }
    public func perform(_ option: UnitOption, on card: LiveCard, until: Date?) -> Watcher.Outcome {
        .failed("this option is not available in this version of Cool Head")
    }
    public func step(now: Date) {}
    public func sampled(_ reading: ProcessReading, now: Date) {}
    public func managed(now: Date) -> [ManagedLine] { [] }
    public func release(_ line: ManagedLine) -> Watcher.Outcome { .failed("this is not available in this version of Cool Head") }
    public func started() {}
    public func memoryRead(_ reading: MemoryReading) {}
    public func draft(_ card: inout CardDraft) {}
    public func lists(for about: CardDraft.About, chrome: CardDraft.ChromePlace) -> [NerdyStuff.List] { [] }
    public func follow(_ option: UnitOption, titled title: String, on card: LiveCard, say: @escaping @MainActor (UnitNote) -> Void) -> Bool { false }
    public var limits: [CPUCap.Limit] { [] }
    public func makeLimiter() -> (any CPULimiting)? { nil }
    public func runningCooler(_ card: Card, _ about: RunningCooler) -> Card? { nil }
    public var everyTimeRules: Int? { nil }
}

/// The Mac's memory on one of the watcher's looks, as `EditionUnit.memoryRead` is handed it.
public struct MemoryReading {
    public let mac: MacState
    /// Memory is what slows the Mac now (see MemoryGate); false while memory is fine.
    public let slowed: Bool
    /// What Chrome and its helpers use, and its memory by part when it is among the biggest; 0 and nil while memory is fine.
    public let chromeBytes: UInt64
    public let chrome: ChromeParts?

    public init(mac: MacState, slowed: Bool, chromeBytes: UInt64, chrome: ChromeParts?) {
        self.mac = mac; self.slowed = slowed; self.chromeBytes = chromeBytes; self.chrome = chrome
    }
    /// From what uses the memory, as the watcher has it: no groups while memory is fine.
    init(_ mac: MacState, slowed: Bool, groups: [MemGroup], chrome: ChromeParts?) {
        self.init(mac: mac, slowed: slowed, chromeBytes: groups.first { $0.name == "Google Chrome" && $0.kind == .browser }?.bytes ?? 0, chrome: chrome)
    }
}

/// A card about the whole Mac while the app makes it, as `EditionUnit.draft` is handed it.
public struct CardDraft {
    /// Memory running short, or many programs busy together.
    public enum About { case memory, busy }
    /// Where Chrome stands among the programs the card is about: the one that uses the most, or below it.
    public enum ChromePlace { case absent, below, biggest }
    public let about: About
    public let chrome: ChromePlace
    /// The card's options so far, in the order the app added them.
    public var fixes: [Fix]
    /// The card's sentence about the memory of tabs out of sight, when it has one.
    public var hiddenTabs: String?

    public init(about: About, chrome: ChromePlace, fixes: [Fix], hiddenTabs: String? = nil) {
        self.about = about; self.chrome = chrome; self.fixes = fixes; self.hiddenTabs = hiddenTabs
    }
    /// Chrome's place on the memory card: absent unless it is among the biggest, when its memory is read by part.
    static func place(_ groups: [MemGroup], chrome: ChromeParts?) -> ChromePlace {
        chrome == nil ? .absent : groups.first?.name == "Google Chrome" ? .biggest : .below
    }
}

/// How an option that takes a while is going, as the note under it (see `EditionUnit.follow`).
public struct UnitNote: Equatable, Sendable {
    public enum Stage: Equatable, Sendable {
        /// Asked, with no answer yet.
        case waiting
        /// It worked, and more is still to come: only the note's first line is kept once the card has gone.
        case measuring
        case done
        /// It worked and there was nothing to do: said as information, not as a success.
        case nothing
        case failed
    }
    public let text: String
    public let stage: Stage
    public init(_ text: String, _ stage: Stage) { self.text = text; self.stage = stage }
}

/// One process's CPU on one of the watcher's samples, as `EditionUnit.sampled` is handed it.
public struct ProcessReading: Equatable, Sendable {
    public let pid: pid_t
    /// CPU in cores (0.5 is half of one core), smoothed over two samples.
    public let cores: Double
    /// Since when it has been busy (half a core, or half the graphics chip); nil when it isn't.
    public let busySince: Date?
    /// Cool Head's own process.
    public let isCoolHead: Bool

    public init(pid: pid_t, cores: Double, busySince: Date?, isCoolHead: Bool) {
        self.pid = pid; self.cores = cores; self.busySince = busySince; self.isCoolHead = isCoolHead
    }
}

/// An option a unit adds to a card: which unit carries it out, what it asks for, and what the panel needs to show and
/// order it, carried with the option, since the app has no kind of its own for it (see `Fix.Kind.unit`). Plain values,
/// so an option is compared and shown like any other.
public struct UnitOption: Equatable {
    /// The unit that carries it out (`EditionUnit.id`).
    public let unit: String
    /// What the unit is asked to do, in its own words: one unit can offer more than one option.
    public let action: String
    public let doer: Fix.Doer
    public let result: Fix.Result
    /// An SF Symbols name for its tile.
    public let symbol: String
    /// Ends or closes something; see `Fix.interrupts`.
    public let interrupts: Bool
    /// Why it is marked Caution, in one sentence; nil when it isn't (see `Fix.cautionReason`).
    public let cautionReason: String?
    /// Times to choose from when it is pressed ("1 hour", "Until 8pm"), shown as the pause choices are; none means it
    /// acts at once. Worked out each time the cards are published, so a time is at most one pass old when chosen.
    public let choices: [Choice]
    /// The id of the card's own steps for doing the same by hand, which this option takes the place of (see `Card.adding`).
    public let replaces: String?
    /// The card's recommendation, in place of its own pick; only for an option that Cool Head does in one click, that helps,
    /// and that is neither Caution nor closes anything (see `Card.adding`).
    public let leads: Bool
    /// How the low-battery notification ends when this option leads a card about a job that drains the battery: "Open Cool
    /// Head to ...". Nil leaves the app's own words.
    public let reminder: String?
    /// How the panel treats it, where its kind can't say; see `Traits`.
    public let traits: Traits

    /// What an option is like, for an option that stands among a card's own. `helpsLater`: it changes nothing now, so its
    /// tag is Helps later. `closes`: it closes something small, such as a tab, while its app stays open (`interrupts` is
    /// for ending the app). `opens`: it opens something outside Cool Head. `own`: it is one of the card's own options, so
    /// it can be recommended next and counts as something to do about the cause (an option added beside them does neither).
    public struct Traits: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let helpsLater = Traits(rawValue: 1), closes = Traits(rawValue: 2), opens = Traits(rawValue: 4), own = Traits(rawValue: 8)
    }

    public struct Choice: Equatable {
        public let title: String
        public let until: Date
        public init(title: String, until: Date) { self.title = title; self.until = until }
    }

    public init(unit: String, action: String, doer: Fix.Doer = .coolHead, result: Fix.Result = .eases, symbol: String,
                interrupts: Bool = false, cautionReason: String? = nil, choices: [Choice] = [], replaces: String? = nil,
                leads: Bool = false, reminder: String? = nil, traits: Traits = []) {
        self.unit = unit; self.action = action; self.doer = doer; self.result = result; self.symbol = symbol
        self.interrupts = interrupts; self.cautionReason = cautionReason; self.choices = choices; self.replaces = replaces
        self.leads = leads; self.reminder = reminder; self.traits = traits
    }
}

extension Fix {
    /// A unit's option. Its id starts with the unit's, so it never takes the id of one of the card's own options.
    public static func unit(_ o: UnitOption, title: String, consequence: String) -> Fix {
        // joined with "/", which an id in words and hyphens never holds, so two units' ids can't run together
        Fix(id: "unit/\(o.unit)/\(o.action)", title: title, consequence: consequence, kind: .unit(o))
    }
}

/// One line in Managed by Cool Head for something a unit holds back, with what the panel shows and the undo's words,
/// carried with the line as `UnitOption` carries an option's.
public struct ManagedLine: Equatable, Identifiable {
    /// The unit that holds it (`EditionUnit.id`).
    public let unit: String
    /// Which of its holds this is, in the unit's own words; unique within the unit.
    public let key: String
    public var id: String { "unit/\(unit)/\(key)" }
    /// What is held, in the present tense ("Time Machine backups are paused"); the panel adds the end time.
    public let line: String
    /// More about it, shown when the line opens.
    public let detail: String
    /// When it ends by itself, if it does: the panel says "until" this time on the line.
    public let ends: Date?
    public let icon: String
    /// The undo on the line itself, in a few words ("Resume"), and in full for its tooltip ("Resume now").
    public let button: String
    public let undoTitle: String
    public let undoIcon: String
    /// The line as a problem report says it, with no file, folder, or project names, as every held line's is.
    public let reportLine: String
    /// What it did, as the start of a report's title ("Pausing backups").
    public let reportDoing: String

    public init(unit: String, key: String, line: String, detail: String, ends: Date? = nil, icon: String, button: String,
                undoTitle: String, undoIcon: String, reportLine: String, reportDoing: String) {
        self.unit = unit; self.key = key; self.line = line; self.detail = detail; self.ends = ends; self.icon = icon
        self.button = button; self.undoTitle = undoTitle; self.undoIcon = undoIcon; self.reportLine = reportLine
        self.reportDoing = reportDoing
    }

    /// The line as shown: with its end time, when it has one.
    public var shown: String { ends.map { "\(line) until \(Fmt.time($0))" } ?? line }
}

/// The units the app started with: none in the free build. Set once by the launcher, before the app starts, and by the
/// selftest, which puts none back in the same check; read on the main thread by the watcher and the panel, and on the
/// watcher's queue for `sampled`, `memoryRead`, `draft`, and `lists`. Nothing sets it while the watcher runs, so the two never meet.
public enum Units {
    nonisolated(unsafe) private static var started: [any EditionUnit] = []

    @_spi(CoolHeadEditions) public static var all: [any EditionUnit] { started }
    /// How many units the app started with: none in the free build.
    public static var count: Int { started.count }

    /// Sets the units. Two units with one id would route each other's options, so the later is left out.
    @_spi(CoolHeadEditions) public static func start(_ units: [any EditionUnit]) {
        var seen = Set<String>()
        started = units.filter { seen.insert($0.id).inserted }
    }

    static func unit(_ id: String) -> (any EditionUnit)? { started.first { $0.id == id } }

    /// Each card with the units' options added (see `Card.adding`); the same cards when there is no unit.
    static func addOptions(_ live: [LiveCard], now: Date) -> [LiveCard] {
        guard !started.isEmpty else { return live }
        return live.map { lc in
            // only options a unit made for itself: one naming another unit, or a kind of the app's own, is left out
            // and one option for each id, as the panel tells options apart by it
            var ids = Set(lc.card.fixes.map(\.id))
            let extra = started.flatMap { u in u.options(for: lc, now: now).filter { f in
                if case .unit(let o) = f.kind { return o.unit == u.id && ids.insert(f.id).inserted }
                return false
            } }
            let notes = started.compactMap { $0.note(for: lc, now: now) }
            guard !extra.isEmpty || !notes.isEmpty else { return lc }
            var c = lc
            c.card = lc.card.adding(extra, notes: notes)
            // Nerdy stuff lists the options too, so it says what the card now offers
            if c.nerdy?.option.isEmpty == false { let now = NerdyStuff.options(c.card); c.nerdy?.option = now }
            return c
        }
    }

    /// Each unit's step on this pass, then what all of them hold now, in the order the units started.
    static func pass(now: Date) -> [ManagedLine] {
        for u in started { u.step(now: now) }
        return lines(now: now)
    }

    /// Hands one process's reading to each unit; nothing at all when there is none.
    static func sampled(_ reading: ProcessReading, now: Date) {
        for u in started { u.sampled(reading, now: now) }
    }

    /// Tells each unit the app has started.
    public static func appStarted() { for u in started { u.started() } }

    /// Hands each unit the memory reading; nothing at all when there is none.
    static func memoryRead(_ reading: @autoclosure () -> MemoryReading) {
        guard !started.isEmpty else { return }
        let r = reading()
        for u in started { u.memoryRead(r) }
    }

    /// The card's options as the units leave them, each in turn; as they were when there is none.
    static func applyUnitDrafts(_ card: CardDraft) -> CardDraft {
        var d = card
        for u in started { u.draft(&d) }
        return d
    }

    /// The units' lists for that card's Nerdy stuff.
    static func lists(for about: CardDraft.About, chrome: CardDraft.ChromePlace) -> [NerdyStuff.List] {
        started.flatMap { $0.lists(for: about, chrome: chrome) }
    }

    /// Whether a unit carries this option out over time (see `EditionUnit.follow`).
    static func follow(_ o: UnitOption, titled title: String, on card: LiveCard, say: @escaping @MainActor (UnitNote) -> Void) -> Bool {
        unit(o.unit)?.follow(o, titled: title, on: card, say: say) ?? false
    }

    /// What the units hold now, each line under the unit that made it.
    static func lines(now: Date) -> [ManagedLine] {
        // one line for each id, as the panel tells lines apart by it
        var ids = Set<String>()
        return started.flatMap { u in u.managed(now: now).filter { $0.unit == u.id && ids.insert($0.id).inserted } }
    }

    /// Carries out a unit's option; a unit that isn't here (a card kept from another build, say) does nothing.
    static func perform(_ o: UnitOption, on card: LiveCard, until: Date?) -> Watcher.Outcome {
        guard let u = unit(o.unit) else { return .failed("this option is not available in this version of Cool Head") }
        return u.perform(o, on: card, until: until)
    }

    /// The units' CPU limits, slowest first, one for each stored name: none in the free build.
    static var limits: [CPUCap.Limit] {
        var seen: Set<String> = [CPUCap.Level.cooler.rawValue, CPUCap.Level.full.rawValue]
        return started.flatMap(\.limits).filter { seen.insert($0.level.rawValue).inserted }
    }

    /// A new Watcher's limiter: the first unit's that makes one, else one that holds nothing.
    static func makeLimiter() -> any CPULimiting {
        for u in started { if let l = u.makeLimiter() { return l } }
        return NoLimiter()
    }

    /// The card for something running cooler as the first unit that changes it leaves it; nil when none does.
    /// How many Every time rules work at once: one, or the most a started unit gives (at least one).
    static var everyTimeRules: Int { max(1, started.compactMap(\.everyTimeRules).max() ?? 1) }

    static func runningCooler(_ card: Card, _ about: RunningCooler) -> Card? {
        for u in started { if let c = u.runningCooler(card, about) { return c } }
        return nil
    }

    static func release(_ line: ManagedLine) -> Watcher.Outcome {
        guard let u = unit(line.unit) else { return .failed("this is not available in this version of Cool Head") }
        return u.release(line)
    }
}
