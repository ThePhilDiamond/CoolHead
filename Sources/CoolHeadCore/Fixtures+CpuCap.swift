import AppKit

/// Checks for the CPU limit (CPUCap): the levels offered, the option on a card, and the card once it's limited.
extension Fixture {
    /// A made-up app already running cooler and still busy, offered the limit; and the same app at Slow and steady, still
    /// adding to the heat (for screenshots: COOLHEAD_SNAPSHOT_SAMPLES).
    static func cpuCapSamples(_ now: Date) -> [(String, Card)] {
        let app = Evidence.sample(name: "Huddle", path: "/Applications/Huddle.app/Contents/MacOS/Huddle", start: now.addingTimeInterval(-3 * 3600), cores: 3)
        return [("cap-offered", Card.make(app, now: now, busySince: now.addingTimeInterval(-3600), warm: true).offeringCap(app: true, cores: 3)),
                ("cap-half", Card.stillHotUnderCap(subject: "Huddle", app: true, level: .slow, now: 1.5))]
    }

    static func cpuCapChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        func offer(_ c: Card) -> CPUCap.Offer? { c.fixes.compactMap { if case .cpuCap(let o) = $0.kind { return o }; return nil }.first }
        let app = Evidence.sample(name: "Huddle", path: "/Applications/Huddle.app/Contents/MacOS/Huddle", start: now.addingTimeInterval(-3 * 3600), cores: 3)
        let c = Card.make(app, now: now, busySince: now.addingTimeInterval(-3600), warm: true).offeringCap(app: true, cores: 3)
        let o = offer(c)
        let ok = c.recommended.map { if case .cpuCap = $0.kind { return true }; return false } == true
            && !c.fixes.contains { $0.kind == .cooler } && c.fixes.filter(\.recommended).count == 1
            && c.explanation.hasSuffix("It already runs cooler and still works hard.")
            && o?.current == .cooler && o?.suggested == .easy && o?.now == 3 && o?.levels == [.barely, .slow, .easy, .cooler, .full]
        review.append(("cpu-cap-offered", ok, "recommended \(c.recommended?.title ?? "none"); \(c.explanation)"))

        // levels: fixed amounts, the same five stops for everything; the lightest limit that at least halves its use is
        // recommended
        let amounts = CPUCap.Level.allCases.map(\.cores)
        let suggestions = [0.8, 1, 1.5, 1.9, 2, 4].map { CPUCap.suggested(cores: $0) }
        // where a Managed line's slider sits: Cooler when only running cooler, its limit, or Full speed as an exception
        var item = Watcher.CooledItem(key: "k", pid: 1, start: nil, name: "Huddle", reportSubject: "a sample", since: now, before: nil, after: nil,
                                      rule: "app:com.example.huddle")
        let onlyCooler = item.level
        item.capLevel = .barely; let atLimit = item.level
        item.fullSpeed = true; let exception = item.level
        review.append(("cpu-cap-levels", amounts == [0.2, 0.5, 1, nil, nil] && CPUCap.levels == [.barely, .slow, .easy, .cooler, .full]
                       && suggestions == [.barely, .slow, .slow, .slow, .easy, .easy]
                       && onlyCooler == .cooler && atLimit == .barely && exception == .full,
                       "amounts \(amounts.map { $0.map { String($0) } ?? "none" }); for 0.8, 1, 1.5, 1.9, 2, 4 cores \(suggestions.map(\.name)); a line at \(onlyCooler.name), \(atLimit.name), \(exception.name)"))

        // the words: an amount always, a comparison only with what it uses now, and no promise where it changes little
        let slowLine = CPUCap.Level.slow.line(now: 1.5, app: true)
        let words = slowLine == "Slow and steady: up to half of one core (50% in Activity Monitor): about a third of its pace now, and about a third of the heat."
            && CPUCap.Level.easy.effect(now: 0.8, app: true) == "up to one core (100% in Activity Monitor): at least what it uses now, so nothing changes."
            && CPUCap.Level.easy.effect(now: 1.25, app: true) == "up to one core (100% in Activity Monitor): about 80% of its pace now, and about 80% of the heat."
            && CPUCap.Level.easy.effect(now: nil, app: true) == "up to one core (100% in Activity Monitor)."
            && CPUCap.Level.easy.effect(now: 4, app: true) == "up to one core (100% in Activity Monitor): about a quarter of its pace now, and about a quarter of the heat."
        review.append(("cpu-cap-words", words, slowLine))

        // already limited and still hot: the next level down is recommended, with no comparison (nothing is measured)
        let h = Card.stillHotUnderCap(subject: "Huddle", app: true, level: .slow, now: 1.5)
        let ho = offer(h)
        let hotOK = ho?.current == .slow && ho?.suggested == .barely && ho?.now == nil
            && h.headline == "Huddle still works hard at Slow and steady. It still adds heat."
        // at Barely running there's no level further down: it doesn't recommend where it already is as slowing it further
        let low = Card.stillHotUnderCap(subject: "Huddle", app: true, level: .barely, now: 1)
        let lowOK = !low.explanation.contains("lower level") && low.explanation.hasSuffix("quit it to stop the heat.")
        review.append(("cpu-cap-still-hot", hotOK && lowOK, "\(h.headline) \(h.explanation) suggested \(ho?.suggested.name ?? "none"); at Barely running: \(low.explanation)"))

        // when a card running cooler offers the limit: a core or more, three minutes or more after; once limited, where it is
        let base = Card.make(app, now: now, busySince: now.addingTimeInterval(-3600), warm: true)
        func when(_ minutes: Double, _ cores: Double, _ level: CPUCap.Level? = nil) -> CPUCap.Offer? {
            offer(base.runningCooler(subject: "Huddle", app: true, since: now.addingTimeInterval(-60 * minutes), level: level, cores: cores, now: now))
        }
        let early = when(2, 3), late = when(3, 3), light = when(10, 0.8), limited = when(1, 1.5, .slow)
        review.append(("cpu-cap-offered-when", early == nil && late?.current == .cooler && light == nil && limited?.current == .slow,
                       "2 minutes \(early != nil); 3 minutes \(late != nil); 0.8 core \(light != nil); limited \(limited?.current.name ?? "none")"))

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

        // never offered: a virtual machine, an extension Finder waits on, a call app; an ordinary app is
        let vm = CPUCap.neverLimited(path: "/Applications/UTM.app/Contents/MacOS/UTM", key: "app:com.utmapp.UTM", virtualMachine: true)
        let appex = CPUCap.neverLimited(path: "/Applications/Drive.app/Contents/PlugIns/FileProvider.appex/Contents/MacOS/FileProvider",
                                        key: "app:com.example.drive", virtualMachine: false)
        let call = CPUCap.neverLimited(path: "/Applications/zoom.us.app/Contents/MacOS/zoom.us", key: "app:us.zoom.xos", virtualMachine: false)
        let ordinary = CPUCap.neverLimited(path: "/Applications/Huddle.app/Contents/MacOS/Huddle", key: "app:com.example.huddle", virtualMachine: false)
        let notOffered = offer(base.runningCooler(subject: "zoom.us", app: true, since: now.addingTimeInterval(-600), level: nil,
                                                  cores: 3, now: now, neverLimited: true)) == nil
        review.append(("cpu-cap-never-limited", vm && appex && call && !ordinary && notOffered,
                       "virtual machine \(vm); extension \(appex); call app \(call); an ordinary app \(ordinary); card offers it \(!notOffered)"))

        // the share settles where the level's amount is used, whatever the app would use at full speed, a step at a time
        func settle(want: Double, target: Double) -> (share: Double, used: Double, biggestStep: Double) {
            var share = 1.0, step = 1.0
            for _ in 0..<40 {
                let next = CPULimiter.nextShare(share, target: target, used: want * share)
                step = max(step == 1 ? 0 : step, max(next / share, share / next)); share = next
            }
            return (share, want * share, step)
        }
        let fourCores = settle(want: 4, target: 0.2), halfOfThree = settle(want: 3, target: 0.5), small = settle(want: 0.1, target: 0.5)
        let idle = CPULimiter.nextShare(0.1, target: 0.2, used: 0)
        let floor = CPULimiter.nextShare(0.05, target: 0.001, used: 8)
        let shareOK = abs(fourCores.used - 0.2) < 0.01 && abs(halfOfThree.used - 0.5) < 0.01 && small.share == 1
            && fourCores.biggestStep <= 2 && abs(idle - 0.15) < 0.0001 && floor == 0.05
        review.append(("cpu-limit-share", shareOK,
                       "4 cores held to \(String(format: "%.2f", fourCores.used)); 3 cores to \(String(format: "%.2f", halfOfThree.used)); under its limit runs fully \(small.share); idle steps up to \(idle); never below \(floor)"))

        // a rule keeps only the level, in a throwaway set; removing the rule or trusting the app forgets it
        let suite = "coolhead.selftest.\(UUID().uuidString)"
        let saved = Trust.defaults
        if let d = UserDefaults(suiteName: suite) { Trust.defaults = d }
        let key = "app:com.example.huddle"
        CoolerRules.add(key, name: "Huddle")
        CoolerRules.setLevel(key, .slow)
        let stored = CoolerRules.levels[key] == .slow
            && (Trust.defaults.dictionary(forKey: "alwaysCoolerLimit") as? [String: String]) == [key: "slow"]
        // 0.21.0's levels: its one-core "steady" and its relative "half" are the one-core level; anything unknown is dropped
        Trust.defaults.set([key: "half", "app:b": "steady", "app:c": "quarter"], forKey: "alwaysCoolerLimit")
        let old = CoolerRules.levels
        let legacy = old == [key: .easy, "app:b": .easy]
        Trust.defaults.set([key: "slow"], forKey: "alwaysCoolerLimit")
        CoolerRules.setLevel(key, .barely)
        let changed = CoolerRules.levels[key] == .barely
        Trust.add(key, name: "Huddle")
        let trustForgets = CoolerRules.levels[key] == nil
        CoolerRules.add(key, name: "Huddle"); CoolerRules.setLevel(key, .easy); CoolerRules.remove(key)
        let removeForgets = CoolerRules.levels.isEmpty
        Trust.defaults = saved
        UserDefaults.standard.removePersistentDomain(forName: suite)
        review.append(("cpu-limit-rule-level", stored && legacy && changed && trustForgets && removeForgets,
                       "stored as the level only \(stored); 0.21.0's levels \(old.mapValues(\.name)); changed \(changed); trusting forgets it \(trustForgets); removing forgets it \(removeForgets)"))

        // for real, on a busy child process of our own: held to the level's fixed amount whatever came before (25
        // November 2026: Half speed after another limit held it to 0.37 core of about 0.95, and a rule's Half speed was
        // 0.1 from each launch, both from a measured "before")
        review.append(cpuLimitHoldsChecks())
        review.append(cpuLimitRecordsLateStops())
        // each stretch of lateness counted once: three groups' stops held up together, and a late stop inside a late
        // cycle (a review held the thread 400 ms and read 0.695 s summed for 0.385 s late), against windows apart
        let together = CPULimiter.merged([(0.025, 0.070), (0.025, 0.070), (0.025, 0.070), (0.125, 0.135)])
        let nested = CPULimiter.merged([(0.100, 0.410), (0.025, 0.410)])
        let total = { (w: [(from: TimeInterval, to: TimeInterval)]) in w.reduce(0.0) { $0 + $1.to - $1.from } }
        // and windows that only touch are one stretch, and one inside another adds nothing
        let touching = CPULimiter.merged([(0.210, 0.220), (0.200, 0.210)])
        let inside = CPULimiter.merged([(0.300, 0.400), (0.320, 0.330)])
        let once = together.count == 2 && abs(total(together) - 0.055) < 1e-9 && nested.count == 1 && abs(total(nested) - 0.385) < 1e-9
            && touching.count == 1 && abs(total(touching) - 0.020) < 1e-9 && inside.count == 1 && abs(total(inside) - 0.100) < 1e-9
            && CPULimiter.merged([]).isEmpty
        review.append(("cpu-limit-counts-overdue-once", once, String(format: "three stops late together %.3f s, a stop inside a late cycle %.3f s, windows that touch %.3f s in %d, one inside another %.3f s",
                                                                    total(together), total(nested), total(touching), touching.count, total(inside))))
        return review
    }
    /// A stop that runs late is recorded as overdue, though the cycles around it come on time: the limiter's thread is
    /// held once, right after it continues its groups, until 50 ms past the last group's stop, so the stops run late and
    /// the next cycle, 100 ms after the last, is not late (that needs 150 ms). Two groups, so their stops, late together,
    /// must read as one stretch. It shows the recording; that the stops are sent is for cpu-limit-holds-the-amount to show
    /// (a limiter that never stops reads 1.00 core there).
    static func cpuLimitRecordsLateStops() -> (String, Bool, String) {
        let id = "cpu-limit-records-late-stops"
        guard let a = busyLoop() else { return (id, false, "could not start a busy loop") }
        defer { end(a) }
        guard let b = busyLoop() else { return (id, false, "could not start a second busy loop") }
        defer { end(b) }
        let limiter = CPULimiter()
        // set before the groups start, so the limiter's thread only ever reads it; it holds the thread once, when armed
        let hold = Hold()
        limiter.afterContinue = { hold.run(until: $0 + 0.05) }
        for (key, p) in [("a", a), ("b", b)] {
            let pid = p.processIdentifier
            limiter.set(key, pids: [pid], trust: nil, root: pid, level: .barely)
        }
        defer { limiter.removeAll() }
        // stops due at most 60 ms after the continue, so the hold ends at most 110 ms after it, before the next cycle is
        // late, and only a late stop can cover the 30 ms after the last was due (the next cycle is due 100 ms after the
        // continue); the share at most halves each measured second, so about a second from full speed
        func widest() -> Double { max(limiter.snapshot["a"]?.share ?? 1, limiter.snapshot["b"]?.share ?? 1) }
        let until = Date().addingTimeInterval(8)
        while widest() > 0.6 && Date() < until { Thread.sleep(forTimeInterval: 0.1) }
        let share = widest()
        guard share <= 0.6 else {
            return (id, false, String(format: "the limiter never narrowed both shares below 60%% in 8 s (%.0f%%), so there was no stop to make late", share * 100))
        }
        hold.arm()
        Thread.sleep(forTimeInterval: 0.5)
        guard let h = hold.held else { return (id, false, String(format: "share %.0f%%; the hold never ran: the limiter's cycle or its hook did not run", share * 100)) }
        // a share that rose meanwhile leaves no stop, or a hold long enough to make the next cycle late
        let after = widest()
        guard after <= 0.6 else { return (id, false, String(format: "the share rose to %.0f%% during the check, so it could not show a late stop", after * 100)) }
        let due = h.at + h.after, overdue = limiter.overdue
        let covering = overdue.first { $0.from <= due + 0.005 && $0.to >= due + 0.03 }
        let length = covering.map { $0.to - $0.from } ?? 0
        // each stretch once: sorted, and none starting before the last one ended
        let once = zip(overdue, overdue.dropFirst()).allSatisfy { $1.from > $0.to }
        // the stretch's length is shown, not checked: where the limiter is often late (2 to 3 s of every 4 on CI), late
        // windows beside the held one join it, so it can run past any fixed length (0.271 s on main, 8 December 2026)
        let ok = covering != nil && once
        return (id, ok, String(format: "shares up to %.0f%% (the last stop due %.0f ms after the continue); ", share * 100, h.after * 1000)
                + (covering == nil ? "no overdue time recorded across the 30 ms after it was due" : String(format: "recorded overdue for %.3f s from when it was due", length))
                + (once ? "" : String(format: "; %d windows overlap, so time is counted twice", overdue.count)))
    }

    /// Holds the limiter's thread once, once armed: when it held, on the clock that only moves forward, and how long after
    /// the continue the stop was due.
    private final class Hold: @unchecked Sendable {
        private let lock = NSLock()
        private var armed = false, done: (at: TimeInterval, after: TimeInterval)?
        func arm() { lock.lock(); armed = true; lock.unlock() }
        var held: (at: TimeInterval, after: TimeInterval)? { lock.lock(); defer { lock.unlock() }; return done }
        func run(until after: TimeInterval) {
            lock.lock()
            guard armed, done == nil else { lock.unlock(); return }
            done = (ProcessInfo.processInfo.systemUptime, after - 0.05)
            lock.unlock()
            Thread.sleep(forTimeInterval: after)
        }
    }

    /// A child process that keeps one core busy, limited to Barely running and then to Slow and steady, and a second
    /// group started at Slow and steady: each should settle at its level's amount.
    static func cpuLimitHoldsChecks() -> (String, Bool, String) {
        guard let a = busyLoop() else { return ("cpu-limit-holds-the-amount", false, "could not start a busy loop") }
        defer { end(a) }
        let limiter = CPULimiter()
        // the limiter narrows toward the amount a step a second, so it settles sooner on a quick Mac than on a busy test
        // machine (a CI runner read 0.69 and 0.90 at a fixed 4 seconds, 25 November 2026). Each second's use wanders on
        // a busy runner, and each step answers the last second's, so one second high is followed by one low (main's CI
        // passed on single seconds from 0.38 to 0.63, and on 30 November 2026 a fresh group never had two seconds in a
        // row in range in 20 seconds). So the process's own CPU time is read every half second, and it holds the amount
        // when what it used over the last 4 seconds is within the level's range, where a high second and the low one
        // after it cancel out, and no half second of those 4 is more than 0.35 core from the amount, so a limit that
        // swings (0.9 core one second, 0.1 the next) doesn't pass on its average: a whole-second read can straddle the
        // limiter's own second, half high and half low, but each second has a half second that doesn't. Nothing is
        // counted from its first 4 seconds: the first measurement only starts the count, and each step after it at most
        // halves or doubles the share (CPULimiter.nextShare), so from full speed it takes until about then to narrow to
        // Barely running, and a window across the narrowing reads between the two (0.29 to 0.61 on this Mac when it was
        // counted). Up to 20 seconds; it says how long it took, and the share the limiter had set (100% means it was
        // not holding the process back: the Mac gave it less than the amount).
        //
        // A half second outside the band is allowed for as far as the limiter running late explains it: on 1 December
        // 2026 a CI runner read one half second at 0.97 core and another at 1.00, 18 seconds or more into a phase, with
        // the 4 seconds' use in range and the share at 11 and 13%. The limiter stops and continues the process from its
        // own thread, so while that thread doesn't run the process stays as it was, running or stopped (with its thread
        // starved on purpose, it went up to 1.95 s without a cycle on this Mac). The limiter records when its cycle was
        // overdue, and when a stop ran late (CPULimiter.overdue, each stretch once: on CI processes ran 20 to 45 ms past
        // their stops while the cycles came on time; 7 December 2026, a half second at 1.00 core with nothing recorded),
        // and it says for how long in the 4 seconds it counted, so a run shows whether the limiter's lateness is what
        // moved the reading. The check reads the clock on both sides of each CPU-time read, so it knows
        // how long each read took. A second of either can move a half second's reading by 2 core at most, all running
        // or all stopped, so a half second is allowed only as far beyond the band as twice that time. Being late is
        // routine on a runner (its first run of this check found the cycle overdue in nearly every half second), so a
        // half second inside the band needs nothing allowed. A window with half or more of its half seconds allowed for
        // doesn't count: a limit that swings is outside the band in every one.
        let warmUp = 4.0, window = 4.0, step = 0.5, swing = 0.35
        let reads = Int((window / step).rounded())
        struct Reading {
            var used = -1.0, seconds = 0.0, share = -1.0, steady = false, widest = 0.0, gone: String? = nil
            var allowed = 0, overdue = 0.0, reading = 0.0, outside = false, late = 0.0, starved = false
        }
        // times from the clock that only moves forward (systemUptime), not the wall clock, and how long the read took
        struct Read { var at: TimeInterval, cpu: Double, took: TimeInterval }
        // Not limiting (the share at 100%) while the loop uses less than the amount: the Mac gave it less than the amount
        // (on a busy Mac it can for a minute), so the limit can't have been exceeded and can't be seen holding either. Then
        // what the check asks is that the loop never goes above the amount's range, and still runs, so a limiter that lets
        // it through, or stops it, still fails; a half second below the band, which a busy Mac causes, isn't counted.
        func settle(_ key: String, _ p: Process, amount: Double, _ fits: (Double) -> Bool, _ fitsStarved: (Double) -> Bool) -> Reading {
            var times: [Read] = [], r = Reading()
            func rate(_ a: Read, _ b: Read) -> Double { (b.cpu - a.cpu) / max(0.001, b.at - a.at) }
            let start = ProcessInfo.processInfo.systemUptime
            for _ in 1...Int((20 / step).rounded()) {
                Thread.sleep(forTimeInterval: step)
                r.seconds = ProcessInfo.processInfo.systemUptime - start
                guard r.seconds >= warmUp else { continue }
                let before = ProcessInfo.processInfo.systemUptime
                guard let u = Proc.usage(p.processIdentifier) else { r.gone = "the busy loop had gone"; return r }
                let after = ProcessInfo.processInfo.systemUptime
                times.append(Read(at: after, cpu: u.cpuSeconds, took: after - before))
                guard times.count > reads else { continue }
                let span = Array(times.suffix(reads + 1)), overdue = limiter.overdue
                r.allowed = 0; r.overdue = 0; r.reading = 0; r.outside = false
                let starved = (limiter.snapshot[key]?.share ?? 0) >= 0.99 && rate(span[0], span[reads]) < amount
                r.late = overdue.reduce(0.0) { $0 + max(0, min($1.to, span[reads].at) - max($1.from, span[0].at)) }
                var worst = 0.0
                for (a, b) in zip(span, span.dropFirst()) {
                    let x = rate(a, b), beyond = (starved ? x - amount : abs(x - amount)) - swing
                    guard beyond > 1e-9 else { continue }   // 0.55 at Barely running is 0.35000000000000003 off
                    let late = overdue.reduce(0.0) { $0 + max(0, min($1.to, b.at) - max($1.from, a.at)) }
                    let unexplained = beyond - 2 * (late + a.took + b.took)
                    if unexplained <= 0 {
                        r.allowed += 1; r.overdue += late; r.reading += a.took + b.took
                    } else if !r.outside || unexplained > worst {
                        worst = unexplained; r.widest = x; r.outside = true
                    }
                }
                r.used = rate(span[0], span[reads])
                r.steady = !r.outside && r.allowed * 2 < reads
                r.share = limiter.snapshot[key]?.share ?? -1
                r.starved = starved
                if (starved ? fitsStarved(r.used) : fits(r.used)) && r.steady { return r }
            }
            return r
        }
        let barelyFits = { (u: Double) in u > 0 && u < 0.35 }, slowFits = { (u: Double) in abs(u - 0.5) < 0.15 }
        let slowFitsStarved = { (u: Double) in u > 0 && u < 0.65 }
        let pid = a.processIdentifier
        limiter.set("a", pids: [pid], trust: nil, root: pid, level: .barely)
        let barely = settle("a", a, amount: 0.2, barelyFits, barelyFits)
        limiter.set("a", pids: [pid], trust: nil, root: pid, level: .slow)
        let change = settle("a", a, amount: 0.5, slowFits, slowFitsStarved)
        limiter.remove("a")
        // ended before the fresh group starts: let go, it would keep a core busy beside it (on 30 November 2026 it
        // still ran while the fresh group read 0.30 core on a CI runner)
        end(a)
        var fresh = Reading(gone: "could not start a second busy loop")
        if let b = busyLoop() {
            let bp = b.processIdentifier
            limiter.set("b", pids: [bp], trust: nil, root: bp, level: .slow)
            fresh = settle("b", b, amount: 0.5, slowFits, slowFitsStarved)
            limiter.remove("b")
            end(b)
        }
        func holds(_ r: Reading, _ fits: (Double) -> Bool, _ fitsStarved: (Double) -> Bool) -> Bool { (r.starved ? fitsStarved(r.used) : fits(r.used)) && r.steady }
        let ok = holds(barely, barelyFits, barelyFits) && holds(change, slowFits, slowFitsStarved) && holds(fresh, slowFits, slowFitsStarved)
        func say(_ r: Reading) -> String {
            let after = String(format: " after %.1f s", r.seconds)
            if let g = r.gone { return "no reading: " + g + (r.seconds > 0 ? after : "") }
            let why = [r.overdue > 0 ? String(format: "the limiter %.2f s overdue", r.overdue) : nil,
                       r.reading >= 0.01 ? String(format: "the check's reading taking %.2f s", r.reading) : nil]
                .compactMap { $0 }.joined(separator: " and ")
            return String(format: "%.2f core over %g s,", r.used, window) + after
                + (r.allowed == 0 ? "" : ", allowing \(r.allowed) half second\(r.allowed == 1 ? "" : "s") outside the band for " + why)
                + (r.outside ? String(format: ", one half second at %.2f", r.widest) + (r.allowed == 0 ? "" : " beyond that")
                   : r.steady ? "" : ", too many half seconds needing allowance to judge")
                + (r.starved ? ", the Mac gave it less than the amount (judged only as not above it)" : "")
                + (r.share < 0 ? "" : ", the limiter set to run it " + String(format: "%.0f", r.share * 100) + "% of the time")
                + String(format: " and recorded late for %.2f s of those 4", r.late)
        }
        return ("cpu-limit-holds-the-amount", ok,
                "Barely running \(say(barely)); then Slow and steady \(say(change)); a fresh group at Slow and steady \(say(fresh))")
    }
}
