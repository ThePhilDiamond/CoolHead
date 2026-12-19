import AppKit
@_spi(CoolHeadEditions) import CoolHeadCore
import SwiftUI

/// A unit (see EditionUnit) that gives the Cleaner tool's page. It is here rather than in EditionUnit because a page is a
/// view, and CoolHeadCore has none. The free build has none: its Cleaner button is dimmed and opens a short page saying
/// what the Cleaner does and that it is part of Pro, and This Mac's low-space line opens macOS's Storage settings.
@_spi(CoolHeadEditions) public protocol CleanerUnit: EditionUnit {
    /// The page; `close` closes it. In a screenshot (COOLHEAD_SNAPSHOT_CLEANER) it shows made-up finds.
    @MainActor func cleanerPage(close: @escaping () -> Void) -> AnyView
}

/// Which unit gives the Cleaner page, if any: the first that started.
enum CleanerPage {
    @MainActor static var unit: (any CleanerUnit)? { Units.all.lazy.compactMap { $0 as? any CleanerUnit }.first }
    /// macOS's Storage settings, which sort what takes space by size.
    static let storage = URL(string: "x-apple.systempreferences:com.apple.settings.Storage")!
}

/// The startup disk's space, for This Mac's Storage line and the Cleaner's meter; in a screenshot, a made-up disk (never
/// this Mac's own): a low one with COOLHEAD_SNAPSHOT_LOWDISK.
@_spi(CoolHeadEditions) public enum StorageSpace {
    /// A screenshot of the Cleaner page (made-up finds).
    public static let cleanerSnapshot = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_CLEANER"] != nil
    @MainActor public static func read() -> ThisMac.Space? {
        guard PanelView.sampleSnapshot || cleanerSnapshot else { return ThisMac.space() }
        return ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_LOWDISK"] != nil
            ? ThisMac.Space(free: 12_400_000_000, total: 245_110_000_000)
            : ThisMac.Space(free: 164_000_000_000, total: 494_380_000_000)
    }
}

/// The Cleaner page in the free build: what the tool does, that it is part of Pro, and the place macOS clears space itself.
struct CleanerProNote: View {
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label { Text("Cleaner") } icon: { ToolIcon(symbol: HardDisk.name, size: 13) }.font(.body.weight(.semibold))
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(Ink.muted).accessibilityLabel("Close")
            }
            Text(CleanerProNote.words).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text("Apple's Storage settings can also clear space.").font(.caption).foregroundStyle(Ink.muted)
                Spacer(minLength: 0)
                Button("Open Storage") { NSWorkspace.shared.open(CleanerPage.storage) }.panelButton().controlSize(.small)
            }
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }

    static let words = "The Cleaner is part of Pro. It finds what deleted apps left behind and what rebuilds itself, "
        + "and moves what you choose to the Trash, where you can put it back."
}

/// While a window opened from a unit's page is up (the Cleaner's folder chooser), clicks in it don't close the panel (see
/// MenuPanel.keepOpen).
@_spi(CoolHeadEditions) public enum PanelHold {
    @MainActor public static var keepOpen: Bool {
        get { MenuPanel.keepOpen }
        set { MenuPanel.keepOpen = newValue }
    }
}
