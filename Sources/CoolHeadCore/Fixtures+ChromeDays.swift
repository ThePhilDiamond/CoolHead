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
             "This reloads it, which frees memory a page builds over days. Tabs with typing not sent, a call, or sound are left alone.", .coolHead),
            (many.first { $0.id == "reload" }, "Reload 3 Chrome tabs open for days",
             "This reloads them, which frees memory a page builds over days. Tabs with typing not sent, a call, or sound are left alone.", .coolHead),
            (one.first { $0.id == "chat" }, "Turn off Chat in Gmail",
             "This opens Gmail's settings at Chat and Meet in Chrome. If you do not use Chat, turning it off frees about 300 MB.", .you),
            (many.first { $0.id == "chat" }, "Turn off Chat in Gmail",
             "This opens Gmail's settings at Chat and Meet in Chrome. If you do not use Chat, turning it off frees about 300 MB in each of your 2 Gmail tabs.", .you),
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
        // Close duplicate tabs: only with copies, by the extension's count; without a report yet, as before; tagged Helps
        func dupsCard(_ d: Int?) -> Card {
            var c = MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2), chrome: chromeParts(now, extGB: 1.6), companion: .connected)
            c.tabsToSleep = 12; c.chromeDuplicates = d
            return MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now, context: c, tabMemoryOn: false)
        }
        let dupTitles = [0, 1, 3, nil].map { (d: Int?) in dupsCard(d).fixes.first { $0.id == "duplicates" }.map { "\($0.title)|\($0.impact)" } ?? "none" }
        if dupTitles != ["none", "Close 1 duplicate tab|Helps", "Close 3 duplicate tabs|Helps", "Close duplicate tabs|Helps"] { bad.append("duplicates: \(dupTitles)") }
        // the extension's report in Nerdy stuff, every profile together, five rows at most so none is cut
        func linkReport(_ asleep: Int, _ held: [String: Int], _ session: Bool, _ dups: Int, _ resting: Int) -> ChromeLink.Report {
            ChromeLink.Report(asleep: asleep, held: held, session: .init(active: session, tabs: session ? 4 : 0), duplicates: dups, extensionsResting: resting,
                              level: .auto, toSleep: 5, toReload: 1, chatTabs: 1)
        }
        let s2 = ChromeLinkServer.Summary(connected: true, toSleep: 12, toReload: 2, chatTabs: 1,
                                          reports: [linkReport(20, ["sound": 1, "pinned": 3, "typing": 0], true, 2, 0), linkReport(3, ["call": 1, "pinned": 1], false, 0, 1)])
        let list = NerdyStuff.chromeList(s2)
        let wantRows = ["Tabs asleep: 23", "Protected: 1 call, 1 sound, 4 pinned", "Session: on, 4 tabs", "Duplicate copies: 2; extensions paused: 1",
                        "Now: would sleep 12; open for days 2; Gmail tabs with Chat 1"]
        if list.rows != wantRows || list.title != "Cool Head for Chrome (Cool Head for Chrome's report, 2 profiles together)" { bad.append("report list: \(list.title) \(list.rows)") }
        let n = NerdyStuff.memory(chromeHeavy, mac: mac("warning", swappedMB: 600), card: daysCard(now, toReload: 2, chatTabs: 1), now: now, chrome: s2)
        if !n.lines().contains(where: { $0.hasPrefix("Cool Head for Chrome (") }) { bad.append("the report is not in the memory card's Nerdy stuff") }
        let off = NerdyStuff.memory(chromeHeavy, mac: mac("warning", swappedMB: 600), card: daysCard(now, toReload: 2, chatTabs: 1), now: now, chrome: nil)
        if off.lines().contains(where: { $0.hasPrefix("Cool Head for Chrome (") }) { bad.append("the report shows without the extension") }
        for p in CardTemplate.clarity(list.rows.joined(separator: "\n")) { bad.append("report list: \(p)") }
        return [("chrome-days", bad.isEmpty, bad.isEmpty ? "report read, profiles added, the two options at 1 and more, on the card while linked" : bad.prefix(4).joined(separator: "; "))]
    }
}
