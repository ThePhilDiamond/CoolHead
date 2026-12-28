import Foundation

/// Checks for how many Every time rules work at once (CoolerRules.working): one in the free build, more with a unit that
/// raises it (EditionUnit.everyTimeRules). The others are kept, switched off: they slow nothing, aren't tidied, and
/// work again when chosen. The stand-in unit here (`RulesUnit`) raises the count for the checks that need several.
extension Fixture {
    static func everyTimeRulesSamples(_ now: Date) -> [(String, Card)] { [] }

    /// A stand-in for a unit that lets more Every time rules work at once.
    final class RulesUnit: EditionUnit {
        let id = "test-rules"
        let count: Int?
        init(_ count: Int?) { self.count = count }
        var everyTimeRules: Int? { count }
    }

    static func everyTimeRulesChecks(_ now: Date) -> [(String, Bool, String)] {
        let units = Units.all
        Units.start([])
        defer { Units.start(units) }
        var review: [(String, Bool, String)] = []
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        defer { Trust.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }
        func clear() { for k in CoolerRules.all.keys { CoolerRules.remove(k) } }
        func keys(_ d: [String: String]) -> String { d.keys.sorted().joined(separator: ",") }
        let a = "script:/Users/x/a.sh", b = "script:/Users/x/b.sh", c = "script:/Users/x/c.sh"

        // the free build: the rule chosen last works, the other is kept, switched off, with its limit; nothing deleted
        do {
            clear()
            let offA = CoolerRules.add(a, name: "a", now: now.addingTimeInterval(-60))
            CoolerRules.setLevel(a, .cooler)
            Trust.defaults.set([a: "slow"], forKey: CoolerRules.levelsKey)
            let offB = CoolerRules.add(b, name: "b", now: now)
            let ok = offA.isEmpty && keys(offB) == a && keys(CoolerRules.working) == b && keys(CoolerRules.switchedOff) == a
                && keys(CoolerRules.all) == "\(a),\(b)" && !CoolerRules.contains(a) && CoolerRules.contains(b)
                && CoolerRules.storedName(a) == "slow" && RuleDates.all(.cooler)[a] != nil
            review.append(("every-time-one-at-once-free", ok,
                           "switched off by b: \(keys(offB)); working \(keys(CoolerRules.working)); kept \(keys(CoolerRules.all)); a's limit \(CoolerRules.storedName(a) ?? "gone")"))

            // chosen again: Every time for a rule already stored, or Use this one, swaps them back
            let again = CoolerRules.add(a, name: "a", now: now.addingTimeInterval(60))
            let w1 = keys(CoolerRules.working)
            let use = CoolerRules.use(b, now: now.addingTimeInterval(120))
            let w2 = keys(CoolerRules.working)
            let none = CoolerRules.use(b, now: now.addingTimeInterval(180))
            review.append(("every-time-chosen-again-swaps", keys(again) == b && w1 == a && keys(use) == a && w2 == b && none.isEmpty,
                           "Every time again: off \(keys(again)), working \(w1); use b: off \(keys(use)), working \(w2); use b again: off \(keys(none))"))
        }

        // several rules when fewer can work (a trial ended): the one that last slowed something works; with none that
        // has, the one chosen or added last
        do {
            clear()
            Units.start([RulesUnit(3)])
            CoolerRules.add(a, name: "a", now: now.addingTimeInterval(-300))
            CoolerRules.add(b, name: "b", now: now.addingTimeInterval(-200))
            CoolerRules.add(c, name: "c", now: now.addingTimeInterval(-100))
            let three = keys(CoolerRules.working)
            Units.start([])
            let unsettled = keys(CoolerRules.working)
            let offAtLaunch = CoolerRules.settleAtLaunch()
            let neverActed = keys(CoolerRules.working)
            CoolerRules.setOff([])
            RuleDates.recordActed(.cooler, [a], now: now)
            CoolerRules.settleAtLaunch()
            let acted = keys(CoolerRules.working)
            Units.start([RulesUnit(2)])
            CoolerRules.settleAtLaunch()
            let two = keys(CoolerRules.working)
            Units.start([RulesUnit(nil)])
            CoolerRules.settleAtLaunch()
            let unitWithout = keys(CoolerRules.working)
            Units.start([RulesUnit(0)])
            CoolerRules.settleAtLaunch()
            let zero = keys(CoolerRules.working)
            Units.start([])
            review.append(("every-time-which-works", three == "\(a),\(b),\(c)" && unsettled == three && keys(offAtLaunch) == "\(a),\(b)" && neverActed == c && acted == a && two == "\(a),\(c)"
                            && unitWithout == a && zero == a,
                           "three at once: \(three); fewer before a launch settles it: \(unsettled); one, none acted: \(neverActed); a acted: \(acted); two: \(two); a unit that leaves it: \(unitWithout); a unit giving 0: \(zero)"))

            // switched off: not offered for tidying, and its dates are kept for when it works again
            let tidy = RuleTidy.rules(now: now).filter { $0.list == .cooler }.map(\.key).sorted().joined(separator: ",")
            review.append(("every-time-switched-off-not-tidied", tidy == a && RuleDates.all(.cooler).count == 3,
                           "offered for tidying: \(tidy); dates kept for \(RuleDates.all(.cooler).count) of 3"))
        }

        // a rule chosen again counts as chosen then, not when it was added: with two at once, the next rule added keeps
        // it working over one added after it but chosen less recently
        do {
            clear()
            Units.start([RulesUnit(2)])
            let d = "script:/Users/x/d.sh"
            CoolerRules.add(a, name: "a", now: now.addingTimeInterval(-300))
            CoolerRules.add(b, name: "b", now: now.addingTimeInterval(-200))
            CoolerRules.add(c, name: "c", now: now.addingTimeInterval(-100))
            let first = keys(CoolerRules.working)
            CoolerRules.use(a, now: now)
            let used = keys(CoolerRules.working)
            let off = CoolerRules.add(d, name: "d", now: now.addingTimeInterval(60))
            let after = keys(CoolerRules.working)
            Units.start([])
            review.append(("every-time-chosen-date-counts", first == "\(b),\(c)" && used == "\(a),\(c)" && after == "\(a),\(d)" && keys(off) == c,
                           "added a, b, c: \(first); a used again: \(used); d added: \(after), switched off \(keys(off))"))
            CoolerRules.remove(d)
        }

        // only choosing changes which work: removing the one that works (the − button, This once, trusting it, the
        // tidy-up) brings none back by itself; one chosen with the clock set back still works
        do {
            clear()
            CoolerRules.add(a, name: "a", now: now.addingTimeInterval(-60))
            CoolerRules.add(b, name: "b", now: now)
            CoolerRules.remove(b)
            let afterRemove = keys(CoolerRules.working), stillOff = keys(CoolerRules.switchedOff)
            CoolerRules.add(c, name: "c", now: now)
            Trust.add(c, name: "c")
            let afterTrust = keys(CoolerRules.working)
            let back = CoolerRules.use(a, now: now.addingTimeInterval(-86_400 * 3))
            let clockBack = keys(CoolerRules.working)
            CoolerRules.add(b, name: "b", now: now)
            let earlier = CoolerRules.add(c, name: "c", now: now.addingTimeInterval(-86_400 * 5))
            let clockBackAdd = keys(CoolerRules.working)
            Trust.remove(c)
            // and none at the next launch either, with as many allowed as before; with more allowed, one comes back
            CoolerRules.remove(c)
            let before = keys(CoolerRules.switchedOff)
            let settled = CoolerRules.settleAtLaunch()
            let afterLaunch = keys(CoolerRules.working)
            Units.start([RulesUnit(2)])
            CoolerRules.settleAtLaunch()
            let moreRoom = keys(CoolerRules.working)
            Units.start([])
            CoolerRules.settleAtLaunch()
            let launchOk = before == "\(a),\(b)" && settled.isEmpty && afterLaunch.isEmpty && moreRoom == "\(a),\(b)"
            review.append(("every-time-removal-brings-none-back-at-launch", launchOk,
                           "off \(before); a launch with one allowed: working [\(afterLaunch)], switched off \(keys(settled)); with two allowed: \(moreRoom)"))
            review.append(("every-time-removal-brings-none-back", afterRemove.isEmpty && stillOff == a && afterTrust.isEmpty && back.isEmpty
                            && clockBack == a && keys(earlier) == b && clockBackAdd == c,
                           "after removing the one that works: working [\(afterRemove)], off \(stillOff); after trusting the next: [\(afterTrust)]; "
                           + "use a with the clock back: \(clockBack); a rule added with the clock back: \(clockBackAdd), switched off \(keys(earlier))"))
        }

        // the notice: what happened, and how to switch back
        do {
            let one = CoolerRules.switchedOffNotice(chose: "Zoom", off: ["Dropbox"])
            let two = CoolerRules.switchedOffNotice(chose: "Zoom", off: ["Mail", "Dropbox"])
            Units.start([RulesUnit(2)])
            let unit = CoolerRules.switchedOffNotice(chose: "Zoom", off: ["Dropbox"])
            Units.start([])
            let expect = "Zoom runs cooler every time now, so Dropbox no longer does: Cool Head runs one Every time rule at a time. "
                + "Its rule is kept in Always cooler, switched off, where you can use it again."
            review.append(("every-time-switched-off-words", one == expect && two.contains("so Dropbox and Mail no longer do")
                            && two.contains("Their rules are kept") && unit.contains("Cool Head runs 2 Every time rules at a time."),
                           "one: \(one) | two: \(two) | with a unit: \(unit)"))
        }

        // through the watcher: Every time for a second program in the free build puts the first back to full speed,
        // keeps its rule, says so; Use this one swaps back, the second back to full speed
        do {
            clear()
            func sleeper() -> Process? {
                let s = Process(); s.executableURL = URL(fileURLWithPath: "/bin/sleep"); s.arguments = ["30"]
                guard Fixture.start(s) else { return nil }
                usleep(200_000)
                return s
            }
            func card(_ p: Process, trust: String, name: String) -> LiveCard {
                let pid = p.processIdentifier
                var l = LiveCard(id: "rules\(pid)", pid: pid, start: Proc.bsd(pid)?.start,
                                 card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
                l.displaySubject = name; l.trustKey = trust; l.trustName = name
                return l
            }
            func slow(_ p: Process) -> Bool { (Proc.schedulingPriority(p.processIdentifier) ?? 99) <= 4 }
            if let pa = sleeper(), let pb = sleeper() {
                let w = Watcher.blank()
                let ca = card(pa, trust: a, name: "first-rule"), cb = card(pb, trust: b, name: "second-rule")
                _ = w.setCooler(ca, on: true); w.addRule(ca)
                let firstSlow = slow(pa)
                _ = w.setCooler(cb, on: true); w.addRule(cb)
                let back = !slow(pa) && slow(pb) && CoolerRules.all[a] != nil && !w.cooled.values.contains { $0.rule == a }
                let said = w.notices.last ?? ""
                w.useRule(key: a)
                let swapped = !slow(pb) && keys(CoolerRules.working) == a
                review.append(("every-time-switched-off-through-watcher", firstSlow && back && said.hasPrefix("second-rule runs cooler every time now, so first-rule")
                                && swapped,
                               "first slowed \(firstSlow); after the second: first back to full speed and kept \(back), said \(said); use first: second back \(swapped)"))
                pa.terminate(); pb.terminate()
            } else {
                review.append(("every-time-switched-off-through-watcher", false, "could not start the sleepers"))
            }
            clear()

            // This once and back to Every time, after another rule was chosen meanwhile: the rule comes back with its
            // old dates, but it was just chosen, so it works and the other is switched off
            if let pa = sleeper(), let pb = sleeper() {
                let w = Watcher.blank()
                let ca = card(pa, trust: a, name: "once-rule"), cb = card(pb, trust: b, name: "other-rule")
                _ = w.setCooler(ca, on: true); w.addRule(ca)
                let line = w.cooledList.first { $0.rule == a }
                _ = line.map { w.setEveryTime($0, false) }
                usleep(10_000)
                _ = w.setCooler(cb, on: true); w.addRule(cb)
                _ = line.map { w.setEveryTime($0, true) }
                // and it counts as chosen now, so it outranks the other at the next launch or choice
                let dates = RuleDates.all(.cooler)
                let chosenNow = (dates[a]?.lastUsed ?? .distantPast) > (dates[b]?.lastUsed ?? .distantFuture)
                let ok = line != nil && keys(CoolerRules.working) == a && keys(CoolerRules.switchedOff) == b && !slow(pb) && chosenNow
                review.append(("every-time-again-after-this-once", ok,
                               "working \(keys(CoolerRules.working)); switched off \(keys(CoolerRules.switchedOff)); other back to full speed \(!slow(pb)); counts as chosen now \(chosenNow)"))
                pa.terminate(); pb.terminate()
            } else {
                review.append(("every-time-again-after-this-once", false, "could not start the sleepers"))
            }
            clear()

            // two rules slowing while two could work, then a crash and a launch where one can (a trial ended): the
            // one used longest ago is back to full speed at launch, its rule kept; the other comes back as its line
            Units.start([RulesUnit(2)])
            if let pa = sleeper(), let pb = sleeper() {
                let w = Watcher()
                let ca = card(pa, trust: a, name: "older-rule"), cb = card(pb, trust: b, name: "newer-rule")
                _ = w.setCooler(ca, on: true); w.addRule(ca)
                usleep(10_000)
                _ = w.setCooler(cb, on: true); w.addRule(cb)
                let both = slow(pa) && slow(pb)
                w.limiter.removeAll()
                Units.start([])
                let next = Watcher()
                next.restoreAtLaunch(CarriedLimits.take())
                let after = !slow(pa) && slow(pb) && CoolerRules.all[a] != nil && next.cooled.values.contains { $0.rule == b }
                    && !next.cooled.values.contains { $0.rule == a }
                    && next.notices.contains { $0.hasPrefix("older-rule no longer runs cooler every time: Cool Head runs one Every time rule at a time, the one you used last.") }
                review.append(("every-time-fewer-at-launch", both && after,
                               "both slowed with two at once \(both); at a launch with one: older back to full speed, kept, said so, newer still its line \(after): \(next.notices)"))
                pa.terminate(); pb.terminate()
            } else {
                review.append(("every-time-fewer-at-launch", false, "could not start the sleepers"))
            }
            Units.start([])
            clear()
        }
        return review
    }
}
