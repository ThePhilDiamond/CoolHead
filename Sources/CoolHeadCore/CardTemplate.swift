import Foundation

/// The card template (docs/BRAND.md, Card template; the rules and their sources are in docs/CARD-TEMPLATE.md).
/// Every card fills the same slots, and the sentences are written here from them, in simple English that a person who
/// learned English as a second language reads correctly the first time: the simple present for now, the simple past
/// for a measured stretch of time, never the present perfect ("has used"), no negative or conditional contractions
/// (GOV.UK's rule: "it's" is fine, "isn't" is "is not"), no idioms, and one word for each idea.
///
/// - Headline: subject, reading, verdict. "A Google Chrome tab is still working hard after 1 hour. This is more than usual."
/// - Explanation: how we know (evidence), then what it means for you (effect).
/// - Each option: what it does, what you lose (`Loss`), and "You can undo this." where Cool Head can undo it.
public struct CardTemplate: Equatable {
    /// What the card is about, named the same way on every card: "Photo Export", "A Google Chrome tab".
    public var subject: String
    public var reading: Reading?
    public var verdict: Verdict?
    /// How we know, as full sentences.
    public var evidence: [String]
    /// What it means for you, as full sentences.
    public var effect: [String]

    /// The verdict leads the headline: on a memory card the verdict is about the whole Mac, and the subject is only who
    /// uses the most ("Apps and programs are using almost all of your Mac's memory. Google Chrome uses the most, 5.1 GB.").
    public var verdictFirst = false
    /// A program's memory that kept growing for hours (see MemoryGrowth): one sentence on the open card, ahead of what it
    /// means for you, and a line on the closed card. Set only on a busy-program card (see Card.make).
    public var grew: MemoryGrowth.Said?

    public init(_ subject: String, _ reading: Reading?, _ verdict: Verdict?, evidence: [String] = [], effect: [String] = [], verdictFirst: Bool = false) {
        self.subject = subject; self.reading = reading; self.verdict = verdict; self.evidence = evidence; self.effect = effect
        self.verdictFirst = verdictFirst
    }

    /// A word a reader may not know, defined once in the terms footer under the cards: one visible line that names
    /// it, under every card on screen, however many use it, so no card carries the definition itself: a standard place
    /// to explain terms. A term joins the list only when a card uses it and a reader is likely to confuse it.
    public struct Term: Equatable {
        public let id: String
        /// The words on a card that bring it up.
        public let pattern: String
        public let definition: String
    }

    /// Memory and storage, which many people don't tell apart: brought up by either word, since a card that says
    /// one may still leave the reader thinking of the other.
    public static let terms = [
        Term(id: "memory-storage", pattern: #"\b(?:[Mm]emory|[Ss]torage)\b"#,
             definition: "Memory is where apps and programs work. Storage is where your files are kept."),
    ]

    /// Every word a card shows: its headline, explanation, and each option's title and consequence.
    static func text(_ c: Card) -> String {
        ([c.headline, c.explanation] + c.fixes.flatMap { [$0.title, $0.consequence] }).joined(separator: " ")
    }

    /// The terms the footer defines under these cards, each once, in the list's order; empty when none is used.
    public static func terms(for cards: [Card]) -> [Term] {
        terms.filter { t in cards.contains { text($0).range(of: t.pattern, options: .regularExpression) != nil } }
    }

    /// One measurement; its type sets its words and its tense. Something still going on is said in the present, with
    /// "still … after" and how long (never "has been", which learners misread, and never the simple past, which reads
    /// as over: docs/CARD-TEMPLATE.md); the past is only for an event that is over. How hard something works is
    /// "working hard" here, and its figure is in Nerdy stuff, since a reader can't judge "1 core" (plain-reader review,
    /// 26 November 2026); the figure stays in the reading for a fuller rendering.
    public enum Reading: Equatable {
        /// "is working hard"
        case coresNow(Double)
        /// "still works hard at Slow and steady"
        case coresUnderLimit(Double, CPUCap.Level)
        /// "is still working hard after 1 hour"
        case coresFor(Double, TimeInterval)
        /// "is still keeping the graphics chip busy after 1 hour"
        case graphicsFor(Double, TimeInterval)
        /// "is still busy after 3 hours"
        case busyFor(TimeInterval)
        /// "is 96% done"
        case done(Double)
        /// "is working"
        case working
        /// "made its last progress at 1:39pm" (an event that is over)
        case noProgressAfter(Date)
        /// "started at 3:38pm" (an event that is over)
        case startedAt(Date)
        /// "waits for another job"
        case waitsFor(String)
        /// "is not busy now"
        case quiet
        /// Any other reading, in the present or, for an event that is over, the past, without its period.
        case words(String)

        public var words: String {
            switch self {
            case .coresNow: return "is working hard"
            case .coresUnderLimit(_, let l): return "still works hard at \(l.name)"
            case .coresFor(_, let d): return "is still working hard after \(Fmt.duration(d))"
            case .graphicsFor(_, let d): return "is still keeping the graphics chip busy after \(Fmt.duration(d))"
            case .busyFor(let d): return "is still busy after \(Fmt.duration(d))"
            case .done(let f): return "is \(Fmt.percent(f)) done"
            case .working: return "is working"
            case .noProgressAfter(let t): return "made its last progress at \(Fmt.time(t))"
            case .startedAt(let t): return "started at \(Fmt.time(t))"
            case .waitsFor(let what): return "waits for \(what)"
            case .quiet: return "is not busy now"
            case .words(let w): return w
            }
        }

        /// The same reading with its figure, for verbose mode, where the figure is on the card itself: "is still using
        /// about 1.5 cores after 1 hour". A reading without a figure reads as it does in `words`.
        public var verboseWords: String {
            switch self {
            case .coresNow(let c): return "is using about \(Fmt.cores(c))"
            case .coresUnderLimit(let c, let l): return "still uses about \(Fmt.cores(c)) at \(l.name)"
            case .coresFor(let c, let d): return "is still using about \(Fmt.cores(c)) after \(Fmt.duration(d))"
            case .graphicsFor(let g, let d): return "is still using \(Fmt.share(g)) of the graphics chip after \(Fmt.duration(d))"
            default: return words
            }
        }
    }

    /// What Cool Head thinks, from a closed set: each verdict has one meaning, and no card writes its own.
    public enum Verdict: Equatable {
        /// Expected; nothing to do.
        case normal
        /// Programs wait their turn for the chip: at least twice as many tasks ready to run as it has cores.
        case everythingSlower
        /// Expected work after a macOS update.
        case normalAfterUpdate
        /// It was busy, and is not now.
        case notBusyNow
        /// Paused by you, and waiting for you to continue it.
        case waitsForYou
        /// It looks like malware (a disguise): the brief disclaimer is in "probably".
        case probablyHarmful
        /// It holds the Mac awake while it does almost nothing.
        case probablyForgot
        /// Expected work, running past its usual length.
        case longerThanUsual
        /// It costs more than this kind of thing normally does, and we know what it is.
        case moreThanUsual
        /// It just started; Cool Head checks again.
        case waitAFewMinutes
        /// No progress for a while, from what Cool Head sees.
        case probablyStuck
        /// Shown directly: a restart didn't clear it.
        case stuck
        /// macOS marks it Not Responding: macOS's own words, a fact.
        case notResponding
        /// Limited or slowed, and still making heat.
        case stillAddsHeat
        /// The Mac moves data from memory to storage. Said as what open apps do, not as what the Mac lacks, since the
        /// fix is to close something, not to buy memory a Mac can't take.
        case lowOnMemory
        /// macOS says memory is critical.
        case veryLowOnMemory
        /// It grew with the same windows open (see Leaks).
        case probablyLeaks
        /// A part that reports errors or a fault that can come before it stops working (the drive).
        case mayFail
        /// macOS or the part itself says it needs a repair (the battery).
        case needsService
        /// Wear from use, as expected (a battery or drive with fewer years left).
        case normalWear
        /// Plugged in, and the battery still loses charge.
        case batteryDrains
        /// A part that is warm or hot: what to do is give it a break (the one other verdict that's advice).
        case letItCool
        /// A forecast from its own progress.
        case finishAt(Date)
        /// Its own estimate has passed.
        case almostDone
        /// Storage with less than 30 GB free (StorageWatch.almostFull, the memory card's line).
        case almostFull
        /// A forecast from storage's own steady fall: when it reaches the almost-full line (see StorageWatch).
        case almostFullAt(Date)

        public var sentence: String {
            switch self {
            case .normal: return "This is normal."
            case .everythingSlower: return "Everything on your Mac is slower."
            case .normalAfterUpdate: return "This is normal after an update."
            case .notBusyNow: return "It is not busy now."
            case .waitsForYou: return "It waits for you."
            case .probablyHarmful: return "It is probably harmful."
            case .probablyForgot: return "It probably forgot to stop."
            case .longerThanUsual: return "This is longer than usual."
            case .moreThanUsual: return "This is more than usual."
            case .waitAFewMinutes: return "Wait a few minutes."
            case .probablyStuck: return "It is probably stuck."
            case .stuck: return "It is stuck."
            case .notResponding: return "It is not responding."
            case .stillAddsHeat: return "It still adds heat."
            case .lowOnMemory: return "Apps and programs are using almost all of your Mac's memory."
            case .veryLowOnMemory: return "Apps and programs are using all of your Mac's memory."
            case .probablyLeaks: return "It probably leaks memory."
            case .mayFail: return "It may fail."
            case .needsService: return "It needs a repair."
            case .normalWear: return "This is normal wear."
            case .batteryDrains: return "The battery drains while plugged in."
            case .letItCool: return "Let it cool."
            // today or tomorrow with its clock time; later, its day alone, and the clock time is in Nerdy stuff
            // (NerdyStuff.busy), so the verdict stays within 9 words in every form
            case .finishAt(let t):
                let cal = Calendar.current
                return cal.isDateInToday(t) || cal.isDateInTomorrow(t) ? "It finishes at about \(Fmt.time(t))." : "It finishes on \(Fmt.day(t))."
            case .almostDone: return "It is almost done."
            case .almostFull: return "It is low."
            // like finishAt: today with its clock time; tomorrow or later, its day alone, with the time in Nerdy stuff,
            // so the verdict stays within 9 words
            case .almostFullAt(let t):
                let cal = Calendar.current
                if cal.isDateInToday(t) { return "At this rate, it will be low by \(Fmt.clock(t))." }
                // the forecast reaches at most 3 days ahead (StorageWatch.horizon), so a day's name is never unclear, and
                // "by Wednesday" keeps 9 words where "by 3 December" takes 10
                let weekday = DateFormatter(); weekday.locale = Locale(identifier: "en_US_POSIX"); weekday.dateFormat = "EEEE"
                return cal.isDateInTomorrow(t) ? "At this rate, it will be low tomorrow." : "At this rate, it will be low by \(weekday.string(from: t))."
            }
        }

        /// The verdict said of the subject itself, when the headline has no reading: "Foo is not responding."
        var predicate: String? {
            switch self {
            case .notResponding: return "is not responding"
            case .stuck: return "is stuck"
            case .probablyStuck: return "is probably stuck"
            case .needsService: return "needs a repair"
            default: return nil
            }
        }
    }

    /// What an option loses, from a closed set.
    public enum Loss: Equatable {
        case nothing
        case unsaved
        /// A job with a known stretch of work.
        case upTo(TimeInterval)
        /// A job whose work is unknown.
        case workItDid
        /// An app that asks before it closes anything unsaved.
        case asksToSave

        public var sentence: String {
            switch self {
            case .nothing: return "Nothing is lost."
            case .unsaved: return "Unsaved work is lost."
            case .upTo(let d): return "You may lose up to \(Fmt.duration(d)) of its work."
            case .workItDid: return "You may lose the work it did."
            case .asksToSave: return "It asks you to save your work first."
            }
        }
    }

    /// Said after what an option does, where Cool Head can undo it from the card or the Managed list.
    public static let undo = "You can undo this."

    /// An option's consequence: what it does ("This closes all its tabs."), what you lose, and the undo.
    public static func says(_ does: String?, _ loss: Loss? = nil, undo: Bool = false) -> String {
        [does, loss?.sentence, undo ? CardTemplate.undo : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// "the last hour", "the last 3 hours", "the last 25 minutes".
    static func last(_ d: TimeInterval) -> String {
        let words = Fmt.duration(d)
        switch words {
        case "1 hour": return "the last hour"
        case "1 minute", "under a minute": return "the last minute"
        default: return "the last \(words)"
        }
    }

    /// Effects joined into one sentence: "It adds heat, slows Hades, and uses a lot of battery power." Each is a verb
    /// phrase in the simple present; nil when there are none.
    public static func joinEffects(_ verbs: [String?]) -> String? {
        let v = verbs.compactMap { $0 }
        return v.isEmpty ? nil : "It \(Fmt.list(v))."
    }

    public var headline: String { headline(\.words) }

    /// Verbose mode's headline: the same slots, with the reading's figure (`Reading.verboseWords`).
    public var verboseHeadline: String { headline(\.verboseWords) }

    func headline(_ words: (Reading) -> String) -> String {
        let who = Fmt.sentenceStart(subject)
        guard let reading else {
            if let p = verdict?.predicate { return "\(who) \(p)." }
            return verdict.map { "\(who). \($0.sentence)" } ?? "\(who)."
        }
        if verdictFirst, let v = verdict { return "\(v.sentence) \(who) \(words(reading))." }
        return "\(who) \(words(reading))." + (verdict.map { " " + $0.sentence } ?? "")
    }

    /// Sentences in a text: ends at . ? or !, with any closing quote or bracket.
    static func sentenceCount(_ s: String) -> Int {
        s.components(separatedBy: CharacterSet.newlines).joined(separator: " ")
            .matches(of: #/[.?!]["”')]?(\s|$)/#).count
    }

    /// The explanation's pieces, at most 3 sentences: evidence first, then effect. Over that, the first evidence and the
    /// first effect stay, and the rest fill in, in order, while they fit; what doesn't fit goes to Nerdy stuff, so it is
    /// moved, not lost (an independent review found optional sentences stacking up to 6 on real inputs).
    public var pieces: (shown: [String], overflow: [String]) {
        // the growth sentence sits between how Cool Head knows and what it means for you
        let growth = grew.map { [$0.face] } ?? []
        let all = evidence + growth + effect
        guard all.map(CardTemplate.sentenceCount).reduce(0, +) > 3 else { return (all, []) }
        let firstEffect = effect.isEmpty ? nil : evidence.count + growth.count
        let growthAt = growth.isEmpty ? nil : evidence.count
        // the growth sentence stays first, so the open card says what the closed card's line says; then the first evidence
        // and the first effect, then the rest in order (each index once)
        var order: [Int] = []
        for i in (growthAt.map { [$0] } ?? []) + [0] + (firstEffect.map { [$0] } ?? []) + Array(all.indices) where all.indices.contains(i) && !order.contains(i) { order.append(i) }
        var kept = Set<Int>(), count = 0
        for i in order {
            let n = CardTemplate.sentenceCount(all[i])
            if count + n <= 3 || kept.isEmpty { kept.insert(i); count += n }
        }
        return (all.indices.filter(kept.contains).map { all[$0] }, all.indices.filter { !kept.contains($0) }.map { all[$0] })
    }

    public var explanation: String { pieces.shown.joined(separator: " ") }

    /// Verbose mode's explanation: every sentence, in order, with no limit of 3, since nothing moves to Nerdy stuff.
    public var verboseExplanation: String { (evidence + (grew.map { [$0.face] } ?? []) + effect).joined(separator: " ") }

    // MARK: - The check the selftest runs on every card made from the template

    /// Words and forms the rules leave out, each with the reason, found by a pattern (docs/CARD-TEMPLATE.md).
    static let banned: [(pattern: String, why: String)] = [
        // GOV.UK's rule: "it's", "you're", and "you'll" are fine; a negative or conditional contraction is spelled out,
        // and "'s" means only "is" (docs/CARD-TEMPLATE.md, Contractions)
        (negativeContraction, "a negative contraction"),
        (conditionalContraction, "a conditional contraction"),
        // only before been, had, or got, where "'s" can only be "has": "it's paused", "it's done", "it's red" are "is"
        (#"\b\w+'s\s+(?:not\s+)?(?:been|had|got)\b"#, "\"'s\" for \"has\", which reads as \"is\""),
        // "you've used", "they've stopped": the present perfect, contracted
        (#"\b\w+'ve\b"#, "the present perfect"),
        // "let's" is "let us"
        (#"\blet's\b"#, "\"we\", which is unclear on a card"),
        (#"\b(?:has|have)\s+(?:not\s+)?(?:been|done|had|gone|made|kept|run|found|seen|grown|slept|left|lost|got|put|set|come|become|risen|taken|given|\w+ed)\b"#, "the present perfect"),
        (#"\b(?:likely|seems?|looks|might|could|perhaps)\b"#, "a word for how sure outside probably, may, and usually"),
        (#"\b(?:since|around)\b"#, "a time word outside for the last, at, after, and about"),
        (#"\b(?:we|us|our)\b"#, "\"we\", which is unclear on a card"),
        // "moved over 256 MB" reads as "moved across" or "moved more than": an amount takes "more than", a time "in"
        // a time with no figure too: "builds over days", "over the last few hours", "over several weeks"
        (#"\bover\s+(?:about\s+)?(?:\d|half\b|a\s+(?:second|minute|hour|day|week|month|year)\b|(?:the\s+)?(?:(?:last|past|next)\s+)?(?:(?:a\s+)?few\s+|several\s+|many\s+)?(?:seconds|minutes|hours|days|weeks|months|years)\b)"#, "\"over\" with an amount or a time, which reads two ways: more than, or in"),
        (#"\b(?:process(?:es)?|helpers?|stalled|frozen|tight|services?|disk space)\b"#, "a word the word list replaces"),
        (#"\b(?:give it a minute|look it up|share this case|undo any time|takes you to|quit and reopen|the cause is unknown|reports nothing about its work|for the last|low on memory|low memory|memory is low)\b"#, "an idiom or a replaced phrase"),
        // two-word verbs; macOS's own Turn on, Turn off, Shut down, Back up, and plugged in are allowed
        (#"\b(?:comes?|came) back\b|\bcarr(?:y|ies) on\b|\bfigures? (?:it )?out\b|\bsets? up\b|\bgo(?:es)? on\b|\blooks? up\b|\bgives? back\b|\bbrings? (?:it )?back\b|\bslows? down\b|\bturns? down\b"#, "a two-word verb"),
    ]
    /// "can't", "isn't", "won't": spelled out everywhere, on cards and off (the selftest's contractions check reads
    /// every string in Sources for it).
    public static let negativeContraction = #"\b\w+n't\b"#
    /// "should've", "could've", and any "'d" ("it'd", "you'd"), which reads as "had" or "would".
    public static let conditionalContraction = #"\b(?:should|could|would|might|must)'ve\b|\b\w+'d\b"#
    /// The rules of the word list that hold beyond the cards, in Nerdy stuff, where technical words are fine: no
    /// negative or conditional contraction, no "'s" for "has", no present perfect, no "we", no "over" with an amount
    /// or a time. Each problem with the words it found.
    public static func clarity(_ text: String) -> [String] {
        // names with a dot (zoom.us, com.apple.mds, build.log) masked first, as the card check masks names
        let t = text.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: #"\S*[A-Za-z_]\.[A-Za-z]\S*"#, with: "Name", options: .regularExpression)
        return banned.filter { $0.why.hasSuffix(" contraction") || $0.why.hasPrefix("\"'s\"") || $0.why == "the present perfect" || $0.why.hasPrefix("\"we\"") || $0.why.hasPrefix("\"over\"") }
            .compactMap { b in t.range(of: b.pattern, options: [.regularExpression, .caseInsensitive]).map { "\(b.why) (\(t[$0]))" } }
    }

    /// Option titles that start with an action the word list replaces.
    static let replacedActions = #"^(?:End|Kill|Terminate|Resume|Bring|Refresh)\b"#

    /// How each option's consequence may begin: "This …", or a fixed phrase.
    static let consequenceStarts = ["This ", "Use this only if ", "You lose no work from after "] + [Loss.nothing, .unsaved, .workItDid, .asksToSave].map(\.sentence) + ["You may lose up to "]

    /// A text's sentences: each ends at . ? or !, with any closing quote or bracket.
    static func split(_ s: String) -> [String] {
        s.replacingOccurrences(of: #"([.?!]["”')]?)\s+"#, with: "$1\u{1}", options: .regularExpression)
            .components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Every way a card's words break the rules, as "headline: a negative contraction (isn't)"; empty when none does.
    /// Names are left out of the words checked (a program may be called "helper"), and curly apostrophes count as
    /// straight ones.
    public static func problems(_ c: Card) -> [String] {
        var out: [String] = []
        var parts = [("headline", c.headline), ("explanation", c.explanation)]
        // the line under the recommended option, and every option's tag from the closed list (docs/CARD-TEMPLATE.md,
        // Option cues)
        if let w = c.why { parts.append(("why", w)) }
        for f in c.fixes where !Fix.impacts.contains(f.impact) { out.append("\(f.id): impact \"\(f.impact)\" is not in the list") }
        for f in c.fixes {
            parts.append(("\(f.id) title", f.title))
            parts.append(("\(f.id) consequence", f.consequence))
            if case .guide(let steps) = f.kind { parts += steps.map { ("\(f.id) step", $0) } }
            if case .reveal(_, let steps) = f.kind { parts.append(("\(f.id) step", steps)) }
            if !f.consequence.isEmpty, !consequenceStarts.contains(where: { f.consequence.hasPrefix($0) }) {
                out.append("\(f.id) consequence: does not start with This or a fixed phrase (\(f.consequence.prefix(30)))")
            }
            if f.title.hasSuffix(".") { out.append("\(f.id) title: ends with a period") }
            if f.title.range(of: replacedActions, options: .regularExpression) != nil { out.append("\(f.id) title: an action the word list replaces (\(f.title))") }
        }
        // a term is defined in the footer, never on the card (so it's said once, however many cards use it)
        for t in terms where text(c).contains(t.definition) || t.definition.split(separator: ".").contains(where: { text(c).contains($0.trimmingCharacters(in: .whitespaces)) }) {
            out.append("\(t.id): defined on the card, not in the terms footer")
        }
        // at most 3 sentences of explanation (docs/CARD-TEMPLATE.md)
        let sentences = split(c.explanation)
        if sentences.count > 3 { out.append("explanation: \(sentences.count) sentences, more than 3") }
        // "This" begins an option's consequence, where it is the option; in the explanation it would be unclear
        for s in sentences where s.hasPrefix("This ") {
            out.append("explanation: a sentence starts with This (\(s.prefix(30)))")
        }
        // names masked, macOS's own "Service Recommended" kept, curly apostrophes straightened
        let names = (c.names + [c.template?.subject].compactMap { $0 }).filter { !$0.isEmpty }.sorted { $0.count > $1.count }
        for (part, raw) in parts {
            var text = raw.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "Service Recommended", with: "Rating")
            for n in names { text = text.replacingOccurrences(of: n, with: "Name") }
            // a quoted name, such as the one Search the web looks for, is a name too
            text = text.replacingOccurrences(of: #"\x{201C}[^\x{201D}]*\x{201D}"#, with: "Name", options: .regularExpression)
            for b in banned {
                if let r = text.range(of: b.pattern, options: [.regularExpression, .caseInsensitive]) { out.append("\(part): \(b.why) (\(text[r]))") }
            }
            // at most 25 words a sentence (ASD-STE100, GOV.UK)
            for s in split(raw) where s.split(separator: " ").count > 25 {
                out.append("\(part): a sentence of more than 25 words (\(s.prefix(30))…)")
            }
        }
        return out
    }
}

extension Card {
    /// Verbose mode's headline, from the card's slots with the reading's figure; the headline itself where the card
    /// isn't from the template, or its headline was not written from these slots.
    public var verboseHeadline: String {
        guard let t = template, t.headline == headline else { return headline }
        return t.verboseHeadline
    }

    /// Verbose mode's explanation, on a card with no key readings (`NerdyStuff.key`): every sentence, the ones moved
    /// to Nerdy stuff back in their place; the explanation itself where the card isn't from the template, or its
    /// explanation was not written from these slots.
    public var verboseExplanation: String {
        guard let t = template, t.explanation == explanation else { return explanation }
        return t.verboseExplanation
    }

    /// A card written from the template: its headline and explanation come from the slots.
    public init(state: JobState, _ t: CardTemplate, fixes: [Fix]) {
        self.init(state: state, headline: t.headline, explanation: t.explanation, fixes: fixes)
        template = t
        facts = t.pieces.overflow
    }

    /// This card with a sentence added, from an extra or a rule line, written through its template when it has one, so
    /// the 3-sentence limit and the rest of the rules hold; the card's record, names, and facts are kept.
    public func adding(evidence: String? = nil, effect: String? = nil, grew: MemoryGrowth.Said? = nil, fixes newFixes: [Fix]? = nil) -> Card {
        var c: Card
        if var t = template {
            if let evidence { t.evidence.append(evidence.trimmingCharacters(in: .whitespaces)) }
            if let effect { t.effect.append(effect.trimmingCharacters(in: .whitespaces)) }
            if let grew { t.grew = grew }
            c = Card(state: state, t, fixes: newFixes ?? fixes)
            c.facts = facts.filter { !(template?.pieces.overflow.contains($0) ?? false) } + c.facts
        } else {
            let added = [evidence, effect].compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            c = Card(state: state, headline: headline, explanation: ([explanation] + added).filter { !$0.isEmpty }.joined(separator: " "), fixes: newFixes ?? fixes)
            c.facts = facts
        }
        c.names = names; c.cardID = cardID; c.choice = choice; c.diagnosis = diagnosis; c.optionFacts = optionFacts
        c.drainsBattery = drainsBattery; c.batteryAlone = batteryAlone; c.provenance = c.provenance ?? provenance
        // the card's own pick, where one click took its place, is still the next once that's done (see Card.updatedAfter)
        if c.displaced == nil, let d = displaced, c.fixes.contains(where: { $0.id == d }) { c.displaced = d }
        return c
    }
}
