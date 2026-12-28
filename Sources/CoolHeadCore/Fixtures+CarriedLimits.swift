import Foundation

/// Checks for what Cool Head carries across its own restart (CarriedLimits): each saved at a quit to open again, as
/// Watcher.beforeQuit does after an update sets `quittingToReopen`, every limit lifted, as quitting does, and put back by
/// a new Watcher, as the next launch does, on child processes of the selftest's own; and nothing carried at a plain
/// Quit. Stored in a throwaway set, never the app's own settings.
extension Fixture {
    static func carriedLimitsSamples(_ now: Date) -> [(String, Card)] { [] }

    static func carriedLimitsChecks(_ now: Date) -> [(String, Bool, String)] {
        // the stand-in unit's stops and limiter (Fixture.LimitUnit), which keeps its groups and stops nothing
        let units = Units.all
        Units.start([LimitUnit()])
        defer { Units.start(units) }
        var review: [(String, Bool, String)] = []
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        defer { Trust.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }

        func sleeper() -> Process? {
            let s = Process(); s.executableURL = URL(fileURLWithPath: "/bin/sleep"); s.arguments = ["30"]
            guard Fixture.start(s) else { return nil }
            usleep(200_000)
            return s
        }
        func card(_ p: Process, trust: String? = nil, name: String = "carried-check") -> LiveCard {
            let pid = p.processIdentifier
            var c = LiveCard(id: "carried\(pid)", pid: pid, start: Proc.bsd(pid)?.start,
                             card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            c.displaySubject = name; c.trustKey = trust; c.trustName = name
            return c
        }
        /// Quitting to open again, as an update does: saved, as applicationWillTerminate does.
        func quitToReopen(_ w: Watcher) { w.quittingToReopen = true; w.beforeQuit() }
        /// Then every limit lifted, as applicationWillTerminate does; then a new launch's Watcher.
        func restart(_ w: Watcher, front: String? = nil, protects: ((pid_t) -> Protected.Reason?)? = nil) -> Watcher {
            quitToReopen(w)
            w.limiter.removeAll()
            let next = Watcher()
            if let protects { next.protects = protects }
            if let front { next.frontChanged(front) }
            next.restoreCarried(CarriedLimits.take())
            return next
        }
        func ruled(_ p: Process, _ key: String) -> [Watcher.Ruled] {
            Proc.bsd(p.processIdentifier).map { [Watcher.Ruled(pid: p.processIdentifier, start: $0.start, key: key)] } ?? []
        }

        // 1. a limit set once from a card comes back on the same process, at its level, with its line as it was; the
        // saved copy is read once
        if let a = sleeper() {
            let w = Watcher()
            let lc = card(a)
            let key = Watcher.key(lc)
            _ = w.limit(lc, level: .slow)
            let before = w.cooled[key]
            let next = restart(w)
            let back = next.cooled[key]
            let line = back.map { $0.capLevel == .slow && $0.rule == nil && $0.name == before?.name && $0.since == before?.since
                && $0.before == before?.before && $0.after == before?.after } ?? false
            let held = next.limiter.snapshot[key].map { $0.level == .slow && $0.pids.contains(a.processIdentifier) } ?? false
            let readOnce = CarriedLimits.take().isEmpty && Trust.defaults.object(forKey: CarriedLimits.defaultsKey) == nil
            // a line that only runs cooler comes back without a limit
            _ = next.limit(lc, level: .cooler)
            let third = restart(next)
            let coolerOnly = third.cooled[key].map { $0.capLevel == nil } ?? false && third.limiter.snapshot[key] == nil
            third.limiter.removeAll()
            _ = third.setCooler(lc, on: false)
            // a limit whose level this version doesn't know (a later version's, say) comes back as running cooler, no limit
            var odd = CarriedLimits()
            odd.items = [.init(key: key, pid: a.processIdentifier, start: lc.start?.timeIntervalSince1970 ?? 0, name: "x", reportSubject: "x",
                               since: now, before: nil, after: nil, trustKey: nil, level: "turbo")]
            let fourth = Watcher()
            fourth.restoreCarried(odd)
            let unknown = fourth.cooled[key].map { $0.capLevel == nil } ?? false && fourth.limiter.isEmpty
            _ = fourth.setCooler(lc, on: false)
            review.append(("carried-limit-same-process", before != nil && line && held && readOnce && coolerOnly && unknown,
                           "set \(before != nil); line back at its level \(line); held to it \(held); read once \(readOnce); Run it cooler alone back with no limit \(coolerOnly); "
                           + "a level it does not know back as running cooler \(unknown)"))
            Fixture.end(a)
        } else { review.append(("carried-limit-same-process", false, "could not start a child process")) }

        // 2. not on another process: the same number with another start time (a number macOS gave to another program),
        // one that quit while Cool Head was off, an id with no start time, and a line whose start time wasn't known
        if let a = sleeper(), let gone = sleeper() {
            let pid = a.processIdentifier, start = Proc.bsd(pid)?.start.timeIntervalSince1970 ?? 0
            let gonePid = gone.processIdentifier, goneStart = Proc.bsd(gonePid)?.start.timeIntervalSince1970 ?? 0
            Fixture.end(gone)
            var c = CarriedLimits()
            func item(_ p: Int32, _ s: Double) -> CarriedLimits.Item {
                .init(key: "\(p)-\(s)", pid: p, start: s, name: "x", reportSubject: "x", since: now, before: nil, after: nil, trustKey: nil, level: "slow")
            }
            c.items = [item(pid, start - 100), item(gonePid, goneStart)]
            // and a rule's line on the same number with another start time, for a rule that still applies
            let otherRule = "program:/Users/x/bin/carried-other"
            CoolerRules.add(otherRule, name: "x")
            c.ruled = [.init(key: "\(pid)-\(start - 100)", pid: pid, start: start - 100, rule: otherRule, name: "x", since: now)]
            let w = Watcher()
            w.restoreCarried(c)
            let none = w.cooled.isEmpty && w.limiter.isEmpty && (Proc.schedulingPriority(pid) ?? 0) > 4
            CoolerRules.remove(otherRule)
            // an id matches only as the samples after the restart would match it: exactly
            let ids = !CarriedLimits.running("\(pid)-0") && !CarriedLimits.running("\(pid)-\(start - 100)") && CarriedLimits.running("\(pid)-\(start)")
                && !CarriedLimits.running("\(pid)-\(start + 0.5)")
            // a line with no start time (a card that had none) isn't saved at all
            var nostart = card(a); nostart.start = nil
            let v = Watcher()
            _ = v.limit(nostart, level: .slow)
            let slowedFirst = (Proc.schedulingPriority(pid) ?? 99) <= 4
            // and set back to full speed at quit, since nothing would undo it after
            quitToReopen(v)
            let unsaved = v.cooled.count == 1 && v.limitsToCarry().items.isEmpty && slowedFirst && (Proc.schedulingPriority(pid) ?? 0) > 4
            v.limiter.removeAll(); _ = v.setCooler(nostart, on: false)
            // and one that became a rule's line (Every time) still has no start time, so it too is at full speed after
            let noStartRule = "program:/Users/x/bin/carried-nostart"
            var nostartKept = card(a, trust: noStartRule); nostartKept.start = nil
            let u = Watcher()
            _ = u.limit(nostartKept, level: .slow); u.addRule(nostartKept)
            let ruleLineFirst = u.cooled.values.contains { $0.pid == pid && $0.rule == noStartRule && $0.start == nil } && (Proc.schedulingPriority(pid) ?? 99) <= 4
            quitToReopen(u)
            let ruleLineFreed = ruleLineFirst && u.limitsToCarry().ruled.isEmpty && (Proc.schedulingPriority(pid) ?? 0) > 4
            u.limiter.removeAll(); CoolerRules.remove(noStartRule)
            review.append(("carried-limit-other-process-not", none && ids && unsaved && ruleLineFreed,
                           "same number, other start, or quit: none put back \(none); ids read by number and start \(ids); a line with no start time not saved, and at full speed after the quit \(unsaved), a rule's too \(ruleLineFreed)"))
            Fixture.end(a)
        } else { review.append(("carried-limit-other-process-not", false, "could not start child processes")) }

        // 3. one on the protected list now isn't slowed again; the app in front comes back free, as the next sample leaves it
        if let a = sleeper() {
            let app = "/Applications/Carried Check.app"
            let w = Watcher()
            let lc = card(a, trust: Trust.key(appPath: app))
            let key = Watcher.key(lc)
            _ = w.limit(lc, level: .slow)
            let pid = a.processIdentifier
            let refused = restart(w, protects: { $0 == pid ? .macOS : Protected.reason(pid: $0) })
            // and set back to full speed: it kept background priority (4) through the quit, with no line left to undo it
            let notBack = refused.cooled[key] == nil && refused.limiter.snapshot[key] == nil && (Proc.schedulingPriority(pid) ?? 0) > 4
                && refused.activity.contains { $0.text == "Put back from before the restart: 0 of 1 set from cards, 0 of 0 This once, 0 of 0 sped up for now, "
                    + "0 of 0 slowed by rules; 0 had quit; 1 that could not be slowed again (on the list Cool Head leaves alone, or refused by macOS), set back to full speed" }
            // the refused restart put nothing back, so set it again for the next one, with nothing protected
            refused.protects = { Protected.reason(pid: $0) }
            _ = refused.limit(lc, level: .slow)
            let front = restart(refused, front: app)
            let free = front.limiter.snapshot[key].map { $0.held && $0.level == .slow } ?? false
            review.append(("carried-limit-protected-and-front", notBack && free,
                           "protected now: not put back, and at full speed \(notBack); in front: back at its limit and running freely \(free)"))
            front.limiter.removeAll(); _ = front.setCooler(lc, on: false)
            Fixture.end(a)
        } else { review.append(("carried-limit-protected-and-front", false, "could not start a child process")) }

        // 4. a rule switched to This once comes back at its level, still not kept, and still ends when its processes
        // quit: what starts after is not slowed. One whose processes quit while Cool Head was off doesn't come back, so
        // the first sample can't slow a new copy before the rule is seen to have ended.
        let rule = "program:/Users/x/bin/carried-check"
        if let a = sleeper(), let b = sleeper() {
            let w = Watcher()
            let lc = card(a, trust: rule)
            _ = w.limit(lc, level: .slow)
            w.addRule(lc)
            let item = w.cooledList.first { $0.rule == rule }
            _ = item.map { w.setEveryTime($0, false) }
            let once = !CoolerRules.contains(rule) && w.limitsToCarry().once.map(\.rule) == [rule]
            let savedDates = w.limitsToCarry().once.first?.dates
            let next = restart(w)
            next.applyRules(ruled(a, rule), now); next.applyLimits(ruled(a, rule), now)
            let back = next.limitsToCarry().once.first.map { $0.rule == rule && $0.level == "slow" && savedDates != nil && $0.dates == savedDates } ?? false
            let slowed = next.cooled.values.contains { $0.pid == a.processIdentifier && $0.rule == rule && $0.capLevel == .slow }
                && next.limiter.snapshot["rule:" + rule]?.level == .slow
            let notKept = !CoolerRules.contains(rule)
            Fixture.end(a)
            next.applyRules([], now); next.applyLimits([], now)
            let ended = next.limitsToCarry().once.isEmpty && next.limiter.isEmpty
            next.applyRules(ruled(b, rule), now)
            let newNotSlowed = !next.cooled.values.contains { $0.pid == b.processIdentifier }
            // its processes quit while Cool Head was off
            let later = Watcher()
            if let c = sleeper() {
                let lc2 = card(c, trust: rule)
                _ = later.limit(lc2, level: .slow); later.addRule(lc2)
                _ = later.cooledList.first { $0.rule == rule }.map { later.setEveryTime($0, false) }
                quitToReopen(later); later.limiter.removeAll()
                Fixture.end(c)
            }
            let off = Watcher()
            off.restoreCarried(CarriedLimits.take())
            // not back even before the first sample, which would end it anyway
            let notBack = off.limitsToCarry().once.isEmpty
            off.applyRules(ruled(b, rule), now)
            let quitWhileOff = notBack && !off.cooled.values.contains { $0.pid == b.processIdentifier }
            review.append(("carried-this-once-ends-when-it-quits", once && back && slowed && notKept && ended && newNotSlowed && quitWhileOff,
                           "switched to This once \(once); back at its level \(back); slowing it \(slowed); still not every time \(notKept); "
                           + "ended when it quit \(ended); the next one not slowed \(newNotSlowed); quit while Cool Head was off: not back \(quitWhileOff)"))
            for v in [w, next, later, off] { v.limiter.removeAll() }
            _ = setpriority(4, id_t(b.processIdentifier), 0)
            Fixture.end(b)
        } else { review.append(("carried-this-once-ends-when-it-quits", false, "could not start child processes")) }

        // 5. a rule at full speed for now stays so after the restart, until it quits; the rule then slows what starts next
        let fastRule = "program:/Users/x/bin/carried-fast"
        if let a = sleeper(), let b = sleeper() {
            let w = Watcher()
            let lc = card(a, trust: fastRule)
            _ = w.setCooler(lc, on: true)
            w.addRule(lc)
            _ = w.cooledList.first { $0.rule == fastRule }.map { w.speedUpForNow($0) }
            let savedAt = w.limitsToCarry().spedUp.first?.at
            usleep(10_000)
            let next = restart(w)
            next.applyRules(ruled(a, fastRule), now)
            let stillFast = !next.cooled.values.contains { $0.pid == a.processIdentifier } && next.limitsToCarry().spedUp.map(\.rule) == [fastRule]
                && savedAt != nil && next.limitsToCarry().spedUp.first?.at == savedAt
            Fixture.end(a)
            next.applyRules(ruled(b, fastRule), now)
            let nextSlowed = next.cooled.values.contains { $0.pid == b.processIdentifier && $0.rule == fastRule } && next.limitsToCarry().spedUp.isEmpty
            // sped up for now, then it quit while Cool Head was off: not back even before the first sample (b ends first,
            // as Speed up for now also keeps every line the rule has, and b's would otherwise still be running)
            Fixture.end(b)
            var quitWhileOff = false
            if let c = sleeper() {
                next.applyRules(ruled(c, fastRule), now)
                _ = next.cooledList.first { $0.pid == c.processIdentifier }.map { next.speedUpForNow($0) }
                let spedNow = next.limitsToCarry().spedUp.map(\.rule) == [fastRule]
                quitToReopen(next); next.limiter.removeAll()
                Fixture.end(c)
                let off = Watcher()
                off.restoreCarried(CarriedLimits.take())
                quitWhileOff = spedNow && off.limitsToCarry().spedUp.isEmpty
            }
            review.append(("carried-sped-up-for-now", stillFast && nextSlowed && quitWhileOff,
                           "still at full speed after the restart \(stillFast); once it quit, the next one slowed by the rule \(nextSlowed); "
                           + "quit while Cool Head was off: not back \(quitWhileOff)"))
            next.removeRule(key: fastRule)
            Fixture.end(b)
        } else { review.append(("carried-sped-up-for-now", false, "could not start child processes")) }

        // 6. the store: nothing to carry leaves nothing saved; what can't be read is dropped
        quitToReopen(Watcher())
        let emptyNotSaved = Trust.defaults.object(forKey: CarriedLimits.defaultsKey) == nil
        Trust.defaults.set(Data("not carried".utf8), forKey: CarriedLimits.defaultsKey)
        let unreadable = CarriedLimits.take().isEmpty && Trust.defaults.object(forKey: CarriedLimits.defaultsKey) == nil
        // today's format, written out by hand, as the next update will read it: a change that stops it reading fails here.
        // Dates are seconds since 1 January 2001, JSONEncoder's own; a field left out (before, after, dates) is optional.
        let today = #"""
        {"items":[{"key":"123-1764700000.5","pid":123,"start":1764700000.5,"name":"Huddle","reportSubject":"Huddle","since":786400000,"trustKey":"app:com.example.huddle","level":"slow"}],
         "once":[{"rule":"program:/Users/x/bin/once","name":"once","level":"easy","running":["456-1764700001.25"]}],
         "spedUp":[{"rule":"program:/Users/x/bin/fast","running":["789-1764700002"],"at":786400100}],
         "ruled":[{"key":"321-1764700003.75","pid":321,"start":1764700003.75,"rule":"app:com.example.slow","name":"Slow","since":786400200}]}
        """#
        Trust.defaults.set(Data(today.utf8), forKey: CarriedLimits.defaultsKey)
        let read = CarriedLimits.take()
        let format = read.items.first.map { $0.pid == 123 && $0.start == 1764700000.5 && $0.level == "slow" && $0.since == Date(timeIntervalSinceReferenceDate: 786400000)
                                                && $0.before == nil && $0.trustKey == "app:com.example.huddle" } == true
            && read.once.first.map { $0.level == "easy" && $0.running == ["456-1764700001.25"] && $0.dates == nil } == true
            && read.spedUp.first.map { $0.at == Date(timeIntervalSinceReferenceDate: 786400100) } == true
            && read.ruled.first.map { $0.pid == 321 && $0.start == 1764700003.75 && $0.rule == "app:com.example.slow"
                                       && $0.since == Date(timeIntervalSinceReferenceDate: 786400200) } == true
        // a copy missing whole lists reads as having none of them, rather than being dropped
        Trust.defaults.set(Data(#"{"items":[{"key":"1-2.5","pid":1,"start":2.5,"name":"a","reportSubject":"a","since":0}]}"#.utf8), forKey: CarriedLimits.defaultsKey)
        let partial = CarriedLimits.take()
        let missingLists = partial.items.count == 1 && partial.once.isEmpty && partial.spedUp.isEmpty && partial.unread == 0
        // an entry that can't be read is left out and counted, and the rest still read
        Trust.defaults.set(Data(#"{"items":[{"pid":"x"},{"key":"1-2.5","pid":1,"start":2.5,"name":"a","reportSubject":"a","since":0}],"once":[{"rule":1}]}"#.utf8),
                           forKey: CarriedLimits.defaultsKey)
        let mixed = CarriedLimits.take()
        let oneBad = mixed.items.count == 1 && mixed.once.isEmpty && mixed.unread == 2
        // what couldn't be read is said at the top of the panel, as what it held may still be slowed
        Trust.defaults.set(Data("not carried".utf8), forKey: CarriedLimits.defaultsKey)
        let told = Watcher()
        told.restoreCarried(CarriedLimits.take())
        let said = told.notices.count == 1 && Watcher().notices.isEmpty

        // 8. what a rule slowed comes back as the rule's line while the rule applies, including a process a This once rule
        // slowed after it was switched; a change made before the first sample lands sees the processes that came back
        // (a limit set on a rule sped up for now ends neither the This once rule nor its lines); and when the This once
        // rule has ended while Cool Head was off (its first process quit), what it slowed is set back to full speed and said
        let laterRule = "program:/Users/x/bin/carried-later", fastToo = "program:/Users/x/bin/carried-fast-too"
        if let a = sleeper(), let c = sleeper() {
            let w = Watcher()
            let la = card(a, trust: laterRule)
            _ = w.limit(la, level: .slow); w.addRule(la)
            _ = w.cooledList.first { $0.rule == laterRule }.map { w.setEveryTime($0, false) }
            let lc = card(c, trust: fastToo)
            _ = w.setCooler(lc, on: true); w.addRule(lc)
            _ = w.cooledList.first { $0.rule == fastToo }.map { w.speedUpForNow($0) }
            var linesBack = false, keptBeforeSample = false, endedFreed = false, said = false
            if let b = sleeper() {
                w.applyRules(ruled(a, laterRule) + ruled(b, laterRule) + ruled(c, fastToo), now)
                let bLine = w.cooled.values.first { $0.pid == b.processIdentifier && $0.rule == laterRule }
                usleep(10_000)
                let next = restart(w)
                // back as it was (since), at the rule's level, and in the samples' last list: b by its line (it isn't one of
                // the processes This once was switched with), c by Speed up for now
                let bBack = next.cooled.values.first { $0.pid == b.processIdentifier && $0.rule == laterRule }
                let seeded = Set(next.lastRuled.map(\.id))
                linesBack = bLine != nil && bBack?.since == bLine?.since && bBack?.capLevel == .slow
                    && next.cooled.values.contains { $0.pid == a.processIdentifier && $0.rule == laterRule }
                    && bBack.map { seeded.contains($0.key) } == true && ruled(c, fastToo).allSatisfy { seeded.contains($0.id) }
                // before any sample: a limit set on the rule sped up for now
                _ = next.spedUpItems.first { $0.rule == fastToo }.map { next.setLimit($0, level: .easy) }
                keptBeforeSample = next.limitsToCarry().once.map(\.rule) == [laterRule]
                    && next.cooled.values.contains { $0.pid == b.processIdentifier && $0.rule == laterRule }
                // quit to open again, and the first process quits while Cool Head is off
                quitToReopen(next); next.limiter.removeAll()
                Fixture.end(a)
                let third = Watcher()
                third.restoreCarried(CarriedLimits.take())
                endedFreed = third.limitsToCarry().once.isEmpty && !third.cooled.values.contains { $0.pid == b.processIdentifier }
                    && (Proc.schedulingPriority(b.processIdentifier) ?? 0) > 4
                    // c is back under its stored rule at the level that rule has now (Easy, set after it came back)
                    && third.cooled.values.first { $0.pid == c.processIdentifier }?.capLevel == .easy
                // a's This once and its line had quit; b's rule had ended; c is back under its rule, now every time at Easy
                said = third.activity.contains { $0.text == "Put back from before the restart: 0 of 0 set from cards, 0 of 1 This once, 0 of 0 sped up for now, "
                    + "1 of 3 slowed by rules; 2 had quit; 1 slowed by a rule that has ended, set back to full speed" }
                for v in [w, next, third] { v.limiter.removeAll() }
                Fixture.end(b)
            }
            review.append(("carried-rule-lines", linesBack && keptBeforeSample && endedFreed && said,
                           "a rule's lines back, the later copy too \(linesBack); a limit set before the first sample keeps This once and its lines \(keptBeforeSample); "
                           + "This once ended while off: the later copy at full speed, no line \(endedFreed); said \(said)"))
            CoolerRules.remove(fastToo)
            _ = setpriority(4, id_t(c.processIdentifier), 0)
            Fixture.end(a); Fixture.end(c)
        } else { review.append(("carried-rule-lines", false, "could not start child processes")) }

        // 9. a rule's line for the app in front is set back to full speed at launch, as the next sample would, and its
        // process is still in the samples' last list (by This once); a copy holding only a rule's line is saved, and that
        // line, on the protected list now, is set back to full speed and said
        let frontApp = "/Applications/Carried Rule Check.app", frontRule = Trust.key(appPath: "/Applications/Carried Rule Check.app")
        let keptOnly = "program:/Users/x/bin/carried-kept-only"
        if let d = sleeper(), let e = sleeper() {
            let w = Watcher()
            let ld = card(d, trust: frontRule)
            _ = w.limit(ld, level: .slow); w.addRule(ld)
            _ = w.cooledList.first { $0.rule == frontRule }.map { w.setEveryTime($0, false) }
            let dSlowed = (Proc.schedulingPriority(d.processIdentifier) ?? 99) <= 4 && w.cooled.values.contains { $0.pid == d.processIdentifier }
            let next = restart(w, front: frontApp)
            let frontFree = dSlowed && !next.cooled.values.contains { $0.pid == d.processIdentifier } && (Proc.schedulingPriority(d.processIdentifier) ?? 0) > 4
                && ruled(d, frontRule).allSatisfy { r in next.lastRuled.contains { $0.id == r.id } } && !ruled(d, frontRule).isEmpty
                && next.activity.contains { $0.text.contains("; 1 slowed by a rule for the app in front, set back to full speed") }
            next.limiter.removeAll()
            let v = Watcher()
            let le = card(e, trust: keptOnly)
            _ = v.setCooler(le, on: true); v.addRule(le)
            let onlyRuled = v.limitsToCarry().items.isEmpty && v.limitsToCarry().once.isEmpty && v.limitsToCarry().ruled.count == 1
            let ePid = e.processIdentifier
            let refused = restart(v, protects: { $0 == ePid ? .macOS : Protected.reason(pid: $0) })
            let protectedFree = onlyRuled && !refused.cooled.values.contains { $0.pid == ePid } && (Proc.schedulingPriority(ePid) ?? 0) > 4
                && refused.activity.contains { $0.text.contains("0 of 1 slowed by rules; 0 had quit; 1 that could not be slowed again") }
            review.append(("carried-rule-lines-edges", frontFree && protectedFree,
                           "the app in front: at full speed, no line, still in the samples' list, and said \(frontFree); "
                           + "a copy with only a rule's line, protected now: at full speed, no line, and said \(protectedFree)"))
            refused.limiter.removeAll()
            CoolerRules.remove(keptOnly)
            Fixture.end(d); Fixture.end(e)
        } else { review.append(("carried-rule-lines-edges", false, "could not start child processes")) }

        // 7. a plain Quit carries nothing, and removes what an earlier quit saved: a line set from a card and a process a
        // This once rule slowed are set back to full speed, as nothing would undo them after; a stored rule's line keeps
        // its background priority, as the rule slows it again at the next launch
        let onceRule = "program:/Users/x/bin/carried-plain-once", keptRule = "program:/Users/x/bin/carried-plain-kept"
        if let a = sleeper(), let b = sleeper(), let c = sleeper() {
            var earlier = CarriedLimits()
            earlier.items = [.init(key: "1-2.5", pid: 1, start: 2.5, name: "a", reportSubject: "a", since: now, before: nil, after: nil, trustKey: nil, level: nil)]
            CarriedLimits.save(earlier)
            let w = Watcher()
            let la = card(a)
            _ = w.limit(la, level: .slow)
            let lb = card(b, trust: onceRule)
            _ = w.limit(lb, level: .slow); w.addRule(lb)
            _ = w.cooledList.first { $0.rule == onceRule }.map { w.setEveryTime($0, false) }
            let lc = card(c, trust: keptRule)
            _ = w.setCooler(lc, on: true); w.addRule(lc)
            func isSlowed(_ p: Process) -> Bool { (Proc.schedulingPriority(p.processIdentifier) ?? 99) <= 4 }
            let slowedFirst = isSlowed(a) && isSlowed(b) && isSlowed(c) && w.limitsToCarry().once.map(\.rule) == [onceRule]
            // and a card line whose process has quit, which can't be set back: the log counts what was
            if let f = sleeper() { _ = w.limit(card(f), level: .slow); _ = Fixture.end(f) }
            w.beforeQuit()
            w.limiter.removeAll()
            let nothingSaved = Trust.defaults.object(forKey: CarriedLimits.defaultsKey) == nil
            let fullSpeed = !isSlowed(a) && !isSlowed(b)
                && w.activity.contains { $0.text == "Quit, not to open again, so nothing is carried: 2 of 3 set back to full speed (2 set from cards, 1 slowed by This once)" }
            let keptSlowed = isSlowed(c)
            let next = Watcher()
            next.restoreCarried(CarriedLimits.take())
            let nothingBack = next.cooled.isEmpty && next.limitsToCarry().isEmpty && next.limiter.isEmpty
            review.append(("carried-plain-quit-not", slowedFirst && nothingSaved && fullSpeed && keptSlowed && nothingBack,
                           "all three slowed first \(slowedFirst); nothing saved, an earlier copy removed \(nothingSaved); "
                           + "set from a card and This once at full speed \(fullSpeed); a stored rule's line still slowed \(keptSlowed); nothing back at launch \(nothingBack)"))
            CoolerRules.remove(keptRule)
            _ = setpriority(4, id_t(c.processIdentifier), 0)
            for p in [a, b, c] { Fixture.end(p) }
        } else { review.append(("carried-plain-quit-not", false, "could not start child processes")) }

        review.append(("carried-store", emptyNotSaved && unreadable && format && missingLists && oneBad && said,
                       "nothing to carry, nothing saved \(emptyNotSaved); unreadable dropped \(unreadable); today's format read \(format); a copy missing lists read \(missingLists); "
                       + "a bad entry left out, the rest read \(oneBad) (\(mixed.unread) unread); unreadable said in the panel \(said)"))
        return review
    }
}
