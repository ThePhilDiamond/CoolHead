import CoolHeadCore
import SwiftUI

/// The Earlier today section on the This Mac page, after Memory this week: the programs that were busy earlier today and are
/// not now, from macOS's own reports and Cool Head's own readings. Every word comes from EarlierToday, which also decides who
/// sees what: a Pro copy sees the list, and a copy that is not Pro sees nothing until the line for it is switched on there.
/// The reports are read when the page opens, off the main thread, and nothing is kept (see EarlierBursts).
struct EarlierTodayView: View {
    /// This copy is Pro (Edition.pro); a screenshot can set it with COOLHEAD_SNAPSHOT_PRO.
    var pro: Bool { Edition.current.pro || (PanelView.sampleSnapshot && ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_PRO"] != nil) }
    @State private var read: EarlierBursts.List?

    /// What the section shows: in a screenshot, made-up bursts, never this Mac's own reports.
    private var section: EarlierToday.Section {
        EarlierToday.section(pro: pro, list: PanelView.sampleSnapshot ? EarlierToday.sample() : read)
    }

    var body: some View {
        let section = section
        if section != .hidden {
            VStack(alignment: .leading, spacing: 14) {
                content(section)
                Divider()
            }
            .task {
                // a copy that is not Pro reads nothing, and a screenshot never reads this Mac's own reports
                guard pro, !PanelView.sampleSnapshot, read == nil else { return }
                let watcher = Watcher.shared
                read = await Task.detached(priority: .utility) { watcher.earlierToday(pro: true) }.value
            }
        }
    }

    @ViewBuilder private func content(_ section: EarlierToday.Section) -> some View {
        switch section {
        case .hidden:
            EmptyView()
        case .freeLine(let words):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "clock").frame(width: 18).accessibilityHidden(true)
                Text(words).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        case .reading:
            VStack(alignment: .leading, spacing: 8) {
                heading
                ProgressView().controlSize(.small).padding(.leading, 26)
            }
        case .page(let page):
            VStack(alignment: .leading, spacing: 8) {
                heading
                VStack(alignment: .leading, spacing: 8) {
                    if let empty = page.empty { Text(empty) }
                    ForEach(Array(page.rows.enumerated()), id: \.offset) { _, row in
                        VStack(alignment: .leading, spacing: 2) {
                            (Text(row.program).bold() + Text(" " + row.words)).fixedSize(horizontal: false, vertical: true)
                            Text(row.source).font(.caption).foregroundStyle(Ink.muted)
                        }
                    }
                    if let more = page.more { Text(more).font(.caption).foregroundStyle(Ink.muted) }
                    Text(page.footer).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 26)
            }
        }
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Image(systemName: "clock").frame(width: 18).accessibilityHidden(true)
            Text("Earlier today")
            Text("PRO").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 4).padding(.vertical, 1)
                .background(Ink.accent, in: RoundedRectangle(cornerRadius: 4))
                .accessibilityLabel("Pro")
            Spacer(minLength: 0)
        }
    }
}
