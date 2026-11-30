import Foundation

/// Checks for the crash-loop card (see CrashLoops.swift): crash reports' headers read right, only app crashes count, a
/// loop needs 5 crashes of one app in 24 hours, macOS's own apps aren't counted, and the card leaves the action to its
/// options. The live read prints counts only, never an app's name.
extension Fixture {
    static func crashHeader(_ app: String, bundle: String, _ time: Date, type: String = "309", fraction: Bool = true) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = fraction ? "yyyy-MM-dd HH:mm:ss.SS Z" : "yyyy-MM-dd HH:mm:ss Z"
        return #"{"app_name":"\#(app)","timestamp":"\#(f.string(from: time))","app_version":"9.1","bug_type":"\#(type)","os_version":"macOS 26.6.2 (25G212)","bundleID":"\#(bundle)","is_first_party":0,"name":"\#(app)","incident_id":"0F1E2D3C"}"#
    }

    /// `n` crashes of a made-up app, one every `every` seconds, the latest `ago` seconds before `now`.
    static func crashes(_ app: String, bundle: String, _ n: Int, every: TimeInterval, ago: TimeInterval = 600, now: Date) -> [CrashLoops.Crash] {
        (0..<n).map { CrashLoops.Crash(app: app, bundle: bundle, time: now.addingTimeInterval(-ago - Double($0) * every)) }
    }

    static func crashLoopsChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let t = now.addingTimeInterval(-3600)
        // a card's words for the review line (split out so the compiler type-checks each piece quickly)
        func said(_ c: LiveCard?) -> String {
            guard let c else { return "none" }
            let identity: String = c.nerdy?.identity.joined() ?? ""
            return [c.card.headline, c.card.explanation, identity].joined(separator: " ")
        }

        // the header: app crashes only, with or without hundredths of a second
        let a = CrashLoops.parseHeader(crashHeader("Backblaze", bundle: "com.backblaze.bzbmenu", t))
        let b = CrashLoops.parseHeader(crashHeader("Backblaze", bundle: "com.backblaze.bzbmenu", t, fraction: false))
        let hang = CrashLoops.parseHeader(crashHeader("Backblaze", bundle: "com.backblaze.bzbmenu", t, type: "288"))
        let r1 = a?.app == "Backblaze" && a?.bundle == "com.backblaze.bzbmenu" && abs((a?.time ?? .distantPast).timeIntervalSince(t)) < 1
            && b != nil && hang == nil && CrashLoops.parseHeader("not a header") == nil
        review.append(("crash-reads", r1, "app crash \(a.map { "\($0.app) \($0.bundle ?? "")" } ?? "none"); without hundredths \(b != nil); hang report counted \(hang != nil)"))

        // a loop: 5 in 24 hours, not 4; older ones don't count; macOS's own apps aren't counted
        let five = crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 3600, now: now)
        let four = crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 4, every: 3600, now: now)
        let old = crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 3, every: 3600, ago: 30 * 3600, now: now)
        let apple = crashes("Music", bundle: "com.apple.Music", 9, every: 600, now: now)
        let other = crashes("Docker", bundle: "com.docker.docker", 12, every: 600, now: now)
        let loops = CrashLoops.loops(five + apple + other, now: now)
        let l1 = loops.map(\.app) == ["Docker", "Backblaze"] && loops.last?.count == 5
            && CrashLoops.loops(four + old, now: now).isEmpty && CrashLoops.loops(apple, now: now).isEmpty
        review.append(("crash-loop-threshold", l1, loops.map { "\($0.app) \($0.count)" }.joined(separator: ", ")))

        // the card: count and time in the headline, needs a look, Look it up recommended, Console second
        let cards = CrashLoops.cards(five, now: now)
        let c = cards.first
        let c1 = cards.count == 1 && c?.card.headline.hasPrefix("Backblaze crashed 5 times") == true && c?.card.headline.contains("starting ") == true && c?.card.headline.contains(", the latest ") == true
            && !(c?.card.headline.contains("helpers") ?? true) && c?.needsLook == true
            && c?.card.recommended?.id == "lookup" && c?.card.fixes.map(\.id) == ["lookup", "console"]
            && c?.card.fixes.allSatisfy { !$0.caution } == true && c?.displaySubject == "Backblaze"
        review.append(("crash-loop-card", c1, c.map { $0.card.headline + " " + $0.card.explanation } ?? "none"))

        // the text gives the verdict and the evidence; the options carry the action
        let w1 = cards.allSatisfy { c in c.card.fixes.allSatisfy { !(c.card.headline + " " + c.card.explanation).contains($0.title) } }
        review.append(("crash-loop-wording", w1, "\(cards.count) card: no option title in the text"))

        // helpers count with their app, in one card that says so; another app's crashes stay apart
        let chrome = crashes("Google Chrome", bundle: "com.google.Chrome", 2, every: 600, now: now)
            + crashes("Google Chrome Helper (Renderer)", bundle: "com.google.Chrome.helper.renderer", 2, every: 600, now: now)
            + crashes("Google Chrome Helper", bundle: "com.google.Chrome.helper", 1, every: 600, now: now)
        let folded = CrashLoops.cards(chrome + four, now: now)
        let f = folded.first
        let advice = " Update it first, and if it keeps crashing, reinstall it or tell its developer."
        let h1a: Bool = folded.count == 1 && f?.displaySubject == "Google Chrome" && f?.card.headline.hasPrefix("Google Chrome crashed 5 times") == true && f?.card.headline.contains("starting ") == true
        let h1b: Bool = f?.card.headline.contains(", the latest ") == true && !(f?.card.headline.contains("program") ?? true)
        let h1c: Bool = f?.card.explanation.hasPrefix("The count includes the programs Google Chrome runs as parts of it. An app that crashes") == true
            && f?.card.explanation.hasSuffix(advice) == true && c?.card.explanation.hasSuffix(advice) == true
        let h1d: Bool = !(c?.card.explanation.contains("program") ?? true) && CrashLoops.parent("Google Chrome Helper (GPU)") == "Google Chrome"
            && CrashLoops.parent("Backblaze") == "Backblaze"
        let h1 = h1a && h1b && h1c && h1d
        review.append(("crash-loop-helpers", h1, folded.map { $0.card.headline + " " + $0.card.explanation }.joined(separator: " | ")))

        // a stopped run with helpers says so too; a run within one minute gives one time, going or stopped
        let stoppedHelpers = CrashLoops.cards(crashes("Google Chrome Helper (GPU)", bundle: "", 5, every: 600, ago: 5 * 3600, now: now), now: now).first
        // 5 crashes 6 to 10 seconds into one minute, so all five share it
        func minuteAgo(_ seconds: TimeInterval) -> TimeInterval { now.timeIntervalSince1970 - ((now.timeIntervalSince1970 - seconds) / 60).rounded(.down) * 60 - 10 }
        let burst = crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 1, ago: minuteAgo(5 * 3600), now: now)
        let goingBurst = CrashLoops.cards(crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 1, ago: minuteAgo(600), now: now), now: now).first
        let atTime = Fmt.at(burst[0].time), goingAt = Fmt.at(now.addingTimeInterval(-minuteAgo(600)))
        let m1 = stoppedHelpers?.card.explanation == "The count includes the programs Google Chrome runs as parts of it. It needs nothing now. If it starts crashing again, this card warns you."
            && CrashLoops.cards(burst, now: now).first?.card.headline == "Backblaze crashed 5 times \(atTime), all within a minute, then stopped."
            && CrashLoops.cards(burst, now: now).first?.details.contains { $0.hasPrefix("Crashes in the last 24 hours: 5, \(atTime), all within a minute (") } == true
            && goingBurst?.card.headline == "Backblaze crashed 5 times \(goingAt), all within a minute. This is more than usual."
        // two times that read the same but are an hour apart (the night the clocks go back) are two times
        let same: (Date) -> String = { _ in "1:30am" }
        let m2 = m1 && !CrashLoops.oneTime(now, now.addingTimeInterval(3600), time: same) && CrashLoops.oneTime(now, now.addingTimeInterval(30), time: same)
            && !CrashLoops.oneTime(now, now.addingTimeInterval(30), time: { $0 == now ? "7:20pm" : "7:21pm" })
        review.append(("crash-loop-one-minute", m2, [said(stoppedHelpers), said(CrashLoops.cards(burst, now: now).first), said(goingBurst)].joined(separator: " | ")))

        // a run that stopped over an hour ago is calm, says when it ran, and offers only the reports; under an hour, it still needs a look
        let stoppedCrashes = crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 600, ago: CrashLoops.stoppedAfter + 60, now: now)
        let stoppedRun = CrashLoops.cards(stoppedCrashes, now: now).first
        let goingRun = CrashLoops.cards(crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 600, ago: CrashLoops.stoppedAfter - 60, now: now), now: now).first
        let s1a: Bool = stoppedRun?.needsLook == false && stoppedRun?.card.state == .quiet && stoppedRun?.card.headline.hasSuffix(", then stopped.") == true
        // its times as one range, the day said once (Fmt.range)
        let span = Fmt.range(stoppedCrashes.map(\.time).min()!, stoppedCrashes.map(\.time).max()!)
        // and a run that started and stopped yesterday says "yesterday" once
        let cal = Calendar.current, yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now))!
        let lastNight = CrashLoops.cards([CrashLoops.Loop(app: "Backblaze", bundle: nil, count: 5, first: cal.date(bySettingHour: 13, minute: 10, second: 0, of: yesterday)!,
                                                          last: cal.date(bySettingHour: 13, minute: 50, second: 0, of: yesterday)!)], now: now).first
        // when Cool Head counted it over, an hour after the latest crash, in Nerdy stuff; a run still crashing has no such line
        let s1b: Bool = stoppedRun?.card.headline == "Backblaze crashed 5 times \(span), then stopped."
            && lastNight?.card.headline == "Backblaze crashed 5 times yesterday from 1:10pm to 1:50pm, then stopped."
            && lastNight?.details.contains { $0.hasPrefix("Counted as stopped: yesterday at 2:50pm, an hour after the latest crash (") } == true
            && goingRun?.details.contains { $0.hasPrefix("Counted as stopped") } == false
        // still crashing just after midnight, both crashes yesterday: the day once, first, in the card and in
        // Nerdy stuff; across midnight each time keeps its own day
        let justAfter = cal.startOfDay(for: now).addingTimeInterval(30 * 60)
        func going(_ h: Int, _ m: Int) -> LiveCard? {
            CrashLoops.cards([CrashLoops.Loop(app: "Backblaze", bundle: nil, count: 5, first: cal.date(bySettingHour: 23, minute: 10, second: 0, of: yesterday)!,
                                              last: cal.date(bySettingHour: h, minute: m, second: 0, of: h == 23 ? yesterday : justAfter)!)], now: justAfter).first
        }
        let goingYesterday = going(23, 50), goingAcross = going(0, 20)
        // on a day the clocks go forward at midnight the day starts at 1am, so the time after midnight is read from the date made
        let across = Fmt.clock(cal.date(bySettingHour: 0, minute: 20, second: 0, of: justAfter)!)
        let s1d: Bool = goingYesterday?.card.headline == "Backblaze crashed 5 times yesterday, starting at 11:10pm, the latest at 11:50pm. This is more than usual."
            && goingYesterday?.details.contains { $0.hasPrefix("Crashes in the last 24 hours: 5, yesterday from 11:10pm to 11:50pm (") } == true
            && goingAcross?.card.headline == "Backblaze crashed 5 times, starting yesterday at 11:10pm, the latest today at \(across). This is more than usual." && stoppedRun?.card.fixes.map(\.id) == ["console"] && stoppedRun?.card.explanation == "It needs nothing now. If it starts crashing again, this card warns you."
        // a run today, still crashing and stopped: no day word while it crashes; "today" in the line that stands alone
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: now)!
        func today(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: now)! }
        let goingToday = CrashLoops.cards([CrashLoops.Loop(app: "Backblaze", bundle: nil, count: 5, first: today(11, 10), last: today(11, 50))], now: noon).first
        let stoppedToday = CrashLoops.cards([CrashLoops.Loop(app: "Backblaze", bundle: nil, count: 5, first: today(9, 10), last: today(9, 50))], now: noon).first
        let s1e: Bool = goingToday?.card.headline == "Backblaze crashed 5 times starting at 11:10am, the latest at 11:50am. This is more than usual."
            && stoppedToday?.card.headline == "Backblaze crashed 5 times from 9:10am to 9:50am, then stopped."
            && stoppedToday?.details.contains { $0.hasPrefix("Counted as stopped: today at 10:50am, an hour after the latest crash (") } == true
        // stopped across midnight: each time keeps its day beside it, two words shorter than the day first
        let firstAcross = cal.date(bySettingHour: 23, minute: 3, second: 0, of: yesterday)!, lastAcross = cal.startOfDay(for: now).addingTimeInterval(27 * 60)
        let stoppedAcross = CrashLoops.cards([CrashLoops.Loop(app: "Google Chrome", bundle: nil, count: 5, first: firstAcross, last: lastAcross)],
                                             now: lastAcross.addingTimeInterval(2 * 3600)).first
        let s1f: Bool = stoppedAcross?.card.headline == "Google Chrome crashed 5 times from 11:03pm yesterday to \(Fmt.clock(lastAcross)) today, then stopped."
            && stoppedAcross?.details.contains { $0.hasPrefix("Crashes in the last 24 hours: 5, from 11:03pm yesterday to \(Fmt.clock(lastAcross)) today (") } == true
        let s1c: Bool = goingRun?.needsLook == true && goingRun?.card.headline.contains("starting ") == true
        let s1 = s1a && s1b && s1c && s1d && s1e && s1f
        review.append(("crash-loop-stopped", s1, [stoppedRun, goingRun, goingYesterday, goingAcross, stoppedAcross].map { $0?.card.headline ?? "none" }.joined(separator: " | ")))

        // test tools: never a loop card; one calm card naming each, helpers with their app; none when none crashed
        let tools = crashes("Google Chrome for Testing", bundle: "com.google.chrome.for.testing", 5, every: 60, now: now)
            + crashes("Google Chrome for Testing Helper (Renderer)", bundle: "com.google.chrome.for.testing.helper.renderer", 70, every: 1, now: now)
            + crashes("Google Chrome for Testing Helper (Alerts)", bundle: "", 4, every: 1, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }
            + crashes("coolhead-test-pixels", bundle: "", 1, every: 1, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }
        let toolCards = CrashLoops.cards(tools + four, now: now)
        let tc = toolCards.first
        let t1 = toolCards.count == 1 && tc?.id == "crash-test-tools" && tc?.needsLook == false
            && tc?.card.headline == "Test tools crashed 80 times in the last day, which is expected while testing."
            && tc?.card.explanation.contains("Google Chrome for Testing 79 times and coolhead-test-pixels once") == true
            && CrashLoops.loops(tools, now: now).isEmpty && CrashLoops.cards(four, now: now).isEmpty
        review.append(("crash-test-tools", t1, toolCards.map { $0.card.headline + " " + $0.card.explanation }.joined(separator: " | ")))

        // a helper's name ends in " Helper", with or without a part in brackets; other names stay their own app
        let names = ["Google Chrome Helper", "Code Helper (Plugin)", "Mail Helper Pro", " Helper X", " Helper", "Foo Helpers", "Helper", "Backblaze"]
        let parents = names.map(CrashLoops.parent)
        let n1 = parents == ["Google Chrome", "Code", "Mail Helper Pro", " Helper X", " Helper", "Foo Helpers", "Helper", "Backblaze"]
        review.append(("crash-helper-names", n1, zip(names, parents).map { "'\($0)' -> '\($1)'" }.joined(separator: ", ")))

        // the card's ID is the app's name: the same whether its helpers crash before it, after it, or alone, and whether
        // the app itself crashed; two bundles of one name give the same one in either order; an empty bundle is none
        let helpersOnly = crashes("Google Chrome Helper (Renderer)", bundle: "com.google.Chrome.helper.renderer", 5, every: 600, now: now)
        let withApp = helpersOnly + crashes("Google Chrome", bundle: "com.google.Chrome", 1, every: 600, ago: 60, now: now)
        let ids = [helpersOnly, withApp, withApp.reversed()].compactMap { CrashLoops.cards($0, now: now).first }
        let dockers = crashes("Docker", bundle: "com.other.docker", 3, every: 600, now: now) + crashes("Docker", bundle: "com.docker.docker", 3, every: 600, now: now)
        let bundles = [dockers, dockers.reversed()].map { CrashLoops.loops($0, now: now).first?.bundle }
        let empty = CrashLoops.parseHeader(crashHeader("toolB", bundle: "", t))
        let i1a: Bool = ids.count == 3 && ids.allSatisfy { $0.id == "crash-loop-Google Chrome" && $0.causeKey == "crash-loop-Google Chrome" && $0.displaySubject == "Google Chrome" }
        let i1b: Bool = CrashLoops.loops(withApp.reversed(), now: now).first?.bundle == "com.google.Chrome" && CrashLoops.loops(helpersOnly, now: now).first?.bundle == nil
        let i1c: Bool = bundles == ["com.docker.docker", "com.docker.docker"] && empty != nil && empty?.bundle == nil
        let i1 = i1a && i1b && i1c
        review.append(("crash-loop-ids", i1, ids.map(\.id).joined(separator: ", ") + "; Docker bundles \(bundles.map { $0 ?? "none" }); empty bundle \(empty?.bundle ?? "none")"))

        // a run whose latest crash is exactly the line old still needs a look
        let atLine = CrashLoops.cards(crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 600, ago: CrashLoops.stoppedAfter, now: now), now: now).first
        review.append(("crash-loop-stopped-line", atLine?.needsLook == true, atLine?.card.headline ?? "none"))

        // test tools: known by bundle under any name and listed as Google Chrome for Testing; three or more take the
        // Oxford comma; older than a day, or macOS's own, they make no card
        let byBundle = crashes("Chromium Helper (GPU)", bundle: "com.google.chrome.for.testing.helper", 3, every: 1, now: now)
            + crashes("coolhead-test-a", bundle: "", 2, every: 1, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }
            + crashes("coolhead-test-b", bundle: "", 1, every: 1, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }
        let three = CrashLoops.cards(byBundle, now: now).first
        let stale = crashes("coolhead-test-old", bundle: "", 5, every: 1, ago: 30 * 3600, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }
            + crashes("coolhead-test-apple", bundle: "com.apple.something", 5, every: 1, now: now)
        let e1 = three?.id == "crash-test-tools" && CrashLoops.loops(byBundle, now: now).isEmpty
            && three?.card.explanation.contains("Google Chrome for Testing 3 times, coolhead-test-a 2 times, and coolhead-test-b once") == true
            && CrashLoops.cards(stale, now: now).isEmpty
        let oneTool = CrashLoops.cards(crashes("coolhead-test-pixels", bundle: "", 1, every: 1, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }, now: now).first
        let e2a: Bool = three?.nerdy?.identity == ["Tools: Google Chrome for Testing, coolhead-test-a, and coolhead-test-b"]
        let e2b: Bool = oneTool?.card.headline == "Test tools crashed once in the last day, which is expected while testing."
            && oneTool?.card.explanation == "The tool is coolhead-test-pixels, used for testing apps. It is no cause for concern."
            && oneTool?.nerdy?.identity == ["Tool: coolhead-test-pixels"]
        let e2 = e1 && e2a && e2b
        review.append(("crash-test-tools-edges", e2, [said(three), said(oneTool)].joined(separator: " | ")))

        // this Mac, quickly; counts only
        let start = Date()
        let (live, system) = CrashLoops.read()
        let took = Date().timeIntervalSince(start)
        review.append(("crash-live-read", took < 1, String(format: "%.2f s; %d app crashes in the last day; system folder readable: %@; apps in a loop: %d",
                                                          took, live.count, system ? "yes" : "no", CrashLoops.loops(live, now: Date()).count)))
        return review
    }

    /// For `coolhead wording` and screenshots: a made-up app that crashed 40 times since early yesterday evening.
    static func crashLoopsSamples(_ now: Date) -> [(String, Card)] {
        var out = CrashLoops.cards(crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 40, every: 1800, ago: 900, now: now), now: now)
            .map { ("crash-loop", $0.card) }
        // a run with helpers, a run that stopped, and test tools
        out += CrashLoops.cards(crashes("Google Chrome Helper (Renderer)", bundle: "com.google.Chrome.helper.renderer", 24, every: 1200, ago: 900, now: now), now: now).map { ("crash-loop-helpers", $0.card) }
        out += CrashLoops.cards(crashes("Backblaze", bundle: "com.backblaze.bzbmenu", 5, every: 1800, ago: 5 * 3600, now: now), now: now).map { ("crash-loop-stopped", $0.card) }
        out += CrashLoops.cards(crashes("Google Chrome for Testing", bundle: "com.google.chrome.for.testing", 79, every: 1, now: now)
                                + crashes("coolhead-test-pixels", bundle: "", 1, every: 1, now: now).map { CrashLoops.Crash(app: $0.app, bundle: nil, time: $0.time) }, now: now)
            .map { ("crash-test-tools", $0.card) }
        return out
    }
}
