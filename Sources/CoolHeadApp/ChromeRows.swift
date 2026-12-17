@_spi(CoolHeadEditions) import CoolHeadCore
import SwiftUI

/// A unit (see EditionUnit) that links Cool Head for Chrome to Cool Head, and so has rows of its own in place of the one
/// that offers it. It is here rather than in EditionUnit because a row is a view, and CoolHeadCore has none.
@_spi(CoolHeadEditions) public protocol ChromeRowsUnit: EditionUnit {
    /// Its rows under Chrome on the Settings page, or on the welcome: nil where it has none to show.
    @MainActor func chromeRows(welcome: Bool) -> AnyView?
}

/// What the Settings page and the welcome say of Cool Head for Chrome: a unit's rows, or in the free build the extension's
/// own, to people who have Chrome, with its page to open. The unit says itself when it has none, since a linked Chrome can
/// be anywhere on the Mac. One unit links the extension, so the first with rows is the one.
@MainActor enum ChromeRows {
    static func view(welcome: Bool) -> AnyView? {
        if let u = Units.all.compactMap({ $0 as? any ChromeRowsUnit }).first { return u.chromeRows(welcome: welcome) }
        return ChromeCompanion.hasChrome ? AnyView(GetExtensionRow()) : nil
    }
}

/// Cool Head for Chrome, with its page in the Chrome Web Store to open. The free build can't tell whether it is in Chrome
/// already, so the row is always the same.
struct GetExtensionRow: View {
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "puzzlepiece.extension").foregroundStyle(Ink.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(ChromeCompanion.name).font(.callout)
                Text(ChromeCompanion.line).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Get") { ChromeCompanion.openStorePage() }
                .controlSize(.small).panelButton()
                .help("Opens its page in the Chrome Web Store, in Chrome.")
                .accessibilityLabel("Get \(ChromeCompanion.name)")
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }
}
