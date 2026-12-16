import CoolHeadCore
import SwiftUI

/// Settings, General (Pro): a check, on request, for programs you started that are still running after whatever started
/// them is closed. It changes nothing until Stop it is pressed on one, and says "looks left running", never that it is
/// certain (the words are StrandedScan's). Nothing is kept: the list is the last check's, and is dropped when the page
/// closes. A copy that is not Pro never shows it (Stranded.available).
struct StrandedScanSection: View {
    let watcher: Watcher
    @State private var found: [StrandedScan.Found]?
    @State private var checkedAt: Date?
    @State private var checking: Bool = false
    @State private var failed: [pid_t: String] = [:]
    /// The last program in the list was stopped here, so "none found" would misstate what the check read.
    @State private var emptiedByStop: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            ForEach(found ?? [], id: \.pid) { f in
                Divider()
                row(f)
            }
        }
        .padding(.vertical, 2)
    }

    private var headline: String {
        if found?.isEmpty == true { return emptiedByStop ? "No stranded programs left" : StrandedScan.none }
        return "Check for stranded programs"
    }

    private var caption: String {
        if checking { return "Checking. This takes a few seconds." }
        guard let at = checkedAt else { return StrandedScan.before }
        let clock: String = "Checked at \(Self.clock.string(from: at))."
        return found?.isEmpty == true && !emptiedByStop ? clock + " " + StrandedScan.noneDetail : clock
    }

    private var buttonTitle: String { found == nil ? "Check" : "Check again" }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(headline).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Text("Pro").font(.caption2.weight(.semibold)).foregroundStyle(Ink.muted)
                }
                Text(caption).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button(buttonTitle) { check() }
                .controlSize(.small).panelButton().fixedSize().disabled(checking)
        }
    }

    private func row(_ f: StrandedScan.Found) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "clock.badge.exclamationmark").frame(width: 18).accessibilityHidden(true)
                Text(StrandedScan.title(f)).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("Stop it") { stop(f) }.controlSize(.small).panelButton().fixedSize().disabled(checking)
                    .accessibilityLabel("Stop it, \(f.label)")
            }
            Text(StrandedScan.detail(f)).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 26)
            if let why = failed[f.pid] {
                Text(why).font(.caption).foregroundStyle(Ink.warnText).fixedSize(horizontal: false, vertical: true).padding(.leading, 26)
            }
        }
    }

    /// 8:45am, 2pm style (a cached formatter, in a fixed locale so the words do not change with the Mac's region).
    private static let clock: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"; f.amSymbol = "am"; f.pmSymbol = "pm"
        return f
    }()

    /// What VoiceOver says as a result arrives, since a press changes the page without moving the focus.
    private func say(_ words: String) { AccessibilityNotification.Announcement(words).post() }

    /// The look reads each program for a moment, so it runs off the main thread.
    private func check() {
        failed = [:]
        emptiedByStop = false
        checking = true
        let watcher = watcher
        Task { @MainActor in
            let list: [StrandedScan.Found] = await Task.detached(priority: .utility) { watcher.strandedPrograms() }.value
            found = list
            checkedAt = Date()
            checking = false
            let names: String = list.map(\.label).joined(separator: ", ")
            let count: String = "\(list.count) \(list.count == 1 ? "program looks" : "programs look") left running: " + names
            say(list.isEmpty ? StrandedScan.none : count)
        }
    }

    private func stop(_ f: StrandedScan.Found) {
        switch watcher.stopStranded(f) {
        case .failed(let why):
            failed[f.pid] = "That did not work: \(why)."
            say("That did not work for \(f.label): \(why).")
        case .gone:
            found?.removeAll { $0.pid == f.pid }       // it had ended, or another program has its number
            emptiedByStop = found?.isEmpty == true
            say("\(f.label) had already ended, so nothing changed.")
        case .done:
            found?.removeAll { $0.pid == f.pid }
            emptiedByStop = found?.isEmpty == true
            say("Stopped \(f.label).")
        }
    }
}
