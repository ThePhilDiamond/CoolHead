import Foundation

/// "Every time" for Run it cooler: apps and jobs the person chose to run cooler whenever they run, listed under Always
/// cooler in the Trusted tool. An app is slowed while it isn't the app in front, a few seconds after you switch away from
/// it, and is back to full speed the moment you switch to it, so the app you're using is never slowed; a job with no
/// windows is slowed whenever it runs. Only your own processes: macOS doesn't let Cool Head change anyone else's.
///
/// Kept on this Mac only, like Trust: the key (`Trust.key`) and the name to show. Nothing about what happened.
/// Trusting something and always slowing it are opposites, so adding one removes the other.
public enum CoolerRules {
    static let defaultsKey = "alwaysCooler"
    /// How long after you switch away from an app before it's slowed, so a download or a copy to the clipboard settles
    /// first.
    public static let settle: TimeInterval = 5

    /// Rules: key → the name to show.
    public static var all: [String: String] {
        Trust.defaults.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
    }
    /// Whether it has a rule that works now (`working`); one switched off is still stored, as `all` shows.
    public static func contains(_ key: String?) -> Bool { key.map { working[$0] != nil } ?? false }

    /// How many rules work at once: one, unless an edition unit raises it (Units.everyTimeRules).
    public static var atOnce: Int { Units.everyTimeRules }

    /// The rules that work now: all of them when there are no more than `atOnce`, otherwise the ones last used (chosen
    /// by the person, or last changed what Cool Head did: RuleDates' `lastUsed`), the newest first. The others are
    /// switched off but kept: they slow nothing, are listed as switched off, and work again when chosen or when more can
    /// work at once. Nothing is deleted.
    public static var working: [String: String] {
        let rules = all
        guard rules.count > atOnce else { return rules }
        let dates = RuleDates.all(.cooler)
        let kept = rules.keys.sorted { a, b in
            let x = dates[a]?.lastUsed ?? .distantPast, y = dates[b]?.lastUsed ?? .distantPast
            return x != y ? x > y : a < b
        }.prefix(max(atOnce, 0))
        return rules.filter { kept.contains($0.key) }
    }
    /// The rules switched off because only `atOnce` work at once.
    public static var switchedOff: [String: String] {
        let w = working
        return all.filter { w[$0.key] == nil }
    }

    /// A CPU limit a rule carries (CPUCap.Level), by rule key; kept on this Mac like the rules. Only the level is kept,
    /// and each level is a fixed amount, so it means the same every launch.
    static let levelsKey = "alwaysCoolerLimit"
    public static var levels: [String: CPUCap.Level] {
        (Trust.defaults.dictionary(forKey: levelsKey) as? [String: String] ?? [:]).compactMapValues(CPUCap.Level.init(stored:))
    }
    /// What was seen of the limit before (RuleDates' days it ran and was held back, and Keep it) goes when it changes.
    public static func setLevel(_ key: String, _ level: CPUCap.Level?) {
        var d = Trust.defaults.dictionary(forKey: levelsKey) as? [String: String] ?? [:]
        let was = d[key]
        d[key] = level?.rawValue
        Trust.defaults.set(d, forKey: levelsKey)
        // by the level each means: a name an earlier version stored ("half") is the same limit as its level now, and one
        // this build doesn't know is still a limit, so clearing it is a change
        if was.map({ CPUCap.Level(stored: $0) ?? CPUCap.Level($0) }) != level { RuleDates.limitChanged(key) }
    }

    /// The limit's name as stored, whether or not this build knows it.
    static func storedName(_ key: String) -> String? { (Trust.defaults.dictionary(forKey: levelsKey) as? [String: String])?[key] }
    /// Puts a stored name back as it was (Every time after This once), with no change to what was seen of the limit.
    static func setStoredName(_ key: String, _ name: String) {
        var d = Trust.defaults.dictionary(forKey: levelsKey) as? [String: String] ?? [:]
        d[key] = name
        Trust.defaults.set(d, forKey: levelsKey)
    }

    /// Adds a rule, and stops trusting it. A new rule gets its dates (RuleDates); one added again keeps them, and is
    /// chosen now. Returns the rules this switched off (where only `atOnce` work at once), key → name.
    @discardableResult public static func add(_ key: String, name: String, now: Date = Date()) -> [String: String] {
        let before = working
        var d = all
        let new = d[key] == nil
        d[key] = name; Trust.defaults.set(d, forKey: defaultsKey)
        if new { RuleDates.added(.cooler, key, now: now) } else { RuleDates.chosen(.cooler, key, now: now) }
        Trust.forget(key)
        let after = working
        return before.filter { after[$0.key] == nil }
    }

    /// Use this one: a rule switched off works again, in place of the one used longest ago. Returns the rules this
    /// switched off, key → name.
    @discardableResult public static func use(_ key: String, now: Date = Date()) -> [String: String] {
        guard all[key] != nil else { return [:] }
        let before = working
        RuleDates.chosen(.cooler, key, now: now)
        let after = working
        return before.filter { after[$0.key] == nil }
    }

    /// What Cool Head says when choosing a rule switched others off: what happened, and how to switch back. (Where more
    /// can work at once is for the app to say once it can be bought; a unit that raises the count never switches any off.)
    public static func switchedOffNotice(chose name: String, off: [String]) -> String {
        let names = Fmt.list(off.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
        let one = off.count == 1
        return "\(name) runs cooler every time now, so \(names) \(one ? "no longer does" : "no longer do"): "
            + (atOnce == 1 ? "Cool Head runs one Every time rule at a time. " : "Cool Head runs \(atOnce) Every time rules at a time. ")
            + "\(one ? "Its rule is" : "Their rules are") kept in Always cooler, switched off, where you can use \(one ? "it" : "one") again."
    }
    public static func remove(_ key: String) { forget(key) }
    /// Removes a rule, and the limit it carried, without touching the trusted list (what Trust.add uses).
    static func forget(_ key: String) {
        // by what is stored, so a limit this build doesn't know (a Pro level after a trial ends) goes with its rule too
        if storedName(key) != nil { setLevel(key, nil) }
        var d = all
        guard d.removeValue(forKey: key) != nil else { return }
        Trust.defaults.set(d, forKey: defaultsKey)
        RuleDates.forget(.cooler, key)
    }

    /// An app's rule follows which app is in front; anything else's applies whenever it runs.
    public static func isApp(_ key: String) -> Bool { key.hasPrefix("app:") }

    /// Whether something under a rule should run cooler now. An app: not while it's in front, nor in the first few
    /// seconds after you switch away from it. Anything else: always.
    public static func slowNow(key: String, frontKey: String?, leftFrontAt: Date?, now: Date) -> Bool {
        guard isApp(key) else { return true }
        if frontKey == key { return false }
        if let t = leftFrontAt, now.timeIntervalSince(t) < settle { return false }
        return true
    }

    /// What a card says about something that already has a rule, in place of offering Run it cooler again.
    public static func cardLine(app: Bool) -> String {
        app ? "It already runs cooler every time you switch away from it, as you chose."
            : "It already runs cooler every time it runs, as you chose."
    }
}

extension Card {
    /// This card for something that already has a rule: it says so, and doesn't offer Run it cooler again.
    public func underRule(app: Bool) -> Card {
        var c = adding(effect: CoolerRules.cardLine(app: app), fixes: fixes.filter { $0.kind != .cooler })
        c.optionFacts = optionFacts.filter { $0.key != "cooler" }
        return c
    }
}
