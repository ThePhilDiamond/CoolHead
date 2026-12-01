import Foundation

/// Checks for the dates on Trusted and Always cooler rules (RuleDates) and the monthly tidy-up (RuleTidy): when the dates
/// are made, kept, and cleared; which rules count as acting in a sample; which rules are offered for tidying, which
/// limits are raised, and when; and the card's words.
extension Fixture {
    /// No cards of its own: the tidy-up is drawn beside the cards, not as one.
    static func ruleTidySamples(_ now: Date) -> [(String, Card)] { [] }

    /// The tidy-up as in the approved render, made up: Slack and Spotify on Always cooler and export.py trusted, none
    /// needed in over 30 days, Photo Backup trusted and needed this week, and Dropbox held to its limit on all 18 days it
    /// ran. Screenshots show it with COOLHEAD_SNAPSHOT_TIDY=1, so they never show this Mac's own rules.
    public static func tidyScene(_ now: Date, calendar: Calendar = .current) -> RuleTidy.Plan {
        func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
        let days = (0..<18).map { RuleDates.day(now, minus: $0, calendar: calendar) }.reversed()
        let rules = [
            RuleTidy.Rule(key: "app:com.example.photobackup", name: "Photo Backup", list: .trusted, dates: .init(added: ago(80), acted: ago(2))),
            RuleTidy.Rule(key: "script:/Users/you/tools/export.py", name: "export.py", list: .trusted, dates: .init(added: ago(90), acted: ago(48))),
            RuleTidy.Rule(key: "app:com.example.dropbox", name: "Dropbox", list: .cooler,
                          dates: .init(added: ago(60), acted: ago(0), ran: Array(days), held: Array(days))),
            RuleTidy.Rule(key: "app:com.example.slack", name: "Slack", list: .cooler, dates: .init(added: ago(70), acted: ago(34))),
            RuleTidy.Rule(key: "app:com.example.spotify", name: "Spotify", list: .cooler, dates: .init(added: ago(45), acted: ago(41))),
        ]
        return RuleTidy.plan(rules: rules, levels: ["app:com.example.dropbox": .barely], tidied: nil, now: now, calendar: calendar)
    }

    static func ruleTidyChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        func ago(_ days: Double, from: Date = now) -> Date { from.addingTimeInterval(-days * 86_400) }
        let app = "app:com.example.huddle", job = "script:/Users/x/tools/export.py"

        // stored in a throwaway set, never the app's own settings
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        defer { Trust.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }

        // dates are made with a rule, kept when it's added again, moved (afresh) with it to the other list, and go with it
        Trust.add(app, name: "Huddle")
        let made = RuleDates.stored(.trusted)[app]
        RuleDates.acted(.trusted, [app], now: now)
        Trust.add(app, name: "Huddle")
        let keptOnReAdd = RuleDates.stored(.trusted)[app]?.acted != nil
        CoolerRules.add(app, name: "Huddle")
        let moved = RuleDates.stored(.trusted)[app] == nil && RuleDates.stored(.cooler)[app].map { $0.acted == nil } == true
        CoolerRules.remove(app)
        let gone = RuleDates.stored(.cooler)[app] == nil
        review.append(("rule-dates-lifetime", made != nil && keptOnReAdd && moved && gone,
                       "made \(made != nil); kept when trusted again \(keptOnReAdd); moved afresh \(moved); gone with the rule \(gone)"))

        // a rule made before Cool Head kept dates gets them when first read, with that time as added (so it isn't
        // unused at once); an entry whose rule went without saying so is dropped
        Trust.defaults.set([job: "export.py"], forKey: Trust.defaultsKey)
        RuleDates.save(.trusted, ["app:gone": .init(added: ago(400))])
        let read = RuleDates.all(.trusted, now: now)
        let old = read[job]?.added == now && read["app:gone"] == nil && RuleDates.stored(.trusted).keys.sorted() == [job]
        review.append(("rule-dates-from-before", old, "entries now: \(read.keys.sorted()); added \(read[job]?.added == now ? "now" : "other")"))

        // acting is dated once a day: a second time the same day keeps the first, the next day moves it; a key on no
        // list is ignored
        Trust.defaults.removeObject(forKey: RuleDates.storeKey(.trusted))
        RuleDates.acted(.trusted, [job, "app:not.a.rule"], now: now)
        let first = RuleDates.stored(.trusted)[job]?.acted
        RuleDates.acted(.trusted, [job], now: now.addingTimeInterval(60))
        let same = RuleDates.stored(.trusted)[job]?.acted
        let tomorrow = now.addingTimeInterval(86_400)
        RuleDates.acted(.trusted, [job], now: tomorrow)
        let next = RuleDates.stored(.trusted)[job]?.acted
        let onceADay = first == now && same == now && next == tomorrow && RuleDates.stored(.trusted)["app:not.a.rule"] == nil
        review.append(("rule-dates-acted-once-a-day", onceADay, "first \(first == now); same day kept \(same == now); next day \(next == tomorrow)"))

        // a limit's days: each day once, the last 31 kept; changing the limit clears them and Keep it; setting the same
        // limit again doesn't
        CoolerRules.add(app, name: "Huddle")
        CoolerRules.setLevel(app, .barely)
        func back(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: now)! }
        for d in 0..<40 { RuleDates.limitSeen(ran: [app], held: d % 2 == 0 ? [app] : [], now: back(39 - d)) }
        RuleDates.limitSeen(ran: [app], held: [app], now: now.addingTimeInterval(-30))
        let e = RuleDates.stored(.cooler)[app]
        let daysKept = e.map { $0.ran.count == RuleDates.keptDays && $0.ran.last == RuleDates.day(now) && Set($0.ran).count == $0.ran.count } == true
        RuleDates.keepLimit(app, now: now)
        CoolerRules.setLevel(app, .barely)
        let sameLevel = RuleDates.stored(.cooler)[app].map { $0.limitKept != nil && !$0.ran.isEmpty } == true
        CoolerRules.setLevel(app, .slow)
        let cleared = RuleDates.stored(.cooler)[app].map { $0.limitKept == nil && $0.ran.isEmpty && $0.held.isEmpty } == true
        review.append(("rule-dates-limit-days", daysKept && sameLevel && cleared,
                       "ran days \(e?.ran.count ?? 0) (one each, today last \(daysKept)); same limit keeps them \(sameLevel); a new limit clears them \(cleared)"))

        // what counts as acting in a sample: trust keeping a card calm (not one flagged anyway); a rule slowing something,
        // not one at full speed for now; a limit's rule running, and held back only while in force and cutting its share
        var calm = LiveCard(id: "a", pid: 1, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
        calm.trustKey = "app:calm"; calm.trusted = true
        var flagged = calm; flagged.trustKey = "app:flagged"; flagged.trusted = false
        func group(_ share: Double, held: Bool) -> CPULimiter.Group {
            var g = CPULimiter.Group(pids: [1], trust: nil, root: 1, level: .barely); g.share = share; g.held = held; return g
        }
        let a = Watcher.rulesActed(live: [calm, flagged], slowing: ["app:slow", "app:fast"], spedUp: ["app:fast"],
                                   running: ["app:cut", "app:free", "app:light", "app:nolimit", "app:cut"],
                                   levels: ["app:cut": .barely, "app:free": .slow, "app:light": .easy, "app:nolimit": .cooler, "app:idle": .barely],
                                   groups: ["rule:app:cut": group(0.3, held: false), "rule:app:free": group(0.3, held: true),
                                            "rule:app:light": group(1, held: false), "rule:app:idle": group(0.2, held: false)])
        let actedOK = a.trusted == ["app:calm"] && a.cooler == ["app:slow"] && a.ran == ["app:cut", "app:free", "app:light"] && a.held == ["app:cut"]
        review.append(("rule-tidy-what-acts", actedOK,
                       "trusted \(a.trusted.sorted()); cooler \(a.cooler.sorted()); ran \(a.ran.sorted()); held \(a.held.sorted())"))

        // unused: not needed for 30 days, longest first; needed within 30 days, or added within, isn't; after an answer,
        // nothing is offered for a month
        func rule(_ key: String, _ list: RuleDates.List = .cooler, added: Double, acted: Double? = nil, ran: [String] = [], held: [String] = [],
                  kept: Bool = false) -> RuleTidy.Rule {
            .init(key: key, name: key, list: list, dates: .init(added: ago(added), acted: acted.map { ago($0) }, ran: ran, held: held,
                                                                 limitKept: kept ? now : nil))
        }
        let rules = [rule("app:a", added: 90, acted: 31), rule("app:b", .trusted, added: 40), rule("app:c", added: 90, acted: 29),
                     rule("app:d", added: 29), rule("app:e", added: 90, acted: 45)]
        let fresh = RuleTidy.plan(rules: rules, levels: [:], tidied: nil, now: now, calendar: cal).unused.map(\.key)
        let soon = RuleTidy.plan(rules: rules, levels: [:], tidied: ago(29), now: now, calendar: cal).unused.map(\.key)
        let month = RuleTidy.plan(rules: rules, levels: [:], tidied: ago(30), now: now, calendar: cal).unused.map(\.key)
        review.append(("rule-tidy-unused", fresh == ["app:e", "app:b", "app:a"] && soon.isEmpty && month == fresh,
                       "offered \(fresh); 29 days after an answer \(soon); 30 days after \(month)"))

        // a limit is raised once it held its app back on every day it ran, on at least 7 days in the last 30; not with a
        // day it ran unheld, fewer days, days only from before the window, Keep it, no limit, or on the trusted list
        func days(_ n: Int, from: Int = 0) -> [String] { (0..<n).map { RuleDates.day(now, minus: from + $0, calendar: cal) }.reversed() }
        let seven = days(7), eight = days(8)
        let limits = [rule("app:held", added: 60, acted: 0, ran: eight, held: eight),
                      rule("app:gap", added: 60, acted: 0, ran: eight, held: Array(eight.dropFirst())),
                      rule("app:six", added: 60, acted: 0, ran: days(6), held: days(6)),
                      rule("app:old", added: 60, acted: 0, ran: days(7, from: 30), held: days(7, from: 30)),
                      rule("app:kept", added: 60, acted: 0, ran: seven, held: seven, kept: true),
                      rule("app:cooler", added: 60, acted: 0, ran: seven, held: seven),
                      rule("app:trust", .trusted, added: 60, acted: 0, ran: seven, held: seven)]
        let lv: [String: CPUCap.Level] = ["app:held": .barely, "app:gap": .barely, "app:six": .barely, "app:old": .barely, "app:kept": .barely,
                                          "app:cooler": .cooler, "app:trust": .barely]
        let raised = RuleTidy.plan(rules: limits, levels: lv, tidied: ago(1), now: now, calendar: cal).limits
        let firstDay = cal.startOfDay(for: cal.date(byAdding: .day, value: -7, to: now)!)
        review.append(("rule-tidy-daily-limit", raised.map(\.rule.key) == ["app:held"] && raised.first?.days == 8 && raised.first?.from == firstDay,
                       "raised \(raised.map(\.rule.key)), \(raised.first?.days ?? 0) days, from the first \(raised.first?.from == firstDay)"))

        // the words, and the scene the screenshots use
        let scene = tidyScene(now, calendar: cal)
        let words = [RuleTidy.headline(1), RuleTidy.headline(3), RuleTidy.button(1), RuleTidy.button(3),
                     RuleTidy.detail(rule("app:x", added: 60, acted: 34), now: now, calendar: cal),
                     RuleTidy.putBack([rule("app:x", added: 1)]), RuleTidy.putBack([rule("app:x", added: 1), rule("script:/y", .trusted, added: 1)]),
                     scene.limits.first.map { RuleTidy.limitLine($0, now: now, calendar: cal) } ?? "", RuleTidy.tidied(["Slack", "Spotify", "export.py"])]
        let sinceDay = RuleTidy.date(ago(34), now: now, calendar: cal)
        let fromDay = RuleTidy.date(cal.date(byAdding: .day, value: -17, to: now)!, now: now, calendar: cal)
        let expected = ["Time for a tidy: 1 of your rules has not been needed in 30 days.",
                        "Time for a tidy: 3 of your rules have not been needed in 30 days.", "Tidy 1 rule", "Tidy 3 rules",
                        "Always cooler · not needed since \(sinceDay)", "You can add it back from Trusted.",
                        "You can add an app back from Trusted, and a job or script from its card the next time it shows.",
                        "Always cooler held Dropbox to a fifth of a core on all 18 days it ran since \(fromDay). If it seems slow or falls behind, this limit is why.",
                        "Removed Slack, Spotify, and export.py."]
        let wrong = zip(words, expected).filter { $0 != $1 }.map(\.0)
        let sceneOK = scene.unused.map(\.name) == ["export.py", "Spotify", "Slack"] && scene.limits.map(\.rule.name) == ["Dropbox"] && scene.all.count == 5
        review.append(("rule-tidy-words", wrong.isEmpty && sceneOK, wrong.isEmpty ? "scene \(sceneOK)" : "differs: \(wrong)"))

        // a date says its year only when it isn't this year's
        let jan = cal.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12))!
        let years = RuleTidy.date(jan.addingTimeInterval(-10 * 86_400), now: jan, calendar: cal) == "26 December 2025"
            && RuleTidy.date(jan, now: jan, calendar: cal) == "5 January"
        review.append(("rule-tidy-date-year", years, RuleTidy.date(jan.addingTimeInterval(-10 * 86_400), now: jan, calendar: cal)))

        // Tidy removes each rule as its list's − does (a trust and an Always cooler rule with its limit), and puts the
        // tidy-up away; Keep them puts it away and removes nothing
        Trust.add(job, name: "export.py"); CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely)
        let w = Watcher()
        let before = RuleTidy.plan(now: now.addingTimeInterval(31 * 86_400)).unused.count
        let removed = w.tidy(RuleTidy.rules(now: now))
        let after = !Trust.contains(job) && !CoolerRules.contains(app) && CoolerRules.levels[app] == nil
            && RuleDates.stored(.trusted).isEmpty && RuleDates.stored(.cooler).isEmpty
        let putAway = (Trust.defaults.object(forKey: RuleTidy.tidiedKey) as? Date).map { now.timeIntervalSince($0) < 60 } ?? false
        Trust.defaults.removeObject(forKey: RuleTidy.tidiedKey)
        Trust.add(job, name: "export.py")
        RuleDates.save(.trusted, [job: .init(added: ago(40))])
        let offeredBeforeKeep = RuleTidy.plan(now: now).unused.count == 1
        w.keepRules()
        let keptAll = offeredBeforeKeep && Trust.contains(job) && RuleTidy.plan(now: now).unused.isEmpty
            && RuleTidy.plan(now: now.addingTimeInterval(31 * 86_400)).unused.count == 1
        review.append(("rule-tidy-actions", before == 2 && removed.sorted() == ["Huddle", "export.py"] && after && putAway && keptAll,
                       "offered \(before); removed \(removed.sorted()), lists empty \(after); put away \(putAway); Keep them \(keptAll)"))

        // Lift the limit keeps the rule, with no limit; Keep it isn't raised again at that limit
        CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely)
        w.liftLimit(rule: app)
        let lifted = CoolerRules.contains(app) && CoolerRules.levels[app] == nil
        CoolerRules.setLevel(app, .barely)
        for d in 0..<8 { RuleDates.limitSeen(ran: [app], held: [app], now: back(7 - d)) }
        let raisedBefore = !RuleTidy.plan(now: now).limits.isEmpty
        w.keepLimit(rule: app)
        let keptLimit = RuleTidy.plan(now: now).limits.isEmpty
        review.append(("rule-tidy-limit-actions", lifted && raisedBefore && keptLimit,
                       "lifted, rule kept \(lifted); raised \(raisedBefore); Keep it puts it away \(keptLimit)"))

        // the watcher dates what a sample saw (a calm trusted card; a limited rule's process running), and its plan for
        // the panel follows each sample and every change at once: a sample, trust taken away, Keep them, a limit
        // lifted, changed, or kept, and a rule removed
        CoolerRules.remove(app)
        Trust.defaults.removeObject(forKey: RuleTidy.tidiedKey)
        Trust.add(job, name: "export.py")
        RuleDates.save(.trusted, [job: .init(added: ago(40))])
        let v = Watcher()
        v.noteRulesActed([], [], now)
        let sampleSeen = v.tidy.unused.map(\.key) == [job]
        v.keepRules()
        let keepSeen = v.tidy.unused.isEmpty
        var trustedCard = calm; trustedCard.trustKey = job
        v.noteRulesActed([trustedCard], [], now)
        let dated = RuleDates.stored(.trusted)[job]?.acted == now
        v.untrust(key: job)
        let untrustSeen = v.tidy.all.isEmpty
        CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely)
        v.noteRulesActed([], [Watcher.Ruled(pid: 1, start: now, key: app)], now)
        let ranDated = RuleDates.stored(.cooler)[app]?.ran == [RuleDates.day(now)]
        func raise() { for d in 0..<8 { RuleDates.limitSeen(ran: [app], held: [app], now: back(7 - d)) }; v.refreshTidy(now) }
        raise()
        let raisedSeen = v.tidy.limits.count == 1
        v.liftLimit(rule: app)
        let liftSeen = v.tidy.limits.isEmpty
        CoolerRules.setLevel(app, .barely); raise()
        _ = v.setLimit(Watcher.CooledItem(key: "x", pid: 0, start: nil, name: "Huddle", reportSubject: "", since: now, before: nil, after: nil,
                                          rule: app, trustKey: app), level: .slow)
        let changeSeen = v.tidy.limits.isEmpty
        CoolerRules.setLevel(app, .barely); raise()
        v.keepLimit(rule: app)
        let keepItSeen = v.tidy.limits.isEmpty
        v.removeRule(key: app)
        let removeSeen = v.tidy.all.isEmpty
        let current = [("a sample", sampleSeen), ("Keep them", keepSeen), ("trust taken away", untrustSeen), ("a limit raised", raisedSeen),
                       ("lifted", liftSeen), ("changed", changeSeen), ("kept", keepItSeen), ("a rule removed", removeSeen)]
        review.append(("rule-tidy-watcher-current", dated && ranDated && current.allSatisfy(\.1),
                       "dated a calm card \(dated); dated a limited rule running \(ranDated); stale after: \(current.filter { !$0.1 }.map(\.0))"))
        return review
    }
}
