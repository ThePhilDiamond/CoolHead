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
        let watched = (0..<100).map { RuleDates.day(now, minus: $0, calendar: calendar) }
        return RuleTidy.plan(rules: rules, levels: ["app:com.example.dropbox": .barely], tidied: nil, watched: watched, now: now, calendar: calendar)
    }

    static func ruleTidyChecks(_ now: Date) -> [(String, Bool, String)] {
        // the stand-in unit's stops and limiter (Fixture.LimitUnit), which keeps its groups and stops nothing
        let units = Units.all
        Units.start([LimitUnit()])
        defer { Units.start(units) }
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
        RuleDates.recordActed(.trusted, [app], now: now)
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
        RuleDates.recordActed(.trusted, [job, "app:not.a.rule"], now: now)
        let first = RuleDates.stored(.trusted)[job]?.acted
        RuleDates.recordActed(.trusted, [job], now: now.addingTimeInterval(60))
        let same = RuleDates.stored(.trusted)[job]?.acted
        let tomorrow = now.addingTimeInterval(86_400)
        RuleDates.recordActed(.trusted, [job], now: tomorrow)
        let next = RuleDates.stored(.trusted)[job]?.acted
        let onceADay = first == now && same == now && next == tomorrow && RuleDates.stored(.trusted)["app:not.a.rule"] == nil
        review.append(("rule-dates-acted-once-a-day", onceADay, "first \(first == now); same day kept \(same == now); next day \(next == tomorrow)"))

        // a limit's days: each day once, the last 31 kept; changing the limit clears them and Keep it; setting the same
        // limit again doesn't
        CoolerRules.add(app, name: "Huddle")
        CoolerRules.setLevel(app, .barely)
        func daysAgo(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: now)! }
        for d in 0..<40 { RuleDates.recordLimitRuns(ran: [app], held: d % 2 == 0 ? [app] : [], now: daysAgo(39 - d)) }
        RuleDates.recordLimitRuns(ran: [app], held: [app], now: now.addingTimeInterval(-30))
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
        func group(_ share: Double, held: Bool) -> CPULimitGroup {
            CPULimitGroup(pids: [1], trust: nil, root: 1, level: .barely, share: share, held: held)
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
        func days(_ n: Int, from: Int = 0) -> [String] { (0..<n).map { RuleDates.day(now, minus: from + $0, calendar: cal) }.reversed() }
        let every = days(100)
        func offered(_ rs: [RuleTidy.Rule], tidied: Date? = nil, watched: [String]) -> [String] {
            RuleTidy.plan(rules: rs, levels: [:], tidied: tidied, watched: watched, now: now, calendar: cal).unused.map(\.key)
        }
        let fresh = offered(rules, watched: every)
        let soon = offered(rules, tidied: ago(29), watched: every)
        let month = offered(rules, tidied: ago(30), watched: every)
        let ahead = offered(rules, tidied: ago(-40), watched: every)
        review.append(("rule-tidy-unused", fresh == ["app:e", "app:b", "app:a"] && soon.isEmpty && month == fresh && ahead == fresh,
                       "offered \(fresh); 29 days after an answer \(soon); 30 days after \(month); an answer dated ahead \(ahead)"))

        // unused counts only days Cool Head was running: a rule last needed 45 days ago is offered after 30 such days
        // since, not after 29, nor after a month with Cool Head off; days before it was last needed don't count
        let lastMonth = [rule("app:old", added: 90, acted: 45)]
        let thirty = offered(lastMonth, watched: days(30)), twentyNine = offered(lastMonth, watched: days(29))
        let off = offered(lastMonth, watched: days(20, from: 50) + days(20))
        review.append(("rule-tidy-days-watched", thirty == ["app:old"] && twentyNine.isEmpty && off.isEmpty,
                       "30 days watched \(thirty); 29 \(twentyNine); 40, half before it was needed \(off)"))

        // a limit is raised once it held its app back on every day it ran, on at least 7 days in the last 30; not with a
        // day it ran unheld, fewer days, days only from before the window, Keep it, no limit, or on the trusted list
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
        let raised = RuleTidy.plan(rules: limits, levels: lv, tidied: ago(1), watched: [], now: now, calendar: cal).limits
        let firstDay = cal.startOfDay(for: cal.date(byAdding: .day, value: -7, to: now)!)
        review.append(("rule-tidy-daily-limit", raised.map(\.rule.key) == ["app:held"] && raised.first?.days == 8 && raised.first?.from == firstDay,
                       "raised \(raised.map(\.rule.key)), \(raised.first?.days ?? 0) days, from the first \(raised.first?.from == firstDay)"))

        // the words, and the scene the screenshots use
        let scene = tidyScene(now, calendar: cal)
        let words = [RuleTidy.headline(1), RuleTidy.headline(3), RuleTidy.button(1), RuleTidy.button(3),
                     RuleTidy.detail(rule("app:x", added: 60, acted: 34), now: now, calendar: cal),
                     RuleTidy.putBackHint([rule("app:x", added: 1)]), RuleTidy.putBackHint([rule("app:x", added: 1), rule("script:/y", .trusted, added: 1)]),
                     scene.limits.first.map { RuleTidy.limitLine($0, now: now, calendar: cal) } ?? "", RuleTidy.removedMessage(["Slack", "Spotify", "export.py"])]
        let sinceDay = RuleTidy.date(ago(34), now: now, calendar: cal)
        let fromDay = RuleTidy.date(cal.date(byAdding: .day, value: -17, to: now)!, now: now, calendar: cal)
        let expected = ["Time for a tidy: 1 of your rules has not been needed in 30 days.",
                        "Time for a tidy: 3 of your rules have not been needed in 30 days.", "Tidy 1 rule", "Tidy 3 rules",
                        "Always cooler · not needed since \(sinceDay)", "You can add it back from Trusted.",
                        "You can add an app back from Trusted, and a job or script from its card the next time it shows.",
                        "Always cooler held Dropbox to test barely's amount on all 18 days it ran since \(fromDay). If it seems slow or falls behind, this limit is why.",
                        "Removed Slack, Spotify, and export.py."]
        let wrong = zip(words, expected).filter { $0 != $1 }.map(\.0)
        let sceneOK = scene.unused.map(\.name) == ["export.py", "Spotify", "Slack"] && scene.limits.map(\.rule.name) == ["Dropbox"] && scene.all.count == 5
        review.append(("rule-tidy-words", wrong.isEmpty && sceneOK, wrong.isEmpty ? "scene \(sceneOK)" : "differs: \(wrong)"))

        // a date says its year only when it isn't this year's
        let jan = cal.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12))!
        let years = RuleTidy.date(jan.addingTimeInterval(-10 * 86_400), now: jan, calendar: cal) == "26 December 2025"
            && RuleTidy.date(jan, now: jan, calendar: cal) == "5 January"
        review.append(("rule-tidy-date-year", years, RuleTidy.date(jan.addingTimeInterval(-10 * 86_400), now: jan, calendar: cal)))

        // days watched, in the throwaway set, for the checks that read the stored plan: the last 40
        Trust.defaults.set(Array((0..<40).map { RuleDates.day(now, minus: $0) }.reversed()), forKey: RuleDates.watchedKey)
        func ageRule(_ l: RuleDates.List, _ key: String) { var d = RuleDates.stored(l); d[key] = .init(added: ago(40)); RuleDates.save(l, d) }

        // Tidy removes each rule as its list's − does (a trust and an Always cooler rule with its limit), and puts the
        // tidy-up away; Keep them puts it away and removes nothing
        Trust.defaults.removeObject(forKey: RuleTidy.tidiedKey)
        Trust.add(job, name: "export.py"); CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely)
        ageRule(.trusted, job); ageRule(.cooler, app)
        let w = Watcher()
        let drawn = RuleTidy.plan(now: now).unused
        let removed = w.tidy(drawn, now: now)
        let after = !Trust.contains(job) && !CoolerRules.contains(app) && CoolerRules.levels[app] == nil
            && RuleDates.stored(.trusted).isEmpty && RuleDates.stored(.cooler).isEmpty
        let putAway = (Trust.defaults.object(forKey: RuleTidy.tidiedKey) as? Date) == now
        Trust.defaults.removeObject(forKey: RuleTidy.tidiedKey)
        Trust.add(job, name: "export.py"); ageRule(.trusted, job)
        let offeredBeforeKeep = RuleTidy.plan(now: now).unused.count == 1
        w.keepRules(now: now)
        let keptAll = offeredBeforeKeep && Trust.contains(job) && RuleTidy.plan(now: now).unused.isEmpty
            && RuleTidy.plan(now: now.addingTimeInterval(31 * 86_400)).unused.count == 1
        review.append(("rule-tidy-actions", drawn.count == 2 && removed.sorted() == ["Huddle", "export.py"] && after && putAway && keptAll,
                       "offered \(drawn.count); removed \(removed.sorted()), lists empty \(after); put away \(putAway); Keep them \(keptAll)"))

        // Tidy pressed on a card drawn before a change: a rule needed since stays, one already gone isn't counted, and
        // with nothing removed the tidy-up isn't put away
        Trust.defaults.removeObject(forKey: RuleTidy.tidiedKey)
        let shown = RuleTidy.plan(now: now).unused
        RuleDates.recordActed(.trusted, [job], now: now)
        let neededSince = w.tidy(shown, now: now)
        ageRule(.trusted, job)
        let shownAgain = RuleTidy.plan(now: now).unused
        Trust.remove(job)
        let alreadyGone = w.tidy(shownAgain, now: now)
        let notPutAway = Trust.defaults.object(forKey: RuleTidy.tidiedKey) == nil
        review.append(("rule-tidy-stale", shown.count == 1 && neededSince.isEmpty && shownAgain.count == 1 && alreadyGone.isEmpty && notPutAway
                            && RuleTidy.nothingTidied.hasPrefix("Nothing was removed"),
                       "needed since: removed \(neededSince); already gone: removed \(alreadyGone); not put away \(notPutAway)"))

        // Lift the limit keeps the rule, with no limit; Keep it isn't raised again at that limit; neither changes
        // anything once the limit or the rule has changed since the card showed it
        func recordLimitedDays(_ v: Watcher? = nil) {
            for d in 0..<8 { RuleDates.recordLimitRuns(ran: [app], held: [app], now: daysAgo(7 - d)) }
            v?.refreshTidy(now)
        }
        CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely); recordLimitedDays()
        let wrongLevel = !w.liftLimit(rule: app, level: .slow) && CoolerRules.levels[app] == .barely
        let lifted = w.liftLimit(rule: app, level: .barely) && CoolerRules.contains(app) && CoolerRules.levels[app] == nil
        let liftedAgain = !w.liftLimit(rule: app, level: .barely)
        CoolerRules.setLevel(app, .barely); recordLimitedDays()
        let raisedBefore = !RuleTidy.plan(now: now).limits.isEmpty
        let keptLimit = w.keepLimit(rule: app, level: .barely) && RuleTidy.plan(now: now).limits.isEmpty
        CoolerRules.setLevel(app, .slow); CoolerRules.setLevel(app, .barely); recordLimitedDays()
        w.removeRule(key: app)
        let keptGone = !w.keepLimit(rule: app, level: .barely)
        review.append(("rule-tidy-limit-actions", wrongLevel && lifted && liftedAgain && raisedBefore && keptLimit && keptGone,
                       "another level left alone \(wrongLevel); lifted, rule kept \(lifted); not twice \(liftedAgain); raised \(raisedBefore); "
                       + "Keep it puts it away \(keptLimit); nothing kept for a rule gone \(keptGone)"))

        // a limit stored by 0.21.0's name ("half") set to the level it means now (.easy) isn't a change: its record stays
        CoolerRules.add(app, name: "Huddle")
        Trust.defaults.set([app: "half"], forKey: CoolerRules.levelsKey)
        RuleDates.recordLimitRuns(ran: [app], held: [app], now: now)
        CoolerRules.setLevel(app, .easy)
        let sameLimit = RuleDates.stored(.cooler)[app]?.ran == [RuleDates.day(now)]
        CoolerRules.setLevel(app, .slow)
        let newLimit = RuleDates.stored(.cooler)[app]?.ran.isEmpty == true
        CoolerRules.remove(app)
        review.append(("rule-dates-old-limit-names", sameLimit && newLimit, "half to easy keeps the days \(sameLimit); to slow clears them \(newLimit)"))

        // the dates are read leniently (an entry missing what another version didn't write keeps the rest), and a list
        // that can't be read at all is kept aside, once, before fresh dates replace it
        Trust.add(job, name: "export.py")
        let partial = #"{"\#(job)":{"added":100,"acted":200}}"#
        Trust.defaults.set(Data(partial.utf8), forKey: RuleDates.storeKey(.trusted))
        let lenient = RuleDates.stored(.trusted)[job].map { $0.acted != nil && $0.ran.isEmpty } == true
        let garbage = Data("not dates".utf8), aside = RuleDates.storeKey(.trusted) + ".unreadable"
        Trust.defaults.set(garbage, forKey: RuleDates.storeKey(.trusted))
        let fresh2 = RuleDates.all(.trusted, now: now)[job]?.added == now
        Trust.defaults.set(Data("other".utf8), forKey: RuleDates.storeKey(.trusted))
        _ = RuleDates.stored(.trusted)
        let keptAside = Trust.defaults.data(forKey: aside) == garbage
        Trust.remove(job)
        review.append(("rule-dates-unreadable", lenient && fresh2 && keptAside,
                       "an entry missing fields read \(lenient); unreadable list dated afresh \(fresh2); first unreadable copy kept \(keptAside)"))

        // This once and back to Every time is the same rule: it keeps its dates (on a child process of the selftest's
        // own, run cooler for real, as Every time needs something running)
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["20"]
        var keptDates = false, onceNote = "not started"
        if Fixture.start(child) {
            let cpid = child.processIdentifier
            usleep(200_000)
            let once = "program:/Users/x/bin/once-check"
            var lc = LiveCard(id: "once", pid: cpid, start: Proc.bsd(cpid)?.start, card: Card(state: .working, headline: "", explanation: "", fixes: []),
                              details: [])
            lc.trustKey = once; lc.trustName = "once-check"
            let ow = Watcher()
            _ = ow.setCooler(lc, on: true)
            ow.addRule(lc)
            RuleDates.save(.cooler, [once: .init(added: ago(90), acted: ago(5))])
            if let item = ow.cooledList.first(where: { $0.rule == once }) {
                _ = ow.setEveryTime(item, false)
                let off = !CoolerRules.contains(once)
                _ = ow.setEveryTime(item, true)
                let e = RuleDates.stored(.cooler)[once]
                keptDates = off && e?.added == ago(90) && e?.acted == ago(5)
                onceNote = "this once took it off the list \(off); added kept \(e?.added == ago(90)); last needed kept \(e?.acted == ago(5))"
            } else { onceNote = "Run it cooler did not take" }
            ow.removeRule(key: once)
            _ = ow.setCooler(lc, on: false)
            Fixture.end(child)
        }
        review.append(("rule-dates-this-once-and-back", keptDates, onceNote))

        // a day is added once, even when a change of time zone has put a later day before it
        CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely)
        RuleDates.recordLimitRuns(ran: [app], held: [], now: now)
        RuleDates.recordLimitRuns(ran: [app], held: [], now: daysAgo(-1))
        RuleDates.recordLimitRuns(ran: [app], held: [], now: now)
        let seenDays = RuleDates.stored(.cooler)[app]?.ran ?? []
        CoolerRules.remove(app)
        review.append(("rule-dates-day-once", seenDays.count == 2, "\(seenDays)"))

        // the watcher dates what a sample saw (a calm trusted card; a limited rule's process running; the day it ran),
        // and its plan for the panel follows each sample and every change at once: a sample, trust taken away, Keep
        // them, a limit lifted, changed, or kept, and a rule removed
        Trust.defaults.removeObject(forKey: RuleTidy.tidiedKey)
        Trust.defaults.set(Array((1..<40).map { RuleDates.day(now, minus: $0) }.reversed()), forKey: RuleDates.watchedKey)
        Trust.add(job, name: "export.py"); ageRule(.trusted, job)
        let v = Watcher()
        v.noteRulesActed([], [], now)
        let sampleSeen = v.tidy.unused.map(\.key) == [job]
        let watchedToday = RuleDates.watchedDays().last == RuleDates.day(now)
        v.keepRules()
        let keepSeen = v.tidy.unused.isEmpty
        var trustedCard = calm; trustedCard.trustKey = job
        v.noteRulesActed([trustedCard], [], now)
        let dated = RuleDates.stored(.trusted)[job]?.acted == now
        let watchedOnce = RuleDates.watchedDays().count == 40          // 39 before, and today once over two samples
        v.untrust(key: job)
        let untrustSeen = v.tidy.all.isEmpty
        CoolerRules.add(app, name: "Huddle"); CoolerRules.setLevel(app, .barely)
        v.noteRulesActed([], [Watcher.Ruled(pid: 1, start: now, key: app)], now)
        let ranDated = RuleDates.stored(.cooler)[app]?.ran == [RuleDates.day(now)]
        recordLimitedDays(v)
        let raisedSeen = v.tidy.limits.count == 1
        v.liftLimit(rule: app, level: .barely)
        let liftSeen = v.tidy.limits.isEmpty
        CoolerRules.setLevel(app, .barely); recordLimitedDays(v)
        _ = v.setLimit(Watcher.CooledItem(key: "x", pid: 0, start: nil, name: "Huddle", reportSubject: "", since: now, before: nil, after: nil,
                                          rule: app, trustKey: app), level: .slow)
        let changeSeen = v.tidy.limits.isEmpty
        CoolerRules.setLevel(app, .barely); recordLimitedDays(v)
        v.keepLimit(rule: app, level: .barely)
        let keepItSeen = v.tidy.limits.isEmpty
        v.removeRule(key: app)
        let removeSeen = v.tidy.all.isEmpty
        let current = [("a sample", sampleSeen), ("Keep them", keepSeen), ("trust taken away", untrustSeen), ("a limit raised", raisedSeen),
                       ("lifted", liftSeen), ("changed", changeSeen), ("kept", keepItSeen), ("a rule removed", removeSeen)]
        review.append(("rule-tidy-watcher-current", dated && ranDated && watchedToday && watchedOnce && current.allSatisfy(\.1),
                       "dated a calm card \(dated); a limited rule running \(ranDated); the day watched \(watchedToday), once \(watchedOnce); "
                       + "stale after: \(current.filter { !$0.1 }.map(\.0))"))
        return review
    }
}
