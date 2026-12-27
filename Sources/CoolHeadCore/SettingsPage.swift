import Foundation

/// Settings' tabs: General, what Cool Head does, Look, how it looks, and Pro, the settings another edition adds, with a gold
/// star (drawn by CoolHeadApp's SettingsView.swift). Pro is shown only when there are such settings (see `shown`), so the
/// free build has General and Look alone.
public enum SettingsTab: String, CaseIterable, Sendable {
    case general, look, pro
    public var name: String {
        switch self { case .general: "General"; case .look: "Look"; case .pro: "Pro" }
    }
    public var symbol: String {
        switch self { case .general: "gearshape"; case .look: "circle.lefthalf.filled"; case .pro: "star.fill" }
    }
    /// The tabs Settings shows, General first: Pro only when an edition adds settings (`editionSettings`), so the free
    /// build never shows an empty tab.
    public static func shown(editionSettings: Bool) -> [SettingsTab] {
        allCases.filter { $0 != .pro || editionSettings }
    }
}

/// Whether Settings is open in the panel, and on which tab, kept here so the selftest can check the rule
/// (Fixtures+SettingsPage.swift): every opening of Settings starts on General, and a tab picked holds only until Settings
/// closes. Nothing is kept between openings, so Settings never opens on whatever tab was left open the time before.
///
/// Settings opens from the gear in the toolbar, Settings… in the right-click menu, and the screenshot setting; all of
/// them set `isOpen`, so the rule lives here rather than in each.
public struct SettingsPage: Equatable, Sendable {
    /// Settings is open in the panel. Opening it (closed, then open) puts it back on General.
    public var isOpen = false {
        didSet { if isOpen && !oldValue { tab = .general } }
    }
    /// The open tab: set by clicking a tab, and back to General each time Settings opens.
    public var tab = SettingsTab.general

    public init() {}
}
