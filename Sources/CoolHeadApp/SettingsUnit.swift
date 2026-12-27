@_spi(CoolHeadEditions) import CoolHeadCore
import SwiftUI

/// A unit (see EditionUnit) that also adds a section to Settings, General, after the check for slowed programs. It is here
/// rather than in EditionUnit because a section is a view, and CoolHeadCore has none.
@_spi(CoolHeadEditions) public protocol SettingsUnit: EditionUnit {
    /// The section, without a divider above it (the page draws one before each). `watcher`: the app's, for what the section
    /// reads or writes to the activity log.
    @MainActor func settingsSection(watcher: Watcher) -> AnyView
}

/// The units' sections in Settings, General, in the order the units started, each after a divider: nothing in the free build,
/// which has none.
@MainActor struct SettingsSections: View {
    let watcher: Watcher
    var body: some View {
        ForEach(Units.all.compactMap { $0 as? any SettingsUnit }, id: \.id) { unit in
            Divider()
            unit.settingsSection(watcher: watcher)
        }
    }
}
