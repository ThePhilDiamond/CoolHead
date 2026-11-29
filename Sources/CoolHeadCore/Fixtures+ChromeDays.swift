import Foundation
import CoolHeadChromeLink

/// Checks for Cool Head for Chrome's two cards that sleeping does not reach, offered on Chrome's memory card too while
/// the extension is linked (MemoryAdvice.chromeDays): tabs open for days to reload, and Gmail's Chat to turn off. The
/// counts are the extension's own, from its report (PROTOCOL.md, from 1.4.0), every linked profile's together.
extension Fixture {
    static func daysCard(_ now: Date, toReload: Int?, chatTabs: Int?, status: ChromeCompanion.Status = .connected) -> Card {
        var c = MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2), chrome: chromeParts(now, extGB: 1.6), companion: status)
        let report = ChromeLink.Report(asleep: 23, held: ["pinned": 3, "sound": 1], session: .init(active: false, tabs: 0), duplicates: 2,
                                       extensionsResting: 0, level: .auto, toSleep: 12, toReload: toReload, chatTabs: chatTabs)
        c.take(ChromeLinkServer.Summary(connected: true, toSleep: 12, toReload: toReload, chatTabs: chatTabs, reports: [report]))
        return MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now, context: c, tabMemoryOn: false)
    }

    static func chromeDaysSamples(_ now: Date) -> [(String, Card)] {
        [("chrome-days", daysCard(now, toReload: 2, chatTabs: 1))]
    }

    static func chromeDaysChecks(_ now: Date) -> [(String, Bool, String)] {
        var bad: [String] = []
        // the report: the two counts read, missing or not a whole number read as unknown, the rest of the report kept
        let base = #"{"v":1,"type":"report","asleep":3,"held":{},"session":{"active":false,"tabs":0},"duplicates":0,"extensionsResting":0,"level":"auto""#
        let decode = { (tail: String) in try? JSONDecoder().decode(ChromeLink.Report.self, from: Data((base + tail + "}").utf8)) }
        let full = decode(#","toSleep":4,"toReload":2,"chatTabs":1"#)
        if full?.toReload != 2 || full?.chatTabs != 1 { bad.append("report read: \(String(describing: full))") }
        let old = decode(#","toSleep":4"#)
        if old == nil || old?.toReload != nil || old?.chatTabs != nil { bad.append("a report from before 1.4.0 is not read as unknown") }
        let odd = decode(#","toReload":"https://secret.example/","chatTabs":1.5"#)
        if odd?.asleep != 3 || odd?.toReload != nil || odd?.chatTabs != nil { bad.append("a count that is not a whole number is not read as unknown") }
        // the two requests, by the names the extension answers to
        for a in ["reloadOld", "openChatSettings"] where ChromeLink.Action(rawValue: a) == nil { bad.append("no request \(a)") }
        // every profile's counts together; unknown when any profile has not said
        func report(_ r: Int?, _ c: Int?) -> ChromeLink.Report {
            ChromeLink.Report(asleep: 0, held: [:], session: .init(active: false, tabs: 0), duplicates: 0, extensionsResting: 0, level: .auto,
                              toSleep: 0, toReload: r, chatTabs: c)
        }
        if ChromeLinkServer.total(of: [report(2, 1), report(3, 0)], \.toReload) != 5 || ChromeLinkServer.total(of: [report(2, 1), report(3, 0)], \.chatTabs) != 1
            || ChromeLinkServer.total(of: [report(2, 1), report(nil, nil)], \.toReload) != nil || ChromeLinkServer.total(of: [], \.chatTabs) != nil {
            bad.append("profiles' counts are not added up, or a missing one is not unknown")
        }
        // taken only while the extension is linked
        var linked = MemoryContext(companion: .connected), notLinked = MemoryContext(companion: .notInstalled)
        let summary = ChromeLinkServer.Summary(connected: true, toSleep: 1, toReload: 2, chatTabs: 3)
        linked.take(summary); notLinked.take(summary)
        if linked.tabsToReload != 2 || linked.chatTabs != 3 || notLinked.tabsToReload != nil || notLinked.chatTabs != nil { bad.append("counts taken while not linked") }
        // the options: only above 0; one click for the reload, you do it for Chat; both tagged Helps, as the extension does
        func ctx(_ r: Int?, _ c: Int?) -> MemoryContext { var m = MemoryContext(companion: .connected); m.tabsToReload = r; m.chatTabs = c; return m }
        for (r, c) in [(0, 0), (nil, nil), (0, nil), (nil, 0)] as [(Int?, Int?)] where !MemoryAdvice.chromeDays(ctx(r, c)).isEmpty {
            bad.append("an option with nothing to do (\(String(describing: r)), \(String(describing: c)))")
        }
        let one = MemoryAdvice.chromeDays(ctx(1, 1)), many = MemoryAdvice.chromeDays(ctx(3, 2))
        let want: [(Fix?, String, String, Fix.Doer)] = [
            (one.first { $0.id == "reload" }, "Reload 1 Chrome tab open for days",
             "This reloads it, which frees memory a page builds while it stays open. Tabs with typing not sent, a call, or sound are left alone.", .coolHead),
            (many.first { $0.id == "reload" }, "Reload 3 Chrome tabs open for days",
             "This reloads them, which frees memory a page builds while it stays open. Tabs with typing not sent, a call, or sound are left alone.", .coolHead),
            (one.first { $0.id == "chat" }, "Turn off Chat in Gmail",
             "This opens Gmail's settings at Chat and Meet in Chrome. If you do not use Chat, turning it off frees about 300 MB. If you use Chat, press I use Chat in Cool Head for Chrome's popup, and this goes.", .you),
            (many.first { $0.id == "chat" }, "Turn off Chat in Gmail",
             "This opens Gmail's settings at Chat and Meet in Chrome. If you do not use Chat, turning it off frees about 300 MB in each of your 2 Gmail tabs. If you use Chat, press I use Chat in Cool Head for Chrome's popup, and this goes.", .you),
        ]
        for (f, title, words, doer) in want {
            guard let f else { bad.append("missing: \(title)"); continue }
            if f.title != title || f.consequence != words || f.doer != doer || f.impact != "Helps" {
                bad.append("\(f.title) / \(f.consequence) / \(f.doer) / \(f.impact)")
            }
            for p in CardTemplate.clarity(f.title + ". " + f.consequence) { bad.append("\(f.id): \(p)") }
        }
        // on Chrome's memory card, while linked, beside the other options; never recommended over sleeping tabs
        let card = daysCard(now, toReload: 2, chatTabs: 1)
        let ids = card.fixes.map(\.id)
        if !ids.contains("reload") || !ids.contains("chat") || card.fixes.contains(where: { ($0.id == "reload" || $0.id == "chat") && $0.recommended }) {
            bad.append("card options: \(ids)")
        }
        if daysCard(now, toReload: 2, chatTabs: 1, status: .notInstalled).fixes.contains(where: { $0.id == "reload" || $0.id == "chat" }) {
            bad.append("offered without the extension")
        }
        // Close duplicate tabs: only while a copy is awake, by the extension's count (duplicatesAwake); from an extension
        // from before that count, only with copies; without a report yet, as before; tagged Helps
        func dupsCard(_ d: Int?, _ awake: Int? = nil) -> Card {
            var c = MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2), chrome: chromeParts(now, extGB: 1.6), companion: .connected)
            c.tabsToSleep = 12; c.chromeDuplicates = d; c.chromeDuplicatesAwake = awake
            return MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now, context: c, tabMemoryOn: false)
        }
        let dupTitles = [(0, nil), (1, nil), (3, nil), (nil, nil), (2, 0), (2, 1), (1, 1)].map { (d: Int?, a: Int?) in
            dupsCard(d, a).fixes.first { $0.id == "duplicates" }.map { "\($0.title)|\($0.impact)" } ?? "none"
        }
        if dupTitles != ["none", "Close 1 duplicate tab|Helps", "Close 3 duplicate tabs|Helps", "Close duplicate tabs|Helps", "none",
                         "Close 2 duplicate tabs|Helps", "Close 1 duplicate tab|Helps"] { bad.append("duplicates: \(dupTitles)") }
        // the extension's report in Nerdy stuff, every profile together, five rows at most so none is cut
        func linkReport(_ asleep: Int, _ held: [String: Int], _ session: Bool, _ dups: Int, _ resting: Int) -> ChromeLink.Report {
            ChromeLink.Report(asleep: asleep, held: held, session: .init(active: session, tabs: session ? 4 : 0), duplicates: dups, extensionsResting: resting,
                              level: .auto, toSleep: 5, toReload: 1, chatTabs: 1)
        }
        let s2 = ChromeLinkServer.Summary(connected: true, toSleep: 12, toReload: 2, chatTabs: 1,
                                          reports: [linkReport(20, ["sound": 1, "pinned": 3, "typing": 0], true, 2, 0), linkReport(3, ["call": 1, "pinned": 1], false, 0, 1)])
        let list = NerdyStuff.chromeList(s2)
        let wantRows = ["Level: Auto", "Tabs asleep: 23", "Protected: 1 on a call, 1 playing sound, 4 pinned", "Session: on, 4 tabs", "Duplicate copies: 2; extensions paused: 1",
                        "Now: would sleep 12; open for days 2; Gmail tabs with Chat 1"]
        if list.rows != wantRows || list.title != "Cool Head for Chrome (Cool Head for Chrome's report, 2 profiles together)" { bad.append("report list: \(list.title) \(list.rows)") }
        let n = NerdyStuff.memory(chromeHeavy, mac: mac("warning", swappedMB: 600), card: daysCard(now, toReload: 2, chatTabs: 1), now: now, chrome: s2)
        if !n.lines().contains(where: { $0.hasPrefix("Cool Head for Chrome (") }) { bad.append("the report is not in the memory card's Nerdy stuff") }
        let off = NerdyStuff.memory(chromeHeavy, mac: mac("warning", swappedMB: 600), card: daysCard(now, toReload: 2, chatTabs: 1), now: now, chrome: nil)
        if off.lines().contains(where: { $0.hasPrefix("Cool Head for Chrome (") }) { bad.append("the report shows without the extension") }
        for p in CardTemplate.clarity(list.rows.joined(separator: "\n")) { bad.append("report list: \(p)") }
        return [("chrome-days", bad.isEmpty, bad.isEmpty ? "report read, profiles added, the two options at 1 and more, on the card while linked" : bad.prefix(4).joined(separator: "; ")),
                chromeDaysTotals(), chromeDaysNotes(), chromeDaysNerdy(now), chromeDaysLooks(), chromeDaysWords(now)]
    }

    /// The report's duplicatesAwake read, and every linked profile's counts together: unknown while any profile has
    /// not reported, a count below 0 read as 0, and taken only while the extension is linked.
    static func chromeDaysTotals() -> (String, Bool, String) {
        var bad: [String] = []
        let base = #"{"v":1,"type":"report","asleep":3,"held":{},"session":{"active":false,"tabs":0},"duplicates":2,"extensionsResting":0,"level":"auto""#
        let decode = { (tail: String) in try? JSONDecoder().decode(ChromeLink.Report.self, from: Data((base + tail + "}").utf8)) }
        if decode(#","duplicatesAwake":1"#)?.duplicatesAwake != 1 { bad.append("duplicatesAwake not read") }
        if let old = decode(""), old.duplicatesAwake != nil || old.duplicates != 2 { bad.append("a report without duplicatesAwake is not read as unknown") }
        if decode(#","duplicatesAwake":"x""#)?.duplicatesAwake != nil { bad.append("a duplicatesAwake that is not a number is not unknown") }
        func r(_ dups: Int, _ awake: Int?) -> ChromeLink.Report {
            ChromeLink.Report(asleep: 0, held: [:], session: .init(active: false, tabs: 0), duplicates: dups, extensionsResting: 0, level: .auto, duplicatesAwake: awake)
        }
        let both = ChromeLinkServer.Summary(connected: true, reports: [r(2, 1), r(3, 0)])
        let waiting = ChromeLinkServer.Summary(connected: true, reports: [r(2, 1), nil])
        let odd = ChromeLinkServer.Summary(connected: true, reports: [r(-3, -1), r(2, 2)])
        let older = ChromeLinkServer.Summary(connected: true, reports: [r(2, 1), r(3, nil)])
        let none = ChromeLinkServer.Summary(connected: true, reports: [])
        let got = [both.duplicates, both.duplicatesAwake, waiting.duplicates, waiting.duplicatesAwake, odd.duplicates, odd.duplicatesAwake,
                   older.duplicates, older.duplicatesAwake, none.duplicates]
        if got != [5, 1, nil, nil, 2, 2, 5, nil, nil] { bad.append("totals: \(got)") }
        // Nerdy stuff still counts the profiles that have reported
        if waiting.reports.count != 1 { bad.append("reports: \(waiting.reports.count)") }
        var linked = MemoryContext(companion: .connected), notLinked = MemoryContext(companion: .notInstalled)
        linked.take(both); notLinked.take(both)
        if linked.chromeDuplicates != 5 || linked.chromeDuplicatesAwake != 1 || notLinked.chromeDuplicates != nil || notLinked.chromeDuplicatesAwake != nil {
            bad.append("duplicates taken while not linked, or not taken while linked")
        }
        return ("chrome-days-totals", bad.isEmpty, bad.isEmpty ? "duplicatesAwake read; totals unknown while a profile has not reported; below 0 read as 0" : bad.joined(separator: "; "))
    }

    /// What an option of the extension's says once it has answered: its own sentence; Cool Head's when it gave none, so
    /// a press never ends in an empty note; and, with several profiles, the sentence of one that has words.
    static func chromeDaysNotes() -> (String, Bool, String) {
        var bad: [String] = []
        func a(_ ok: Bool, _ done: String, _ count: Int? = 0) -> ChromeLink.ActionResult { ChromeLink.ActionResult(id: "r", ok: ok, done: done, count: count) }
        let cases: [(ChromeLink.Action, ChromeLink.ActionResult?, String)] = [
            (.openChatSettings, a(false, ""), "No Gmail tab with Chat is open in Chrome."),
            (.reloadOld, a(false, ""), "That did not work: Cool Head for Chrome did not say why."),
            (.openChatSettings, a(false, "Left Gmail as it is."), "Left Gmail as it is."),
            (.openChatSettings, a(true, "Opened Gmail's settings."), "Opened Gmail's settings."),
            (.openPopup, a(true, ""), ""),
            (.reloadOld, nil, "Cool Head for Chrome did not answer. Is Chrome open?"),
        ]
        for (action, answer, want) in cases where ChromeLinkServer.note(action, answer) != want {
            bad.append("\(action) \(String(describing: answer?.done)): \(ChromeLinkServer.note(action, answer))")
        }
        let quiet = ChromeLinkServer.combined([a(false, ""), a(false, "Left Gmail as it is.")])
        let oneDid = ChromeLinkServer.combined([a(false, ""), a(true, "Opened Gmail's settings.")])
        let noneSaid = ChromeLinkServer.combined([a(false, ""), a(false, "")])
        if quiet?.done != "Left Gmail as it is." || quiet?.ok != false { bad.append("none done: \(String(describing: quiet))") }
        if oneDid?.done != "Opened Gmail's settings." || oneDid?.ok != true { bad.append("one done: \(String(describing: oneDid))") }
        if noneSaid.map({ ChromeLinkServer.note(.openChatSettings, $0) }) != "No Gmail tab with Chat is open in Chrome." { bad.append("no words from any profile") }
        for (_, _, want) in cases { for p in CardTemplate.clarity(want) { bad.append("\(want): \(p)") } }
        return ("chrome-days-notes", bad.isEmpty, bad.isEmpty ? "the extension's sentence, Cool Head's when it gave none, and the profile with words" : bad.joined(separator: "; "))
    }

    /// The extension's report in the memory card's Nerdy stuff: its reasons as words, and shown only while the extension
    /// is linked, by Cool Head's reading (ChromeLinkServer.forNerdy) and by the link's own.
    static func chromeDaysNerdy(_ now: Date) -> (String, Bool, String) {
        var bad: [String] = []
        let all = ChromeLink.Report(asleep: 4, held: ["call": 1, "screen": 1, "typing": 2, "sound": 1, "kept": 1, "pinned": 1, "session": 3, "other": 5],
                                    session: .init(active: false, tabs: 0), duplicates: 0, extensionsResting: 0, level: .auto)
        let s = ChromeLinkServer.Summary(connected: true, reports: [all])
        let row = NerdyStuff.chromeList(s).rows.first { $0.hasPrefix("Protected: ") }
        // a reason Cool Head has no words for yet (one a later extension adds) is shown by the extension's own name, not dropped
        let want = "Protected: 1 on a call, 1 sharing the screen, 2 unsent typing, 1 playing sound, 1 kept, 1 pinned, 3 in a session, 5 other"
        if row != want { bad.append(row ?? "no Protected row") }
        if ChromeLinkServer.forNerdy(s, companion: .connected) != s || ChromeLinkServer.forNerdy(s, companion: .notInstalled) != nil
            || ChromeLinkServer.forNerdy(s, companion: nil) != nil {
            bad.append("the report given to Nerdy stuff while Cool Head does not count the extension as linked")
        }
        let card = daysCard(now, toReload: 2, chatTabs: 1)
        let dropped = ChromeLinkServer.Summary(connected: false, reports: [all])
        if NerdyStuff.memory(chromeHeavy, mac: mac("warning", swappedMB: 600), card: card, now: now, chrome: dropped).lines().contains(where: { $0.hasPrefix("Cool Head for Chrome (") }) {
            bad.append("the report shows from a link that is not connected")
        }
        return ("chrome-days-nerdy", bad.isEmpty, bad.isEmpty ? "reasons as words; shown only while linked" : bad.joined(separator: "; "))
    }

    /// How the extension's options look in the panel (Fix.symbol, Fix.opensElsewhere): Turn off Chat in Gmail opens
    /// Gmail's settings in Chrome, so a gear and the arrow out, like other settings pages; the others, the sign that Cool
    /// Head and its Chrome extension work together, and no arrow out.
    static func chromeDaysLooks() -> (String, Bool, String) {
        var bad: [String] = []
        let want: [(Fix.Kind, String, Bool)] = [
            (.chromeCompanion("openChatSettings"), "gearshape", true), (.chromeCompanion("reloadOld"), "arrow.triangle.2.circlepath", false),
            (.chromeCompanion("closeDuplicates"), "arrow.triangle.2.circlepath", false), (.chromeCompanion("setup"), "arrow.triangle.2.circlepath", false),
            (.openPage("/Applications/Google Chrome.app", "chrome://settings/performance"), "gearshape", true), (.lookUp("x"), "magnifyingglass", true),
            (.stop, "stop.circle", false),
        ]
        for (kind, symbol, out) in want {
            let f = Fix(id: "x", title: "x", consequence: "", kind: kind)
            if f.symbol() != symbol || f.opensElsewhere != out { bad.append("\(kind): \(f.symbol()) \(f.opensElsewhere)") }
        }
        let cooler = Fix(id: "x", title: "x", consequence: "", kind: .cooler)
        if cooler.symbol(cooled: false) != "tortoise" || cooler.symbol(cooled: true) != "hare" { bad.append("Run cooler's picture") }
        return ("chrome-days-looks", bad.isEmpty, bad.isEmpty ? "Turn off Chat in Gmail: a gear and the arrow out; the extension's others: its sign, no arrow" : bad.joined(separator: "; "))
    }

    /// The word list's rules where these options meet them: "Reload" is the action's word, "Refresh" the one it
    /// replaces, and "over" with a time is caught with no figure too ("builds over days").
    static func chromeDaysWords(_ now: Date) -> (String, Bool, String) {
        var bad: [String] = []
        for t in ["This frees memory a page builds over days.", "It grew over the last few hours.", "Used over several weeks.", "It moved over 2 GB."]
            where CardTemplate.clarity(t).isEmpty { bad.append("not caught: \(t)") }
        for t in ["This frees memory a page builds while it stays open.", "Hand over the keys.", "It is over.", "over time"]
            where !CardTemplate.clarity(t).isEmpty { bad.append("caught: \(t)") }
        let options = MemoryAdvice.chromeDays({ var m = MemoryContext(companion: .connected); m.tabsToReload = 2; m.chatTabs = 2; return m }())
        let ok = Card(state: .working, headline: "Chrome is using most of the memory.", explanation: "Chrome is using 9 GB.", fixes: options)
        for p in CardTemplate.problems(ok) where p.hasPrefix("reload") || p.hasPrefix("chat") { bad.append(p) }
        let refresh = Card(state: .working, headline: "Chrome is using most of the memory.", explanation: "Chrome is using 9 GB.",
                           fixes: [Fix(id: "refresh", title: "Refresh 2 Chrome tabs", consequence: "This reloads them.", kind: .chromeCompanion("reloadOld"))])
        if !CardTemplate.problems(refresh).contains(where: { $0.hasPrefix("refresh title: an action the word list replaces") }) { bad.append("Refresh not caught") }
        return ("chrome-days-words", bad.isEmpty, bad.isEmpty ? "Reload passes, Refresh is caught, and over with a time is caught without a figure" : bad.joined(separator: "; "))
    }
}
