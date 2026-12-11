import Foundation

/// Checks for the line the memory card says when a program's memory kept growing (MemoryAdvice.growthLine): whose it is,
/// its words, and where it never shows. Each mechanism has its own check, so breaking one on purpose fails that check and
/// no other mechanism hides it.
extension Fixture {
    static func memoryGrowersSamples(_ now: Date) -> [(String, Card)] { [] }

    static func memoryGrowersChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        let since = now.addingTimeInterval(-26 * 3600)
        let grew = MemoryGrowth.Growth(from: 1_900_000_000, to: 3_100_000_000, since: since)
        let bigger = MemoryGrowth.Growth(from: 800_000_000, to: 3_900_000_000, since: since)
        let claude = MemGroup(key: "/Applications/Claude.app", name: "Claude", kind: .app, bundle: "/Applications/Claude.app", bytes: 3_100_000_000, count: 6)
        let chrome = MemGroup(key: "/Applications/Google Chrome.app", name: "Google Chrome", kind: .browser, bundle: "/Applications/Google Chrome.app", bytes: 5_100_000_000, count: 30)
        let slack = MemGroup(key: "/Applications/Slack.app", name: "Slack", kind: .app, bundle: "/Applications/Slack.app", bytes: 1_600_000_000, count: 5)
        let finder = MemGroup(key: "macos-Finder", name: "Finder", kind: .macOS, bundle: nil, bytes: 900_000_000, count: 1)
        let tight = leakTightMac()
        func card(_ groups: [MemGroup], _ growers: [MemoryAdvice.Grower], leak: Leaks.Leak? = nil) -> Card {
            var c = MemoryContext(); c.growers = growers
            return MemoryAdvice.card(groups, mac: tight, now: now, context: c, leak: leak)
        }
        func grower(_ g: MemGroup, _ growth: MemoryGrowth.Growth = grew) -> MemoryAdvice.Grower { .init(groupKey: g.key, growth: growth) }
        let said = "memory grew from 1.8 GB to 2.9 GB in the last 26 hours"

        // the biggest user grew: "Its", and the sentence is on the open card once, with the shorter line for the closed card
        let own = card([claude, slack], [grower(claude)])
        out.append(("memory-grower-biggest-says-its", own.grew?.closed == "Its \(said)." && own.explanation.contains("Its \(said), so less is left for other programs.")
                    && own.explanation.components(separatedBy: "memory grew").count == 2 && own.headline.contains("Claude"), "\(own.headline) | \(own.explanation)"))

        // a smaller program grew: it is named, and the headline and options stay about the biggest user
        let other = card([chrome, claude], [grower(claude)])
        let plain = card([chrome, claude], [])
        out.append(("memory-grower-smaller-is-named", other.grew?.closed == "Claude's \(said)." && other.explanation.contains("Claude's \(said), so less is left")
                    && other.headline == plain.headline && other.fixes.map(\.id) == plain.fixes.map(\.id), "\(other.headline) | \(other.explanation)"))

        // nothing grew: the card is what it was
        out.append(("memory-grower-absent-without-growth", plain.grew == nil && !plain.explanation.contains("memory grew") && !plain.explanation.contains("Its memory"), plain.explanation))

        // never a browser (its own card) or macOS's own, even when the record names one
        let skipped = card([claude, chrome, finder], [grower(chrome), grower(finder)])
        out.append(("memory-grower-never-browser-or-macos", skipped.grew == nil && !skipped.explanation.contains("memory grew"), skipped.explanation))
        // a browser in the list does not hide a program behind it
        let behind = card([claude, chrome, finder], [grower(chrome), grower(finder), grower(claude)])
        out.append(("memory-grower-skips-to-next", behind.grew?.closed == "Its \(said).", behind.grew?.closed ?? "-"))

        // a record whose group is not among the groups (the program ended) says nothing
        out.append(("memory-grower-gone-says-nothing", card([claude], [MemoryAdvice.Grower(groupKey: "/Applications/Gone.app", growth: grew)]).grew == nil, "group not listed"))

        // one line, the first listed (the largest growth): never both
        let two = card([chrome, claude, slack], [grower(slack, bigger), grower(claude)])
        out.append(("memory-grower-one-line-largest-first", two.grew?.closed.hasPrefix("Slack's memory grew from 762 MB") == true && two.explanation.components(separatedBy: "memory grew").count == 2,
                    two.explanation))

        // the Leaks card keeps its own words and is not said twice for the same program; another program that grew still gets a line
        let leak = Leaks.Leak(from: 1_200_000_000, to: 3_100_000_000, since: since)
        let leaking = card([claude, slack], [grower(claude)], leak: leak)
        let plainLeak = card([claude, slack], [], leak: leak)
        out.append(("memory-grower-not-twice-with-leak", leaking.grew == nil && leaking.explanation == plainLeak.explanation && leaking.headline == plainLeak.headline
                    && leaking.fixes.map(\.id) == plainLeak.fixes.map(\.id), leaking.explanation))
        let leakAndOther = card([claude, slack], [grower(claude), grower(slack, bigger)], leak: leak)
        out.append(("memory-grower-other-program-with-leak", leakAndOther.grew?.closed.hasPrefix("Slack's memory grew") == true && leakAndOther.headline == plainLeak.headline,
                    leakAndOther.grew?.closed ?? "-"))

        // two programs of the same name: told apart, and the line starts with a capital
        let nodeA = MemGroup(key: "other-node", name: "node", kind: .other, bundle: nil, bytes: 3_000_000_000, count: 1)
        let nodeB = MemGroup(key: "job-77", name: "a script", kind: .job, bundle: nil, bytes: 2_500_000_000, count: 1, pid: 77)
        let jobs = card([nodeA, nodeB], [grower(nodeB)])
        out.append(("memory-grower-job-named-in-capitals", jobs.grew?.closed.first?.isUppercase == true && jobs.grew?.closed.contains("memory grew") == true, jobs.grew?.closed ?? "-"))

        // a program with the same name as the biggest user cannot be told from it by name, so it is not named
        let twin = MemGroup(key: "/Users/x/Applications/Claude.app", name: "Claude", kind: .app, bundle: "/Users/x/Applications/Claude.app", bytes: 2_000_000_000, count: 2)
        out.append(("memory-grower-same-name-not-named", card([claude, twin], [grower(twin)]).grew == nil, card([claude, twin], [grower(twin)]).explanation))

        // a group now smaller than the program was when it began to grow: the record is stale or the program restarted
        let shrunk = MemGroup(key: claude.key, name: "Claude", kind: .app, bundle: claude.bundle, bytes: 600_000_000, count: 6)
        out.append(("memory-grower-smaller-than-it-began-says-nothing", card([shrunk], [grower(shrunk)]).grew == nil && card([chrome, shrunk], [grower(shrunk)]).grew == nil, "600 MB now, began at 1.8 GB"))

        // several processes of one name are one group the record (one process) cannot speak for
        let many = MemGroup(key: "other-node", name: "node", kind: .other, bundle: nil, bytes: 2_800_000_000, count: 4)
        let one = MemGroup(key: "other-node", name: "node", kind: .other, bundle: nil, bytes: 2_800_000_000, count: 1)
        out.append(("memory-grower-merged-group-says-nothing", card([many, claude], [grower(many)]).grew == nil && card([one, claude], [grower(one)]).grew != nil, "4 processes: none; 1: said"))

        // a name keeps its own spelling, and a name ending in s takes an apostrophe alone
        let zoom = MemGroup(key: "/Applications/zoom.us.app", name: "zoom.us", kind: .app, bundle: "/Applications/zoom.us.app", bytes: 2_100_000_000, count: 3)
        let notes = MemGroup(key: "/Applications/Notes.app", name: "Notes", kind: .app, bundle: "/Applications/Notes.app", bytes: 2_100_000_000, count: 1)
        out.append(("memory-grower-name-spelling", card([chrome, zoom], [grower(zoom)]).grew?.closed.hasPrefix("zoom.us' memory grew") == true
                    && card([chrome, notes], [grower(notes)]).grew?.closed.hasPrefix("Notes' memory grew") == true,
                    "\(card([chrome, zoom], [grower(zoom)]).grew?.closed ?? "-") | \(card([chrome, notes], [grower(notes)]).grew?.closed ?? "-")"))

        // the span is said in days from 48 hours, as on the busy-program card
        let days = card([chrome, claude], [grower(claude, MemoryGrowth.Growth(from: 1_900_000_000, to: 3_100_000_000, since: now.addingTimeInterval(-51 * 3600)))])
        out.append(("memory-grower-days", days.grew?.closed.hasSuffix("in the last 2 days.") == true, days.grew?.closed ?? "-"))

        // varied: both memory levels, every kind of group first, the card's own rules hold, at most 3 sentences, the words never say leak
        let kinds: [(String, [MemGroup], MemGroup)] = [("app", [claude, slack], claude), ("browser first", [chrome, claude], claude), ("job first", [nodeA, claude], claude),
                                                       ("other", [claude, nodeA], nodeA)]
        var bad: [String] = []
        for level in ["warning", "critical"] {
            for (label, groups, g) in kinds {
                var s = tight; s.memoryPressure = level
                var c = MemoryContext(); c.growers = [grower(g)]
                let made = MemoryAdvice.card(groups, mac: s, now: now, context: c)
                let said = made.grew?.face ?? ""
                if made.grew == nil || !made.explanation.contains(said) || CardTemplate.split(made.explanation).count > 3 || !CardTemplate.problems(made).isEmpty
                    || made.explanation.lowercased().contains("leak") || made.explanation.contains("not from new work") { bad.append("\(level) \(label)") }
            }
        }
        out.append(("memory-grower-fits-the-card-rules", bad.isEmpty, bad.isEmpty ? "8 cards" : "failed: \(bad)"))

        // the record's process maps to its group by the same rule the card's groups use: an app's helper to its app, a script to its own
        let helper = MemoryAdvice.group(pid: 500, path: "/Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper", args: [], footprint: 1)
        let script = MemoryAdvice.group(pid: 77, path: "/opt/homebrew/bin/node", args: ["node", "serve.js"], footprint: 1)
        out.append(("memory-grower-record-maps-to-group", helper?.key == "/Applications/Claude.app" && script?.key == "job-77", "\(helper?.key ?? "-") | \(script?.key ?? "-")"))
        return out
    }
}
