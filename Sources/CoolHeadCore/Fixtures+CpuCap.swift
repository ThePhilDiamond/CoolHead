import AppKit

/// Checks for the slider's stops (CPUCap): the free build's two, Cooler and Full speed; the limits a unit adds and how
/// they are named and stored; and the slider itself. The CPU limits and their limiter are another build's (see
/// EditionUnit.limits); the glue's checks elsewhere use the stand-in unit here (`LimitUnit`), which holds nothing.
extension Fixture {
    static func cpuCapSamples(_ now: Date) -> [(String, Card)] { [] }

    static func cpuCapChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let was = Units.all
        defer { Units.start(was) }
        Units.start([])
        let app = Evidence.sample(name: "Huddle", path: "/Applications/Huddle.app/Contents/MacOS/Huddle", start: now.addingTimeInterval(-3 * 3600), cores: 3)
        let base = Card.make(app, now: now, busySince: now.addingTimeInterval(-3600), warm: true)
        func text(_ c: Card) -> String { ([c.headline, c.explanation] + c.fixes.map { $0.id + ":" + $0.title + ":" + $0.consequence }).joined(separator: "|") }
        func about(_ minutes: Double, _ cores: Double, _ level: CPUCap.Level? = nil) -> RunningCooler {
            RunningCooler(subject: "Huddle", app: true, since: now.addingTimeInterval(-60 * minutes), level: level, cores: cores, now: now)
        }

        // the free build: two stops, a stored limit it doesn't know means only running cooler, and the card for something
        // still busy after Run it cooler is left as it is, with nothing limited and no limiter
        var item = Watcher.CooledItem(key: "k", pid: 1, start: nil, name: "Huddle", reportSubject: "a sample", since: now, before: nil, after: nil,
                                      rule: "app:com.example.huddle")
        let onlyCooler = item.level
        item.fullSpeed = true; let exception = item.level
        let unknown = CPUCap.Level(stored: "slow"), oddName = CPUCap.Level("turbo").name
        let left = text(base.runningCooler(about(10, 3))) == text(base)
        let words = CPUCap.phrase(.cooler) == "is running cooler" && CPUCap.phrase(.full) == "is at full speed"
            && CPUCap.Level.cooler.line(now: 2, app: true) == "Cooler: no limit; it runs on the efficiency cores, a little slower and cooler."
            && CPUCap.Level.full.effect(now: nil, app: true) == "back to normal, with nothing slowing it."
        let free = CPUCap.levels == [.cooler, .full] && CPUCap.limits.isEmpty && CPUCap.Level(stored: "cooler") == .cooler
            && CPUCap.Level(stored: "full") == .full && unknown == nil && onlyCooler == .cooler && exception == .full
            && CPUCap.Offer(current: .cooler, suggested: .cooler, now: nil, app: true).levels == [.cooler, .full]
            && Units.makeLimiter() is NoLimiter && Watcher.blank().limiter.isEmpty && left && words
        review.append(("cpu-cap-free-stops", free,
                       "stops \(CPUCap.levels.map(\.name)); \"slow\" known \(unknown != nil); an unknown name shows as \(oddName); a line at \(onlyCooler.name), \(exception.name); "
                       + "limiter holds nothing \(Units.makeLimiter() is NoLimiter); card left as it is \(left); words \(words)"))

        // a unit's limits: before Cooler, slowest first, found by their names and by a name once stored; one that takes
        // Cooler's or another's name is left out; its limiter is each Watcher's; its card for something running cooler
        // is used, and the first unit's wins
        let unit = LimitUnit(), second = LimitUnit(id: "test-limits-2", stops: [("cooler", 0.1), ("slow", 0.4), ("faster", 2)])
        Units.start([unit, second])
        let stops = CPUCap.levels.map(\.rawValue)
        let found = CPUCap.Level(stored: "slow") == .slow && CPUCap.Level(stored: "half") == .easy && CPUCap.Level(stored: "faster")?.rawValue == "faster"
            && CPUCap.Level.slow.name == "Test slow" && CPUCap.Level.slow.cores == 0.5 && CPUCap.Level.cooler.cores == nil
            && CPUCap.phrase(.slow) == "is at test slow" && CPUCap.Level.slow.effect(now: 2, app: true) == "test slow from 2.0"
        let w = Watcher.blank()
        let own = (w.limiter as? TestLimiter).map { $0 !== (Watcher.blank().limiter as? TestLimiter) } ?? false
        let routed = base.runningCooler(about(10, 3)).headline == "test-limits: Huddle"
        Units.start([])
        let gone = CPUCap.levels == [.cooler, .full] && CPUCap.Level(stored: "slow") == nil
        review.append(("cpu-cap-unit-stops", stops == ["barely", "slow", "easy", "faster", "cooler", "full"] && found && own && routed && gone,
                       "stops \(stops); found by name and old name \(found); a limiter for each Watcher \(own); the unit's card \(routed); gone with the unit \(gone)"))

        // a rule keeps the level's stored name alone, in a throwaway set; without the unit it stays stored, meaning only
        // running cooler, and removing the rule or trusting the app forgets it all the same
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        let key = "app:com.example.huddle"
        func raw() -> [String: String] { Trust.defaults.dictionary(forKey: "alwaysCoolerLimit") as? [String: String] ?? [:] }
        Units.start([unit])
        CoolerRules.add(key, name: "Huddle")
        CoolerRules.setLevel(key, .slow)
        let stored = CoolerRules.levels[key] == .slow && raw() == [key: "slow"]
        Trust.defaults.set([key: "half", "app:b": "turbo"], forKey: "alwaysCoolerLimit")
        let old = CoolerRules.levels == [key: .easy]
        Trust.defaults.set([key: "slow"], forKey: "alwaysCoolerLimit")
        Units.start([])
        let kept = CoolerRules.levels.isEmpty && raw() == [key: "slow"]
        // cleared from the slider without the unit: still a change, so what was seen of the limit goes with it
        RuleDates.keepLimit(key, now: now)
        let keptBefore = RuleDates.stored(.cooler)[key]?.limitKept != nil
        CoolerRules.setLevel(key, nil)
        let clearedIsChange = keptBefore && RuleDates.stored(.cooler)[key]?.limitKept == nil && raw().isEmpty
        Trust.defaults.set([key: "slow"], forKey: "alwaysCoolerLimit")
        CoolerRules.remove(key)
        let removeForgets = raw().isEmpty
        CoolerRules.add(key, name: "Huddle"); Trust.defaults.set([key: "slow"], forKey: "alwaysCoolerLimit")
        Trust.add(key, name: "Huddle")
        let trustForgets = raw().isEmpty
        Trust.defaults = saved
        UserDefaults.standard.removePersistentDomain(forName: suite)
        review.append(("cpu-limit-rule-level", stored && old && kept && clearedIsChange && removeForgets && trustForgets,
                       "stored as the name only \(stored); an old name and an unknown one read \(old); kept without the unit \(kept); cleared without it a change \(clearedIsChange); "
                       + "removing forgets it \(removeForgets); trusting forgets it \(trustForgets)"))

        // a rule switched to This once and back to Every time without the unit keeps the limit it doesn't know, as it was;
        // one the slider set meanwhile is the rule's level instead
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        func once(_ slider: CPUCap.Level?) -> String? {
            let r = "script:/Users/x/coolhead-test-once.sh"
            CoolerRules.add(r, name: "once"); Trust.defaults.set([r: "slow"], forKey: "alwaysCoolerLimit")
            let w = Watcher.blank()
            w.lastRuled = [Watcher.Ruled(pid: 99999, start: now, key: r)]
            let item = Watcher.CooledItem(key: "99999-1", pid: 99999, start: now, name: "once", reportSubject: "a sample", since: now,
                                          before: nil, after: nil, rule: r, trustKey: r)
            _ = w.setEveryTime(item, false)
            let wasOnce = !CoolerRules.contains(r)
            if let slider { _ = w.setLimit(item, level: slider) }
            _ = w.setEveryTime(item, true)
            defer { CoolerRules.remove(r) }
            return wasOnce && CoolerRules.contains(r) ? CoolerRules.storedName(r) ?? "none" : nil
        }
        let back = once(nil), moved = once(.cooler)
        Trust.defaults = saved
        UserDefaults.standard.removePersistentDomain(forName: suite)
        review.append(("cpu-limit-this-once-keeps-name", back == "slow" && moved == "none",
                       "back to Every time with \(back ?? "not switched"); after the slider set Cooler \(moved ?? "not switched")"))

        // what a limiter may have left stopped is continued at the next launch (Watcher.restoreAtLaunch), only the same process: a child of this
        // selftest stopped and recorded is continued; a record whose start time is another process's is not acted on
        var record = (continued: false, otherLeft: false, cleared: false)
        let s1 = Process(); s1.executableURL = URL(fileURLWithPath: "/bin/sleep"); s1.arguments = ["20"]
        let s2 = Process(); s2.executableURL = URL(fileURLWithPath: "/bin/sleep"); s2.arguments = ["20"]
        if Fixture.start(s1), Fixture.start(s2) {
            usleep(200_000)
            let a = s1.processIdentifier, b = s2.processIdentifier
            kill(a, SIGSTOP); kill(b, SIGSTOP)
            CPULimitRecord.save([a])
            // b recorded as if a different process had had its number
            var saved: [CPULimitRecord.Saved] = PauseStore.load(CPULimitRecord.defaultsKey)
            saved.append(.init(pid: b, start: (Proc.bsd(b)?.start.timeIntervalSince1970 ?? 0) - 100))
            PauseStore.save(saved, CPULimitRecord.defaultsKey)
            usleep(100_000)
            Watcher.blank().restoreAtLaunch(CarriedLimits())   // as a launch does, after a crash
            usleep(100_000)
            record = (Proc.bsd(a)?.stopped == false, Proc.bsd(b)?.stopped == true,
                      (PauseStore.load(CPULimitRecord.defaultsKey) as [CPULimitRecord.Saved]).isEmpty)
            kill(b, SIGCONT)
            Fixture.end(s1); Fixture.end(s2)
        }
        review.append(("cpu-limit-record-continues", record.continued && record.otherLeft && record.cleared,
                       "recorded and stopped: continued \(record.continued); another process by that number left \(record.otherLeft); record cleared \(record.cleared)"))

        // the slider reports once, where it's let go (25 November 2026: a drag applied each stop it passed, and passing
        // Cooler cleared a rule's level): macOS's own slider, not continuous, stopping only at the levels; a VoiceOver
        // step reports once, at once, up or down. A control sends its action through the application, and on macOS 27.2.1
        // a program built for an SDK before macOS 26 (as this one is: Package.swift's macOS 14) sends nothing where there
        // is none: the app always has one, the command-line selftest has none until it asks (1 December 2026: the step
        // moved the thumb and reported nothing), so the check runs where the app does
        _ = NSApplication.shared
        final class Count: NSObject { var stops: [Int] = []; @objc func changed(_ s: CPUCap.Slider) { stops.append(s.stop) } }
        let slider = CPUCap.Slider.make(levels: 5, at: 1), count = Count()
        slider.target = count; slider.action = #selector(Count.changed(_:))
        slider.accessibilityPerformIncrement()
        let up = count.stops
        slider.accessibilityPerformDecrement()
        // what a release applies: where it's let go, unless that's its level or where it was grabbed; and the page's
        // level moves the thumb when it isn't held (a pick that didn't take puts it back)
        let applies = [CPUCap.Slider.apply(released: 3, grabbed: 1, level: 1),   // dragged to Cooler: Cooler
                       CPUCap.Slider.apply(released: 1, grabbed: 3, level: 1),   // dragged back to where it is: nothing
                       CPUCap.Slider.apply(released: 1, grabbed: 1, level: 2),   // grabbed, not moved, level changed: nothing
                       CPUCap.Slider.apply(released: 2, grabbed: nil, level: 1)] // a key or VoiceOver step: applies
        let shown = CPUCap.Slider.make(levels: 5, at: 1)
        shown.doubleValue = 3; shown.show(1)
        let putBack1 = shown.stop == 1 && shown.level == 1 && shown.toApply == nil
        // released on a stop that didn't take (no redraw from the page): back on its level
        shown.doubleValue = 2; shown.putBack()
        let putBack = putBack1 && shown.stop == 1
        let sliderOK = !slider.isContinuous && slider.allowsTickMarkValuesOnly && slider.numberOfTickMarks == 5
            && slider.minValue == 0 && slider.maxValue == 4 && up == [2] && count.stops == [2, 1] && !slider.tracking
            && applies == [3, nil, nil, 2] && putBack
        review.append(("cpu-cap-slider-applies-once", sliderOK,
                       "continuous \(slider.isContinuous); stops only \(slider.allowsTickMarkValuesOnly); \(slider.numberOfTickMarks) stops from \(slider.minValue) to \(slider.maxValue); a VoiceOver step up reported \(up), then down \(count.stops); releases apply \(applies); put back \(putBack)"))

        return review
    }

    /// A stand-in for a unit that adds CPU limits, for the glue's checks: stops named "Test ..." with fixed amounts, a
    /// limiter that keeps groups but stops nothing (`TestLimiter`), and a card of its own for something running cooler.
    final class LimitUnit: EditionUnit {
        let id: String
        let stops: [(String, Double)]
        init(id: String = "test-limits", stops: [(String, Double)] = [("barely", 0.2), ("slow", 0.5), ("easy", 1)]) { self.id = id; self.stops = stops }
        var limits: [CPUCap.Limit] {
            stops.map { name, cores in
                CPUCap.Limit(level: CPUCap.Level(name), name: "Test " + name, cores: cores, phrase: "is at test " + name, amount: "test \(name)'s amount",
                             stored: name == "easy" ? ["half"] : []) { now, _ in "test \(name)" + (now.map { " from \($0)" } ?? "") }
            }
        }
        func makeLimiter() -> (any CPULimiting)? { TestLimiter() }
        func runningCooler(_ card: Card, _ about: RunningCooler) -> Card? {
            Card(state: card.state, headline: "\(id): \(about.subject)", explanation: "", fixes: [])
        }
    }

    /// A limiter that keeps its groups as a real one does and stops nothing.
    final class TestLimiter: CPULimiting {
        private var groups: [String: CPULimitGroup] = [:]
        var isEmpty: Bool { groups.isEmpty }
        var snapshot: [String: CPULimitGroup] { groups }
        func set(_ key: String, pids: Set<pid_t>, trust: String?, root: pid_t, level: CPUCap.Level) {
            guard level.limit != nil, !pids.isEmpty else { remove(key); return }
            var g = groups[key] ?? CPULimitGroup(pids: pids, trust: trust, root: root, level: level)
            g.pids = pids; g.level = level
            groups[key] = g
        }
        func update(_ key: String, pids: Set<pid_t>) { groups[key]?.pids = pids }
        func hold(_ key: String, _ on: Bool) { groups[key]?.held = on }
        func remove(_ key: String) { groups[key] = nil }
        func removeAll() { groups = [:] }
    }
}

/// The stand-in unit's stops, by name, for the glue's checks.
extension CPUCap.Level {
    static let barely = CPUCap.Level("barely"), slow = CPUCap.Level("slow"), easy = CPUCap.Level("easy")
}
