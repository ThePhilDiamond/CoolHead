import Foundation

/// Checks for what a crash or a force quit leaves at background priority (SlowedRecord): a Watcher slows child
/// processes of the selftest's own and then ends without `beforeQuit`, as a crash does (its limits lifted, as
/// CPULimitRecord.recover does at the next launch), and a new Watcher launches as the app does (`restoreAtLaunch`). Stored in
/// a throwaway set, never the app's own settings.
extension Fixture {
    static func slowedRecordSamples(_ now: Date) -> [(String, Card)] { [] }

    static func slowedRecordChecks(_ now: Date) -> [(String, Bool, String)] {
        // the stand-in unit's stops and limiter (Fixture.LimitUnit), which keeps its groups and stops nothing
        let units = Units.all
        // and several Every time rules at once (Fixture.RulesUnit), for the checks with more than one
        Units.start([LimitUnit(), RulesUnit(10)])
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
        func card(_ p: Process, trust: String? = nil, name: String = "slowed-check") -> LiveCard {
            let pid = p.processIdentifier
            var c = LiveCard(id: "slowed\(pid)", pid: pid, start: Proc.bsd(pid)?.start,
                             card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            c.displaySubject = name; c.trustKey = trust; c.trustName = name
            return c
        }
        func startTime(_ p: Process) -> Double { Proc.bsd(p.processIdentifier)?.start.timeIntervalSince1970 ?? 0 }
        func isSlowed(_ p: Process) -> Bool { (Proc.schedulingPriority(p.processIdentifier) ?? 99) <= 4 }
        func isFullSpeed(_ p: Process) -> Bool { (Proc.schedulingPriority(p.processIdentifier) ?? 0) > 4 }
        func background(_ p: Process, _ on: Bool) { _ = setpriority(4, id_t(p.processIdentifier), on ? 0x1000 : 0) }
        /// A crash or a force quit: no `beforeQuit`; what the limiter stopped is continued, as CPULimitRecord.recover does at
        /// the next launch. Then a new launch's Watcher, as `start` sets it up.
        func crashAndLaunch(_ w: Watcher, front: String? = nil, protects: ((pid_t) -> Protected.Reason?)? = nil) -> Watcher {
            w.limiter.removeAll()
            return launch(front: front, protects: protects)
        }
        func launch(front: String? = nil, protects: ((pid_t) -> Protected.Reason?)? = nil) -> Watcher {
            let next = Watcher()
            if let protects { next.protects = protects }
            if let front { next.frontChanged(front) }
            next.restoreAtLaunch(CarriedLimits.take())
            return next
        }
        func ruled(_ p: Process, _ key: String) -> [Watcher.Ruled] {
            Proc.bsd(p.processIdentifier).map { [Watcher.Ruled(pid: p.processIdentifier, start: $0.start, key: key)] } ?? []
        }
        func recordedIDs() -> Set<String> { Set(SlowedRecord.load().entries.map { "\($0.pid)-\($0.from.rawValue)" }) }
        func slowedNotice(_ w: Watcher) -> String? { w.activity.first { $0.text.hasPrefix("At background priority when Cool Head last ended") }?.text }
        let saying = "At background priority when Cool Head last ended: "

        // 1. after a crash: a line set from a card (with a limit) and a process a This once rule slowed are set back to
        // full speed; a stored rule's comes back as its line at launch, so the record keeps it and a second crash before
        // any sample still finds it; the first sample keeps it; the record is written afresh at launch, so the next
        // launch doesn't act on the rest again
        let onceRule = "program:/Users/x/bin/slowed-once", keptRule = "program:/Users/x/bin/slowed-kept"
        if let a = sleeper(), let b = sleeper(), let c = sleeper() {
            let w = Watcher()
            _ = w.limit(card(a), level: .slow)
            let lb = card(b, trust: onceRule)
            _ = w.setCooler(lb, on: true); w.addRule(lb)
            _ = w.cooledList.first { $0.rule == onceRule }.map { w.setEveryTime($0, false) }
            let lc = card(c, trust: keptRule)
            _ = w.setCooler(lc, on: true); w.addRule(lc)
            let (pa, pb, pc) = (a.processIdentifier, b.processIdentifier, c.processIdentifier)
            let first = isSlowed(a) && isSlowed(b) && isSlowed(c) && recordedIDs() == ["\(pa)-card", "\(pb)-once", "\(pc)-rule"]
            // the rule has a limit, which its line comes back with
            CoolerRules.setLevel(keptRule, .easy)
            let cLine = w.cooled.values.first { $0.pid == pc }
            // a crash part way through the launch, after the record is read and before the carried copy is put back: the
            // record is still whole, though a rule's line has been put back
            w.limiter.removeAll()
            let partWay = Watcher()
            partWay.recoverSlowed(except: CarriedLimits())
            let whole = partWay.cooled.count == 1 && recordedIDs() == ["\(pa)-card", "\(pb)-once", "\(pc)-rule"]
            let launched = crashAndLaunch(w)
            func isCooledBack(_ v: Watcher) -> Bool {
                v.cooled.count == 1 && v.cooled.values.first.map { $0.pid == pc && $0.rule == keptRule && $0.key == cLine?.key && $0.since == cLine?.since
                    && $0.name == "slowed-check" && $0.capLevel == .easy } == true && Set(v.lastRuled.map(\.id)) == Set(ruled(c, keptRule).map(\.id))
            }
            let setBack = isFullSpeed(a) && isFullSpeed(b) && isSlowed(c) && isCooledBack(launched)
            let log = slowedNotice(launched) == saying + "2 of 3 set back to full speed (1 set from cards, 1 slowed by This once); 1 slowed by rules, back as their lines; "
                + "0 carried by a quit to open again; 0 had quit"
            let afresh = recordedIDs() == ["\(pc)-rule"]
            // crashes again before any sample: still recorded, so it comes back again
            let next = crashAndLaunch(launched)
            let secondCrash = isSlowed(c) && isCooledBack(next) && recordedIDs() == ["\(pc)-rule"]
            next.applyRules(ruled(c, keptRule), now)
            let ruleTakes = isCooledBack(next) && isSlowed(c) && recordedIDs() == ["\(pc)-rule"]
            review.append(("slowed-after-crash-set-back", first && whole && setBack && log && afresh && secondCrash && ruleTakes,
                           "all three slowed and recorded \(first); a crash part way through the launch leaves the record whole \(whole); after the crash: card and This once at full speed, the rule's back as its line \(setBack); "
                           + "said \(log); record written afresh \(afresh); a second crash before any sample \(secondCrash); the first sample keeps it \(ruleTakes)"))
            next.removeRule(key: keptRule)
            for p in [a, b, c] { background(p, false); Fixture.end(p) }
        } else { review.append(("slowed-after-crash-set-back", false, "could not start child processes")) }

        // 2. not on another process: the same number with another start time (a number macOS gave another program) is left
        // as it is, and one that quit is counted; a line with no start time isn't recorded, as it couldn't be told apart
        if let a = sleeper(), let gone = sleeper() {
            let pid = a.processIdentifier, goneStart = startTime(gone), gonePid = gone.processIdentifier
            Fixture.end(gone)
            background(a, true)
            SlowedRecord.save([.init(key: "\(pid)-\(startTime(a) - 100)", pid: pid, start: startTime(a) - 100, from: .card, rule: nil, since: now),
                               .init(key: "\(gonePid)-\(goneStart)", pid: gonePid, start: goneStart, from: .once, rule: onceRule, since: now)])
            let next = launch()
            let untouched = isSlowed(a)
            let log = slowedNotice(next) == saying + "0 of 2 set back to full speed (0 set from cards, 0 slowed by This once); 0 slowed by rules, back as their lines; "
                + "0 carried by a quit to open again; 2 had quit"
            background(a, false)
            var nostart = card(a); nostart.start = nil
            let v = Watcher()
            _ = v.setCooler(nostart, on: true)
            let notRecorded = v.cooled.count == 1 && isSlowed(a) && Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil
            _ = v.setCooler(nostart, on: false)
            review.append(("slowed-after-crash-other-process-not", untouched && log && notRecorded,
                           "same number, another start time: left slowed \(untouched); said, the quit one counted \(log); a line with no start time not recorded \(notRecorded)"))
            Fixture.end(a)
        } else { review.append(("slowed-after-crash-other-process-not", false, "could not start child processes")) }

        // 3. a quit to open again: the copy it saved holds what was slowed, so the record leaves it to that copy (put back
        // as before, nothing said); a record holding one more than that copy (a card's, written by hand) has only that one
        // set back, and said; then a crash of the copy that opened sets back what came back
        let onceToo = "program:/Users/x/bin/slowed-once-too"
        if let a = sleeper(), let b = sleeper(), let x = sleeper() {
            let w = Watcher()
            _ = w.limit(card(a), level: .slow)
            let lb = card(b, trust: onceToo)
            _ = w.setCooler(lb, on: true); w.addRule(lb)
            _ = w.cooledList.first { $0.rule == onceToo }.map { w.setEveryTime($0, false) }
            w.quittingToReopen = true; w.beforeQuit(); w.limiter.removeAll()
            let (pa, pb) = (a.processIdentifier, b.processIdentifier)
            let recordKept = recordedIDs() == ["\(pa)-card", "\(pb)-once"]
            let next = launch()
            let carried = isSlowed(a) && isSlowed(b) && next.cooled.values.contains { $0.pid == pa && $0.rule == nil }
                && next.cooled.values.contains { $0.pid == pb && $0.rule == onceToo } && slowedNotice(next) == nil
                && recordedIDs() == ["\(pa)-card", "\(pb)-once"]
            next.quittingToReopen = true; next.beforeQuit(); next.limiter.removeAll()
            background(x, true)
            let px = x.processIdentifier
            SlowedRecord.save(SlowedRecord.load().entries + [.init(key: "\(px)-\(startTime(x))", pid: px, start: startTime(x), from: .card, rule: nil, since: now)])
            let reopened = launch()
            let mixed = isFullSpeed(x) && isSlowed(a) && isSlowed(b) && reopened.cooled.count == 2 && recordedIDs() == ["\(pa)-card", "\(pb)-once"]
                && slowedNotice(reopened) == saying + "1 of 3 set back to full speed (1 set from cards, 0 slowed by This once); 0 slowed by rules, back as their lines; "
                + "2 carried by a quit to open again; 0 had quit"
            let third = crashAndLaunch(reopened)
            let crashAfter = isFullSpeed(a) && isFullSpeed(b) && slowedNotice(third) == saying + "2 of 2 set back to full speed (1 set from cards, 1 slowed by This once); "
                + "0 slowed by rules, back as their lines; 0 carried by a quit to open again; 0 had quit"
            review.append(("slowed-after-crash-carried-not", recordKept && carried && mixed && crashAfter,
                           "record left at the quit to open again \(recordKept); carried copy put back, the record not acted on, nothing said \(carried); "
                           + "one more than the carried copy: only it set back, and said \(mixed); a crash after that sets them back \(crashAfter)"))
            for p in [a, b, x] { background(p, false); Fixture.end(p) }
        } else { review.append(("slowed-after-crash-carried-not", false, "could not start child processes")) }

        // 4. a plain Quit sets back what a card and This once slowed itself, and keeps only a stored rule's in the record,
        // so the next launch sets nothing back again and leaves the rule's to it
        let plainOnce = "program:/Users/x/bin/slowed-plain-once", plainKept = "program:/Users/x/bin/slowed-plain-kept"
        if let a = sleeper(), let b = sleeper(), let c = sleeper() {
            let w = Watcher()
            _ = w.setCooler(card(a), on: true)
            let lb = card(b, trust: plainOnce)
            _ = w.setCooler(lb, on: true); w.addRule(lb)
            _ = w.cooledList.first { $0.rule == plainOnce }.map { w.setEveryTime($0, false) }
            let lc = card(c, trust: plainKept)
            _ = w.setCooler(lc, on: true); w.addRule(lc)
            w.beforeQuit(); w.limiter.removeAll()
            let pc = c.processIdentifier
            let onlyRule = recordedIDs() == ["\(pc)-rule"] && isFullSpeed(a) && isFullSpeed(b) && isSlowed(c)
            let next = launch()
            let log = slowedNotice(next) == saying + "0 of 1 set back to full speed (0 set from cards, 0 slowed by This once); 1 slowed by rules, back as their lines; "
                + "0 carried by a quit to open again; 0 had quit"
            let lineBack = isSlowed(c) && next.cooled.values.map(\.pid) == [pc]
            review.append(("slowed-after-plain-quit", onlyRule && log && lineBack,
                           "after a plain Quit only the stored rule's is recorded, the others at full speed \(onlyRule); the next launch sets nothing back, said \(log); "
                           + "the rule's back as its line \(lineBack)"))
            CoolerRules.remove(plainKept)
            for p in [a, b, c] { background(p, false); Fixture.end(p) }
        } else { review.append(("slowed-after-plain-quit", false, "could not start child processes")) }

        // 5. a stored rule's process is set back when the rule wouldn't keep it slowed now: it's for the app in front, the
        // process is on the protected list now, or the rule has gone (written by hand, as only a crash between two writes
        // could leave it); one that can't be read for a moment comes back as its line; and a rule's line that came back is
        // set back the moment its app comes to the front, before any sample, as any rule's line is
        let frontApp = "/Applications/Slowed Record Check.app", frontRule = Trust.key(appPath: frontApp)
        let protRule = "program:/Users/x/bin/slowed-protected", unknownRule = "program:/Users/x/bin/slowed-unknown"
        let laterApp = "/Applications/Slowed Later Check.app", laterRule = Trust.key(appPath: "/Applications/Slowed Later Check.app")
        if let d = sleeper(), let e = sleeper(), let f = sleeper(), let g = sleeper(), let h = sleeper() {
            let w = Watcher()
            for (p, r) in [(d, frontRule), (e, protRule), (g, unknownRule), (h, laterRule)] {
                let l = card(p, trust: r); _ = w.setCooler(l, on: true); w.addRule(l)
            }
            background(f, true)
            let pf = f.processIdentifier
            SlowedRecord.save(SlowedRecord.load().entries + [.init(key: "\(pf)-\(startTime(f))", pid: pf, start: startTime(f), from: .rule, rule: "program:/Users/x/bin/slowed-gone", since: now)])
            let (pe, pg, ph) = (e.processIdentifier, g.processIdentifier, h.processIdentifier)
            let next = crashAndLaunch(w, front: frontApp, protects: { $0 == pe ? .macOS : $0 == pg ? .unknown : Protected.reason(pid: $0) })
            let back = isFullSpeed(d) && isFullSpeed(e) && isFullSpeed(f) && isSlowed(g) && isSlowed(h) && Set(next.cooled.values.map(\.pid)) == [pg, ph] && recordedIDs() == ["\(pg)-rule", "\(ph)-rule"]
            let log = slowedNotice(next) == saying + "3 of 5 set back to full speed (0 set from cards, 0 slowed by This once, 1 slowed by a rule that has gone, "
                + "1 slowed by a rule for the app in front, 1 slowed by a rule but on the list Cool Head leaves alone); 2 slowed by rules, back as their lines; "
                + "0 carried by a quit to open again; 0 had quit"
            next.frontChanged(laterApp)
            // lifted for now: no line, and remembered in the record as lifted (SlowedRecord), so what it started is still reached
            let frontLater = isFullSpeed(h) && !next.cooled.values.contains { $0.pid == ph } && recordedIDs() == ["\(pg)-rule", "\(ph)-lifted"]
            review.append(("slowed-after-crash-rule-not-kept-now", back && log && frontLater,
                           "in front, protected now, rule gone: at full speed; cannot be read for a moment, and another, back as their lines \(back); said \(log); "
                           + "its app to the front before any sample: at full speed, no line, kept in the record as lifted for now \(frontLater)"))
            for r in [frontRule, protRule, unknownRule, laterRule] { CoolerRules.remove(r) }
            for p in [d, e, f, g, h] { background(p, false); Fixture.end(p) }
        } else { review.append(("slowed-after-crash-rule-not-kept-now", false, "could not start child processes")) }

        // 6. the record follows the lines as they change, with where each came from: a card's, a stored rule's once it is
        // kept every time, This once's when switched, a stored rule's again, and gone when set back; a change that leaves
        // it as it was (a limit's level) writes nothing
        let follows = "program:/Users/x/bin/slowed-follows"
        if let a = sleeper() {
            let w = Watcher()
            let la = card(a, trust: follows)
            let pa = a.processIdentifier
            _ = w.setCooler(la, on: true)
            let asCard = recordedIDs() == ["\(pa)-card"]
            Trust.defaults.set(Data("unchanged".utf8), forKey: SlowedRecord.defaultsKey)
            _ = w.limit(la, level: .slow)
            let notWritten = Trust.defaults.data(forKey: SlowedRecord.defaultsKey) == Data("unchanged".utf8)
            w.limiter.removeAll(); _ = w.limit(la, level: .cooler)
            w.addRule(la)
            let asRule = recordedIDs() == ["\(pa)-rule"]
            _ = w.cooledList.first.map { w.setEveryTime($0, false) }
            let asOnce = recordedIDs() == ["\(pa)-once"]
            _ = w.cooledList.first.map { w.setEveryTime($0, true) }
            let asRuleAgain = recordedIDs() == ["\(pa)-rule"]
            w.removeRule(key: follows)
            let goneWithRule = Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil && isFullSpeed(a)
            _ = w.setCooler(card(a), on: true)
            let again = recordedIDs() == ["\(pa)-card"]
            _ = w.cooledList.first.map { w.restore($0) }
            let goneBack = Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil && isFullSpeed(a)
            review.append(("slowed-record-follows-lines", asCard && notWritten && asRule && asOnce && asRuleAgain && goneWithRule && again && goneBack,
                           "card \(asCard); a limit's level writes nothing \(notWritten); every time \(asRule); This once \(asOnce); every time again \(asRuleAgain); "
                           + "rule removed, gone \(goneWithRule); card again \(again); Back to full speed, gone \(goneBack)"))
            Fixture.end(a)
        } else { review.append(("slowed-record-follows-lines", false, "could not start a child process")) }

        // 7. the store: today's format, written out by hand, as the next version will read it; an entry this version can't
        // read (a kind a later one added) is left out and counted; a record that can't be read at all touches nothing, is
        // said, and is written afresh
        let today = #"""
        [{"key":"123-1764700000.5","pid":123,"start":1764700000.5,"from":"card","since":786400000},
         {"key":"456-1764700001.25","pid":456,"start":1764700001.25,"from":"once","rule":"program:/Users/x/bin/once","since":786400100},
         {"key":"789-1764700002.0","pid":789,"start":1764700002,"from":"rule","rule":"app:com.example.slow","since":786400200}]
        """#
        Trust.defaults.set(Data(today.utf8), forKey: SlowedRecord.defaultsKey)
        let read = SlowedRecord.load()
        // dates are seconds since 1 January 2001, JSONEncoder's own; a rule left out (a card's) is nil
        let format = read.unread == 0 && read.entries == [
            .init(key: "123-1764700000.5", pid: 123, start: 1764700000.5, from: .card, rule: nil, since: Date(timeIntervalSinceReferenceDate: 786400000)),
            .init(key: "456-1764700001.25", pid: 456, start: 1764700001.25, from: .once, rule: "program:/Users/x/bin/once", since: Date(timeIntervalSinceReferenceDate: 786400100)),
            .init(key: "789-1764700002.0", pid: 789, start: 1764700002, from: .rule, rule: "app:com.example.slow", since: Date(timeIntervalSinceReferenceDate: 786400200))]
        Trust.defaults.set(Data(#"[{"key":"1-2.5","pid":1,"start":2.5,"from":"later","since":0},{"key":"1-2.5","pid":1,"start":2.5,"from":"card","since":0}]"#.utf8),
                           forKey: SlowedRecord.defaultsKey)
        let mixed = SlowedRecord.load()
        let oneBad = mixed.entries.count == 1 && mixed.unread == 1 && mixed.readable
            && launch().activity.contains { $0.text == saying + "1 entry of its record could not be read, and that process was left as it was" }
        var unreadable = false
        if let a = sleeper() {
            background(a, true)
            Trust.defaults.set(Data("not a record".utf8), forKey: SlowedRecord.defaultsKey)
            let next = launch()
            unreadable = isSlowed(a) && Trust.defaults.object(forKey: SlowedRecord.defaultsKey) == nil
                && next.activity.contains { $0.text == saying + "its record could not be read, so what it had slowed was left as it was" }
            background(a, false)
            Fixture.end(a)
        }
        review.append(("slowed-record-store", format && oneBad && unreadable,
                       "today's format read \(format); an entry of a later kind left out and counted \(oneBad); unreadable: nothing touched, said, written afresh \(unreadable)"))
        return review
    }
}
