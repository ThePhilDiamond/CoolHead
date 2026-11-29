import Foundation
import CoolHeadChromeLink

/// Checks for the sync audit's gaps between Cool Head and Cool Head for Chrome (29 November 2026): what the report adds
/// (groupsToFold, checksTyping), what Cool Head promises and offers by it, the tags set one by one, the notes, and
/// Settings' line at each level.
extension Fixture {
    /// Chrome's memory card while linked to an extension that sends the new counts: groups to fold, typing checked,
    /// and Gmail's Chat loaded, so screenshots show every option the extension now offers here.
    static func chromeSyncSamples(_ now: Date) -> [(String, Card)] { [("chrome-sync", syncCard(now, groups: 2, typing: true, chat: 1))] }

    /// Chrome's memory card while linked, with the extension's counts as given.
    static func syncCard(_ now: Date, groups: Int?, typing: Bool?, chat: Int? = nil) -> Card {
        var c = MemoryContext(slowed: true, week: PressureHistory.Week(count: 3, minutes: 40, chromeCount: 2), chrome: chromeParts(now, extGB: 1.6), companion: .connected)
        let report = ChromeLink.Report(asleep: 23, held: ["pinned": 3], session: .init(active: false, tabs: 0), duplicates: 0, extensionsResting: 0,
                                       level: .auto, toSleep: 12, toReload: 0, chatTabs: chat, groupsToFold: groups, checksTyping: typing)
        c.take(ChromeLinkServer.Summary(connected: true, toSleep: 12, toReload: 0, chatTabs: chat, reports: [report]))
        return MemoryAdvice.card(chromeHeavy, mac: mac("warning", swappedMB: 600), now: now, context: c, tabMemoryOn: false)
    }

    static func chromeSyncChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []

        // the report's two new fields: read when sent, unknown when missing or of the wrong kind, the rest kept
        let base = #"{"v":1,"type":"report","asleep":3,"held":{},"session":{"active":false,"tabs":0},"duplicates":0,"extensionsResting":0,"level":"auto""#
        let decode = { (tail: String) in try? JSONDecoder().decode(ChromeLink.Report.self, from: Data((base + tail + "}").utf8)) }
        let read = decode(#","groupsToFold":3,"checksTyping":true"#), old = decode(""), odd = decode(#","groupsToFold":2.5,"checksTyping":"yes""#)
        out.append(("chrome-sync-report", read?.groupsToFold == 3 && read?.checksTyping == true && old?.groupsToFold == nil && old?.checksTyping == nil
                        && odd?.asleep == 3 && odd?.groupsToFold == nil && odd?.checksTyping == nil,
                    "\(String(describing: read)); old \(String(describing: old)); odd \(String(describing: odd))"))

        // every profile together: typing is checked only if every profile says so, no as soon as one says no
        func rep(_ typing: Bool?, groups: Int? = nil, level: ChromeLink.Level = .auto) -> ChromeLink.Report {
            ChromeLink.Report(asleep: 0, held: [:], session: .init(active: false, tabs: 0), duplicates: 0, extensionsResting: 0, level: level,
                              groupsToFold: groups, checksTyping: typing)
        }
        func typing(_ r: [ChromeLink.Report?]) -> Bool? { ChromeLinkServer.Summary(connected: true, reports: r).checksTyping }
        let together = [typing([rep(true), rep(true)]) == true, typing([rep(true), rep(false)]) == false, typing([rep(true), rep(nil)]) == nil,
                        typing([rep(false), rep(nil)]) == false, typing([]) == nil, typing([rep(true), nil]) == nil,
                        ChromeLinkServer.Summary(connected: true, reports: [rep(true, groups: 2), rep(true, groups: 1)]).groupsToFold == 3,
                        ChromeLinkServer.Summary(connected: true, reports: [rep(true, groups: 2), rep(true)]).groupsToFold == nil,
                        ChromeLinkServer.Summary(connected: true, reports: [rep(true), rep(true)]).level == .auto,
                        ChromeLinkServer.Summary(connected: true, reports: [rep(true), rep(true, level: .focus)]).level == nil]
        out.append(("chrome-sync-together", together.allSatisfy { $0 }, "\(together)"))

        // Fold tab groups not used today: the extension's words, offered only while its count is above 0, never counted
        // as closing anything; from an extension that doesn't count them, offered as before
        let some = syncCard(now, groups: 2, typing: true), none = syncCard(now, groups: 0, typing: true), unknown = syncCard(now, groups: nil, typing: true)
        let fold = some.fixes.first { $0.id == "groups" }
        out.append(("chrome-sync-groups", fold?.title == "Fold tab groups not used today"
                        && fold?.consequence == "This folds each tab group not used today and puts its tabs to sleep. They stay in the tab bar, and each reloads when you click it."
                        && fold?.closesSomething == false && !none.fixes.contains { $0.id == "groups" } && unknown.fixes.contains { $0.id == "groups" },
                    "\(String(describing: fold)); at 0: \(none.fixes.map(\.id)); unknown: \(unknown.fixes.map(\.id))"))

        // the extensions option opens the list to choose which pause later: tagged Helps later, as the extension tags it,
        // and never recommended
        let ext = some.fixes.first { $0.id == "extensions" }
        out.append(("chrome-sync-extensions", ext?.title == "Choose which Chrome extensions pause" && ext?.result == .informs && ext?.impact == "Helps later" && ext?.recommended == false
                        && ext?.consequence.contains("pause when your Mac's memory is full") == true,
                    String(describing: ext)))

        // I use Chat: beside Turn off Chat, only from an extension that takes it, and only while Chat is offered
        let chat = syncCard(now, groups: 0, typing: true, chat: 1), chatOld = syncCard(now, groups: nil, typing: nil, chat: 1), noChat = syncCard(now, groups: 0, typing: true, chat: 0)
        let keep = chat.fixes.first { $0.id == "keepchat" }
        out.append(("chrome-sync-keep-chat", keep?.title == "I use Chat in Gmail" && keep?.result == .informs && keep.map { if case .chromeCompanion("keepChat") = $0.kind { return true }; return false } == true
                        && !chatOld.fixes.contains { $0.id == "keepchat" } && !noChat.fixes.contains { $0.id == "keepchat" || $0.id == "chat" },
                    "\(String(describing: keep)); old \(chatOld.fixes.map(\.id)); none \(noChat.fixes.map(\.id))"))

        // every action Cool Head sends has its own tag, set one by one, and every tag is for an action that exists; the
        // actions it never sends (openPopup, restExtensions) need none
        let sent = ChromeLink.Action.allCases.filter { ![.unknown, .openPopup, .restExtensions].contains($0) }.map(\.rawValue) + ["setup"]
        let missing = sent.filter { Fix.chromeTags[$0] == nil }
        let stray = Fix.chromeTags.keys.filter { !sent.contains($0) }
        let offered = [some, chat, companionCard(now, .notInstalled, weekCount: 3)].flatMap(\.fixes).compactMap { f -> String? in
            if case .chromeCompanion(let a) = f.kind { return a }; return nil }
        out.append(("chrome-tags", missing.isEmpty && stray.isEmpty && offered.allSatisfy { Fix.chromeTags[$0] != nil },
                    "missing \(missing), stray \(stray), offered \(offered)"))

        // the note after a press: the extension's sentence; opening the list from an extension from before its sentence
        // says what opened; any other empty answer is as it was
        let ok = { (done: String) in ChromeLink.ActionResult(id: "r", ok: true, done: done, count: 0) }
        let notes = [ChromeLinkServer.note(.openExtensionsList, ok("")) == "Opened the list of extensions in Cool Head for Chrome.",
                     ChromeLinkServer.note(.openExtensionsList, ok("Opened it.")) == "Opened it.",
                     ChromeLinkServer.note(.keepChat, ok("Kept.")) == "Kept.",
                     ChromeLinkServer.note(.openPopup, ok("")) == ""]
        out.append(("chrome-sync-notes", notes.allSatisfy { $0 }, "\(notes)"))

        // the sleep option promises unsent typing and calls only when every profile can see them (Fixture.sleepWords
        // has the words); here, from the card itself
        let sleepOK = syncCard(now, groups: 0, typing: true).fixes.first { $0.id == "sleep" }?.consequence ?? ""
        let sleepNo = syncCard(now, groups: 0, typing: false).fixes.first { $0.id == "sleep" }?.consequence ?? ""
        out.append(("chrome-sync-typing-promise", sleepOK.hasSuffix("calls, sound, and unsent typing stay awake.") && sleepNo.contains("checked only when Typing and calls is on"),
                    "\(sleepOK) / \(sleepNo)"))

        // Settings' line: what the extension does at the level it reports, in the extension's own words
        let lines = [ChromeCompanion.workingLine(.auto).contains("only when memory slows your Mac"),
                     ChromeCompanion.workingLine(.light).contains("5 most used tabs stay loaded"),
                     ChromeCompanion.workingLine(.balanced).contains("3 most used tabs stay loaded"),
                     ChromeCompanion.workingLine(.focus).contains("only the tab you are on stays loaded"),
                     !ChromeCompanion.workingLine(nil).isEmpty,
                     !ChromeCompanion.pitch.contains("memory is full") && ChromeCompanion.notLinkedLine.contains("slows your Mac")]
        out.append(("chrome-sync-working-line", lines.allSatisfy { $0 }, "\(lines)"))

        // Nerdy stuff: the level, how many copies are awake, and the groups to fold
        let s = ChromeLinkServer.Summary(connected: true, toSleep: 4, reports: [
            ChromeLink.Report(asleep: 1, held: [:], session: .init(active: false, tabs: 0), duplicates: 3, extensionsResting: 0, level: .balanced,
                              duplicatesAwake: 1, groupsToFold: 2, checksTyping: true)])
        let rows = NerdyStuff.chromeList(s).rows
        out.append(("chrome-sync-nerdy", rows.first == "Level: Balanced" && rows.contains("Duplicate copies: 3 (1 awake); extensions paused: 0")
                        && rows.contains { $0.hasPrefix("Now: ") && $0.contains("groups to fold 2") },
                    "\(rows)"))
        return out
    }
}
