import AppKit
import CoolHeadCore
import SwiftUI

/// How full the startup disk is: its free and total space, a bar, and when little is free, the line that says so. It is at the
/// top of the Cleaner, the tool that can clear space; the This Mac page keeps only the figures (see HardwareView.storage).
/// The Cleaner's own Open Storage row opens macOS's Storage settings, so no button for it is repeated here.
struct StorageMeter: View {
    let space: ThisMac.Space

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "internaldrive").levelInk(1, otherwise: space.low ? nil : Ink.text).frame(width: 18)
                Text("Storage").font(.callout.weight(.semibold))
                Spacer()
                Text(space.text)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(space.low ? NetworkView.color(1) : Ink.accent.opacity(0.7))
                        .frame(width: max(6, g.size.width * space.used))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
            if space.low {
                Text("Under \(MemoryAdvice.diskGB(MemoryAdvice.lowDiskBytes)) free can slow the Mac.").font(.caption).foregroundStyle(Ink.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    /// The startup disk's space, or in a screenshot a made-up disk (never this Mac's own): a low one with
    /// COOLHEAD_SNAPSHOT_LOWDISK.
    static func read() -> ThisMac.Space? {
        guard PanelView.sampleSnapshot || CleanerView.snapshot else { return ThisMac.space() }
        return ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_LOWDISK"] != nil
            ? ThisMac.Space(free: 12_400_000_000, total: 245_110_000_000)
            : ThisMac.Space(free: 164_000_000_000, total: 494_380_000_000)
    }
}
