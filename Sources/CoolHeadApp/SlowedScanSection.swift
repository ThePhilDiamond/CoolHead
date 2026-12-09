import CoolHeadCore
import SwiftUI

/// Settings, General: a check, on request, for programs running slowed that Cool Head has no record of slowing. It
/// changes nothing until Undo is pressed on one, and says "slowed by something", never "slowed by Cool Head" (the words
/// are SlowedScan's). Nothing is kept: the list is the last check's, and is dropped when the page closes.
struct SlowedScanSection: View {
    let watcher: Watcher
    @State private var found: [SlowedScan.Found]?
    @State private var checkedAt: Date?
    @State private var failed: [pid_t: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(found?.isEmpty == true ? SlowedScan.none : "Check for slowed programs").font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(found == nil ? SlowedScan.before : checkedWords + (found?.isEmpty == true ? " " + SlowedScan.noneDetail : ""))
                        .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button(found == nil ? "Check" : "Check again") { check() }
                    .controlSize(.small).panelButton().fixedSize()
            }
            ForEach(found ?? [], id: \.pid) { f in
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "gauge.with.dots.needle.33percent").frame(width: 18).accessibilityHidden(true)
                        Text(SlowedScan.title(f)).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Undo") { undo(f) }.controlSize(.small).panelButton().fixedSize()
                            .accessibilityLabel("Undo, \(f.name)")
                    }
                    Text(SlowedScan.detail).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 26)
                    if let why = failed[f.pid] {
                        Text(why).font(.caption).foregroundStyle(Ink.warnText).fixedSize(horizontal: false, vertical: true).padding(.leading, 26)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var checkedWords: String {
        guard let at = checkedAt else { return "" }
        return "Checked at \(Self.clock.string(from: at))."
    }

    /// 8:45am, 2pm style (a cached formatter, in a fixed locale so the words don't change with the Mac's region).
    private static let clock: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"; f.amSymbol = "am"; f.pmSymbol = "pm"
        return f
    }()

    /// What VoiceOver says as a result arrives, since a press changes the page without moving the focus.
    private func say(_ words: String) { AccessibilityNotification.Announcement(words).post() }

    private func check() {
        failed = [:]
        let list = watcher.slowedBySomething()
        found = list
        checkedAt = Date()
        say(list.isEmpty ? SlowedScan.none : "\(list.count) \(list.count == 1 ? "program is" : "programs are") running slowed by something: " + list.map(\.name).joined(separator: ", "))
    }

    private func undo(_ f: SlowedScan.Found) {
        switch watcher.undoSlowedBySomething(f) {
        case .failed(let why):
            failed[f.pid] = "That did not work: \(why)."
            say("That did not work for \(f.name): \(why).")
        case .gone:
            found?.removeAll { $0.pid == f.pid }       // it had ended, or another program has its number
            say("\(f.name) had already ended, so nothing changed.")
        case .done:
            found?.removeAll { $0.pid == f.pid }
            say("\(f.name) is back to full speed.")
        }
    }
}
