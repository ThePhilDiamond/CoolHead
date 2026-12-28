import Foundation

/// The card gate (docs/CARD-TEMPLATE.md, What the selftest checks): on every sample card and every varied card the
/// card-template check reads, each figure is said once, and the headline keeps its length (the first sentence at
/// most 14 words, the verdict 3 to 9, and a verdict that leads the headline at most 14, as the first sentence); the
/// lines under a trusted card keep the word list.
extension Fixture {
    static func cardGateSamples(_ now: Date) -> [(String, Card)] { [] }

    /// Every card the gate reads: the samples, then the varied cards (Fixture.variedCards), each with its name.
    static func gateCards(_ now: Date) -> [(String, Card)] {
        let samples = Dictionary(Wording.samples(now: now).map { ($0.0, $0.1) }, uniquingKeysWith: { a, _ in a })
        return samples.sorted { $0.key < $1.key } + variedCards(now, samples: samples).cards
    }

    /// The figures in a text, each as the card writes it: a macOS version ("macOS 26.4"), a time of day ("6:25am",
    /// "2pm"), a percentage or a temperature ("80%", "108°F"), or a number with its unit or what it counts ("5.1 GB",
    /// "30 W", "3 days", "1,000 cycles", "2 Chrome tabs", "6 of these errors"), or a date ("15 November"). A number
    /// inside a word or a name ("llama3.2:3b", "an M2 chip") is not one, nor one after its noun ("USB-C port 1").
    static func figures(_ s: String) -> [String] {
        let n = #"(?<![\w.,:/-])\d[\d,]*(?:\.\d+)?"#
        let pattern = [#"\bmacOS \d+(?:\.\d+)*"#,
                       #"(?<![\w.,:/-])\d{1,2}(?::\d{2})?(?:am|pm)\b"#,
                       n + #"%"#,
                       // a temperature, below zero too ("-5°C")
                       #"(?<![\w.,:/])-?\d+°[FC]"#,
                       // a unit ("GB", "W"), what it counts ("days", "Chrome tabs", "of these errors"), or a month: the
                       // word after the number, unless it is one that joins words
                       n + #" (?!(?:and|or|to|in|at|on|by|for|from|with|is|are|a|an|the)\b)[A-Za-z]+\b"#].joined(separator: "|")
        let re = try! NSRegularExpression(pattern: pattern)
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
    }

    /// A figure's key, so "3 day" and "3 days" are one figure: lowercase, a plural "s" dropped.
    static func figureKey(_ f: String) -> String {
        let l = f.lowercased()
        return l.range(of: #"^\d[\d,.]* [a-z]+s$"#, options: .regularExpression) != nil ? String(l.dropLast()) : l
    }

    /// The words a card shows, part by part, in reading order: headline, any line drawn under it (`also`: the trust
    /// line), explanation, then each option's title,
    /// consequence, and steps (an option that opens an app says its steps in its consequence). The line under the
    /// recommended option is left out: it is written from fixed words and has no figure. Names with a digit are masked, as
    /// CardTemplate.problems masks names, so a number in an app's name is not a figure. In a step, quoted words are
    /// what the person types or says, and a figure there stays in its step (notes/card-figures-stage3.md, Readings to
    /// confirm): they are left out.
    static func shownParts(_ c: Card, also: [(String, String)] = []) -> [(String, String)] {
        var parts = [("headline", c.headline)] + also + [("explanation", c.explanation)]
        for f in c.fixes {
            parts += [("\(f.id) title", f.title), ("\(f.id) consequence", f.consequence)]
            switch f.kind {
            case .guide(let steps): parts += steps.map { ("\(f.id) step", $0) }
            case .reveal(_, let steps): parts.append(("\(f.id) step", steps))
            default: break
            }
        }
        let names = (c.names + [c.template?.subject].compactMap { $0 }).filter { !$0.isEmpty && $0.range(of: #"\d"#, options: .regularExpression) != nil }
            .sorted { $0.count > $1.count }
        return parts.map { part, raw in
            var t = raw
            for n in names { t = t.replacingOccurrences(of: n, with: "Name") }
            if part.hasSuffix(" step") {
                t = t.replacingOccurrences(of: #"[\x{201C}"][^\x{201D}"]*[\x{201D}"]"#, with: "Quote", options: .regularExpression)
            }
            return (part, t)
        }
    }

    /// Each figure said more than once on a card, with every place it is: "80%: explanation, explanation".
    static func repeatedFigures(_ c: Card, also: [(String, String)] = []) -> [String] {
        var places: [String: [String]] = [:], order: [String] = []
        for (part, text) in shownParts(c, also: also) {
            for f in figures(text) {
                let k = figureKey(f)
                if places[k] == nil { order.append(k) }
                places[k, default: []].append(part)
            }
        }
        return order.filter { places[$0]!.count > 1 }.map { "\($0): \(places[$0]!.joined(separator: ", "))" }
    }

    /// The card as verbose mode shows it: the readings with their figures in the headline, every sentence of the
    /// explanation; the same options and names.
    static func verboseCard(_ c: Card) -> Card {
        var v = Card(state: c.state, headline: c.verboseHeadline, explanation: c.verboseExplanation, fixes: c.fixes)
        v.names = c.names + [c.template?.subject].compactMap { $0 }
        return v
    }

    /// Words in a sentence, as a reader counts them: "3:45pm" and "Mac's" are one each.
    static func wordCount(_ s: String) -> Int { s.split(whereSeparator: \.isWhitespace).count }

    /// Every verdict, for the length check on verdicts no card in the samples uses, and a forecast in each of its
    /// forms: today, tomorrow, and another day ("It finishes on 3 December."). `verdictPosition` has
    /// no default, so a new verdict stops the build until it has a place, and headline-reader checks that the list
    /// holds every place, so one left out of the list fails too.
    static func everyVerdict(_ now: Date) -> [CardTemplate.Verdict] {
        let cal = Calendar.current, midnight = cal.startOfDay(for: now)
        // by the calendar, so a day the clocks change is still a day; today's time is fixed, as the verdict reads only its day
        let today = cal.date(bySettingHour: 15, minute: 45, second: 0, of: now)!, day = { cal.date(byAdding: .day, value: $0, to: midnight)! }
        return [.normal, .normalAfterUpdate, .notBusyNow, .waitsForYou, .probablyHarmful, .probablyForgot, .longerThanUsual, .moreThanUsual,
                .waitAFewMinutes, .probablyStuck, .stuck, .notResponding, .stillAddsHeat, .lowOnMemory, .veryLowOnMemory, .probablyLeaks,
                .mayFail, .needsService, .normalWear, .batteryDrains, .letItCool,
                .finishAt(today), .finishAt(day(1).addingTimeInterval(20 * 60)), .finishAt(day(3).addingTimeInterval(3 * 3600 + 29 * 60)),
                .almostDone, .almostFull,
                .almostFullAt(today), .almostFullAt(day(1).addingTimeInterval(20 * 60)), .almostFullAt(day(3).addingTimeInterval(3 * 3600 + 29 * 60)),
                .everythingSlower]
    }

    static func verdictPosition(_ v: CardTemplate.Verdict) -> Int {
        switch v {
        case .normal: return 0
        case .normalAfterUpdate: return 1
        case .notBusyNow: return 2
        case .waitsForYou: return 3
        case .probablyHarmful: return 4
        case .probablyForgot: return 5
        case .longerThanUsual: return 6
        case .moreThanUsual: return 7
        case .waitAFewMinutes: return 8
        case .probablyStuck: return 9
        case .stuck: return 10
        case .notResponding: return 11
        case .stillAddsHeat: return 12
        case .lowOnMemory: return 13
        case .veryLowOnMemory: return 14
        case .probablyLeaks: return 15
        case .mayFail: return 16
        case .needsService: return 17
        case .normalWear: return 18
        case .batteryDrains: return 19
        case .letItCool: return 20
        case .finishAt: return 21
        case .almostDone: return 22
        case .almostFull: return 23
        case .almostFullAt: return 24
        case .everythingSlower: return 25
        }
    }

    /// The verdicts that lead the headline (`CardTemplate.verdictFirst`, the memory card's): held to the first
    /// sentence's 14 words, where the verdict is the first sentence, not to a verdict's 3 to 9.
    static func leads(_ v: CardTemplate.Verdict) -> Bool {
        switch v {
        case .lowOnMemory, .veryLowOnMemory: return true
        default: return false
        }
    }

    /// A verdict's length: up to 9 words, so a forecast can say what it rests on in a whole sentence ("At this rate, it
    /// will be low by 4:03pm."); a shorter one is less clear, and an unclear verdict does not help.
    static let verdictWords = 3...9

    /// Verdicts outside 3 to 9 words, or over 14 for verdicts that lead the headline, each with its count.
    static func verdictProblems(_ sentences: [String], leading: Bool = false) -> [String] {
        sentences.filter { leading ? wordCount($0) > 14 : !verdictWords.contains(wordCount($0)) }.map { "verdict \($0) (\(wordCount($0)) words)" }
    }

    /// The headline's length (notes/card-template-grammar.md, Each slot's grammar): each sentence that is not the
    /// verdict at most 14 words, and the verdict 3 to 9; a verdict that leads the headline is its first sentence, and
    /// held to 14. Each problem with the sentence and its count.
    static func headlineProblems(_ c: Card) -> [String] {
        let verdict = c.template?.verdict?.sentence, leading = c.template?.verdictFirst == true
        var out: [String] = []
        for s in CardTemplate.split(c.headline) {
            let n = wordCount(s)
            if s == verdict && !leading {
                if !verdictWords.contains(n) { out.append("verdict of \(n) words (\(s))") }
            } else if n > 14 {
                out.append("first sentence of \(n) words (\(s))")
            }
        }
        return out
    }

    static func cardGateChecks(_ now: Date) -> [(String, Bool, String)] {
        let cards = gateCards(now)
        // figure-reader: the reader itself, on made-up text and cards, one case for each thing it does, so each passes
        // now and a break in any of them shows, whatever the real cards say
        let read = figures("Pages uses 5.1 GB, 600 MB, and 80% of it at 6:25am or 2pm, after 3 days, at 108°F and 30 W, on macOS 26.4, for 1,000 cycles, on 15 November, in 2 Chrome tabs, with 6 of these errors, at -5°C.")
        let readOK = read == ["5.1 GB", "600 MB", "80%", "6:25am", "2pm", "3 days", "108°F", "30 W", "macOS 26.4", "1,000 cycles", "15 November", "2 Chrome", "6 of", "-5°C"]
            && figures("llama3.2:3b and v2.1 and com.apple.mds on USB-C port 1 for power, an M2 chip, and x86 apps").isEmpty
            && figureKey("3 days") == figureKey("3 day") && figureKey("80%") != figureKey("80 cycles")
        // times say their day first (Fmt.range, Fmt.at), once when two share it; across days each its own, beside it
        let cal = Calendar.current, midnight = cal.startOfDay(for: now)
        func dateAt(_ day: Int, _ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: day, to: midnight)!)! }
        let rangeOK = Fmt.range(dateAt(0, 4, 40), dateAt(0, 12, 15)) == "from 4:40am to 12:15pm" && Fmt.range(dateAt(-1, 13, 10), dateAt(-1, 17, 30)) == "yesterday from 1:10pm to 5:30pm"
            && Fmt.range(dateAt(-1, 23, 40), dateAt(0, 7, 15)) == "from 11:40pm yesterday to 7:15am today"
            && Fmt.range(dateAt(-5, 4, 40), dateAt(-5, 12, 15)) == "on \(Fmt.day(dateAt(-5, 0, 0))) from 4:40am to 12:15pm"
            && Fmt.range(dateAt(-5, 23, 40), dateAt(-4, 7, 15)) == "from 11:40pm on \(Fmt.day(dateAt(-5, 0, 0))) to 7:15am on \(Fmt.day(dateAt(-4, 0, 0)))"
            && Fmt.range(dateAt(0, 23, 40), dateAt(1, 7, 15)) == "from 11:40pm today to 7:15am tomorrow"
            && Fmt.at(dateAt(0, 14, 10)) == "at 2:10pm" && Fmt.at(dateAt(0, 14, 10), sayToday: true) == "today at 2:10pm" && Fmt.at(dateAt(-1, 23, 50)) == "yesterday at 11:50pm"
            && Fmt.at(dateAt(1, 9, 0)) == "tomorrow at 9am" && Fmt.range(dateAt(1, 9, 0), dateAt(1, 9, 30)) == "tomorrow from 9am to 9:30am"
        // every place a card shows words: a repeat between the headline and a step, a title and a step shown in Finder,
        // and a consequence and the explanation, each found; a figure in quotes in a step (what the person types or says)
        // left out; a number in a name left out
        func makeCard(_ head: String, _ explanation: String, _ fixes: [Fix], names: [String] = []) -> Card {
            var c = Card(state: .working, headline: head, explanation: explanation, fixes: fixes); c.names = names; return c
        }
        let places: [(Card, [String])] = [
            (makeCard("Site is still busy after 3 hours.", "", [Fix.guide("g", "Wait", "This shows how.", steps: ["Wait 3 hours."])]), ["3 hour: headline, g step"]),
            (makeCard("Xcode build data uses 14 GB.", "", [Fix(id: "r", title: "Delete 14 GB of build data", consequence: "This shows it in Finder.", kind: .reveal("/tmp", "Move 14 GB to the Trash."))]),
             ["14 gb: headline, r title, r step"]),
            (makeCard("Site is busy.", "It uses 2 cores.", [Fix(id: "s", title: "Stop it", consequence: "This stops 2 cores.", kind: .stop)]), ["2 core: explanation, s consequence"]),
            (makeCard("dasd is still busy after 3 days.", "", [Fix.guide("tell", "Tell Apple", "This shows how.", steps: ["In Feedback Assistant, write \u{201C}dasd is busy for 3 days\u{201D}."])]), []),
            (makeCard("Logic Pro 11 Beta uses 5 GB.", "", [Fix(id: "q", title: "Quit Logic Pro 11 Beta", consequence: "This closes it.", kind: .quitApp("/Applications/Logic Pro.app"))], names: ["Logic Pro 11 Beta"]), []),
        ]
        var placeMiss = places.filter { repeatedFigures($0.0) != $0.1 }.map { "\($0.0.headline) gave \(repeatedFigures($0.0)), not \($0.1)" }
        let under = repeatedFigures(makeCard("Site is still busy after 8 hours.", "", []), also: [("trust", "You trust Site, but it is busy for 8 hours.")])
        if under != ["8 hour: headline, trust"] { placeMiss.append("a line under the headline gave \(under)") }
        // verbose mode: the reading's figure is in the headline there, so a figure the explanation says too is a repeat
        let busy = Card(state: .working, CardTemplate("Site", .coresFor(1.5, 3600), .moreThanUsual, evidence: ["It uses about 1.5 cores."]), fixes: [])
        let verbose = repeatedFigures(verboseCard(busy))
        if !repeatedFigures(busy).isEmpty || verbose != ["1.5 core: headline, explanation"] { placeMiss.append("verbose mode gave \(verbose)") }
        // and its names masked, as normally: a subject with a number in it is a name there too
        let named = repeatedFigures(verboseCard(Card(state: .working, CardTemplate("Logic Pro 11", .coresFor(1.5, 3600), .moreThanUsual,
                                                                                    evidence: ["Logic Pro 11 now plays.", "Logic Pro 11 now records."]), fixes: [])))
        if !named.isEmpty { placeMiss.append("verbose mode's names gave \(named)") }
        // and the cards the gate reads: the samples and every kind of varied card, the two cards about the Mac included
        let names = Set(cards.map(\.0))
        let inputs = ["memory-chrome", "stuck-after-restart", "hardware-battery-worn", "catalogue-contacts-sync-long", "hang drive", "memory, every note",
                      "rule line", "warm, busiest program and full memory", "warm, nothing named", "fast charging",
                      "crash loop across midnight, two-word name"].filter { !names.contains($0) }
        let catalogue = cards.filter { $0.0.hasPrefix("catalogue ") && ($0.0.hasSuffix(" calm") || $0.0.hasSuffix(" long")) }.count
        if !rangeOK { placeMiss.append("a time range on one day gave \(Fmt.range(dateAt(-1, 13, 10), dateAt(-1, 17, 30))), across days \(Fmt.range(dateAt(-1, 23, 40), dateAt(0, 7, 15)))") }
        let readerOK = readOK && placeMiss.isEmpty && inputs.isEmpty && catalogue == 2 * Pattern.catalogue.count
        let reader = ("figure-reader", readerOK,
                      readerOK ? "every kind of figure read, every place on a card, quotes in steps and names left out, a time's day said first and once; \(cards.count) cards read, \(catalogue) of them catalogue entries"
                      : (["read \(read)"] + placeMiss + inputs.map { "\($0) not read" } + ["\(catalogue) catalogue cards for \(Pattern.catalogue.count) entries"]).joined(separator: "; "))
        // figure-once: every card the gate reads, as it reads normally and in verbose mode (where the readings carry
        // their figures), and the trust line under a trusted job's card, at each of its limits
        // a made-up card with a repeat, and a made-up trust line that repeats its headline's figure, go through the same
        // sweeps and must be found, so a sweep that reads nothing fails, as it would not if only a pass were expected
        var repeats: [String] = []
        for (id, c) in cards + [("made-up", makeCard("Site is still busy after 3 hours.", "It waits 3 hours.", []))] {
            repeats += repeatedFigures(c).map { "\(id) \($0)" }
            repeats += repeatedFigures(verboseCard(c)).filter { !repeatedFigures(c).contains($0) }.map { "\(id) verbose \($0)" }
        }
        let trusted = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "export.py"], cwd: "/Users/x/Photos",
                                      start: now.addingTimeInterval(-40 * 3600), cores: 1.5)
        var underCards: [(String, Card, String)] = [("made-up", makeCard("Site is still busy after 8 hours.", "", []), "You trust Site, but it is busy for 8 hours.")]
        for (hours, thermal) in [(3.0, "nominal"), (3.0, "serious"), (28771.0 / 3600, "nominal"), (8.1, "nominal"), (9.5, "nominal"), (30, "nominal")] {
            let busy = hours * 3600
            let c = Card.make(trusted, now: now, busySince: now.addingTimeInterval(-busy))
            let line = Trust.overLimitReason(state: c.state, thermal: thermal, busyFor: busy).map { Trust.flaggedNote(name: "export.py", why: $0) } ?? Trust.promise
            underCards.append(("trusted job after \(hours) hours", c, line))
        }
        for (label, c, line) in underCards {
            repeats += repeatedFigures(c, also: [("trust", line)]).filter { !repeatedFigures(c).contains($0) }.map { "\(label) \($0)" }
        }
        let madeRepeats = ["made-up 3 hour: headline, explanation", "made-up 8 hour: headline, trust"]
        let repeatsFound = madeRepeats.allSatisfy(repeats.contains)
        repeats.removeAll { madeRepeats.contains($0) }
        let figureOnce = ("figure-once", repeatsFound && repeats.isEmpty,
                          repeatsFound && repeats.isEmpty ? "all \(cards.count) cards say each figure once, and the made-up repeats are found"
                          : (repeatsFound ? "" : "a made-up repeat not found; ") + "\(repeats.count) repeats: " + repeats.joined(separator: "; "))
        // headline-reader: the count on made-up headlines, a reading of 14 words and one of 15, a verdict of 4 words and
        // one of 11, the same 11 leading the headline (held to 14), and a leading verdict of 15
        func problemsForHeadline(_ reading: String, _ v: CardTemplate.Verdict?, first: Bool = false) -> [String] {
            headlineProblems(Card(state: .working, CardTemplate("Photo Export", .words(reading), v, verdictFirst: first), fixes: []))
        }
        let thirteen = "is one two three four five six seven eight nine ten eleven"
        let measureOK = problemsForHeadline(thirteen, .moreThanUsual).isEmpty
            && problemsForHeadline(thirteen + " twelve", .moreThanUsual) == ["first sentence of 15 words (Photo Export \(thirteen) twelve.)"]
            && problemsForHeadline("is done", .lowOnMemory) == ["verdict of 11 words (\(CardTemplate.Verdict.lowOnMemory.sentence))"]
            && problemsForHeadline("uses the most, 5.1 GB", .lowOnMemory, first: true).isEmpty
            && problemsForHeadline("is done", nil).isEmpty && wordCount("It finishes at about 3:45pm.") == 5
            && verdictProblems(["It is stuck.", "Stuck.", "One two three four five six seven eight nine.", "One two three four five six seven eight nine ten."]) == ["verdict Stuck. (1 words)", "verdict One two three four five six seven eight nine ten. (10 words)"]
            && verdictProblems(["Seven words lead the headline on this card.", "\(thirteen) twelve thirteen fourteen."], leading: true) == ["verdict \(thirteen) twelve thirteen fourteen. (15 words)"]
            && everyVerdict(now).filter(leads).count == 2
            // 26 verdicts: a new one adds its place in verdictPosition, in everyVerdict, and here
            && Array(Set(everyVerdict(now).map(verdictPosition))).sorted() == Array(0...25) && Set(everyVerdict(now).map(\.sentence)).count == 30
        let headReader = ("headline-reader", measureOK, measureOK ? "14 words pass and 15 fail; a verdict of 4 passes and 11 fails, and passes when it leads; a leading verdict of 15 fails" : "the count is wrong on made-up headlines")
        // headline-length: every card's headline, and every verdict, used by a sample or not
        // each sweep with a made-up headline of 15 words, a verdict of 1, and a leading verdict of 15, which must be found
        var long: [String] = []
        for (id, c) in cards + [("made-up", makeCard("Photo Export \(thirteen) twelve.", "", []))] { long += headlineProblems(c).map { "\(id): \($0)" } }
        var verdicts = verdictProblems(everyVerdict(now).filter { !leads($0) }.map(\.sentence) + ["Stuck."])
            + verdictProblems(everyVerdict(now).filter(leads).map(\.sentence) + ["\(thirteen) twelve thirteen fourteen."], leading: true)
        let madeLong = ["made-up: first sentence of 15 words (Photo Export \(thirteen) twelve.)"], madeVerdicts = ["verdict Stuck. (1 words)", "verdict \(thirteen) twelve thirteen fourteen. (15 words)"]
        let longFound = madeLong.allSatisfy(long.contains) && madeVerdicts.allSatisfy(verdicts.contains)
        long.removeAll { madeLong.contains($0) }
        verdicts.removeAll { madeVerdicts.contains($0) }
        if !longFound { verdicts.append("a made-up long headline or verdict not found") }
        // a forecast 3 days off gives its day, and its clock time is in the Nerdy stuff the panel shows (Watcher.busyCard)
        let finish = now.addingTimeInterval(3 * 24 * 3600)
        let far = Evidence.sample(name: "Python", path: "/opt/homebrew/bin/python3", args: ["python3", "build.py"], cwd: "/Users/x/Photo Export",
                                  start: now.addingTimeInterval(-7200), cores: 6,
                                  progress: Progress(file: "/tmp/build.log", line: "100/26512 passages", done: 100, total: 26512, unit: "passages",
                                                     minutesLeft: 3 * 24 * 60, lineTime: now))
        let farCard = Card.make(far, now: now, busySince: now.addingTimeInterval(-7200)), farHead = farCard.headline
        let farDetails = Watcher.busyCard(far, pid: far.pid, card: farCard, helper: nil, buildFolder: nil, busySince: now.addingTimeInterval(-7200), now: now, alsoBusy: [], log: []).details
        if !farHead.hasSuffix(" It finishes on \(Fmt.day(finish)).") || !farDetails.contains(where: { $0.hasPrefix("Finishes: about \(Fmt.time(finish)) (") }) {
            verdicts.append("a forecast 3 days off: \(farHead) with Nerdy stuff \(farDetails.filter { $0.hasPrefix("Finishes") })")
        }
        let headline = ("headline-length", long.isEmpty && verdicts.isEmpty,
                        long.isEmpty && verdicts.isEmpty ? "all \(cards.count) cards: first sentence at most 14 words, verdict 3 to 9 (14 when it leads); every verdict too, and a forecast's clock time in Nerdy stuff when it is days off; the made-up ones found"
                        : (long + verdicts).joined(separator: "; "))
        // trust-words: every line under a trusted card, with card-template's word check (the lines are not written from
        // the template, so card-template does not read them): each reason a trusted card is shown anyway, the memory
        // card's line at both levels, and the promise
        let reasons = [Trust.overLimitReason(state: .stalled, thermal: "nominal", busyFor: 60), Trust.overLimitReason(state: .working, thermal: "serious", busyFor: 60),
                       Trust.overLimitReason(state: .working, thermal: "nominal", busyFor: Trust.limitHours * 3600)].compactMap { $0 }
        let lines = reasons.map { Trust.flaggedNote(name: "export.py", why: $0) } + [false, true].map { Trust.memoryNote(name: "Chat", critical: $0) } + [Trust.promise]
        var wordProblems: [String] = []
        for l in lines + ["You trust Site, but it looks stuck."] {
            wordProblems += CardTemplate.problems(Card(state: .unknown, headline: l, explanation: "", fixes: [])).map { "\(l) \($0)" }
        }
        let madeWord = wordProblems.filter { $0.hasPrefix("You trust Site, but it looks stuck.") }
        wordProblems.removeAll { madeWord.contains($0) }
        let trustOK = reasons.count == 3 && wordProblems.isEmpty && !madeWord.isEmpty
        let trust = ("trust-words", trustOK, trustOK ? "all \(lines.count) lines under a trusted card keep the word list"
                     : "\(reasons.count) reasons; " + (madeWord.isEmpty ? "the made-up line not found; " : "") + wordProblems.joined(separator: "; "))
        return [reader, figureOnce, headReader, headline, trust]
    }
}
