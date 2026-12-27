@_spi(CoolHeadEditions) import CoolHeadCore
import SwiftUI

/// A unit (see EditionUnit) that also adds a section to Settings, in the Pro tab, which shows only when a unit adds one. It is here
/// rather than in EditionUnit because a section is a view, and CoolHeadCore has none.
@_spi(CoolHeadEditions) public protocol SettingsUnit: EditionUnit {
    /// The section, without a divider above it (the tab draws one between sections). `watcher`: the app's, for what the section
    /// reads or writes to the activity log.
    @MainActor func settingsSection(watcher: Watcher) -> AnyView
}

/// The units' sections in Settings' Pro tab, in the order the units started, with a divider between each: nothing in the free
/// build, which has none and shows no Pro tab (see `any`).
@MainActor struct SettingsSections: View {
    let watcher: Watcher
    /// A unit adds a section, so Settings shows the Pro tab (SettingsTab.shown).
    static var any: Bool { units.isEmpty == false }
    private static var units: [any SettingsUnit] { Units.all.compactMap { $0 as? any SettingsUnit } }

    var body: some View {
        let units = Self.units
        ForEach(units.indices, id: \.self) { i in
            if i > 0 { Divider() }
            units[i].settingsSection(watcher: watcher)
        }
    }
}
