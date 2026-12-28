import Foundation

/// Checks for how the panel lays out its cards (Triage.swift): the one action at the top, the rest to act on as rows,
/// everything monitored folded into one line with copies of one program together, the header's count, and the
/// bar back to the cards.
extension Fixture {
    /// No cards of its own: it lays out the others.
    static func triageSamples(_ now: Date) -> [(String, Card)] { [] }

    /// The panel in the state of 1 December 2026, made up: three Swift compilers building (one writing its output),
    /// nehelper stuck for two days, memory almost full with Chrome using the most, and test tools that crashed 48 times.
    /// Screenshots show it with COOLHEAD_SNAPSHOT_SCENE=triage, so they never show this Mac's own processes.
    public static func triageScene(_ now: Date) -> [LiveCard] {
        let swiftc = "/Library/Developer/CommandLineTools/usr/bin/swift-frontend"
        func compiler(_ pid: pid_t, _ minutes: Double) -> LiveCard {
            let start = now.addingTimeInterval(-minutes * 60)
            let e = Evidence(pid: pid, name: "swift-frontend", path: swiftc, args: [], cwd: nil, start: start, mine: true, coresNow: 1.0,
                             coresAverage: 1.0, performanceShare: nil, memoryBytes: 500_000_000, ancestors: [], writing: [], locks: [],
                             progress: nil, bytesWrittenDuringSample: 2_000_000, lastOutput: now, lastLine: nil, savesAsItGoes: false, workStart: start)
            return LiveCard(id: "pid-\(pid)", pid: pid, card: Card.make(e, now: now, busySince: start), details: [])
        }
        let ne = macOSProcess("nehelper", "/usr/libexec/nehelper", start: now.addingTimeInterval(-3 * 86400), cores: 0.6)
        let stuck = Card.make(ne, now: now, busySince: now.addingTimeInterval(-2 * 86400 - 3600),
                              background: .init(stuck: .init(since: now.addingTimeInterval(-2 * 86400 - 3600), afterRestart: false)))
        var memory = LiveCard.sample("memory-warning", MemoryAdvice.card(
            [MemGroup(key: "o", name: "Ollama", kind: .app, bundle: "/Applications/Ollama.app", bytes: 6_000_000_000, count: 2)] + chromeHeavy,
            mac: mac("warning", swappedMB: 600), now: now, models: [.init(name: "llama3", bytes: 5_000_000_000)], tabMemoryOn: false))
        memory.causeKey = "memory"
        return [compiler(90001, 4), compiler(90002, 3), compiler(90003, 12),
                LiveCard(id: "pid-90004", pid: 90004, card: stuck, details: []), memory]
            + CrashLoops.testToolsCard([("Google Chrome for Testing", 48)])
    }

    static func triageChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let never: (LiveCard) -> Bool = { _ in false }
        func ids(_ cs: [LiveCard]) -> String { cs.map(\.id).joined(separator: ",") }

        // the scene: memory's one click at the top, nehelper's restart as a row, and the compilers (one line for all
        // three) and the test tools monitored
        let scene = triageScene(now)
        let p = Triage.plan(scene, cooled: never)
        let bar = Triage.bar(p, cooled: never) ?? "none"
        let leadTitle = p.lead?.card.recommended?.title ?? "none"
        review.append(("triage-scene",
                       p.lead?.id == "memory-warning" && p.lead?.card.recommended?.doer == .coolHead && ids(p.rows) == "pid-90004"
                       && p.expected.map(\.count) == [3, 1] && p.toActOn == 2 && bar == "Do this first: \(leadTitle)"
                       && Triage.copies(p.expected[0]) == "One of 3 copies of swift-frontend running now; the other 2 look the same.",
                       "lead \(p.lead?.id ?? "none") (\(leadTitle)), rows \(ids(p.rows)), expected \(p.expected.map { ids($0) }), bar \(bar), copies \(p.expected.first.flatMap(Triage.copies) ?? "none")"))

        // with no one click to press, there is no lead: the stuck card is a row, and the bar names its task
        let alone = Triage.plan([scene[3]], cooled: never)
        let task = scene[3].card.recommended
        review.append(("triage-no-one-click", alone.lead == nil && ids(alone.rows) == "pid-90004" && task?.doer == .you
                       && Triage.bar(alone, cooled: never) == "To do: \(task?.title ?? "?")",
                       "lead \(alone.lead?.id ?? "none"), rows \(ids(alone.rows)), task \(task?.title ?? "none"), bar \(Triage.bar(alone, cooled: never) ?? "none")"))

        // a warm Mac with nothing working hard ("Let it cool") is monitored: nothing counted, no bar, though
        // it suggests giving it air; the busy form adds heat, so it's to act on until it runs cooler
        let warm = Dictionary(uniqueKeysWithValues: warmLiveSamples(now))
        var warmLine = "no warm samples"
        if let calm = warm["warm-calm"], let busy = warm["warm-together"] {
            let c = Triage.plan([calm], cooled: never), b = Triage.plan([busy], cooled: never), eased = Triage.plan([busy], cooled: { _ in true })
            review.append(("triage-let-it-cool", calm.card.recommended != nil && c.toActOn == 0 && Triage.bar(c, cooled: never) == nil && c.expected.count == 1
                           && b.toActOn == 1 && eased.toActOn == 0,
                           "calm: recommends \(calm.card.recommended?.title ?? "nothing"), to act on \(c.toActOn), bar \(Triage.bar(c, cooled: never) ?? "none"); busy: \(b.toActOn), cooled \(eased.toActOn)"))
            // dealt with while the panel is open (its programs run cooler), the busy card keeps its row until the panel
            // closes, so its note stays in view; it's no longer counted, and the bar no longer calls anyone back to it
            let held = Triage.plan([busy], cooled: { _ in true }, held: [busy.id])
            review.append(("triage-held-in-place", ids(held.rows) == busy.id && held.expected.isEmpty && held.toActOn == 0
                           && Triage.bar(held, cooled: { _ in true }) == nil && eased.rows.isEmpty && eased.expected.count == 1,
                           "held: rows \(ids(held.rows)), to act on \(held.toActOn), bar \(Triage.bar(held, cooled: { _ in true }) ?? "none"); not held: rows \(ids(eased.rows)), expected \(eased.expected.count)"))
            warmLine = ""
        }
        if !warmLine.isEmpty { review.append(("triage-let-it-cool", false, warmLine)) }

        // the most serious one click leads, whichever is given first; a tie goes to the one given first
        let oneClicks = Wording.samples().filter { $0.1.recommended?.doer == .coolHead && $0.1.state == .unknown }.prefix(2)
        if oneClicks.count == 2 {
            let a = LiveCard.sample("a", oneClicks[oneClicks.startIndex].1)
            var b = LiveCard.sample("b", oneClicks[oneClicks.startIndex + 1].1)
            let tie = Triage.plan([a, b], cooled: never).lead?.id
            b.serious = true
            let red = Triage.plan([a, b], cooled: never)
            review.append(("triage-serious-leads", tie == "a" && red.lead?.id == "b" && ids(red.rows) == "a",
                           "tie \(tie ?? "none"); b red: lead \(red.lead?.id ?? "none"), rows \(ids(red.rows))"))
            // while the panel is open, the card at the top stays there when a more serious one comes
            let stays = Triage.plan([a, b], cooled: never, held: ["a"], heldLead: "a")
            // once the card held at the top has gone, a held row stays a row (moving would lose its note), and a card
            // not yet placed can take the top
            let gone = Triage.plan([a, b], cooled: never, held: ["a", "b", "x"], heldLead: "x")
            let c = LiveCard.sample("c", oneClicks[oneClicks.startIndex].1)
            let fresh = Triage.plan([a, b, c], cooled: never, held: ["a", "b", "x"], heldLead: "x")
            review.append(("triage-held-lead", stays.lead?.id == "a" && ids(stays.rows) == "b" && stays.toActOn == 2
                           && gone.lead == nil && ids(gone.rows) == "b,a" && fresh.lead?.id == "c",
                           "held a at the top, b red: lead \(stays.lead?.id ?? "none"), rows \(ids(stays.rows)), to act on \(stays.toActOn); "
                           + "top gone: lead \(gone.lead?.id ?? "none"), rows \(ids(gone.rows)); with c new: lead \(fresh.lead?.id ?? "none")"))
        } else { review.append(("triage-serious-leads", false, "fewer than two samples with a one-click recommendation")) }

        // a card whose own verdict says something is wrong is to act on, whatever its state ("It probably forgot to
        // stop.", "The battery drains while plugged in."), unless it's trusted; a calm verdict ("This is normal.",
        // "Let it cool.") is not, on its own
        let all = Wording.samples()
        let hidden = all.filter { Triage.saysAProblem($0.1) && Triage.plan([LiveCard.sample($0.0, $0.1)], cooled: never).toActOn == 0 }.map(\.0)
        let problems = all.filter { Triage.saysAProblem($0.1) && $0.1.state != .stalled }
        let calmOnes = all.filter { $0.1.template?.verdict != nil && !Triage.saysAProblem($0.1) }
        let calmNoFlag = calmOnes.filter { s in
            let c = LiveCard.sample(s.0, s.1)
            return !c.needsLook && Triage.plan([c], cooled: never).toActOn == 0
        }
        var trustedLine = "no sample says a problem in a calm state"
        var trustedOK = false
        if let p = problems.first(where: { $0.1.state != .unknown }) {
            var t = LiveCard.sample(p.0, p.1); t.trusted = true
            trustedOK = Triage.plan([t], cooled: never).toActOn == 0 && Triage.plan([LiveCard.sample(p.0, p.1)], cooled: never).toActOn == 1
            trustedLine = "\(p.0) (\(p.1.state.rawValue)): trusted \(Triage.plan([t], cooled: never).toActOn), not \(Triage.plan([LiveCard.sample(p.0, p.1)], cooled: never).toActOn)"
        }
        // named, so a verdict put on the wrong side of the list is caught: more than usual is to act on, normal is not
        func acts(_ name: String) -> Bool? {
            all.first { $0.0 == name }.map { Triage.plan([LiveCard.sample($0.0, $0.1)], cooled: never).toActOn == 1 }
        }
        let named = ["windowserver-old-electron": true, "power-night-wakes": true, "power-night-upkeep": true, "time-machine-build": false]
        let wrong = named.filter { acts($0.key) != $0.value }.map(\.key).sorted()
        review.append(("triage-verdicts", hidden.isEmpty && !problems.isEmpty && !calmNoFlag.isEmpty && trustedOK && wrong.isEmpty,
                       "\(problems.count) samples say a problem outside a stuck state, hidden: \(hidden.isEmpty ? "none" : hidden.prefix(5).joined(separator: ", ")); "
                       + "\(calmNoFlag.count) of \(calmOnes.count) calm verdicts monitored; \(trustedLine); named samples placed wrongly: \(wrong.isEmpty ? "none" : wrong.joined(separator: ", "))"))

        // Run it cooler, once it runs cooler, is no lead: its option reads Back to full speed there
        if let s = Wording.samples().first(where: { $0.1.recommended?.kind == .cooler && $0.1.state == .unknown }) {
            var c = LiveCard.sample("cool", s.1); c.heatCause = true
            let hot = Triage.plan([c], cooled: never), cooled = Triage.plan([c], cooled: { _ in true })
            review.append(("triage-cooled-not-lead", hot.lead?.id == "cool" && cooled.lead == nil && ids(cooled.rows) == "cool"
                           && Triage.oneClick(c, cooled: true) == nil && Triage.bar(cooled, cooled: { _ in true }) == LakeRule.cardsNeedALook(1),
                           "\(s.0): lead while hot \(hot.lead?.id ?? "none"), while cooled \(cooled.lead?.id ?? "none"), rows \(ids(cooled.rows)), bar \(Triage.bar(cooled, cooled: { _ in true }) ?? "none")"))
        } else { review.append(("triage-cooled-not-lead", false, "no sample recommends Run it cooler")) }

        // copies are grouped only as the same kind of card about the same program in the same state, and only for a
        // process: a card about the Mac, or one with no process, is never grouped
        let other = LiveCard(id: "pid-1", pid: 1, card: scene[3].card, details: [])
        let mixed = Triage.plan([scene[0], other, scene[1]], cooled: never)
        // each with a process of its own, so only the rule under test keeps them apart
        func liveCard(_ id: pid_t, _ card: Card, mac: Bool = false) -> LiveCard {
            var c = LiveCard(id: "pid-\(id)", pid: id, card: card, details: []); c.aboutTheMac = mac; return c
        }
        let base = scene[0].card
        var renamed = base; renamed.names = ["clang"]
        var unkinded = base; unkinded.cardID = nil
        // the same compiler just started, writing nothing yet: the same kind of card in another state
        let fresh = Evidence.sample(name: "swift-frontend", path: "/Library/Developer/CommandLineTools/usr/bin/swift-frontend",
                                    start: now.addingTimeInterval(-60), cores: 1.0, pid: 90010)
        let starting = Card.make(fresh, now: now, busySince: fresh.start)
        let apart: [(String, [LiveCard])] = [
            ("about the Mac", [liveCard(10, base, mac: true), liveCard(11, base, mac: true)]),
            ("no process", [LiveCard.sample("n1", base), LiveCard.sample("n2", base)]),
            ("other names", [liveCard(12, base), liveCard(13, renamed)]),
            ("no kind", [liveCard(14, unkinded), liveCard(15, unkinded)]),
            ("other state", [liveCard(16, base), liveCard(17, starting)])]
        let wrongly = apart.filter { Triage.plan($0.1, cooled: never).expected.count != 2 }.map(\.0)
        let stateMeant = starting.cardID == base.cardID && starting.state != base.state && starting.names == base.names
        review.append(("triage-copies-grouped", mixed.expected.map(\.count) == [2] && ids(mixed.rows) == "pid-1" && wrongly.isEmpty && stateMeant
                       && Triage.copies([scene[0]]) == nil
                       && Triage.copies([scene[0], scene[1]]) == "One of 2 copies of swift-frontend running now; the other one looks the same.",
                       "mixed: expected \(mixed.expected.map { ids($0) }), rows \(ids(mixed.rows)); grouped though apart: \(wrongly.isEmpty ? "none" : wrongly.joined(separator: ", ")); "
                       + "just started: \(starting.cardID ?? "no kind") \(starting.state.rawValue) against \(base.cardID ?? "no kind") \(base.state.rawValue)"))

        // a card that needs a look (busy with no explanation) is to act on even when it carries no verdict to say so
        let unexplained = LiveCard(id: "pid-30", pid: 30, card: Card(state: .unknown, headline: "Something is busy.", explanation: "", fixes: []), details: [])
        review.append(("triage-needs-a-look", unexplained.needsLook && !Triage.saysAProblem(unexplained.card)
                       && Triage.plan([unexplained], cooled: never).toActOn == 1,
                       "needs a look \(unexplained.needsLook), verdict says a problem \(Triage.saysAProblem(unexplained.card)), to act on \(Triage.plan([unexplained], cooled: never).toActOn)"))

        // a red card, or a safety matter, is to act on even when its job is going as it should
        var red = liveCard(20, base), hot = liveCard(21, base)
        red.serious = true; hot.safety = true
        let calmRed = Triage.plan([red], cooled: never), calmHot = Triage.plan([hot], cooled: never)
        review.append(("triage-red-acts", Triage.plan([liveCard(22, base)], cooled: never).toActOn == 0 && calmRed.toActOn == 1 && calmHot.toActOn == 1,
                       "working job: \(Triage.plan([liveCard(22, base)], cooled: never).toActOn), red: \(calmRed.toActOn), safety: \(calmHot.toActOn)"))

        // a card that says only to wait ("Wait a few minutes.", "Let it cool.") is never a cause of heat to act on, even
        // on a warm Mac where it has something to press: nothing counted, no row, no bar, and the heat line doesn't
        // blame it; a card busy with no wait verdict is still to act on, and the heat line blames it
        // (a part's own heat says "Let it cool." too, and is counted for another reason, needing a look; so the check is
        // that the heat flag adds nothing, and that the wait cards without that other reason are not counted at all)
        // chosen by verdict here, not by the rule under test, so a verdict dropped from the rule is still caught
        let waitSamples = all.filter { $0.1.template?.verdict == .waitAFewMinutes || $0.1.template?.verdict == .letItCool }
        let waitVerdicts = Set(waitSamples.compactMap { $0.1.template?.verdict == .waitAFewMinutes ? "wait" : "cool" })
        let waitFlagged: [LiveCard] = waitSamples.map { var c = LiveCard.sample($0.0, $0.1); c.heatCause = true; return c }
        let waitPlain = waitSamples.map { LiveCard.sample($0.0, $0.1) }
        let watcher = Watcher()
        let flagAdds = zip(waitFlagged, waitPlain).filter { Triage.plan([$0], cooled: never).toActOn != Triage.plan([$1], cooled: never).toActOn }.map(\.0.id)
        let calmWaits = waitFlagged.filter { !$0.needsLook && !$0.serious && !$0.safety }
        let calmPlans = calmWaits.map { Triage.plan([$0], cooled: never) }
        var judged = unexplained; judged.heatCause = true
        let waitOK = waitVerdicts == ["wait", "cool"] && !calmWaits.isEmpty && waitFlagged.allSatisfy { !$0.heatCause } && flagAdds.isEmpty
            && calmPlans.allSatisfy { $0.toActOn == 0 && $0.rows.isEmpty && $0.lead == nil && $0.expected.count == 1 && Triage.bar($0, cooled: never) == nil }
            && calmWaits.allSatisfy { !watcher.signs([$0]).addingHeat }
        let judgedOK = judged.heatCause && watcher.signs([judged]).addingHeat
        review.append(("triage-wait-cards", waitOK && judgedOK,
                       "\(waitFlagged.count) wait samples on a warm Mac, \(calmWaits.count) with no other reason to count: to act on \(calmPlans.map { String($0.toActOn) }.joined(separator: ",")); heat flag added a count to: \(flagAdds.isEmpty ? "none" : flagAdds.joined(separator: ", ")); busy with no wait verdict blamed for the heat: \(judgedOK)"))

        // a job within 10 minutes of its own estimate (before it, or after it ran out) ends by itself, so on a warm Mac it
        // is not a cause of heat to act on; further from it, or with no estimate, it is. Made from real job evidence, so
        // the card and the estimate come as the scan makes them.
        func jobHeat(endsInMinutes m: Double?) -> (card: Card, ends: Date?, adds: Bool) {
            let line = now.addingTimeInterval(-60)
            let p = Progress(file: "/tmp/train.log", line: "120/500 epochs", done: 120, total: 500, unit: "epochs",
                             minutesLeft: m.map { $0 + 1 }, lineTime: line)        // the line is a minute old
            let e = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model",
                                    start: line - 3600, cores: 1, progress: p, lastOutput: now)
            let card = Card.make(e, now: now, busySince: line.addingTimeInterval(-3600), warm: true)
            let lc = Watcher.busyCard(e, pid: e.pid, card: card, helper: nil, buildFolder: nil, busySince: line.addingTimeInterval(-3600), now: now, alsoBusy: [], log: [], warm: true)
            return (card, lc.endsBy, lc.heatCause)
        }
        let nearly = [9.0, 11.0, -9.0, -11.0].map { jobHeat(endsInMinutes: $0) }, noEstimate = jobHeat(endsInMinutes: nil)
        let nearlyOK = nearly.map(\.adds) == [false, true, false, true] && noEstimate.adds
            && ([nearly[0], nearly[2]].allSatisfy { $0.card.hasAction && $0.card.state == .working })
            && !Watcher.addsHeat(nearly[1].card, warm: false, endsBy: nearly[1].ends, now: now)
        // the same job under another card that does not say it ends (limited and still adding heat) is not given the grace,
        // however near its estimate
        let limitedHot = Card(state: .unknown, CardTemplate("python3", .busyFor(3600), .stillAddsHeat), fixes: nearly[0].card.fixes)
        let limitedLive = Watcher.busyCard(Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model",
                                                       start: now.addingTimeInterval(-7200), cores: 1,
                                                       progress: Progress(file: "/tmp/train.log", line: "120/500 epochs", done: 120, total: 500, unit: "epochs",
                                                                          minutesLeft: 5, lineTime: now.addingTimeInterval(-60)), lastOutput: now),
                                       pid: 1, card: limitedHot, helper: nil, buildFolder: nil, busySince: nil, now: now, alsoBusy: [], log: [], warm: true)
        let limitedOK = limitedHot.hasAction && limitedLive.endsBy == nil && limitedLive.heatCause
        review.append(("triage-nearly-done", nearlyOK && limitedOK,
                       "warm job ending in 9, 11 minutes, ended 9, 11 minutes ago: adds heat \(nearly.map { String($0.adds) }.joined(separator: ", ")); no estimate \(noEstimate.adds); limited and still hot near its estimate adds heat \(limitedOK); verdicts \(nearly.map { $0.card.template.map { String(describing: $0.verdict) } ?? "none" }.joined(separator: " | "))"))

        // the words: the header's count and the folded line
        let words = [Triage.count(1), Triage.count(3), Triage.monitoringLine(1), Triage.monitoringLine(2)].compactMap { $0 }
        review.append(("triage-words", words == ["1 to act on", "3 to act on", "Monitoring 1 thing", "Monitoring 2 things"]
                       && Triage.count(0) == nil && Triage.bar(Triage.plan([], cooled: never), cooled: never) == nil, words.joined(separator: " | ")))
        return review
    }
}
