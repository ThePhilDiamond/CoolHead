import Foundation

/// Checks for the units another build adds (see EditionUnit.swift): the free build has none and its cards are as they
/// were, and a test unit goes through each point a unit joins at, on a real watcher pass (`Watcher.applyResults`): an option on
/// a card, carrying out that option, a step on each pass, and a line in Managed by Cool Head with its end time and undo.
extension Fixture {
    /// A unit for the checks: it offers a pause on one card, holds what was paused until the time chosen, ends it on the
    /// first pass after that time, and resumes it on its line's undo. It also tries to add an option and a line naming
    /// another unit, and an option of the app's own kind, which the registry must leave out.
    final class TestUnit: EditionUnit {
        let id: String
        let onCards: Set<String>
        var performed: [(action: String, until: Date?)] = []
        var steps = 0
        var readings: [ProcessReading] = []
        var holds: [String: Date?] = [:]
        init(_ id: String, onCards: Set<String>) { self.id = id; self.onCards = onCards }

        func options(for card: LiveCard, now: Date) -> [Fix] {
            guard onCards.contains(card.id) else { return [] }
            let mine = UnitOption(unit: id, action: "pause", symbol: "pause.circle", choices: [.init(title: "1 hour", until: now.addingTimeInterval(3600))])
            // it asks to be the recommendation, which a unit's option never is (see Card.adding)
            var pause = Fix.unit(mine, title: "Pause it for a while", consequence: "It carries on by itself at the time you choose.")
            pause.recommended = true
            // the same option twice, which the registry keeps once
            return [pause, pause,
                    Fix.unit(UnitOption(unit: "someone-else", action: "x", symbol: "xmark"), title: "Not mine", consequence: ""),
                    Fix(id: "stop", title: "Stop it", consequence: "", kind: .stop)]
        }
        func perform(_ option: UnitOption, on card: LiveCard, until: Date?) -> Watcher.Outcome {
            performed.append((option.action, until))
            holds[card.id] = until
            return .done("Paused.")
        }
        func step(now: Date) {
            steps += 1
            holds = holds.filter { ($0.value ?? .distantFuture) > now }
        }
        func sampled(_ reading: ProcessReading, now: Date) { readings.append(reading) }
        func managed(now: Date) -> [ManagedLine] {
            func line(_ unit: String, _ key: String, _ ends: Date?) -> ManagedLine {
                ManagedLine(unit: unit, key: key, line: "Test is paused", detail: "It carries on by itself.", ends: ends, icon: "pause.circle",
                            button: "Resume", undoTitle: "Resume now", undoIcon: "play", reportLine: "Test is paused", reportDoing: "Pausing a test")
            }
            let mine = holds.keys.sorted().map { line(id, $0, holds[$0] ?? nil) }
            // with a line naming another unit, and its first line again, which the registry leaves out
            return mine.isEmpty ? [] : mine + [line("someone-else", "x", nil), mine[0]]
        }
        func release(_ line: ManagedLine) -> Watcher.Outcome {
            guard holds[line.key] != nil else { return .gone }
            holds[line.key] = nil
            return .done("Resumed.")
        }
    }

    static func unitsChecks(_ now: Date) -> [(String, Bool, String)] {
        // c3 recommends nothing of its own
        func card(_ id: String) -> LiveCard {
            LiveCard(id: id, pid: nil, card: Card(state: .working, headline: "Test \(id) is busy", explanation: "",
                                                  fixes: [Fix(id: "cooler", title: "Run it cooler", consequence: "", kind: .cooler, recommended: id != "c3"),
                                                          Fix(id: "look", title: "Search the web", consequence: "", kind: .lookUp("test"))]),
                     details: [])
        }
        func keys(_ c: LiveCard?) -> [String] { c?.card.fixes.map(\.doneKey) ?? [] }
        let cards = [card("c1"), card("c2"), card("c3")]

        // the free build: no unit, so a pass leaves every card as it was and holds nothing of a unit's
        let free = Watcher.blank()
        let atStart = Units.count
        free.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: now)
        let freeCard = free.cards.first { $0.id == "c1" }
        let freeSame = keys(freeCard) == keys(cards[0]) && free.unitLines.isEmpty

        // a test unit, a second with the same id (left out), and one that offers nothing
        let a = TestUnit("test-a", onCards: ["c1", "c3"]), twin = TestUnit("test-a", onCards: ["c2"]), b = TestUnit("test-b", onCards: [])
        Units.start([a, twin, b])
        let started = Units.count == 2 && Units.all.first === a
        let w = Watcher.blank()
        w.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: now)
        let c1 = w.cards.first { $0.id == "c1" }, c2 = w.cards.first { $0.id == "c2" }, c3 = w.cards.first { $0.id == "c3" }
        let added = c1?.card.fixes.first { if case .unit = $0.kind { return true }; return false }
        let unitOptions = c1?.card.fixes.filter { if case .unit = $0.kind { return true }; return false }.count ?? 0
        let joins = started && added?.id == "unit/test-a/pause" && added?.recommended == false && unitOptions == 1
            && c1?.card.recommended?.id == "cooler" && (c1?.card.fixes.count ?? 0) == 3
            && !(c1?.card.fixes.contains { $0.kind == .stop } ?? true)
            && added?.doer == .coolHead && added?.impact == "Helps" && added?.symbol() == "pause.circle"
            && added?.caution == false && keys(c2) == keys(cards[1]) && twin.steps == 0
            && c3?.card.recommended == nil && (c3?.card.fixes.count ?? 0) == 3

        // the option made again on a later pass, with later times, is still the same option, so pressing it once clears it;
        // with the card's own pick done, the next recommendation is one of the card's own, never a unit's; and a unit's
        // option never makes a card count as a cause of heat (hasAction)
        let later = Watcher.blank()
        later.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: now.addingTimeInterval(90))
        let again = later.cards.first { $0.id == "c1" }?.card.fixes.first(where: \.fromUnit)
        let sameKey = added != nil && again?.doneKey == added?.doneKey
        let cleared = c1.map { c in added.map { a in !c.card.updatedAfter([a.doneKey]).fixes.contains { $0.id == a.id } } ?? false } ?? false
        let nextOwn = c1.map { c in c.card.updatedAfter([c.card.recommended?.doneKey ?? ""]).recommended?.fromUnit == false } ?? false
        let guideOnly = Card(state: .working, headline: "", explanation: "", fixes: [Fix.guide("how", "Show me how", "", steps: ["One"])])
        let noHeat = added.map { !guideOnly.adding([$0]).hasAction } ?? false
        let pressedOnce = sameKey && cleared && nextOwn && noHeat

        // pressed, with the time chosen: the unit that added it carries it out, and its line shows at once with that time
        let until = now.addingTimeInterval(3600)
        var acted = false, lineShown = false, otherLeftOut = false, unknownRefused = false
        if case .unit(let o) = added?.kind, let c1 {
            if case .done = w.performUnit(o, on: c1, until: until) { acted = a.performed.count == 1 && a.performed[0].action == "pause" && a.performed[0].until == until }
            lineShown = w.unitLines.count == 1 && w.unitLines[0].ends == until && w.unitLines[0].shown == "Test is paused until \(Fmt.time(until))"
                && w.unitLines[0].id == "unit/test-a/c1"
            otherLeftOut = !w.unitLines.contains { $0.unit == "someone-else" }
            let stranger = UnitOption(unit: "not-here", action: "pause", symbol: "pause.circle")
            if case .failed = w.performUnit(stranger, on: c1, until: until) { unknownRefused = true }
        }
        let acts = acted && lineShown && otherLeftOut && unknownRefused && twin.performed.isEmpty

        // each pass is a step: before the time the line stays; on the first pass after it, the unit ends it and it goes
        let stepsBefore = a.steps
        w.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: now.addingTimeInterval(60))
        let kept = a.steps == stepsBefore + 1 && w.unitLines.count == 1
        w.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: until.addingTimeInterval(1))
        let ended = a.steps == stepsBefore + 2 && w.unitLines.isEmpty && a.holds.isEmpty && b.steps == a.steps

        // the line's undo: carried out by its unit, the line goes at once, and a second press finds nothing to undo
        var released = false
        if case .unit(let o) = added?.kind, let c1 {
            _ = w.performUnit(o, on: c1, until: nil)
            if let line = w.unitLines.first, case .done = w.releaseUnit(line), w.unitLines.isEmpty, case .gone = w.releaseUnit(line) { released = true }
        }

        // a sample: each unit is handed every process once, with its CPU, since when it is busy, and which is Cool Head
        let sampler = Watcher.blank()
        let since = now.addingTimeInterval(-60)
        sampler.tracks[501] = Watcher.Track(cpu: 0, written: 0, cores: 0.9, busySince: since)     // busy already
        sampler.tracks[502] = Watcher.Track(cpu: 0, written: 0, cores: 0.6)                       // busy from this sample
        sampler.tracks[503] = Watcher.Track(cpu: 0, written: 0, cores: 0.1, busySince: since)     // quiet again
        sampler.settleTracks(gpuTimes: [:], dt: 2, me: 502, now: now)
        let handed = a.readings.sorted { $0.pid < $1.pid }
        let expected = [ProcessReading(pid: 501, cores: 0.9, busySince: since, isCoolHead: false),
                        ProcessReading(pid: 502, cores: 0.6, busySince: now, isCoolHead: true),
                        ProcessReading(pid: 503, cores: 0.1, busySince: nil, isCoolHead: false)]
        let sampled = handed == expected && b.readings.count == 3 && twin.readings.isEmpty
        // the graphics chip alone makes a program busy (all of it, for this one); one that left the chip starts again from none
        let chip = Watcher.blank()
        chip.tracks[601] = Watcher.Track(cpu: 0, written: 0, gpuTime: 0)
        chip.tracks[602] = Watcher.Track(cpu: 0, written: 0, busySince: since, gpuTime: 5, gpu: 1)
        chip.settleTracks(gpuTimes: [601: 2_000_000_000], dt: 2, me: 1, now: now)
        let drawing = chip.tracks[601], left = chip.tracks[602]
        let chipBusy = (drawing?.gpu ?? 0) > 0.9 && drawing?.busySince == now && drawing?.gpuTime == 2_000_000_000
            && left?.gpu == 0 && left?.gpuTime == nil && left?.busySince == nil

        // a unit's option takes the place of the card's own steps for the same thing, and their recommendation; one that is
        // Caution can't be put forward, so recommended steps stay beside it; an option that acts is never replaced
        func swapped(_ steps: Fix, caution: String? = nil, replaces: String = "byhand") -> Card {
            Card(state: .working, headline: "", explanation: "", fixes: [steps, Fix(id: "look", title: "", consequence: "", kind: .lookUp("x"))])
                .adding([Fix.unit(UnitOption(unit: "test-a", action: "do", result: .fixesCause, symbol: "bolt", cautionReason: caution, replaces: replaces), title: "Do it", consequence: "")])
        }
        let byHand = Fix.guide("byhand", "Show me how", "", steps: ["One"], recommended: true)
        var offered = byHand; offered.recommended = false
        let took = swapped(byHand), risky = swapped(byHand, caution: "Why"), beside = swapped(offered, caution: "Why")
        let acts2 = swapped(Fix(id: "byhand", title: "", consequence: "", kind: .cooler), caution: "Why")
        // Nerdy stuff lists what the card offers once a unit has joined it
        var listed = card("c1"), slots = NerdyStuff(); slots.option = NerdyStuff.options(listed.card); listed.nerdy = slots
        let nerdyOwn = listed.nerdy?.option ?? [], nerdyNow = Units.addOptions([listed], now: now)[0].nerdy?.option ?? []
        let nerdyListed = !nerdyOwn.contains { $0.contains("Pause it for a while") } && nerdyNow.contains { $0.contains("Pause it for a while") }
        let replacing = took.recommended?.fromUnit == true && !took.fixes.contains { $0.id == "byhand" } && took.displaced == nil
            && risky.recommended?.id == "byhand" && risky.fixes.contains(where: \.fromUnit)
            && beside.recommended == nil && !beside.fixes.contains { $0.id == "byhand" }
            && acts2.fixes.contains { $0.id == "byhand" }

        // the free build again: no unit, so the same pass adds nothing
        Units.start([])
        let after = Watcher.blank()
        after.applyResults(MacState(), cards, own: 0, ruled: [], look: (false, 0), now: now)
        let back = Units.count == 0 && keys(after.cards.first { $0.id == "c1" }) == keys(cards[0])

        return [
            ("units-none-in-free", atStart == 0 && freeSame && back, "units at start \(atStart); card unchanged \(freeSame); none again after the test \(back)"),
            ("units-option-pressed-once", pressedOnce, "same option next pass \(sameKey); cleared once pressed \(cleared); next pick the card's own \(nextOwn); no heat cause from it \(noHeat)"),
            ("units-option-joins", joins, "added \(added?.id ?? "none"), \(unitOptions) unit option(s); recommended \(c1?.card.recommended?.id ?? "none"), with none of its own \(c3?.card.recommended?.id ?? "none"); other card unchanged \(keys(c2) == keys(cards[1]))"),
            ("units-option-acts", acts, "carried out \(acted); line shown \(lineShown); another unit's line left out \(otherLeftOut); unknown unit refused \(unknownRefused)"),
            ("units-step-ends", kept && ended, "kept before its time \(kept); ended after it \(ended)"),
            ("units-sampled", sampled, "handed over: \(handed.map { "\($0.pid) at \($0.cores)" }.joined(separator: ", "))"),
            ("units-option-in-nerdy-stuff", nerdyListed, "before \(nerdyOwn.count) lines, after \(nerdyNow.count)"),
            ("units-option-replaces-steps", replacing, "took its place: \(took.fixes.map(\.id)); caution beside a recommendation: \(risky.fixes.map(\.id)); caution alone: \(beside.fixes.map(\.id)); an option that acts: \(acts2.fixes.map(\.id))"),
            ("busy-by-graphics-chip", chipBusy, "drawing: \(drawing?.gpu ?? -1) of the chip, busy \(drawing?.busySince != nil); left the chip: \(left?.gpu ?? -1), busy \(left?.busySince != nil)"),
            ("units-line-undo", released, "undone and gone \(released)"),
        ] + unitsDraftChecks(now)
    }

    /// A unit that does in one click what the memory card and the busy card show how to do, tells something else of the
    /// Mac's memory, and carries one option out over time.
    final class DraftUnit: EditionUnit {
        let id = "test-draft"
        var starts = 0, readings: [MemoryReading] = [], places: [CardDraft.ChromePlace] = [], followed: [String] = []
        func option(_ action: String, result: Fix.Result = .fixesCause, _ traits: UnitOption.Traits = .own) -> Fix {
            Fix.unit(UnitOption(unit: id, action: action, result: result, symbol: "bolt", traits: traits), title: "Do \(action)", consequence: "")
        }
        func started() { starts += 1 }
        func memoryRead(_ reading: MemoryReading) { readings.append(reading) }
        func draft(_ card: inout CardDraft) {
            places.append(card.chrome)
            card.hiddenTabs = nil
            card.fixes = card.fixes.map { f in
                guard f.id == "tabs" || f.id == "saver" else { return f }
                var mine = option(f.id); mine.recommended = f.recommended; return mine
            }
        }
        func lists(for about: CardDraft.About, chrome: CardDraft.ChromePlace) -> [NerdyStuff.List] {
            about == .memory && chrome == .biggest ? [NerdyStuff.List("From the unit", ["one row"])] : []
        }
        func follow(_ option: UnitOption, titled title: String, on card: LiveCard, say: @escaping @MainActor (UnitNote) -> Void) -> Bool {
            guard option.action == "slow" else { return false }
            followed.append(title); return true
        }
    }

    /// The points a unit joins a card about the whole Mac at (EditionUnit.draft and the rest), each also with no unit.
    static func unitsDraftChecks(_ now: Date) -> [(String, Bool, String)] {
        let was = Units.all
        defer { Units.start(was) }
        func text(_ c: Card) -> String { Wording.text(c) + c.fixes.map(\.doneKey).joined() }
        func busy() -> Card {
            var chrome = Watcher.BusyGroup(name: "Google Chrome", cores: 1, started: false); chrome.app = (2, "/Applications/Google Chrome.app"); chrome.front = true; chrome.browser = true
            return Watcher.warmCard(busiest: nil, memoryFull: false, together: [chrome], now: now)
        }
        func queued() -> Card {
            var chrome = Watcher.BusyGroup(name: "Google Chrome", cores: 1, started: false); chrome.app = (2, "/Applications/Google Chrome.app"); chrome.front = true; chrome.browser = true
            return Watcher.warmCard(busiest: nil, memoryFull: false, together: [chrome], queue: (21, 8), now: now)
        }
        Units.start([])
        let free = [companionCard(now), companionBelowCard(now), busy(), queued()]
        let u = DraftUnit()
        Units.start([u])
        let pro = [companionCard(now), companionBelowCard(now), busy(), queued()]
        let hidden = "in tabs you are not looking at"
        let memory = pro[0].recommended?.id == "unit/test-draft/tabs" && !pro[0].fixes.contains { $0.id == "tabs" } && pro[0].displaced == nil
            && free[0].explanation.contains(hidden) && !pro[0].explanation.contains(hidden)
        // on both busy cards it takes the steps' place; with programs waiting for the chip, a one click is recommended
        let busyOnes = [2, 3].allSatisfy { i in pro[i].fixes.contains { $0.id == "unit/test-draft/saver" } && !pro[i].fixes.contains { $0.id == "saver" } && free[i].fixes.contains { $0.id == "saver" } }
            && pro[3].recommended?.id == "unit/test-draft/saver"
        let places = u.places == [.biggest, .below, .biggest, .biggest]
        let nerdy = NerdyStuff.memory(chromeHeavy, mac: mac("warning", swappedMB: 600), card: pro[0], now: now, more: Units.lists(for: .memory, chrome: .biggest)).lines()
        let listed = nerdy.contains("From the unit:") && Units.lists(for: .busy, chrome: .biggest).isEmpty
        var parts = ChromeParts(); parts.hiddenBytes = 7
        Units.memoryRead(MemoryReading(mac: mac("critical", swappedMB: 1), slowed: true, chromeBytes: 5, chrome: parts))
        Units.appStarted()
        let told = u.readings.count == 1 && u.readings[0].slowed && u.readings[0].chromeBytes == 5 && u.readings[0].chrome == parts
            && u.readings[0].mac.memoryPressure == "critical" && u.starts == 1
        // what the watcher hands over, from its own groups; and Chrome's place, by whether its memory was read by part
        let other = MemGroup(key: "o", name: "Other", kind: .app, bundle: nil, bytes: 9, count: 1), chrome = MemGroup(key: "c", name: "Google Chrome", kind: .browser, bundle: nil, bytes: 8, count: 1)
        let handed = MemoryReading(mac("warning", swappedMB: 1), slowed: true, groups: [other, chrome], chrome: parts), none = MemoryReading(mac("normal", swappedMB: nil), slowed: false, groups: [], chrome: nil)
        let passed = handed.slowed && handed.chromeBytes == 8 && handed.chrome == parts && handed.mac.memoryPressure == "warning" && !none.slowed && none.chromeBytes == 0 && none.chrome == nil
            && CardDraft.place([other, chrome], chrome: parts) == .below && CardDraft.place([chrome, other], chrome: parts) == .biggest && CardDraft.place([other, chrome], chrome: nil) == .absent
        let live = LiveCard.sample("x", pro[0])
        func follows(_ unit: String, _ action: String) -> Bool { Units.follow(UnitOption(unit: unit, action: action, symbol: ""), titled: "Take a while", on: live) { _ in } }
        let follow = follows("test-draft", "slow") && !follows("test-draft", "tabs") && !follows("gone", "slow") && u.followed == ["Take a while"]
        // what an option is like, and that an option beside the card's own is never put forward next
        let closes = u.option("a", [.own, .closes]), opens = u.option("a", .opens), later = u.option("a", result: .informs, .helpsLater), plain = u.option("a", [])
        let traits = closes.closesSomething && !closes.interrupts && opens.opensElsewhere && later.impact == "Helps later"
            && !plain.closesSomething && !plain.opensElsewhere && plain.impact == "Fixes the cause"
        func next(_ f: Fix) -> String? {
            // the card recommends its own one click, which nothing displaces, then that is done
            let lead = Fix(id: "lead", title: "", consequence: "", kind: .unloadModels(["x"]), recommended: true)
            let c = Card(state: .working, headline: "", explanation: "", fixes: [lead, f])
            return c.recommended?.id == "lead" ? c.updatedAfter([lead.doneKey]).recommended?.id : "not its own"
        }
        // two steps that are yours: the one among the card's own goes with the one clicks, before the one beside them
        func yourStep(_ a: String, _ t: UnitOption.Traits) -> Fix { Fix.unit(UnitOption(unit: u.id, action: a, doer: .you, symbol: "bolt", traits: t), title: a, consequence: "") }
        let order = Card(state: .working, headline: "", explanation: "", fixes: [yourStep("beside", []), yourStep("own", .own)]).fixes.map(\.title) == ["own", "beside"]
        let standing = order && next(u.option("a")) == "unit/test-draft/a" && next(plain) == nil
            && Card(state: .working, headline: "", explanation: "", fixes: [u.option("a")]).hasAction && !Card(state: .working, headline: "", explanation: "", fixes: [plain]).hasAction
        Units.start([])
        let back = [companionCard(now), companionBelowCard(now), busy(), queued()]
        let same = zip(free, back).allSatisfy { text($0) == text($1) } && Units.lists(for: .memory, chrome: .biggest).isEmpty && !follows("test-draft", "slow")
        return [
            ("units-draft-card", memory && busyOnes && places, "memory: \(pro[0].fixes.map(\.id)), displaced \(pro[0].displaced ?? "none"); busy: \(pro[2].fixes.map(\.id)), queued: \(pro[3].recommended?.id ?? "none"); Chrome \(u.places)"),
            ("units-lists-in-nerdy-stuff", listed, "\(nerdy.suffix(2))"),
            ("units-told-of-memory-and-start", told && passed, "readings \(u.readings.count), starts \(u.starts)"),
            ("units-option-over-time", follow, "\(u.followed)"),
            ("units-option-traits", traits && standing, "cues \(traits); stands among the card's own, or beside them \(standing)"),
            ("units-draft-none-in-free", same, "the cards with no unit are as before one joined \(same)"),
        ]
    }

    /// No sample cards of its own for `coolhead wording`.
    static func unitsSamples(_ now: Date) -> [(String, Card)] { [] }
}
