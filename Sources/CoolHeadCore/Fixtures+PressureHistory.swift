import Foundation

/// Checks for the memory history and the gate (see PressureHistory and MemoryGate): a record kept on this Mac only, for one
/// stated purpose.
extension Fixture {
    static func mac(_ pressure: String, swappedMB: Double?) -> MacState {
        var s = MacState(); s.memoryPressure = pressure; s.swapUsedMB = 2000; s.swapTotalMB = 3072; s.swappedOutMB = swappedMB
        return s
    }
    static let chromeHeavy = [MemGroup(key: "c", name: "Google Chrome", kind: .browser, bundle: "/Applications/Google Chrome.app", bytes: 5_500_000_000, count: 41)]

    static func pressureHistoryChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        typealias E = PressureHistory.Episode
        let t0 = now.addingTimeInterval(-3600)
        func dateAfter(_ s: Double) -> Date { t0.addingTimeInterval(s) }

        // the gate: macOS has said so for a minute, and memory is being moved to disk now
        let gate = [MemoryGate.slowed(mac("warning", swappedMB: 400), tightSince: dateAfter(0), now: dateAfter(30)),
                    MemoryGate.slowed(mac("warning", swappedMB: 40), tightSince: dateAfter(0), now: dateAfter(90)),
                    MemoryGate.slowed(mac("warning", swappedMB: 400), tightSince: dateAfter(0), now: dateAfter(90)),
                    MemoryGate.slowed(mac("critical", swappedMB: 400), tightSince: dateAfter(0), now: dateAfter(90)),
                    MemoryGate.slowed(mac("normal", swappedMB: 1400), tightSince: nil, now: dateAfter(90)),
                    MemoryGate.slowed(mac("warning", swappedMB: nil), tightSince: dateAfter(0), now: dateAfter(90))]
        review.append(("memory-gate", gate == [false, false, true, true, false, false],
                       "30 s with 400 MB moved, 90 s with 40 MB, 90 s with 400 MB, critical, normal with 1.4 GB, not yet measured: \(gate)"))

        // spells: a short one isn't kept; two close together are one; the peak rises; it ends after 2 minutes fine
        var short: [E] = []
        for s in stride(from: 0.0, through: 40, by: 10) { PressureHistory.note(&short, tight: .warning, slowed: false, top: .chrome, swapOutPages: 100, now: dateAfter(s)) }
        for s in stride(from: 50.0, through: 200, by: 10) { PressureHistory.note(&short, tight: nil, slowed: false, top: nil, swapOutPages: 100, now: dateAfter(s)) }
        var list: [E] = []
        var saves = 0
        func tick(_ s: Double, _ level: E.Level?, slowed: Bool = false, pages: UInt64 = 1000) {
            if PressureHistory.note(&list, tight: level, slowed: slowed, top: level == nil ? nil : .chrome, swapOutPages: pages, pageSize: 16384, now: dateAfter(s)) { saves += 1 }
        }
        for s in stride(from: 0.0, to: 300, by: 10) { tick(s, .warning, slowed: s >= 90, pages: 1000 + UInt64(s)) }
        for s in stride(from: 300.0, to: 420, by: 10) { tick(s, nil) }       // fine for 2 minutes: ends at 290
        for s in stride(from: 480.0, to: 600, by: 10) { tick(s, .critical, slowed: true, pages: 1600) }   // 3 minutes later: continues it
        let one = list.count == 1 ? list[0] : nil
        for s in stride(from: 600.0, to: 740, by: 10) { tick(s, nil) }
        let ended = list.first?.end == dateAfter(590)
        review.append(("pressure-episodes", short.isEmpty && one?.peak == .critical && one?.slowed == true && one?.top == .chrome
                       && one?.movedMB == Double(600) * 16384 / 1_048_576 && ended && saves >= 4 && saves <= 8,
                       "short spell kept \(!short.isEmpty); one spell \(one != nil), peak \(one.map { "\($0.peak)" } ?? "-"), moved \(one?.movedMB ?? 0) MB; ended at 590 \(ended); saved \(saves) times"))

        // the minutes memory slowed the Mac, between slowed readings: slowed from 90 to 290 (200 seconds between the first
        // and last), then fine, then slowed again from 480 to 590 in the same spell (110); the gap from 290 to 480 isn't
        // counted, so 310 of 590 seconds. A spell saved before the count reads back and counts whole, and goes on counting
        // whole once slowed.
        let slowedRight = one?.slowedSeconds == 310 && one?.seconds == 590 && one?.slowedTime == 310
        let oldJSON = #"[{"start":0,"last":600,"end":600,"peak":1,"slowed":true,"top":"chrome","movedMB":0}]"#
        let oldRead = try? JSONDecoder().decode([E].self, from: Data(oldJSON.utf8))
        var oldOpen = [E(start: dateAfter(0), last: dateAfter(100), end: nil, peak: .warning, slowed: true, top: .chrome, startPages: nil)]
        PressureHistory.note(&oldOpen, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(110))
        var lateSlowed: [E] = []
        PressureHistory.note(&lateSlowed, tight: .warning, slowed: false, top: .chrome, swapOutPages: nil, now: dateAfter(0))
        PressureHistory.note(&lateSlowed, tight: .warning, slowed: false, top: .chrome, swapOutPages: nil, now: dateAfter(10))
        PressureHistory.note(&lateSlowed, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(20))
        PressureHistory.note(&lateSlowed, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(30))
        PressureHistory.note(&lateSlowed, tight: .warning, slowed: false, top: .chrome, swapOutPages: nil, now: dateAfter(40))
        // slowed from its first reading, then tight but not slowed: 50 of 200 seconds, not the whole spell
        var slowedFirst: [E] = []
        for x in stride(from: 0.0, through: 200, by: 10) { PressureHistory.note(&slowedFirst, tight: .warning, slowed: x <= 50, top: .chrome, swapOutPages: nil, now: dateAfter(x)) }
        // memory fine between two slowed readings: only the time from 30 to 40 counts
        var fineBetween: [E] = []
        for (x, t) in [(0.0, true), (10, false), (20, false), (30, true), (40, true)] {
            PressureHistory.note(&fineBetween, tight: t ? .warning : nil, slowed: t, top: .chrome, swapOutPages: nil, now: dateAfter(x))
        }
        // readings 35 seconds apart (macOS delaying the timer), every one slowed, for about 10 minutes: all of it counts;
        // 3 minutes apart (the Mac asleep between): none of the gap does
        var spaced: [E] = [], asleepBetween: [E] = []
        for x in stride(from: 0.0, through: 595, by: 35) { PressureHistory.note(&spaced, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(x)) }
        for x in [0.0, 10, 190, 200] { PressureHistory.note(&asleepBetween, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(x)) }
        // Cool Head quit and opened again 15 seconds later: the spell goes on, and the time it was not running is not counted
        var relaunched: [E] = []
        for x in stride(from: 0.0, through: 100, by: 10) { PressureHistory.note(&relaunched, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(x)) }
        PressureHistory.closeOpen(&relaunched, now: dateAfter(105))
        for x in [115.0, 125] { PressureHistory.note(&relaunched, tight: .warning, slowed: true, top: .chrome, swapOutPages: nil, now: dateAfter(x)) }
        review.append(("pressure-slowed-minutes", slowedRight && slowedFirst.first?.slowedTime == 50 && fineBetween.first?.slowedSeconds == 10
                       && spaced.first?.slowedSeconds == 595 && asleepBetween.first?.slowedSeconds == 20 && relaunched.count == 1 && relaunched.first?.slowedSeconds == 110 && oldRead?.first?.slowedSeconds == nil && oldRead?.first?.slowedTime == 600
                       && oldOpen.first?.slowedSeconds == nil && lateSlowed.first?.slowedSeconds == 10,
                       "slowed \(one?.slowedSeconds ?? -1) of \(one?.seconds ?? -1) s; an old spell read back \(oldRead != nil), counts \(oldRead?.first?.slowedTime ?? -1) s; old open spell still whole \(oldOpen.first?.slowedSeconds == nil); slowed from the third reading \(lateSlowed.first?.slowedSeconds ?? -1) s; slowed from the first \(slowedFirst.first?.slowedTime ?? -1) of \(slowedFirst.first?.seconds ?? -1) s; fine between \(fineBetween.first?.slowedSeconds ?? -1); 35 s apart \(spaced.first?.slowedSeconds ?? -1); asleep between \(asleepBetween.first?.slowedSeconds ?? -1); relaunched \(relaunched.first?.slowedSeconds ?? -1) in \(relaunched.count) spell"))

        // a spell left open by a crash ends when it was last seen; old ones go after 30 days, and at most 500 are kept
        var crashed = [E(start: dateAfter(0), last: dateAfter(200), end: nil, peak: .warning, slowed: true, top: .app, startPages: nil)]
        PressureHistory.closeOpen(&crashed, now: dateAfter(5000))
        func pastEpisode(hoursAgo: Double) -> E {
            let start = now.addingTimeInterval(-hoursAgo * 3600 - 600), end = now.addingTimeInterval(-hoursAgo * 3600 - 300)
            return E(start: start, last: end, end: end, peak: .warning, slowed: true, top: .app, startPages: nil)
        }
        var many: [E] = [pastEpisode(hoursAgo: 40 * 24)]
        for i in stride(from: 519, through: 0, by: -1) { many.append(pastEpisode(hoursAgo: Double(i))) }
        PressureHistory.prune(&many, now: now)
        review.append(("pressure-retention", crashed.first?.end == dateAfter(200) && many.count == PressureHistory.maxEpisodes
                       && many.allSatisfy { now.timeIntervalSince($0.start) < 30 * 24 * 3600 },
                       "crashed spell ended at its last sighting \(crashed.first?.end == dateAfter(200)); kept \(many.count), none older than 30 days"))

        // the week line: only spells that slowed the Mac, in the last 7 days
        func episode(_ daysAgo: Double, _ minutes: Double, _ top: E.Top, slowed: Bool = true, slowedMinutes: Double? = nil) -> E {
            let s = now.addingTimeInterval(-daysAgo * 24 * 3600)
            return E(start: s, last: s.addingTimeInterval(minutes * 60), end: s.addingTimeInterval(minutes * 60), peak: .warning, slowed: slowed, top: top, startPages: nil,
                     slowedSeconds: slowedMinutes.map { $0 * 60 })
        }
        // a long tight spell with a few slowed minutes: the week says the slowed minutes, and the whole spell only as tight
        let wLong = PressureHistory.week([episode(1, 300, .chrome, slowedMinutes: 6), episode(2, 600, .chrome, slowedMinutes: 9)], now: now)
        // slowed for seconds: "less than a minute", never "about 1 minute"
        let wBrief = PressureHistory.week([episode(1, 30, .chrome, slowedMinutes: 10.0 / 60), episode(2, 30, .chrome, slowedMinutes: 10.0 / 60)], now: now)
        let wBrief1 = PressureHistory.week([episode(1, 30, .chrome, slowedMinutes: 10.0 / 60)], now: now)
        let briefCard = MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now, context: MemoryContext(slowed: true, week: wBrief), tabMemoryOn: false)
        review.append(("pressure-week-slowed-only", wLong.count == 2 && wLong.minutes == 15 && wLong.tightMinutes == 900
                       && PressureHistory.weekLine(wLong) == "Memory slowed your Mac 2 times this week, about 15 minutes in all."
                       && PressureHistory.weekLine(wBrief) == "Memory slowed your Mac 2 times this week, less than a minute in all."
                       && PressureHistory.weekLine(wBrief1) == "Memory slowed your Mac once this week, for less than a minute."
                       && wBrief.tightMinutes == 60 && briefCard.explanation.contains("for less than a minute in total"),
                       "\(wLong.minutes) slowed minutes, \(wLong.tightMinutes) tight: " + PressureHistory.weekLine(wLong) + " | " + PressureHistory.weekLine(wBrief)
                       + " | " + PressureHistory.weekLine(wBrief1) + " | " + briefCard.explanation))
        let w3 = PressureHistory.week(PressureHistory.sample(now: now), now: now)
        let w1 = PressureHistory.week([episode(2, 12.4, .chrome), episode(3, 30, .chrome, slowed: false), episode(9, 50, .chrome)], now: now)
        let w0 = PressureHistory.week([], now: now)
        // tight but never slowed by the gate (the 23 November state): said as tight, never as "hasn't slowed"
        let wTight = PressureHistory.week([episode(1, 16, .chrome, slowed: false), episode(3, 30, .chrome, slowed: false)], now: now)
        let wTight1 = PressureHistory.week([episode(1, 16, .chrome, slowed: false)], now: now)
        let lines = [PressureHistory.weekLine(w3), PressureHistory.chromeLine(w3) ?? "-", PressureHistory.weekLine(w1), PressureHistory.chromeLine(w1) ?? "-",
                     PressureHistory.weekLine(w0), PressureHistory.chromeLine(w0) ?? "-", PressureHistory.weekLine(wTight), PressureHistory.chromeLine(wTight) ?? "-",
                     PressureHistory.weekLine(wTight1)]
        review.append(("pressure-week-line", lines == ["Memory slowed your Mac 3 times this week, about 40 minutes in all.", "Chrome was using the most memory in 2 of them.",
                                                       "Memory slowed your Mac once this week, for about 12 minutes.", "Chrome was using the most memory.",
                                                       "Memory was not tight this week.", "-", "Memory was tight 2 times this week, about 46 minutes in all.", "-",
                                                       "Memory was tight once this week, for about 16 minutes."], lines.joined(separator: " | ")))

        // a screenshot never reads this Mac's saved spells: made-up ones, or none
        var reads = 0
        let own = [episode(1, 16, .chrome)], saved: () -> [E] = { reads += 1; return own }
        let shot = PressureHistory.forPage(madeUp: false, screenshot: true, saved: saved)
        let made = PressureHistory.forPage(madeUp: true, screenshot: true, saved: saved).count
        let unread = reads
        let live = PressureHistory.forPage(madeUp: false, screenshot: false, saved: saved)
        review.append(("pressure-screenshot-made-up", shot.isEmpty && made == 3 && unread == 0 && live == own && reads == 1,
                       "screenshot \(shot.count), made up \(made), reads in screenshots \(unread), live \(live.count)"))

        // saved in Cool Head's preferences and read back, with no names in it
        let suite = "coolhead-selftest-pressure"
        let d = UserDefaults(suiteName: suite)!
        PressureHistory.save(PressureHistory.sample(now: now), d, now: now)
        let back = PressureHistory.load(d)
        let json = d.data(forKey: PressureHistory.key).map { String(decoding: $0, as: UTF8.self) } ?? ""
        d.removePersistentDomain(forName: suite)
        review.append(("pressure-saved", back == PressureHistory.sample(now: now) && !json.contains("Google") && !json.contains("Chrome") && json.contains("\"chrome\""),
                       "\(back.count) spells read back; \(json.count) characters, no app names"))

        // no calm card: Chrome using the most, macOS says warning, nothing moved to disk, the gate not met. That state slowed
        // a Mac badly on 23 November 2026 while the card was green, so Chrome gets the card every app gets, which needs a look
        let unmoved = MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 0), now: now, context: MemoryContext(slowed: false), tabMemoryOn: false)
        let slackUnmoved = MemoryAdvice.card([MemGroup(key: "s", name: "Slack", kind: .app, bundle: "/Applications/Slack.app", bytes: 3_000_000_000, count: 5)],
                                             mac: mac("warning", swappedMB: 0), now: now, context: MemoryContext(slowed: false))
        review.append(("memory-chrome-warning-unmoved", unmoved.state == .unknown && unmoved.headline.contains("Google Chrome uses the most")
                       && unmoved.fixes.first?.recommended == true && slackUnmoved.state == .unknown,
                       unmoved.headline + " " + unmoved.explanation))

        // the week on Chrome's card: from the second time this week
        let twice = MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now,
                                      context: MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2)), tabMemoryOn: false)
        let once = MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now,
                                     context: MemoryContext(slowed: true, week: PressureHistory.Week(count: 1, minutes: 12, chromeCount: 1)), tabMemoryOn: false)
        review.append(("memory-chrome-week", twice.explanation.hasSuffix("Full memory slowed your Mac 3 times this week, for about 40 minutes in total, so it will probably happen again.")
                       && !once.explanation.contains("this week"), twice.explanation))

        // trusting the biggest user never calms the memory card, at warning or critical: a trusted app's tight memory showed
        // green on 23 November 2026 while the Mac was slowed. The trusted list is a throwaway set, never the app's own.
        let trustSuite = "coolhead.selftest.\(UUID().uuidString)"
        let savedTrust = Trust.defaults
        if let d = UserDefaults(suiteName: trustSuite) { Trust.defaults = d }
        Trust.add("app:com.example.chat", name: "Chat")
        func memoryCard(_ level: String) -> LiveCard {
            var c = LiveCard(id: "memory-\(level)", pid: nil, card: unmoved, details: [])
            c.causeKey = "memory"; c.trustKey = "app:com.example.chat"; c.trustName = "Chat"; c.trusted = true
            Watcher.applyMemoryTrust(&c, critical: level == "critical")
            return c
        }
        let tight = memoryCard("warning"), veryTight = memoryCard("critical")
        Trust.defaults = savedTrust
        UserDefaults.standard.removePersistentDomain(forName: trustSuite)
        let w = Watcher()
        review.append(("memory-trust-never-calms", !tight.trusted && tight.trustNote == "You trust Chat, but your Mac's memory is almost full." && w.signs([tight]).memoryTight
                       && !veryTight.trusted && veryTight.trustNote == "You trust Chat, but your Mac's memory is full." && w.signs([veryTight]).memoryCritical,
                       (tight.trustNote ?? "no note") + " | " + (veryTight.trustNote ?? "no note")))

        // the first look: no "All calm" before the first full reading (an update relaunch opened the panel 1.5 seconds in,
        // on 23 November 2026, and said all was calm), nor while a program busy since then can't be judged yet, at most a
        // minute; one busy later doesn't hold it. Screenshots skip it unless they ask for it.
        let none: [String: String] = [:], t1 = now.addingTimeInterval(10)
        let quiet = Watcher(), busy = Watcher(), capped = Watcher()
        let steps = [quiet.noteSample(dt: 0, busySince: [], now: now, environment: none), quiet.noteSample(dt: 10, busySince: [], now: t1, environment: none),
                     busy.noteSample(dt: 0, busySince: [], now: now, environment: none), busy.noteSample(dt: 10, busySince: [now, t1], now: t1, environment: none),
                     busy.noteSample(dt: 10, busySince: [t1, t1.addingTimeInterval(20)], now: t1.addingTimeInterval(30), environment: none),
                     busy.noteSample(dt: 10, busySince: [t1.addingTimeInterval(20)], now: t1.addingTimeInterval(40), environment: none),
                     capped.noteSample(dt: 10, busySince: [t1], now: t1, environment: none),
                     capped.noteSample(dt: 10, busySince: [t1], now: t1.addingTimeInterval(60), environment: none)]
        let shots = [Watcher().noteSample(dt: 0, busySince: [], now: now, environment: ["COOLHEAD_SNAPSHOT": "/tmp/p"]).over,
                     Watcher().noteSample(dt: 0, busySince: [], now: now, environment: ["COOLHEAD_SNAPSHOT": "/tmp/p", "COOLHEAD_SNAPSHOT_FIRSTLOOK": "1"]).over]
        let want: [(Bool, Int)] = [(false, 0), (true, 0), (false, 0), (false, 2), (false, 1), (true, 0), (false, 1), (true, 1)]
        let stepsOK = steps.count == want.count && zip(steps, want).allSatisfy { $0.over == $1.0 && $0.judging == $1.1 }
        // setting the clock back can't stretch it: the eighth full reading ends it whatever the clock says
        let stuck = Watcher()
        let counted = (0..<8).map { _ in stuck.noteSample(dt: 10, busySince: [t1], now: t1, environment: none).over }
        // what ends it, once: a reading that's over ends it, and a later one can't bring it back
        let shown = Watcher()
        shown.applyLook((false, 2)); let waiting = (shown.firstLook, shown.firstLookJudging)
        shown.applyLook((true, 0)); let lookEnded = shown.firstLook
        shown.applyLook((false, 1)); let stays = (shown.firstLook, shown.firstLookJudging)
        // what counts as busy: half a core or half the graphics chip, never Cool Head itself
        var hog = Watcher.Track(cpu: 0, written: 0); hog.cores = 0.6; hog.busySince = t1
        var drawing = Watcher.Track(cpu: 0, written: 0); drawing.gpu = 0.6; drawing.busySince = now
        var idle = Watcher.Track(cpu: 0, written: 0); idle.cores = 0.1
        let busyList = Watcher.busySince([10: hog, 11: drawing, 12: idle, 99: hog], me: 99).sorted()
        // a warm Mac while the first look watches a busy program: never "nothing is working hard"
        let heat = [Watcher.heatExplained(cards: false, look: (false, 1)), Watcher.heatExplained(cards: false, look: (true, 1)),
                    Watcher.heatExplained(cards: false, look: (false, 0)), Watcher.heatExplained(cards: true, look: (true, 0))]
        let wiringOK = heat == [true, false, false, true] && counted == [false, false, false, false, false, false, false, true] && waiting == (true, 2) && !lookEnded && stays == (false, 0)
            && busyList == [now, t1]
        review.append(("first-look", w.firstLook && stepsOK && shots == [true, false] && wiringOK,
                       "starts looking \(w.firstLook); steps \(steps.map { "\($0.over)/\($0.judging)" }); screenshots \(shots); by count \(counted); applied \(waiting) \(lookEnded) \(stays); busy \(busyList.count)"))
        return review
    }

    static func pressureHistorySamples(_ now: Date) -> [(String, Card)] {
        [("memory-chrome-warning-unmoved", MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 0), now: now, context: MemoryContext(slowed: false), tabMemoryOn: false)),
         ("memory-chrome-week", MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now,
                                                  context: MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2)), tabMemoryOn: false))]
    }
}
