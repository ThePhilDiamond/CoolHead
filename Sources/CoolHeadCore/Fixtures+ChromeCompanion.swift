import Foundation

/// Checks for Cool Head for Chrome on Chrome's memory card (see ChromeCompanion): offered when memory keeps slowing the Mac
/// and Chrome is among the biggest, beside Chrome's own steps, and never the recommendation. And for what the panel says
/// once memory clears.
extension Fixture {
    static func companionCard(_ now: Date, offers: Bool = true, weekCount: Int = 3) -> Card {
        MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now,
                          context: MemoryContext(slowed: true, week: PressureHistory.Week(count: weekCount, minutes: 40, chromeCount: 2),
                                                 chrome: chromeParts(now, extGB: 1.6), offersExtension: offers), tabMemoryOn: false)
    }

    /// A build using the most and Chrome second, as when a compiler runs beside a full browser; or with no Chrome at all.
    static func companionBelowCard(_ now: Date, chrome: Bool = true) -> Card {
        let build = MemGroup(key: "rustc", name: "rustc", kind: .job, bundle: nil, bytes: 5_700_000_000, count: 1)
        let second = chrome ? MemGroup(key: "c", name: "Google Chrome", kind: .browser, bundle: "/Applications/Google Chrome.app", bytes: 3_800_000_000, count: 41)
            : MemGroup(key: "s", name: "Slack", kind: .app, bundle: "/Applications/Slack.app", bytes: 3_800_000_000, count: 6)
        return MemoryAdvice.card([build, second], mac: mac("warning", swappedMB: 843), now: now,
                                 context: MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2),
                                                        chrome: chrome ? chromeParts(now, hiddenGB: 1.4) : nil, offersExtension: true), tabMemoryOn: false)
    }

    static func chromeCompanionChecks(_ now: Date) -> [(String, Bool, String)] {
        let card = companionCard(now), offer = card.fixes.first { $0.id == "companion" }
        func offered(_ c: Card) -> Bool { c.fixes.contains { $0.kind == .getExtension } }
        let notYet = !offered(companionCard(now, weekCount: 1)), noChrome = !offered(companionCard(now, offers: false))
        let below = offered(companionBelowCard(now)), absent = !offered(companionBelowCard(now, chrome: false))
        // beside it, Chrome's own steps as they are, and the memory in tabs out of sight
        let own = card.recommended?.id == "tabs" && Set(["saver", "extensions", "groups"]).isSubset(of: Set(card.fixes.map(\.id)))
            && card.explanation.contains("of Chrome's memory is in tabs you are not looking at")
        // its page opens and you add it there: a task for you that changes nothing now, so nothing puts it forward
        let cues = offer.map { $0.doer == .you && $0.impact == "Helps later" && $0.opensElsewhere && !$0.caution && !$0.closesSomething && !$0.recommended } == true
        let alone = Card(state: .unknown, headline: "x", explanation: "", fixes: [Fix(id: "companion", title: "x", consequence: "", kind: .getExtension)])
        let words = [ChromeCompanion.offer, ChromeCompanion.line].flatMap { CardTemplate.clarity($0) }
        let store = URL(string: ChromeCompanion.getPage)?.host == "chromewebstore.google.com"
        return [("companion-offered", offer?.title == "Get Cool Head for Chrome" && notYet && noChrome && below && absent && own,
                 "offered \(offer != nil), not after once \(notYet), not without Chrome \(noChrome), with Chrome second \(below), not with no Chrome on the card \(absent), Chrome's own steps kept \(own)"),
                ("companion-cues", cues && !alone.hasAction, "\(String(describing: offer)); alone it is nothing to act on \(!alone.hasAction)"),
                ("companion-words", words.isEmpty && store, words.isEmpty ? "clear; its page is in the Chrome Web Store \(store)" : words.joined(separator: "; ")),
                ("option-looks", optionLooks.isEmpty, optionLooks.joined(separator: "; ")),
                ("word-list-reload-and-over", wordList.isEmpty, wordList.joined(separator: "; ")),
                // memory clearing while its card was open: said, and for how long (Watcher.MemoryCleared)
                ("memory-cleared-said", memoryClearedWords(now).allSatisfy { $0 }, "\(memoryClearedWords(now))")]
    }

    /// How options look in the panel (Fix.symbol, Fix.opensElsewhere): a page of settings is a gear and the arrow out.
    static var optionLooks: [String] {
        var bad: [String] = []
        let want: [(Fix.Kind, String, Bool)] = [
            (.openPage("/Applications/Google Chrome.app", "chrome://settings/performance"), "gearshape", true), (.lookUp("x"), "magnifyingglass", true),
            (.getExtension, "puzzlepiece.extension", true), (.stop, "stop.circle", false),
        ]
        for (kind, symbol, out) in want {
            let f = Fix(id: "x", title: "x", consequence: "", kind: kind)
            if f.symbol() != symbol || f.opensElsewhere != out { bad.append("\(kind): \(f.symbol()) \(f.opensElsewhere)") }
        }
        let cooler = Fix(id: "x", title: "x", consequence: "", kind: .cooler)
        if cooler.symbol(cooled: false) != "tortoise" || cooler.symbol(cooled: true) != "hare" { bad.append("Run cooler's picture") }
        return bad
    }

    /// The word list's rules: "Reload" is the action's word, "Refresh" the one it replaces, and "over" with a time is caught
    /// with no figure too ("builds over days").
    static var wordList: [String] {
        var bad: [String] = []
        for t in ["This frees memory a page builds over days.", "It grew over the last few hours.", "Used over several weeks.", "It moved over 2 GB."]
            where CardTemplate.clarity(t).isEmpty { bad.append("not caught: \(t)") }
        for t in ["This frees memory a page builds while it stays open.", "Hand over the keys.", "It is over.", "over time"]
            where !CardTemplate.clarity(t).isEmpty { bad.append("caught: \(t)") }
        func problems(_ id: String, _ title: String) -> [String] {
            CardTemplate.problems(Card(state: .working, headline: "Chrome is using most of the memory.", explanation: "Chrome is using 9 GB.",
                                       fixes: [Fix(id: id, title: title, consequence: "This reloads them.", kind: .openPage("/Applications/Google Chrome.app", "x"))]))
        }
        bad += problems("reload", "Reload 2 Chrome tabs").filter { $0.hasPrefix("reload") }
        if !problems("refresh", "Refresh 2 Chrome tabs").contains(where: { $0.hasPrefix("refresh title: an action the word list replaces") }) { bad.append("Refresh not caught") }
        return bad
    }

    /// Memory clearing while its card was open (Watcher.memoryClearedNext), reading by reading: said when the card goes
    /// and memory is no longer tight with the panel open; kept between readings; gone after 5 minutes, when memory is
    /// tight again, or the card shows again; never when the card was put off while memory is still tight, or the panel
    /// is closed. Two separate clearings with the card back between them each get their own.
    static func memoryClearedWords(_ now: Date) -> [Bool] {
        typealias M = Watcher.MemoryCleared
        func next(_ p: M?, was: Bool, shown: Bool = false, tight: Bool = false, open: Bool = true, note: String? = nil, at s: Double) -> M? {
            Watcher.memoryClearedNext(p, cardWasShown: was, cardShown: shown, tight: tight, panelOpen: open, note: note, now: now.addingTimeInterval(s))
        }
        let first = next(nil, was: true, at: 0)
        let kept = next(first, was: false, at: 10)
        let late = next(first, was: false, at: 300)
        let backTight = next(first, was: false, tight: true, at: 20)
        let cardBack = next(first, was: false, shown: true, tight: true, at: 30)
        let second = next(cardBack, was: true, note: "Slept 12 tabs.", at: 40)
        let putOff = next(nil, was: true, tight: true, at: 0)
        // the card showing says nothing, whatever memory reads (a screenshot switch can show it with memory fine)
        let stillShown = next(first, was: true, shown: true, at: 50)
        // the clock set back an hour: the line goes, rather than staying an hour more
        let clockBack = next(first, was: false, at: -3600)
        // a note from a press, then the card put off (it leaves the panel at once), then memory tight and clear again with
        // a new card where nothing was pressed: the old note is not said for the new spell
        var note: String? = "Slept 12 tabs."
        note = Watcher.memoryNoteKept(note, cardShown: true)
        let keptWhileShown = note
        note = Watcher.memoryNoteKept(note, cardShown: false)          // put off
        note = Watcher.memoryNoteKept(note, cardShown: true)           // a new spell's card
        let later = next(nil, was: true, note: note, at: 60)
        let closed = next(nil, was: true, open: false, at: 0)
        let at = Fmt.time(now)
        return [first?.before == nil, first?.lines == ["Memory is OK again at \(at). No option on its card was used."],
                kept == first, late == nil, backTight == nil, cardBack == nil,
                second?.lines == ["Memory is OK again at \(Fmt.time(now.addingTimeInterval(40))).", "Before that: Slept 12 tabs."],
                putOff == nil, closed == nil, stillShown == nil, clockBack == nil,
                keptWhileShown == "Slept 12 tabs.", later?.before == nil,
                M(at: now, before: "").lines.count == 1]
    }

    static func chromeCompanionSamples(_ now: Date) -> [(String, Card)] {
        [("memory-chrome-get-companion", companionCard(now)), ("memory-chrome-second-get-companion", companionBelowCard(now))]
    }
}
