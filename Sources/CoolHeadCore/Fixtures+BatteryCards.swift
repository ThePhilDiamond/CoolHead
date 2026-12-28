import Foundation

/// Checks for the cards that show only because a job drains the battery (see BatteryCards): which cards those are, turning
/// them off and on, the low-battery notification's words, and a unit's option and sentence on one.
extension Fixture {
    /// A made-up job that drains the battery (for screenshots: COOLHEAD_SNAPSHOT_SAMPLES).
    static func batteryCardsSamples(_ now: Date) -> [(String, Card)] { [("battery-job", batteryCard(now))] }

    static func batteryCard(_ now: Date, cores: Double = 2, battery: Int? = 80, busyFor: TimeInterval = 3600, warm: Bool = false, game: String? = nil,
                            on: Bool = true, signing: Provenance.Signing = .notRead, path: String = "/usr/bin/python3",
                            grew: MemoryGrowth.Growth? = nil) -> Card {
        let script = path == "/usr/bin/python3"
        let job = Evidence.sample(name: (path as NSString).lastPathComponent, path: path, args: script ? ["python3", "export.py"] : [path],
                                  cwd: "/Users/x/Photo Export", start: now.addingTimeInterval(-2 * 3600), cores: cores)
        return Card.make(job, now: now, busySince: now.addingTimeInterval(-busyFor), warm: warm, gameRunning: game, battery: battery,
                         batteryCards: on, signing: signing, memoryGrowth: grew)
    }

    /// A unit with one option and a sentence for every card.
    final class LeadUnit: EditionUnit {
        let id = "test-lead"
        var option: UnitOption, said: String?
        init(_ option: UnitOption, said: String? = nil) { self.option = option; self.said = said }
        func options(for card: LiveCard, now: Date) -> [Fix] { [Fix.unit(option, title: "Do it", consequence: "Nothing is lost.")] }
        func note(for card: LiveCard, now: Date) -> String? { said }
    }

    static func batteryCardsChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        let tmp = "/private/tmp/x/miner"
        let grew = MemoryGrowth.Growth(from: 1_000_000_000, to: 6_000_000_000, since: now.addingTimeInterval(-4 * 3600))
        let plain = batteryCard(now)

        // alone: a card that shows for the battery and nothing else; each other reason to show keeps a card
        let others: [(String, Card)] = [("a warm Mac", batteryCard(now, warm: true)), ("a game", batteryCard(now, game: "Lumen")),
                                        ("suspicious", batteryCard(now, signing: .read(.unsigned), path: tmp)), ("growing memory", batteryCard(now, grew: grew))]
        let kept = others.filter { $0.1.drainsBattery && !$0.1.batteryAlone }.map(\.0)
        let notBattery = [batteryCard(now, battery: nil), batteryCard(now, cores: 0.9), batteryCard(now, busyFor: 300)]
        out.append(("battery-alone", plain.drainsBattery && plain.batteryAlone && kept.count == others.count
                        && !notBattery.contains { $0.drainsBattery || $0.batteryAlone },
                    "a draining job alone \(plain.batteryAlone); kept for another reason: \(kept.joined(separator: ", "))"))

        // to act on, and the header needs a look, but a cool Mac is never called warm; not once it runs cooler, is trusted, or
        // has nothing left to recommend. A job whose log says how far it is has nothing else to flag it
        let log = Wording.samples(now: now).first { $0.0 == "job-with-progress" }!.1
        var working = LiveCard(id: "w", pid: 1, card: log.adding(fixes: log.fixes.map { f in var f = f; f.recommended = f.kind == .cooler; return f }), details: [])
        let calmBefore = Triage.toActOn(working, cooled: false)
        working.card.drainsBattery = true
        let signs = Watcher.blank().signs([working]), header = HardwarePage.running(thermal: "nominal", signs: signs, fans: nil)
        var trusted = working; trusted.trusted = true
        var nothing = working; nothing.card = log.adding(fixes: log.fixes.filter { $0.kind != .cooler }); nothing.card.drainsBattery = true
        let flagged = !calmBefore && Triage.toActOn(working, cooled: false) && !Triage.toActOn(working, cooled: true)
            && !Triage.toActOn(trusted, cooled: false) && !Triage.toActOn(nothing, cooled: false)
        out.append(("battery-not-heat", flagged && !signs.addingHeat && signs.toWatch == 1 && header.icon == 1 && header.meaning == "A normal temperature, at full speed.",
                    "flagged \(flagged); \(header.meaning)"))

        // turned off: no card says the battery is the reason, and one with another reason still says that reason
        let offPlain = batteryCard(now, on: false), offWarm = batteryCard(now, warm: true, on: false)
        out.append(("battery-off-words", !offPlain.drainsBattery && !offPlain.explanation.contains("battery") && !offWarm.explanation.contains("battery")
                        && offWarm.explanation.contains("adds heat") && offWarm.recommended?.kind == .cooler,
                    "\(offPlain.explanation) | \(offWarm.explanation)"))

        // what a pass makes of each while battery cards are off: one for the battery alone keeps its mark, so it is left out every
        // time and not only on the first; one with another reason stays, without the battery's words
        let alone = Watcher.cardForBatterySetting(off: true) { batteryCard(now, on: $0) }, warmOff = Watcher.cardForBatterySetting(off: true) { batteryCard(now, warm: true, on: $0) }
        let on = Watcher.cardForBatterySetting(off: false) { batteryCard(now, warm: true, on: $0) }
        out.append(("battery-off-every-pass", alone.batteryAlone && !warmOff.drainsBattery && !warmOff.explanation.contains("battery") && on.drainsBattery,
                    "alone \(alone.batteryAlone); warm \(warmOff.explanation)"))

        // a suspicious program's story stays with its card when it changes, so no unit's option takes the place of stopping it
        let suspect = others[2].1
        out.append(("battery-suspicious-kept", suspect.provenance?.flag == .suspicious && suspect.underRule(app: false).provenance?.flag == .suspicious, ""))

        // the marks stay on a card changed after it was made (under a rule, offered a limit)
        let changed = [plain.underRule(app: false), plain.adding(evidence: "It is new.")]
        out.append(("battery-marks-kept", changed.allSatisfy { $0.drainsBattery && $0.batteryAlone }, "\(changed.map(\.batteryAlone))"))

        // the switch, in settings of the selftest's own
        let suite = "coolhead.selftest.\(UUID().uuidString)", saved = BatteryCards.defaults
        guard let d = UserDefaults(suiteName: suite) else { return out + [("battery-switch", false, "no settings to test with")] }
        BatteryCards.defaults = d
        defer { BatteryCards.defaults = saved; UserDefaults.standard.removePersistentDomain(forName: suite) }
        func liveCard(_ id: String, _ c: Card, pid: pid_t? = getpid()) -> LiveCard { LiveCard(id: id, pid: pid, start: pid.flatMap { Proc.bsd($0)?.start }, card: c, details: []) }
        let cards = [liveCard("battery", plain), liveCard("gone", plain, pid: 99_998), liveCard("warm", batteryCard(now, warm: true), pid: 1)]
        let pass = { (w: Watcher) in w.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: now) }
        func ids(_ w: Watcher) -> [String] { w.cards.map(\.id).sorted() }
        let w = Watcher.blank()
        pass(w); let before = ids(w)
        w.stopBatteryCards(); let pressed = ids(w), hidden = w.batteryCardsHidden?.count
        // a pass already under way when it was pressed brings none of them back
        pass(w); let next = ids(w)
        w.showBatteryCards(); let undone = ids(w), noteGone = w.batteryCardsHidden == nil
        pass(w); let again = ids(w)
        out.append(("battery-switch", before == ["battery", "gone", "warm"] && pressed == ["warm"] && hidden == 2 && next == ["warm"]
                        // a job that ended meanwhile does not come back with Undo
                        && undone == ["battery", "warm"] && noteGone && again == before && d.object(forKey: BatteryCards.key) == nil,
                    "before \(before); pressed \(pressed); next pass \(next); undone \(undone); next pass \(again)"))
        // the note goes when the panel closes, and the cards stay off, in a new watcher too
        w.stopBatteryCards(); w.panelClosed()
        let fresh = Watcher.blank(); pass(fresh)
        let stays = w.batteryCardsHidden == nil && BatteryCards.off && ids(fresh) == ["warm"] && fresh.batteryCardsHidden == nil
        out.append(("battery-switch-lasts", stays, "note gone \(w.batteryCardsHidden == nil); still off \(BatteryCards.off); a new start shows \(ids(fresh))"))

        // the low-battery notification says what the card can do, once for each job, and not at all for one whose card is off
        func lowBatteryNotices(_ c: [LiveCard], percent: Int = 15, power: Bool = false, times: Int = 1) -> [String] {
            var said: [String] = [], mac = MacState()
            mac.batteryPercent = percent; mac.onPower = power
            let w = Watcher.blank(); w.onReminder = { said.append($0) }
            for i in 0..<times { w.applyResults(mac, c, own: 0, ruled: [], look: (false, 0), now: now.addingTimeInterval(Double(i) * 10)) }
            return said
        }
        let one = [liveCard("battery", plain)], slow = "Your battery is low and a job is draining it. Open Cool Head to slow it down."
        var noCooler = plain.adding(evidence: nil, fixes: plain.fixes.filter { $0.kind != .cooler }); noCooler.drainsBattery = true
        let silent = lowBatteryNotices(one)
        BatteryCards.off = false
        let words = silent.isEmpty && lowBatteryNotices(one, times: 3) == [slow] && lowBatteryNotices(one, percent: 25).isEmpty && lowBatteryNotices(one, power: true).isEmpty
            && Watcher.lowBatteryNotice(noCooler) == "Your battery is low and a job is draining it. Open Cool Head to see what you can do."
        // a job a unit freezes is on the saved list before it is frozen, and off it again if it did not stay frozen; with no start
        // time the freeze is never tried
        let holder = Watcher.blank(); var listedFirst = false, tried = false
        let failed = !holder.hold(one[0]) { p in listedFirst = PauseStore.load("pausedJobs").contains { (j: PausedJob) in j.pid == p }; return false }
        let cleared = holder.pausedJobs.isEmpty && PauseStore.load("pausedJobs").allSatisfy { (j: PausedJob) in j.pid != getpid() }
        var unknown = one[0]; unknown.start = nil
        let never = !holder.hold(unknown) { _ in tried = true; return true }
        // one already listed from an earlier press stays listed when a second freeze fails
        let earlier = holder.hold(one[0]) { _ in true }, second = holder.hold(one[0]) { _ in false }, stillListed = holder.pausedJobs.count == 1
        holder.resumeAllPaused(why: "the checks end")
        out.append(("units-hold", earlier && !second && stillListed && failed && cleared && listedFirst && never && !tried && holder.pausedJobs.isEmpty && !PauseStore.load("pausedJobs").contains { (j: PausedJob) in j.pid == getpid() },
                    "listed first \(listedFirst); tried with no start time \(tried)"))

        // turned off and on again, the same job is not told a second time
        var told = 0, mac = MacState()
        mac.batteryPercent = 15; mac.onPower = false
        let twice = Watcher.blank(); twice.onReminder = { _ in told += 1 }
        for off in [false, true, false] { BatteryCards.off = off; twice.applyResults(mac, one, own: 0, ruled: [], look: (false, 0), now: now) }
        out.append(("battery-low-once", told == 1, "told \(told)"))
        out.append(("battery-low-words", words, "\(lowBatteryNotices(one)); off: \(silent); with nothing to slow: \(Watcher.lowBatteryNotice(noCooler))"))

        // a unit's option that leads: recommended in place of the card's own, named in the notification; never when it is
        // Caution, closes something, or is a task for you, nor on a suspicious program
        func cardWithUnitOption(_ c: Card, _ o: UnitOption, said: String? = nil) -> LiveCard {
            Units.start([LeadUnit(o, said: said)]); defer { Units.start([]) }
            return Units.addOptions([liveCard("battery", c)], now: now)[0]
        }
        func option(_ doer: Fix.Doer = .coolHead, _ result: Fix.Result = .eases, interrupts: Bool = false, caution: String? = nil, leads: Bool = true) -> UnitOption {
            UnitOption(unit: "test-lead", action: "go", doer: doer, result: result, symbol: "circle", interrupts: interrupts, cautionReason: caution, leads: leads, reminder: "pause it")
        }
        let led = cardWithUnitOption(plain, option())
        let refused = [cardWithUnitOption(plain, option(.you)), cardWithUnitOption(plain, option(interrupts: true)), cardWithUnitOption(plain, option(caution: "Why.")), cardWithUnitOption(plain, option(leads: false)),
                       cardWithUnitOption(others[2].1, option())]
        let leads = led.card.recommended?.fromUnit == true && led.card.fixes.filter(\.recommended).count == 1 && led.draining && !led.heatCause && led.card.displaced == "cooler"
            && Watcher.lowBatteryNotice(led.card) == "Your battery is low and a job is draining it. Open Cool Head to pause it."
            && refused.allSatisfy { $0.card.recommended?.fromUnit == false && $0.card.fixes.contains(where: \.fromUnit) }
            && Watcher.lowBatteryNotice(refused[3].card) == slow
        out.append(("units-option-leads", leads, "led \(led.card.recommended?.id ?? "none"); refused: \(refused.map { $0.card.recommended?.id ?? "none" })"))

        // a unit's sentence joins the card, within its limit of 3 sentences, and nothing of the card's own is lost
        let note = "Cool Head does not pause it now."
        let noted = cardWithUnitOption(plain, option(), said: note).card, full = cardWithUnitOption(others[3].1.adding(evidence: "One more."), option(), said: note).card
        let bare = cardWithUnitOption(Card(state: .working, headline: "Test", explanation: "", fixes: []), option(), said: note).card
        let keptAll = others[3].1.explanation.isEmpty ? false : CardTemplate.split(full.explanation).count <= 3 && (full.explanation + full.facts.joined()).contains(note)
        out.append(("units-note", noted.explanation == plain.explanation + " " + note && bare.explanation == note && keptAll && noted.batteryAlone,
                    "\(noted.explanation) | full: \(full.explanation) | more: \(full.facts)"))

        // what a unit asks before it acts on a card's process: gone, protected, or fine
        let ask = Watcher.blank(); ask.protects = { _ in nil }
        var gone = false, refusedOne = false
        if case .gone? = ask.refusal(liveCard("gone", plain, pid: 99_998), to: "Pause") { gone = true }
        let fine = ask.refusal(liveCard("battery", plain), to: "Pause") == nil
        ask.protects = { _ in .macOS }
        if case .failed? = ask.refusal(liveCard("battery", plain), to: "Pause") { refusedOne = true }
        out.append(("units-refusal", gone && fine && refusedOne, "gone \(gone); fine \(fine); protected \(refusedOne)"))
        return out
    }
}
