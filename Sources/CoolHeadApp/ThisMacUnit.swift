@_spi(CoolHeadEditions) import CoolHeadCore
import SwiftUI

/// A unit (see EditionUnit) that also adds a section to the This Mac page, under its tiles and their open details. A check of
/// what else may be slowing the Mac goes here, rather than among the tiles, which are one small value each. It is here rather than
/// in EditionUnit because a section is a view, and CoolHeadCore has none.
@_spi(CoolHeadEditions) public protocol ThisMacUnit: EditionUnit {
    /// The section. The page draws the divider above the units' sections, so a section ends without one. `sample`: the page is being
    /// drawn for a screenshot, so the section shows made-up content and never reads this Mac.
    @MainActor func thisMacSection(sample: Bool) -> AnyView
}

/// The units' sections on the This Mac page, in the order the units started: nothing in the free build, which has none.
@MainActor struct ThisMacSections: View {
    var body: some View {
        let units = Units.all.compactMap { $0 as? any ThisMacUnit }
        // a line between the tiles and what a unit adds, and none where nothing is added
        if !units.isEmpty { Divider() }
        ForEach(units, id: \.id) { $0.thisMacSection(sample: PanelView.sampleSnapshot) }
    }
}
