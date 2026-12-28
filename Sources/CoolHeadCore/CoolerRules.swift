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

    /// Rules switched off because only `atOnce` work at once: kept, with their dates and limits, but they slow nothing,
    /// are listed as switched off, and aren't tidied. Stored, so only choosing one (`add`, `use`) or a launch (`settleAtLaunch`)
    /// changes which work; removing the rule that works never brings another back by itself.
    static let offKey = "alwaysCoolerOff"
    /// How many could work at once at the last launch, so a launch can tell whether more can now (`settleAtLaunch`).
    static let atOnceKey = "alwaysCoolerAtOnce"
    static var off: Set<String> { Set(Trust.defaults.stringArray(forKey: offKey) ?? []) }
    static func setOff(_ keys: Set<String>) {
        let kept = keys.filter { all[$0] != nil }
        if kept.isEmpty { Trust.defaults.removeObject(forKey: offKey) } else { Trust.defaults.set(kept.sorted(), forKey: offKey) }
    }

    /// The rules that work now: every stored rule not switched off. A plain read, safe from any thread.
    public static var working: [String: String] {
        let o = off
        return o.isEmpty ? all : all.filter { !o.contains($0.key) }
    }
    /// The rules switched off.
    public static var switchedOff: [String: String] {
        let o = off
        return all.filter { o.contains($0.key) }
    }

    /// `key` was just chosen: it works, and where more than `atOnce` would then work, the others used longest ago
    /// (RuleDates' `lastUsed`) are switched off. Returns those, key → name.
    private static func keep(_ key: String) -> [String: String] {
        var o = off
        o.remove(key)
        let others = all.keys.filter { $0 != key && !o.contains($0) }
        let room = max(atOnce - 1, 0)
        guard others.count > room else { setOff(o); return [:] }
        let dates = RuleDates.all(.cooler)
        let ranked = others.sorted { a, b in
            let x = dates[a]?.lastUsed ?? .distantPast, y = dates[b]?.lastUsed ?? .distantPast
            return x != y ? x > y : a < b
        }
        let newlyOff = Set(ranked.dropFirst(room))
        setOff(o.union(newlyOff))
        return all.filter { newlyOff.contains($0.key) }
    }

    /// At launch, as the count may have changed since (a license added, or a trial ended): where more work than can, the
    /// ones used most recently work (RuleDates' `lastUsed`, chosen or last needed) and the rest are switched off; where
    /// more can work than at the last launch, rules switched off work again, the ones used last first. Otherwise none
    /// changes, so one switched off stays off after the one that worked was removed.
    /// Returns the rules this switched off, key → name.
    @discardableResult public static func settleAtLaunch() -> [String: String] {
        let rules = all
        // rules switched off come back only when more can work than at the last launch (a license added): never because
        // the one that worked was removed
        let before = Trust.defaults.object(forKey: atOnceKey) as? Int ?? atOnce
        Trust.defaults.set(atOnce, forKey: atOnceKey)
        let grew = atOnce > before
        guard rules.count > atOnce || !grew else { setOff([]); return [:] }
        let dates = RuleDates.all(.cooler)
        func ranked(_ keys: [String]) -> [String] {
            keys.sorted { a, b in
                let x = dates[a]?.lastUsed ?? .distantPast, y = dates[b]?.lastUsed ?? .distantPast
                return x != y ? x > y : a < b
            }
        }
        let o = off
        let on = ranked(rules.keys.filter { !o.contains($0) })
        if on.count > atOnce {
            let newlyOff = Set(on.dropFirst(atOnce))
            setOff(o.union(newlyOff))
            return rules.filter { newlyOff.contains($0.key) }
        }
        guard grew else { return [:] }
        let back = ranked(Array(o)).prefix(max(atOnce - on.count, 0))
        setOff(o.subtracting(back))
        return [:]
    }

    /// What Cool Head says at a launch that switched rules off (fewer work at once than before).
    public static func settledNotice(off names: [String]) -> String {
        let list = Fmt.list(names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
        let one = names.count == 1
        return "\(list) no longer \(one ? "runs" : "run") cooler every time: "
            + (atOnce == 1 ? "Cool Head runs one Every time rule at a time, the one you used last. "
                           : "Cool Head runs \(atOnce) Every time rules at a time, the ones you used last. ")
            + "\(one ? "Its rule is" : "Their rules are") kept in Always cooler, switched off, where you can use \(one ? "it" : "one") again."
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
        if was.map({ CPUCap.Level(stored: $0) ?? CPUCap.Level($0) }) != level { RuleDates.forgetLimitHistory(key) }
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
        var d = all
        let new = d[key] == nil
        d[key] = name; Trust.defaults.set(d, forKey: defaultsKey)
        if new { RuleDates.recordAdded(.cooler, key, now: now) } else { RuleDates.chosen(.cooler, key, now: now) }
        Trust.forget(key)
        return keep(key)
    }

    /// Use this one: a rule switched off works again, in place of the one used longest ago. Returns the rules this
    /// switched off, key → name.
    @discardableResult public static func use(_ key: String, now: Date = Date()) -> [String: String] {
        guard all[key] != nil else { return [:] }
        RuleDates.chosen(.cooler, key, now: now)
        return keep(key)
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
        // and from the rules switched off; none of those starts working because this one went
        setOff(off)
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
