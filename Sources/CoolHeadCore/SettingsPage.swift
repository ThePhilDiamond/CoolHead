import Foundation

/// Settings' two tabs: General, what Cool Head does, and Look, how it looks (drawn by CoolHeadApp's SettingsView.swift).
public enum SettingsTab: String, CaseIterable, Sendable {
    case general, look
    public var name: String { self == .general ? "General" : "Look" }
    public var symbol: String { self == .general ? "gearshape" : "circle.lefthalf.filled" }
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
