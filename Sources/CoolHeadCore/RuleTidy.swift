import Foundation

/// Dates on the rules a person makes, Trusted and Always cooler, so Cool Head can tell which no longer do anything
/// (RuleTidy). Kept on this Mac beside the rules (Trust.defaults), one entry per rule, and nothing about what happened
/// beyond the dates.
///
/// Lifetime: an entry is made when its rule is added (Trust.add, CoolerRules.add) and goes when the rule goes
/// (Trust.forget, CoolerRules.forget), so a rule moved from one list to the other starts afresh. A rule made before
/// Cool Head kept dates gets its entry the first time the dates are read, with that time as when it was added, so it
/// isn't called unused until it has gone unused that long under watch. `acted` is set by the watcher each sample a rule
/// changes what Cool Head does (Watcher.noteRulesActed), written at most once a day; `ran` and `held` likewise, for a
/// rule with a CPU limit, and both are cleared with `limitKept` whenever the rule's limit changes (CoolerRules.setLevel),
/// since they describe one limit.
public enum RuleDates {
    public enum List: String, Equatable { case trusted, cooler }

    public struct Entry: Codable, Equatable {
        /// When the rule was added; for one made before Cool Head kept dates, when Cool Head first read it.
        public var added: Date
        /// The last time the rule changed what Cool Head did: a trusted item's card kept calm, or something slowed by an
        /// Always cooler rule. Nil until it first does.
        public var acted: Date?
        /// For a rule with a CPU limit, at its present limit: the days (this Mac's calendar, "2026-11-28") something
        /// under it ran, and the days the limit held it back, the last `keptDays` of each.
        public var ran: [String] = []
        public var held: [String] = []
        /// When Keep it was pressed for the limit, so it isn't raised again until the limit changes.
        public var limitKept: Date?
        /// For an Always cooler rule: when the person last chose it (Every time, or Use this one in the list), when it
        /// was chosen again after it was added. With `acted`, it says which rules work where only some can
        /// (CoolerRules.working).
        public var chosen: Date?

        public init(added: Date, acted: Date? = nil, ran: [String] = [], held: [String] = [], limitKept: Date? = nil, chosen: Date? = nil) {
            self.added = added; self.acted = acted; self.ran = ran; self.held = held; self.limitKept = limitKept; self.chosen = chosen
        }

        /// The last time the person chose it or it changed what Cool Head did.
        public var lastUsed: Date { max(chosen ?? added, acted ?? added) }

        /// Read leniently: anything but `added` may be missing, so an entry written by another version (a field added
        /// or dropped since) keeps its dates rather than failing the whole list.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            added = try c.decode(Date.self, forKey: .added)
            acted = try c.decodeIfPresent(Date.self, forKey: .acted)
            ran = try c.decodeIfPresent([String].self, forKey: .ran) ?? []
            held = try c.decodeIfPresent([String].self, forKey: .held) ?? []
            limitKept = try c.decodeIfPresent(Date.self, forKey: .limitKept)
            chosen = try c.decodeIfPresent(Date.self, forKey: .chosen)
        }
    }

    /// How many days of `ran` and `held` are kept: enough for RuleTidy's window.
    static let keptDays = 31

    static func storeKey(_ l: List) -> String { l == .trusted ? "trustedDates" : "alwaysCoolerDates" }

    /// The entries as stored, without filling in any that are missing. A list that can't be read at all is treated as
    /// none, so the rules get fresh dates (never called unused early), and its bytes are kept aside first, under the
    /// same name with ".unreadable" (the first such copy only), so what was lost can still be looked at.
    static func stored(_ l: List) -> [String: Entry] {
        guard let data = Trust.defaults.data(forKey: storeKey(l)) else { return [:] }
        do { return try JSONDecoder().decode([String: Entry].self, from: data) } catch {
            let aside = storeKey(l) + ".unreadable"
            if Trust.defaults.object(forKey: aside) == nil { Trust.defaults.set(data, forKey: aside) }
            NSLog("Cool Head: the dates on the %@ rules could not be read (%@); they start again from now, and what was stored is kept as %@",
                  l.rawValue, "\(error)", aside)
            return [:]
        }
    }

    static func save(_ l: List, _ d: [String: Entry]) {
        do { Trust.defaults.set(try JSONEncoder().encode(d), forKey: storeKey(l)) } catch {
            NSLog("Cool Head: the dates on the %@ rules could not be saved (%@)", l.rawValue, "\(error)")
        }
    }

    static func names(_ l: List) -> [String: String] { l == .trusted ? Trust.all : CoolerRules.all }

    /// Every rule on a list, with its dates. A rule with none yet gets them now; an entry whose rule has gone is dropped.
    public static func all(_ l: List, now: Date = Date()) -> [String: Entry] {
        let names = names(l)
        var d = stored(l)
        let before = d
        for k in names.keys where d[k] == nil { d[k] = Entry(added: now) }
        d = d.filter { names[$0.key] != nil }
        if d != before { save(l, d) }
        return d
    }

    /// A rule was just added to a list (from Trust.add or CoolerRules.add, only when it wasn't on it).
    static func recordAdded(_ l: List, _ key: String, now: Date = Date()) {
        var d = stored(l); d[key] = Entry(added: now); save(l, d)
    }

    /// The person chose a rule that was already on its list (Every time again, or Use this one).
    static func chosen(_ l: List, _ key: String, now: Date = Date()) {
        var d = all(l, now: now)
        guard d[key] != nil else { return }
        d[key]?.chosen = now; save(l, d)
    }

    /// A rule back on its list with the dates it had (Every time again after This once).
    static func restore(_ l: List, _ key: String, _ e: Entry) {
        var d = stored(l); d[key] = e; save(l, d)
    }

    /// A rule left its list.
    static func forget(_ l: List, _ key: String) {
        var d = stored(l)
        guard d.removeValue(forKey: key) != nil else { return }
        save(l, d)
    }

    /// The day a date falls on, on this Mac's calendar: "2026-11-28", which sorts as the days do.
    static func day(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The day `days` days before `d`, counted on the calendar, so a change of clocks never skips or repeats one.
    static func day(_ d: Date, minus days: Int, calendar: Calendar = .current) -> String {
        day(calendar.date(byAdding: .day, value: -days, to: d) ?? d.addingTimeInterval(-Double(days) * 86_400), calendar: calendar)
    }

    /// Back from a day to its start, on this Mac's calendar.
    static func date(day: String, calendar: Calendar = .current) -> Date? {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// What the watcher saw this sample: the rules on a list that changed what Cool Head did. Written only when a rule's
    /// last day changes, so once a day at most.
    public static func recordActed(_ l: List, _ keys: Set<String>, now: Date = Date()) {
        guard !keys.isEmpty else { return }
        var d = all(l, now: now)
        let today = day(now)
        var changed = false
        for k in keys where d[k] != nil {
            if let a = d[k]?.acted, day(a) == today { continue }
            d[k]?.acted = now; changed = true
        }
        if changed { save(l, d) }
    }

    /// For Always cooler rules with a CPU limit: which ran this sample, and which of those the limit held back. A day is
    /// added once; only the last `keptDays` are kept.
    public static func recordLimitRuns(ran: Set<String>, held: Set<String>, now: Date = Date()) {
        guard !ran.isEmpty || !held.isEmpty else { return }
        var d = all(.cooler, now: now)
        let today = day(now)
        let oldest = day(now, minus: keptDays - 1)
        var changed = false
        for (k, isHeld) in ran.map({ ($0, false) }) + held.map({ ($0, true) }) {
            guard var e = d[k] else { continue }
            var days = isHeld ? e.held : e.ran
            // a day once, even after a change of time zone has put an earlier day last
            guard !days.contains(today) else { continue }
            days.append(today)
            days = days.filter { $0 >= oldest }
            if isHeld { e.held = days } else { e.ran = days }
            d[k] = e
            changed = true
        }
        if changed { save(.cooler, d) }
    }

    /// The rule's limit changed (or went): what was seen of the old one no longer describes it.
    static func forgetLimitHistory(_ key: String) {
        var d = stored(.cooler)
        guard var e = d[key], !(e.ran.isEmpty && e.held.isEmpty && e.limitKept == nil) else { return }
        e.ran = []; e.held = []; e.limitKept = nil
        d[key] = e; save(.cooler, d)
    }

    /// The days Cool Head was running, kept so a rule is called unused only after 30 days it could have been needed:
    /// with the Mac off or Cool Head quit for a month, nothing is offered on its return. Added once a day by the watcher
    /// (Watcher.noteRulesActed); the last `watchedKept` days are kept.
    static let watchedKey = "rulesWatchedDays"
    static let watchedKept = 400
    public static func recordWatchedDay(now: Date = Date()) {
        var days = watchedDays()
        let today = day(now)
        guard !days.contains(today) else { return }
        let oldest = day(now, minus: watchedKept - 1)
        days = (days + [today]).filter { $0 >= oldest }
        Trust.defaults.set(days, forKey: watchedKey)
    }
    static func watchedDays() -> [String] { Trust.defaults.stringArray(forKey: watchedKey) ?? [] }

    /// Keep it, for a limit raised by the tidy-up: not raised again until the limit changes.
    public static func keepLimit(_ key: String, now: Date = Date()) {
        var d = all(.cooler, now: now)
        guard d[key] != nil else { return }
        d[key]?.limitKept = now
        save(.cooler, d)
    }
}

/// The monthly tidy-up (Panel Triage, stage 6): a calm card offering, in one click, to remove the Trusted and Always
/// cooler rules that haven't been needed in 30 days, and saying when a CPU limit has held something back every day it
/// ran. A rule left in place keeps working: an unused Always cooler rule slows its app the next time it runs, and an
/// unused trust keeps a card calm that the person might want to see.
///
/// The unused rules are offered at most once a month: Tidy or Keep them puts them away for 30 days (`tidiedKey`). A
/// limit is raised once it has held something back on every day it ran, on at least `dailyDays` days in the last
/// `windowDays`, and once answered (Lift the limit, or Keep it) isn't raised again at that limit.
public enum RuleTidy {
    /// A rule not needed on this many days Cool Head was running is offered for tidying (RuleDates.recordWatchedDay).
    public static let unusedDays = 30
    /// After Tidy or Keep them, the unused rules aren't offered again for this long.
    public static let answerLasts: TimeInterval = 30 * 86_400
    /// The days a limit's record is read over, and how many it must have run on before it's raised.
    public static let windowDays = 30
    public static let dailyDays = 7
    static let tidiedKey = "rulesTidied"

    public struct Rule: Identifiable, Equatable {
        public let key: String
        public let name: String
        public let list: RuleDates.List
        public let dates: RuleDates.Entry
        public var id: String { list.rawValue + "|" + key }
        /// Since when it hasn't been needed: the last time it was, or when it was added.
        public var since: Date { dates.acted ?? dates.added }
        public init(key: String, name: String, list: RuleDates.List, dates: RuleDates.Entry) {
            self.key = key; self.name = name; self.list = list; self.dates = dates
        }
    }

    public struct DailyLimit: Identifiable, Equatable {
        public let rule: Rule
        public let level: CPUCap.Level
        /// The days it ran, all of them held back, and the first of them.
        public let days: Int
        public let from: Date
        public var id: String { rule.id }
    }

    public struct Plan: Equatable {
        /// Rules to offer for tidying, longest unused first (empty while the last answer is under a month old).
        public var unused: [Rule]
        public var limits: [DailyLimit]
        /// Every rule, for See all rules.
        public var all: [Rule]
        public var isEmpty: Bool { unused.isEmpty && limits.isEmpty }
        public init(unused: [Rule], limits: [DailyLimit], all: [Rule]) { self.unused = unused; self.limits = limits; self.all = all }
    }

    /// The tidy-up as things stand, from the rules and their dates on this Mac.
    public static func plan(now: Date = Date()) -> Plan {
        let tidied = Trust.defaults.object(forKey: tidiedKey) as? Date
        return plan(rules: rules(now: now), levels: CoolerRules.levels, tidied: tidied, watched: RuleDates.watchedDays(), now: now)
    }

    /// Every rule with its dates, Trusted first, each list by name.
    public static func rules(now: Date = Date()) -> [Rule] {
        [RuleDates.List.trusted, .cooler].flatMap { l -> [Rule] in
            // a rule switched off (CoolerRules.working) acts on nothing, so it isn't offered for tidying: it is kept
            let names = l == .cooler ? CoolerRules.working : RuleDates.names(l)
            return RuleDates.all(l, now: now).compactMap { k, e in names[k].map { Rule(key: k, name: $0, list: l, dates: e) } }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    /// The same, from given rules, limits, when the last answer was (nil for never), and the days Cool Head was
    /// running, for the checks. A rule is unused after `unusedDays` of those days since the day it was last needed (or
    /// added). An answer dated ahead of now (the clock was set back) doesn't hold the card off.
    public static func plan(rules: [Rule], levels: [String: CPUCap.Level], tidied: Date?, watched: [String], now: Date,
                            calendar: Calendar = .current) -> Plan {
        let offer = tidied.map { $0 > now || now.timeIntervalSince($0) >= answerLasts } ?? true
        func unusedFor(_ r: Rule) -> Bool {
            let since = RuleDates.day(r.since, calendar: calendar)
            return watched.filter { $0 > since }.count >= unusedDays
        }
        let unused = offer ? rules.filter(unusedFor).sorted { $0.since < $1.since } : []
        let first = RuleDates.day(now, minus: windowDays - 1, calendar: calendar)
        let limits = rules.compactMap { r -> DailyLimit? in
            guard r.list == .cooler, let level = levels[r.key], level.cores != nil, r.dates.limitKept == nil else { return nil }
            let ran = Set(r.dates.ran.filter { $0 >= first })
            guard ran.count >= dailyDays, ran.isSubset(of: Set(r.dates.held)),
                  let start = ran.min().flatMap({ RuleDates.date(day: $0, calendar: calendar) }) else { return nil }
            return DailyLimit(rule: r, level: level, days: ran.count, from: start)
        }
        return Plan(unused: unused, limits: limits, all: rules)
    }

    /// Tidy or Keep them was pressed: the unused rules are put away for a month.
    public static func recordAnswer(now: Date = Date()) { Trust.defaults.set(now, forKey: tidiedKey) }

    // MARK: - Words

    public static func headline(_ n: Int) -> String {
        n == 1 ? "Time for a tidy: 1 of your rules has not been needed in 30 days."
               : "Time for a tidy: \(n) of your rules have not been needed in 30 days."
    }

    public static let why = "A rule you no longer need still slows an app the next time it runs, or hides a card you would want to see."

    public static func listName(_ l: RuleDates.List) -> String { l == .trusted ? "Trusted" : "Always cooler" }

    /// Beside an unused rule's name: "Always cooler · not needed since 28 October".
    public static func detail(_ r: Rule, now: Date, calendar: Calendar = .current) -> String {
        "\(listName(r.list)) · not needed since \(date(r.since, now: now, calendar: calendar))"
    }

    /// Beside a rule's name under See all rules: "Trusted · added 2 October · last needed 28 November".
    public static func dates(_ r: Rule, now: Date, calendar: Calendar = .current) -> String {
        let added = "added \(date(r.dates.added, now: now, calendar: calendar))"
        let last = r.dates.acted.map { "last needed \(date($0, now: now, calendar: calendar))" } ?? "not needed yet"
        return [listName(r.list), added, last].joined(separator: " · ")
    }

    public static func button(_ n: Int) -> String { n == 1 ? "Tidy 1 rule" : "Tidy \(n) rules" }

    /// Under the button: how to put a rule back. Trusted's + adds an app to either list; a job or script is added from
    /// its card (the clock to trust it, Every time after Run it cooler).
    public static func putBackHint(_ rules: [Rule]) -> String {
        if rules.allSatisfy({ $0.key.hasPrefix("app:") }) {
            return rules.count == 1 ? "You can add it back from Trusted." : "You can add any of them back from Trusted."
        }
        return "You can add an app back from Trusted, and a job or script from its card the next time it shows."
    }

    /// The limit raised: "Always cooler held Dropbox to a fifth of a core on all 18 days it ran since 2 November. If it
    /// seems slow or falls behind, this limit is why."
    public static func limitLine(_ l: DailyLimit, now: Date, calendar: Calendar = .current) -> String {
        let to = l.level.limit?.amount ?? "its limit"
        return "Always cooler held \(l.rule.name) to \(to) on all \(l.days) days it ran since \(date(l.from, now: now, calendar: calendar)). "
            + "If it seems slow or falls behind, this limit is why."
    }

    /// After Tidy: "Removed Slack, Spotify, and export.py."
    public static func removedMessage(_ names: [String]) -> String { "Removed \(Fmt.list(names))." }
    /// After Tidy, when every rule the card showed was needed since or had already gone.
    public static let nothingTidied = "Nothing was removed: those rules were needed since, or had already gone."
    public static let kept = "Kept. Cool Head asks again in a month about any still not needed."
    /// After Lift the limit or Keep it, when the rule or its limit changed after the card showed it.
    public static func nothingChangedMessage(_ name: String) -> String { "Nothing was changed: \(name)'s rule or its limit has changed since." }
    public static func limitLiftedMessage(_ name: String) -> String { "\(name) has no limit now. It still runs cooler every time." }
    public static func limitKeptMessage(_ name: String) -> String { "Kept. Cool Head will not ask about \(name)'s limit again unless you change it." }

    /// "28 October", with the year when it isn't this year's.
    static func date(_ d: Date, now: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = calendar.timeZone; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = calendar.component(.year, from: d) == calendar.component(.year, from: now) ? "d MMMM" : "d MMMM yyyy"
        return f.string(from: d)
    }
}
