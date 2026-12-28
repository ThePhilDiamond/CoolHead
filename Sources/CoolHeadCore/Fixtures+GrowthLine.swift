import Foundation

/// Checks for the line a busy-program card says when the program's memory kept growing for hours (MemoryGrowth.Said): its
/// words, where it shows, and where it never does. Each mechanism has its own check, so breaking one on purpose fails
/// that check and no other mechanism hides it.
extension Fixture {
    static func growthLineSamples(_ now: Date) -> [(String, Card)] { [] }

    static func growthLineChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        let busy = now.addingTimeInterval(-19 * 3600)
        let job = Evidence.sample(name: "node", path: "/opt/homebrew/bin/node", args: ["node", "server.js"], cwd: "/Users/x/Site",
                                  start: busy, cores: 1.2)
        let grew = MemoryGrowth.Growth(from: 1_300_000_000, to: 2_800_000_000, since: busy)
        let face = "Its memory grew from 1.2 GB to 2.6 GB in the last 19 hours, so less is left for other programs."
        let closed = "Its memory grew from 1.2 GB to 2.6 GB in the last 19 hours."
        let with = Card.make(job, now: now, busySince: busy, memoryGrowth: grew)
        let without = Card.make(job, now: now, busySince: busy)

        // the open card says it, once, in the explanation; the closed card has its shorter line
        out.append(("growth-line-words", with.cardID == "job" && with.explanation.contains(face) && with.grew?.face == face && with.grew?.closed == closed
                    && with.explanation.components(separatedBy: "memory grew").count == 2,
                    "\(with.cardID ?? "-"): \(with.explanation) | \(with.grew?.closed ?? "-")"))

        // no growth, no line: the card is what it was
        out.append(("growth-line-absent-without-growth", without.grew == nil && !without.explanation.contains("memory") && without.headline == with.headline,
                    without.explanation))

        // at most 3 sentences, the card's own rules hold, and every sentence the card had is still on it or in Nerdy stuff, not lost
        out.append(("growth-line-fits-the-card-rules", CardTemplate.problems(with).isEmpty && CardTemplate.split(with.explanation).count <= 3
                    && CardTemplate.split(without.explanation).allSatisfy { (with.facts + [with.explanation]).joined(separator: " ").contains($0) },
                    "\(CardTemplate.problems(with)) | facts \(with.facts)"))

        // varied: every busy-program sample (progress, stalled, waiting, no signs, a virtual machine, other states) keeps the
        // sentence on its face within 3 sentences, with the card's own rules still holding
        let samples = all(now).filter { JobCard.samples.contains($0.id) }
        let bad = samples.compactMap { f -> String? in
            let c = Card.make(f.evidence, now: now, busySince: now.addingTimeInterval(-f.busyFor), memoryGrowth: grew)
            guard c.cardID == "job", c.state != .quiet else { return nil }
            return c.explanation.contains(face) && CardTemplate.split(c.explanation).count <= 3 && CardTemplate.problems(c).isEmpty ? nil : f.id
        }
        out.append(("growth-line-on-every-job-sample", !samples.isEmpty && bad.isEmpty, "\(samples.count) samples; failing: \(bad)"))

        // varied: a warm Mac (an effect sentence), a graphics-chip line, on battery (a battery effect): the open card keeps the
        // sentence the closed card shows
        let hot = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model", start: busy, cores: 3)
        let warmCards = [Card.make(hot, now: now, busySince: busy, warm: true, memoryGrowth: grew),
                         Card.make(hot, now: now, busySince: busy, warm: true, battery: 40, memoryGrowth: grew),
                         Card.make(job, now: now, busySince: busy, warm: true, gameRunning: "Hades", memoryGrowth: grew)]
        let lost = warmCards.filter { $0.grew != nil && !$0.explanation.contains(face) }.count
        out.append(("growth-line-kept-on-a-warm-card", warmCards.allSatisfy { $0.grew != nil } && lost == 0 && warmCards.allSatisfy { CardTemplate.split($0.explanation).count <= 3 },
                    warmCards.map(\.explanation).joined(separator: " | ")))

        // the words the card rules ban are in neither the sentence nor Nerdy stuff's lines about it
        let shownNerdy = NerdyStuff.busy(job, card: with, busySince: busy, now: now)
        let nerdyWords = (shownNerdy.saw.filter { $0.name == "Memory growth" }.map(\.value) + shownNerdy.verdict.filter { $0.hasPrefix("Memory growth") } + [face, closed])
        out.append(("growth-line-words-pass-the-rules", nerdyWords.allSatisfy { CardTemplate.clarity($0).isEmpty }, nerdyWords.flatMap { CardTemplate.clarity($0) }.joined(separator: "; ")))

        // never the word leak, a verdict, or a reason, on the card, the closed line, or Nerdy stuff
        let nerdy = NerdyStuff.busy(job, card: with, busySince: busy, now: now)
        let said = ([with.headline, with.explanation, with.grew?.closed ?? ""] + nerdy.saw.map(\.value) + nerdy.verdict).joined(separator: " ").lowercased()
        out.append(("growth-line-never-says-why", !said.contains("leak") && !said.contains("not from new work") && with.template?.verdict == without.template?.verdict,
                    "leak in text: \(said.contains("leak"))"))

        // Nerdy stuff has the figures with their source, and the rule with its limit
        out.append(("growth-line-nerdy-stuff", nerdy.saw.contains { $0.name == "Memory growth" && $0.value.hasPrefix("1.2 GB to 2.6 GB in 19 hours") }
                    && nerdy.verdict.contains { $0.hasPrefix("Memory growth: shown for a program of 500 MB or more") && $0.contains("not why") },
                    nerdy.saw.map(\.name).joined(separator: ", ")))
        let plain = NerdyStuff.busy(job, card: without, busySince: busy, now: now)
        out.append(("growth-line-nerdy-absent-without-growth", !plain.saw.contains { $0.name == "Memory growth" } && !plain.verdict.contains { $0.hasPrefix("Memory growth") },
                    plain.saw.map(\.name).joined(separator: ", ")))

        // only the busy-program card says it: a card that explains a known program does not
        let spotlight = Evidence.sample(name: "mds_stores", path: "/System/Library/Frameworks/CoreServices.framework/mds_stores",
                                        start: now.addingTimeInterval(-48 * 3600), cores: 1.5)
        let other = Card.make(spotlight, now: now, busySince: now.addingTimeInterval(-48 * 3600), memoryGrowth: grew)
        out.append(("growth-line-only-on-the-busy-program-card", other.cardID != "job" && other.grew == nil && !other.explanation.contains("memory grew"),
                    "\(other.cardID ?? "-"): \(other.explanation)"))

        // verbose mode says every sentence, with none moved to Nerdy stuff, so the growth sentence is in it
        out.append(("growth-line-in-verbose-mode", with.verboseExplanation.contains(face) && !without.verboseExplanation.contains("memory grew"), with.verboseExplanation))

        // a program that is not busy now has no card to say it on
        let calm = Evidence.sample(name: "node", path: "/opt/homebrew/bin/node", args: ["node", "server.js"], cwd: "/Users/x/Site", start: busy, cores: 0)
        let quiet = Card.make(calm, now: now, busySince: nil, memoryGrowth: grew)
        out.append(("growth-line-not-on-a-quiet-card", quiet.state == .quiet && quiet.grew == nil && !quiet.explanation.contains("memory grew"), "\(quiet.state): \(quiet.explanation)"))

        // a rewrite of the card (a rule line, a unit's option) keeps it, and its provenance stays
        let rewritten = with.adding(effect: "It is under a rule.")
        out.append(("growth-line-survives-a-rewrite", rewritten.grew == with.grew && rewritten.explanation.contains(face), rewritten.explanation))
        let script = storyProcess(path: "/opt/homebrew/bin/node", script: "serve.js", start: busy)
        let story = Card.make(script, now: now, busySince: busy, memoryGrowth: grew)
        out.append(("growth-line-keeps-the-story", story.cardID == "job" && story.grew != nil && story.provenance == Card.make(script, now: now, busySince: busy).provenance && story.provenance != nil,
                    "\(story.provenance?.paragraphs.count ?? 0) paragraphs"))

        // when the explanation is full, the first evidence and the first effect stay, then the growth sentence; the rest moves
        var t = CardTemplate("Site", .working, .normal, evidence: ["First.", "Second."], effect: ["It adds heat."])
        t.grew = MemoryGrowth.describeGrowth(grew, now: now)
        let pieces = t.pieces
        out.append(("growth-line-priority", pieces.shown == ["First.", face, "It adds heat."] && pieces.overflow == ["Second."],
                    "\(pieces.shown) | \(pieces.overflow)"))
        // a first piece of two sentences, and an effect: the growth sentence still shows (the closed card's line must not
        // vanish on opening), and what does not fit moves to Nerdy stuff
        var noRoom = t; noRoom.evidence = ["First one. First two."]
        out.append(("growth-line-priority-shows-first", noRoom.pieces.shown == ["First one. First two.", face] && noRoom.pieces.overflow == ["It adds heat."],
                    "\(noRoom.pieces.shown) | \(noRoom.pieces.overflow)"))
        // no evidence at all and three effects: each index once, so three sentences show
        var bare = t; bare.evidence = []; bare.effect = ["One.", "Two.", "Three."]
        out.append(("growth-line-priority-each-index-once", bare.pieces.shown == [face, "One.", "Two."] && bare.pieces.overflow == ["Three."],
                    "\(bare.pieces.shown) | \(bare.pieces.overflow)"))

        // the time: hours up to 47, days from 48
        let hours: [Double] = [0, 1, 1.4, 6, 47.4, 47.6, 48, 60]
        let spans: [String] = hours.map { MemoryGrowth.spanWords($0 * 3600) }
        let want: [String] = ["1 hour", "1 hour", "1 hour", "6 hours", "47 hours", "2 days", "2 days", "3 days"]
        out.append(("growth-line-span-words", spans == want, "\(spans)"))

        // the record is matched by process number and start time: a reused number, or another start, has no growth
        let key = ProgramSeries.Key(name: "node", pid: 4242, start: busy)
        let list = [(key: key, growth: grew)]
        out.append(("growth-line-matches-by-number-and-start", MemoryGrowth.match(list, pid: 4242, start: busy) == grew
                    && MemoryGrowth.match(list, pid: 4243, start: busy) == nil && MemoryGrowth.match(list, pid: 4242, start: busy.addingTimeInterval(1)) == nil
                    && MemoryGrowth.match(list, pid: 4242, start: nil) == nil, "matched, other number, other start, no start"))
        return out
    }
}
