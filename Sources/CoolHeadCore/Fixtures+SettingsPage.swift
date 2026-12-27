import Foundation

/// Checks for Settings' tabs (SettingsPage.swift; drawn by CoolHeadApp's SettingsView.swift): every opening starts on
/// General, and a tab picked holds until Settings closes.
extension Fixture {
    static func settingsPageChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []

        // the tabs, General first (the page's top left corner is square under the first tab): General and Look in the free
        // build, and Pro after them only when an edition adds settings
        let free = SettingsTab.shown(editionSettings: false).map(\.name), pro = SettingsTab.shown(editionSettings: true).map(\.name)
        review.append(("settings-tabs", free == ["General", "Look"] && pro == ["General", "Look", "Pro"] && SettingsTab.allCases.first == .general,
                       "free: \(free.joined(separator: ", ")); with edition settings: \(pro.joined(separator: ", "))"))

        // within one opening: Look, once picked, stays open; setting open again while open changes nothing
        var page = SettingsPage()
        let fresh = page.tab
        page.isOpen = true
        page.tab = .look
        page.isOpen = true
        let within = page.tab
        page.tab = .general
        page.tab = .look
        let back = page.tab
        review.append(("settings-tab-holds-while-open", fresh == .general && within == .look && back == .look,
                       "new \(fresh.rawValue), picked look \(within.rawValue), general then look \(back.rawValue)"))

        // each opening after Look was left open: closed by the ✕, the panel closing, or another tool (all set it closed),
        // and opened by the gear or the right-click menu (both close every tool first, then open Settings), twice over
        var seen: [String] = []
        for round in 1...2 {
            page.tab = .look
            page.isOpen = false
            page.isOpen = false               // closing every tool, then opening, as Settings… in the right-click menu does
            page.isOpen = true
            seen.append("round \(round): \(page.tab.rawValue)")
        }
        // left on Look while closed (a click as it closed) still opens on General
        page.isOpen = false
        page.tab = .look
        page.isOpen = true
        seen.append("picked while closed: \(page.tab.rawValue)")
        review.append(("settings-opens-on-general", seen.allSatisfy { $0.hasSuffix("general") }, seen.joined(separator: "; ")))
        return review
    }

    static func settingsPageSamples(_ now: Date) -> [(String, Card)] { [] }
}
