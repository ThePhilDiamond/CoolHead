import AppKit
import CoolHeadCore
import SwiftUI

/// "Test my network", one of the tools along the bottom of the panel, shown in the panel's middle. Opening it reads
/// what the Mac can say about its connection (no prompt, about a second); Apple's test runs only when Start test is
/// pressed. A test that's started carries on when another tool opens or the panel closes, and its results wait here,
/// so the work isn't wasted; only Stop, or Cool Head quitting, stops it.
@MainActor
final class NetworkTester: ObservableObject {
    static let shared = NetworkTester()

    enum Phase: Equatable { case reading, ready, testing(started: Date), done(NetworkCheck.Outcome) }

    @Published var shown = false
    @Published private(set) var phase = Phase.reading
    @Published private(set) var setup: NetworkCheck.Setup?
    /// Where websites see the Mac, asked of Cloudflare as part of the test; nil before.
    @Published private(set) var seen: NetworkCheck.Where?
    /// When the last test finished. Its results stay for `keep` after the panel or the view closes, so someone on the
    /// phone with their internet provider can look elsewhere and come back to them. Each result shows when it was
    /// taken.
    @Published private(set) var finished: Date?
    static let keep: TimeInterval = 30 * 60
    /// A test finished while the view was closed, and its results haven't been looked at yet: the Network tool shows a
    /// dot in the result's color until they are.
    @Published private(set) var unseen = false
    /// The page's height as last laid out, which the view reports; not published, as nothing redraws for it.
    var height: CGFloat = 0
    /// The height the page keeps from the moment a test starts until its result arrives, so pressing Start test or Test
    /// again never shrinks the page: the last result's fixes, a longer top line, or the time it was tested leave room
    /// behind them rather than pulling everything below up. Set by `start()` from `height`; kept through Stop (the
    /// page would shrink on that press too) and while the panel is closed; cleared when the result arrives, and when the
    /// page closes or opens with nothing running or kept, where it starts afresh.
    @Published private(set) var held: CGFloat?
    /// The last result's advice as it was shown, while Test again runs, so it can stay in place, paused, until the new
    /// result replaces it. Kept as shown, not worked out again: the test reads who is using the network again as it
    /// starts, which can change the advice. Set by `start()` from a result; cleared when the result arrives, on Stop,
    /// and on a fresh open or a close with nothing running (a test still running keeps it, for when the page reopens).
    @Published private(set) var previous: [Fix] = []
    private var work: Task<Void, Never>?

    /// A finished test's results, still within `keep`.
    var resultsKept: Bool {
        guard case .done = phase, let f = finished else { return false }
        return Date().timeIntervalSince(f) < NetworkTester.keep
    }

    /// The advice the page shows: the fixes for a finished test's result, none before or after a failed test.
    var advice: [Fix] {
        guard case .done(.done(let r)) = phase, let s = setup else { return [] }
        return NetworkCheck.fixes(r, s)
    }

    /// A test is running, seen or not.
    var running: Bool { if case .testing = phase { return true }; return false }

    /// The level of results that finished out of sight and are still kept (0 good, 1 fair, 2 poor), for the tool's dot.
    var readyLevel: Int? {
        guard unseen, resultsKept, case .done(let outcome) = phase else { return nil }
        return NetworkCheck.verdict(outcome).level
    }

    /// Opens the view: a test still running, or the last results if they're under 30 minutes old; otherwise reads the
    /// connection, and nothing is sent.
    func open() {
        shown = true
        unseen = false
        if running || resultsKept { return }
        finished = nil
        phase = .reading
        seen = nil
        held = nil
        previous = []
        work?.cancel()
        work = Task {
            let s = await Task.detached { NetworkCheck.readSetup() }.value
            guard !Task.isCancelled else { return }
            setup = s
            phase = .ready
        }
    }

    /// Runs Apple's test, and asks Cloudflare where websites see the Mac alongside it (a few hundred bytes, so it
    /// doesn't disturb the measurement). Who was using the network is read again first, since the test itself fills it.
    func start() {
        work?.cancel()
        held = max(held ?? 0, height)
        previous = advice
        phase = .testing(started: Date())
        seen = nil
        finished = nil
        work = Task {
            let s = await Task.detached { NetworkCheck.readSetup() }.value
            guard !Task.isCancelled else { return }
            setup = s
            // stopped with the test: Stop, or a new start, ends the request under way
            async let place = NetworkCheck.askWhereSeen(s)
            let outcome = await NetworkCheck.run()
            guard !Task.isCancelled else { return }
            // taken, then checked: a lookup stopped by Stop answers "Cloudflare did not answer", which mustn't be shown
            let answer = await place
            guard !Task.isCancelled else { return }
            seen = answer
            phase = .done(outcome)
            finished = Date()
            unseen = !shown
            held = nil
            previous = []
        }
    }

    /// Stops a running test and goes back to the start.
    func stop() {
        work?.cancel()
        previous = []
        phase = setup == nil ? .reading : .ready
        if setup == nil { open() }
    }

    /// Closes the view. A test still running carries on and keeps its results; finished results are kept for `keep`.
    func close() {
        shown = false
        if running || resultsKept { return }
        work?.cancel()
        work = nil
        seen = nil
        finished = nil
        held = nil
        previous = []
        height = 0          // the page reports its own when it next appears; none carried over from before
        phase = .reading
    }

    /// Stops whatever is running, for when Cool Head quits (macOS doesn't stop a program's children when it quits).
    func halt() {
        work?.cancel()
        work = nil
    }

    /// For renders: show a given state without reading or testing; `started` as if Start test had just been pressed on
    /// the page as it was, keeping its height as `start()` does.
    func show(_ phase: Phase, setup: NetworkCheck.Setup, seen: NetworkCheck.Where? = nil, started: Bool = false) {
        work?.cancel()
        held = started ? max(held ?? 0, height) : nil
        // as `start()`, and with a state other than testing, as if Stop had been pressed after it
        if started, case .testing = phase { previous = advice } else { previous = [] }
        self.setup = setup
        self.seen = seen
        self.phase = phase
        if case .done = phase { finished = Date() } else { finished = nil }
        shown = true
    }

    /// For renders: the view closed with the test still running, or with its results not yet looked at.
    func showAway() {
        shown = false
        if case .done = phase { unseen = true }
    }
}

struct NetworkView: View {
    @AppStorage(Whimsy.key) private var whimsy = false
    @ObservedObject var tester: NetworkTester
    let watcher: Watcher
    @State private var note: String?
    @State private var allFixes = false
    @State private var signalNumbers = false
    /// When the button row's button was pressed without the mouse (the keyboard, VoiceOver), focus moves to each button
    /// that takes its place (Stop, then Test again when the result arrives), so the person doesn't lose their place when
    /// the pressed button goes. Set by a press; cleared by the next press with the mouse, and with the page.
    @State private var refocus = false
    @AccessibilityFocusState private var rowA11yFocus: Bool
    @FocusState private var rowKeyFocus: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("Test my network", systemImage: "network").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { tester.close() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(Ink.muted).accessibilityLabel("Close Test my network")
            }
            // one layout from the moment it opens, the same in every state: placeholders that turn into the data, so
            // the page never grows or shrinks as it goes, since a page that jumps is jarring. When a result arrives, advice
            // longer than its box, or a top line longer than two lines, changes the height (see advice; and
            // NetworkTester.held for starting a test).
            let result: NetworkCheck.Result? = { if case .done(.done(let r)) = tester.phase { return r }; return nil }()
            status
            HStack(spacing: 8) {
                signalTile
                speedTiles(result)
            }
            if let s = tester.setup, s.proxy || s.autoProxy {
                HStack(spacing: 6) { chip("Proxy", "arrow.triangle.branch") }
            }
            meter(result, failed: { if case .done(.failed) = tester.phase { return true }; return false }())
            taskRow(result)
            privacy
            actionRow
            // the one fact the old Nerdy stuff held that nothing else shows, and only when it's the problem: from the
            // moment the connection is read, before a test and after one that couldn't finish (with no server to look
            // names up, Apple's test can't reach its own servers), so the page doesn't grow when a result arrives. DNS's
            // own none: `case .none` on the optional matched a missing reading, so this never showed
            if tester.setup?.dns == NetworkCheck.DNS.none {
                Label("No server is set to look up website names, so sites will not load by name.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(Ink.alertText).fixedSize(horizontal: false, vertical: true)
            }
            advice(result)
        }
        .padding(12)
        // while a test runs, at least as tall as the page was when it started (see NetworkTester.held): the room stays
        // at the bottom. The page keeps its own height inside, so the held height only ever adds room (offered as the
        // height, half a point short, it shrank the tiles' words to fit)
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: tester.held, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tester.height = $0 }
        // the result said aloud as it arrives, for VoiceOver: everything on the page changes at once, without a sound
        .onChange(of: tester.phase) { _, phase in
            if refocus {
                // cleared first, so setting them again is a change even if they were still set from the button that went
                rowA11yFocus = false; rowKeyFocus = false
                DispatchQueue.main.async { rowA11yFocus = true; rowKeyFocus = true }
            }
            guard case .done(let outcome) = phase else { return }
            // high priority, so the focus moving to Test again doesn't cut it off
            var said = AttributedString(NetworkView.announcement(outcome, advice: tester.advice, setup: tester.setup))
            said.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(said).post()
        }
    }

    /// What VoiceOver says as a result arrives: the answer, then the advice or the good news.
    static func announcement(_ outcome: NetworkCheck.Outcome, advice: [Fix], setup: NetworkCheck.Setup?) -> String {
        let v = NetworkCheck.verdict(outcome)
        // a test that couldn't finish says so, and why
        guard case .done(let r) = outcome else { return v.title + ". " + v.meaning }
        let said = "Test finished. " + v.title + "."
        if let first = advice.first { return said + " Advice: " + first.title + (advice.count > 1 ? ", and \(advice.count - 1) more." : ".") }
        if let s = setup, NetworkCheck.nothingToImprove(r, s) { return said + " Good news: the test found nothing to improve." }
        return said
    }

    // MARK: pieces

    // poor is red, as at the menu bar's worst level. For fills (bars, a dial's bands), where the shape carries the level;
    // words and symbols take `ink`, since macOS's yellow is too faint to read on the light panel.
    static func color(_ level: Int) -> Color { [Color.green, .yellow, .red][min(max(level, 0), 2)] }
    /// The fine and poor levels for words and symbols: deeper in light, readable on the card and a tile's gray (see
    /// Ink.goodText). The fair level has no color of its own for words or symbols: any yellow dark enough to read reads
    /// as brown, so it's shown on a yellow badge instead (`levelInk`).
    static func ink(_ level: Int) -> Color { level >= 2 ? Ink.alertText : Ink.goodText }
    /// A level in words for VoiceOver, after a tile's figure (", fair"), since the tile shows it by color or a badge;
    /// nothing for a tile with no level.
    static func levelWords(_ level: Int) -> String { (0...2).contains(level) ? ", " + ["good", "fair", "poor"][level] : "" }
    /// A result's mark, in the top line and on the Network tool when results wait: good, fair, or poor.
    static func mark(_ level: Int) -> String { ["checkmark.circle.fill", "minus.circle.fill", "exclamationmark.triangle.fill"][min(max(level, 0), 2)] }

    var testing: Bool { if case .testing = tester.phase { return true }; return false }

    /// The top line, the same height in every state: checking, ready, testing (with the time left), or the answer.
    var status: some View {
        ZStack(alignment: .topLeading) {
            // room for a two-line explanation, from a two-line one under it, so every state is the same height
            // (letters, not blank lines: blank lines came out half a point shorter)
            statusText("circle", .clear, "X", "X\nX").hidden().accessibilityHidden(true)
            statusNow
        }
    }

    @ViewBuilder var statusNow: some View {
        HStack(alignment: .top, spacing: 9) {
            switch tester.phase {
            case .reading:
                statusText("ellipsis.circle", Ink.muted, "Checking your connection…", "Nothing is sent until you start the test.")
            case .ready where tester.setup?.selfAssigned == true:
                // the one reading that means the Mac can't go online at all, so it takes the top line
                statusText("exclamationmark.triangle.fill", Ink.alertText, "The router did not give this Mac an address",
                           "So it cannot go online. Turn Wi-Fi off and on, or restart the router.")
            case .ready:
                let busy = tester.setup?.talkers.filter { $0.bytesPerSecond >= NetworkCheck.talkerFloor }.prefix(2) ?? []
                statusText("play.circle", Ink.muted, "Ready to test",
                           busy.isEmpty ? "Nothing else is using much of the network."
                               : "Using it now: " + busy.map { "\($0.name) (\(NetworkCheck.rate($0.bytesPerSecond).replacingOccurrences(of: " a second", with: "/s")))" }.joined(separator: ", ") + ".")
            case .testing(let started):
                TimelineView(.periodic(from: started, by: 1)) { t in
                    let left = max(1, NetworkCheck.testSeconds - Int(t.date.timeIntervalSince(started)))
                    statusText("arrow.triangle.2.circlepath", Ink.accent, "Testing…", "About \(left) seconds left. Calls and downloads may slow for a moment.")
                }
            case .done(let outcome):
                let v = NetworkCheck.verdict(outcome)
                // the answer, then what it means in plain words: what the connection is fine for and only what isn't;
                // when it's fine, that the Mac, not the network, is where to look
                let meaning: String = {
                    guard case .done(let r) = outcome, let s = tester.setup else { return v.meaning }
                    return NetworkCheck.summary(r, s.link) + (v.level == 0 ? " If the Mac feels slow, look at the Mac." : "")
                }()
                // when, with the date, so it can be read out on a call later (kept 30 minutes)
                statusText(NetworkView.mark(v.level), Ink.text, v.title, meaning, level: v.level)
            }
        }
    }

    /// "2:41pm on 19 November 2026": always with the date.
    static func stamp(_ d: Date) -> String {
        let f = Calendar.autoupdatingCurrent.component(.minute, from: d) == 0 ? stampHour : stampMinutes
        return "\(f.string(from: d).lowercased()) on \(stampDay.string(from: d))"
    }
    // made once: the button row draws its hidden Test again row, with a time, every time the page is drawn
    private static func formatter(_ format: String) -> DateFormatter {
        // in the Mac's time zone as it is now, not as it was when Cool Head started (it runs for weeks, and travels)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .autoupdatingCurrent; f.dateFormat = format
        return f
    }
    private static let stampHour = formatter("ha"), stampMinutes = formatter("h:mma"), stampDay = formatter("d MMMM yyyy")

    func statusText(_ symbol: String, _ tint: Color, _ title: String, _ meaning: String, level: Int? = nil) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol).font(.title3).levelInk(level ?? -1, otherwise: level == nil ? tint : nil, filled: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(meaning).font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The signal, large and first, as a picture and a word, like the speed and quality tiles: a clear picture of the
    /// signal's strength matters more than its numbers, which are in its tooltip. Its bars cycle while the connection
    /// is read.
    @ViewBuilder var signalTile: some View {
        if tester.phase == .reading || tester.setup == nil {
            tileFrame {
                if still {
                    // with Reduce motion, two bars, still, and no timer
                    Image(systemName: "wifi", variableValue: 2.0 / 3).font(.title3).foregroundStyle(Ink.muted)
                } else {
                    TimelineView(.periodic(from: .now, by: 0.35)) { t in
                        let step = Int(t.date.timeIntervalSinceReferenceDate / 0.35) % 4
                        Image(systemName: "wifi", variableValue: Double(step) / 3).font(.title3).foregroundStyle(Ink.muted)
                    }
                }
            } unit: { Text("signal") }
        } else if let s = tester.setup {
            let sig = NetworkView.signal(s.link)
            let shownNow: String = signalNumbers ? sig.numbers + ", " + sig.channel : sig.word
            let face = tileFrame {
                HStack(spacing: 5) {
                    Image(systemName: sig.symbol, variableValue: sig.strength).font(.title3).levelInk(sig.level)
                    Text(signalNumbers ? sig.numbers : sig.word).font(.system(.callout, design: .rounded).weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
                }
            } unit: { Text(signalNumbers ? sig.channel : sig.unit) }
            if case .wifi = s.link {
                // a click shows the numbers in the same space, and another shows the word again: a button, so the keyboard
                // and VoiceOver can press it too, and it says what it now shows
                Button {
                    signalNumbers.toggle()
                    let now: String = signalNumbers ? sig.numbers + ", " + sig.channel : sig.word
                    AccessibilityNotification.Announcement(now).post()
                } label: { face.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help(sig.detail + (signalNumbers ? ". Click for the word." : ". Click for the numbers."))
                .accessibilityLabel("Wi-Fi signal")
                .accessibilityValue(shownNow + ". " + sig.detail)
                .accessibilityHint(signalNumbers ? "Shows the word" : "Shows the numbers")
            } else {
                // a cable, or another link, has no numbers to show, so the tile is just a reading
                face.help(sig.detail)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Connection")
                    .accessibilityValue(sig.word + ". " + sig.detail)
            }
        }
    }

    /// Signal strength in a word: Strong from -67 dBm (`NetworkCheck.strongSignal`), Fair down to the -75 dBm where a Mac
    /// starts looking for a better access point (`NetworkCheck.weakSignal`), Weak below that. The thresholds are Cool
    /// Head's own.
    static func signal(_ link: NetworkCheck.Link)
        -> (symbol: String, strength: Double, word: String, unit: String, level: Int, detail: String, numbers: String, channel: String) {
        switch link {
        case .wifi(let w):
            let level = NetworkCheck.signalLevel(link)
            let channel = "ch \(w.channel)" + (w.band.isEmpty ? "" : " · \(w.band)")
            return ("wifi", min(1, max(0.05, Double(w.rssi + 90) / 30)), ["Strong", "Fair", "Weak"][level], "Wi-Fi signal", level,
                    "\(w.rssi) dBm on channel \(w.channel)" + (w.band.isEmpty ? "" : " (\(w.band))"), "\(w.rssi) dBm", channel)
        case .cable: return ("cable.connector", 1, "Cable", "connection", NetworkCheck.signalLevel(link), "Connected by cable", "Cable", "connection")
        case .other: return ("point.3.connected.trianglepath.dotted", 1, "Other", "connection", NetworkCheck.signalLevel(link), "Connected, but not by Wi-Fi or cable", "Other", "connection")
        case .none: return ("wifi.slash", 1, "None", "connection", NetworkCheck.signalLevel(link), "Not connected to a network", "None", "connection")
        }
    }

    /// Download, upload and the wait when busy: dashes before a test, dashes moving while it runs, then the figures.
    @ViewBuilder func speedTiles(_ r: NetworkCheck.Result?) -> some View {
        let downLevel = r.map { $0.download < NetworkCheck.hdVideoMbps * 1e6 ? 2 : $0.download < NetworkCheck.uhdVideoMbps * 1e6 ? 1 : 0 } ?? 0          // HD and 4K video
        let upLevel = r.map { $0.upload < 1e6 ? 2 : $0.upload < NetworkCheck.callUploadMbps * 1e6 ? 1 : 0 } ?? 0               // video calls
        let waitLevel = r.map { $0.rpm <= NetworkCheck.poorRPM ? 2 : $0.rpm < NetworkCheck.goodRPM ? 1 : 0 } ?? 0
        // plain labels under each figure, with its unit small beside it, so the figures aren't jargon to a lay person;
        // "Delay" rather than "latency", as it's what people notice
        tile("arrow.down", r.map { megabitsText($0.download) }, "Mbps", "Download", downLevel)
        tile("arrow.up", r.map { megabitsText($0.upload) }, "Mbps", "Upload", upLevel)
        tile("timer", r.map { NetworkCheck.withCommas(NetworkCheck.delay($0)) }, "ms", "Delay", waitLevel)
    }

    func tile(_ symbol: String, _ value: String?, _ unit: String, _ label: String, _ level: Int) -> some View {
        tileFrame {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Image(systemName: symbol).font(.system(size: NetworkView.tileIcon, weight: .semibold))
                    .levelInk(level, otherwise: value == nil ? Ink.muted : nil)
                if let value {
                    // the figure gives way before its unit does, so "Mbps" is never cut off
                    Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(unit).font(.caption2).foregroundStyle(Ink.muted).fixedSize().layoutPriority(1)
                } else if testing {
                    DashWave()
                } else {
                    Text("–").font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(Ink.muted)
                }
            }
        } unit: { Text(label) }
        // one item for VoiceOver, its name then its reading, as the privacy tiles
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value.map { $0 + " " + unit + NetworkView.levelWords(level) } ?? (testing ? "Measuring" : "Not yet known"))
    }

    /// The symbol on every speed and privacy tile, in points: a little bigger than before, so the icons read clearly.
    static let tileIcon: CGFloat = 14

    /// A tile's frame, the same size whatever it holds.
    func tileFrame<Top: View, Unit: View>(@ViewBuilder _ top: () -> Top, @ViewBuilder unit: () -> Unit) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            top().frame(height: 24, alignment: .leading)
            unit().font(.caption2).foregroundStyle(Ink.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
    }

    /// Start, Stop or Test again, always in the same place, with what pressing it means.
    var actionRow: some View {
        let shown: ActionRow = { switch tester.phase { case .reading, .ready: return .start; case .testing: return .stop; case .done: return .again } }()
        // every state's row under the one shown, hidden, so the row is as tall as the tallest of them whatever it shows,
        // and pressing its button, or a result arriving, never moves the page
        return ZStack(alignment: .leading) {
            ForEach(ActionRow.allCases.filter { $0 != shown }, id: \.self) { rowContent($0, live: false).hidden().accessibilityHidden(true) }
            rowContent(shown, live: true)
        }
        .frame(minHeight: 32)
    }

    enum ActionRow: CaseIterable { case start, stop, again }

    @ViewBuilder func rowContent(_ row: ActionRow, live: Bool) -> some View {
        HStack(spacing: 10) {
            switch row {
            case .start:
                rowFocus(Button("Start test") { press { tester.start() } }.panelButton(prominent: true).controlSize(.small)
                    .disabled(tester.phase == .reading), live: live)
                if tester.setup?.mayBeMetered == true {
                    Label(NetworkCheck.meteredNote, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Ink.warnText)
                } else {
                    Text(NetworkCheck.dataNote).foregroundStyle(Ink.muted)
                }
            case .stop:
                rowFocus(Button("Stop") { press { tester.stop() } }.panelButton(), live: live)
                Text("Stops the test. Or look elsewhere: it carries on, and its results wait here.").foregroundStyle(Ink.muted)
            case .again:
                rowFocus(Button("Test again") { press { note = nil; allFixes = false; tester.start() } }.panelButton(), live: live)
                // when, beside the button and in bold, to read out on a call later; results are kept 30 minutes. The
                // time stands on its own, not in the explaining text, so it's easy to see. Before a result, the row
                // keeps room for the longest time there is
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tested at \(NetworkView.stamp(tester.finished ?? NetworkView.longestStamp))").font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                    Text(NetworkCheck.dataNote).foregroundStyle(Ink.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Carries out a press of the button row's button, unless it's the second click of a double click (see Clicks).
    func press(_ action: () -> Void) {
        // the event behind this press, if it is one: a VoiceOver press comes with no event of its own, and the last one
        // handled may be an old click, so only an event from the last moment counts
        let event = NSApp.currentEvent.flatMap { ProcessInfo.processInfo.systemUptime - $0.timestamp < 0.3 ? $0 : nil }
        let mouse = event.map { [.leftMouseDown, .leftMouseUp].contains($0.type) } ?? false
        let repeated = event.map { $0.type == .keyDown && $0.isARepeat } ?? false
        guard Clicks.counts(clickCount: mouse ? event?.clickCount : nil, keyRepeat: repeated) else { return }
        // focus follows the row's button from a press without the mouse until the next press with it, through the
        // result arriving too
        refocus = !mouse
        action()
    }

    /// The shown row's button takes focus after a press without the mouse; the hidden rows' buttons never do.
    @ViewBuilder func rowFocus<B: View>(_ button: B, live: Bool) -> some View {
        if live { button.accessibilityFocused($rowA11yFocus).focused($rowKeyFocus) } else { button }
    }

    /// A time as long as `stamp` writes, for the room the row keeps before a result (the line has room to spare).
    static let longestStamp = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 9, day: 30, hour: 12, minute: 59)) ?? Date()

    /// Responsiveness on the draft's scale, Poor, Fair and Good, with a marker where this connection sits (none before a
    /// test, so the scale is there from the start).
    func meter(_ r: NetworkCheck.Result?, failed: Bool = false) -> some View {
        // a log scale from 30 to 10,000 RPM, so the three bands each get room
        func logPosition(_ rpm: Double) -> Double { min(1, max(0, (log10(rpm) - log10(30)) / (log10(10_000) - log10(30)))) }
        let poorEnd = logPosition(Double(NetworkCheck.poorRPM)), fairEnd = logPosition(Double(NetworkCheck.goodRPM))
        return VStack(alignment: .leading, spacing: 3) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    HStack(spacing: 2) {
                        Capsule().fill(Color.orange.opacity(r == nil ? 0.2 : 0.55)).frame(width: w * poorEnd - 2)
                        Rectangle().fill(Color.yellow.opacity(r == nil ? 0.2 : 0.55)).frame(width: w * (fairEnd - poorEnd) - 2)
                        Capsule().fill(Color.green.opacity(r == nil ? 0.2 : 0.55))
                    }
                    .frame(height: 6)
                    if let r {
                        Circle().fill(Ink.text).frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(Ink.card, lineWidth: 2))
                            .offset(x: w * logPosition(Double(r.rpm)) - 5.5)
                    }
                }
            }
            .frame(height: 11)
            .accessibilityElement()
            .accessibilityLabel("Responsiveness")
            .accessibilityValue(r.map { $0.rpm <= NetworkCheck.poorRPM ? "Poor" : $0.rpm < NetworkCheck.goodRPM ? "Fair" : "Good" } ?? "Not measured")
            HStack {
                Text("Poor").frame(maxWidth: .infinity, alignment: .leading)
                Text("Fair").frame(maxWidth: .infinity, alignment: .center)
                Text("Good").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption2).foregroundStyle(Ink.muted)
            .accessibilityHidden(true)      // the meter says its band
            Text("Responsiveness: " + (r.map { "\(NetworkCheck.withCommas($0.rpm)) round trips a minute while busy" }
                                      ?? (failed ? "not measured, since the test could not finish" : "after the test")))
                .font(.caption2).foregroundStyle(Ink.muted)
        }
    }

    /// Its own section, filled the same way as the speed: the VPN and who looks website names up are read on the Mac as
    /// the view opens; where websites see you comes with the test, which asks Cloudflare, so there's one test to run,
    /// but privacy keeps a section of its own. Three tiles the size of the speed tiles, then one sentence on what it
    /// means; same size in every state.
    var privacy: some View {
        let s = tester.setup
        let vpn = s.map { NetworkCheck.vpnSummary($0.vpn) }
        let dns = s.map(NetworkCheck.dnsSummary)
        let seen = tester.seen.map { NetworkCheck.whereSaid($0, s?.vpn) }
        let noServer = s?.dns == NetworkCheck.DNS.none
        return VStack(alignment: .leading, spacing: 5) {
            Text("Privacy").textCase(.uppercase).font(.caption.weight(.bold)).tracking(0.5).foregroundStyle(Ink.muted).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                privacyTile(vpn?.level == 0 ? "lock.shield.fill" : "lock.shield", vpn?.level ?? -1, vpn?.value, "VPN", waiting: s == nil)
                    .help(s.map { $0.vpn.map(NetworkCheck.vpnLine) ?? "No VPN is connected." } ?? "")
                // no server to look names up is an error, not a level: the tile says it in red, as the line below does
                // and a warning shape, so it isn't said by color alone
                privacyTile(noServer ? "exclamationmark.triangle.fill" : "text.magnifyingglass", noServer ? 2 : -1, dns?.value, "Site lookup (DNS)",
                            waiting: s == nil, error: noServer)
                    .help(s.map(NetworkCheck.dnsLine) ?? "")
                privacyTile("globe", seen?.level ?? -1, seen?.value, "Sites see you in", waiting: testing && seen == nil)
                    .help(seen?.detail ?? "")
            }
            // two lines' room in every state, from two lines of letters under it: room reserved by lineLimit, or by blank
            // lines, came out a point shorter than two lines of text, so the page moved when the sentence filled them
            ZStack(alignment: .topLeading) {
                Text("X\nX").hidden().accessibilityHidden(true)
                Text(s.map { NetworkCheck.privacySentence($0, tester.seen) } ?? "").lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption).foregroundStyle(Ink.muted)
        }
    }

    /// A tile like the speed tiles: a symbol and a word on top, what it is under it; dashes while waiting.
    func privacyTile(_ symbol: String, _ level: Int, _ value: String?, _ label: String, waiting: Bool, error: Bool = false) -> some View {
        tileFrame {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: NetworkView.tileIcon, weight: .semibold))
                    .levelInk(level, otherwise: value == nil || level < 0 ? Ink.muted : nil)
                if let value {
                    Text(value).font(.system(.callout, design: .rounded).weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(error ? Ink.alertText : Ink.text)
                } else if waiting {
                    DashWave()
                } else {
                    Text("–").font(.system(.callout, design: .rounded).weight(.semibold)).foregroundStyle(Ink.muted)
                }
            }
        } unit: { Text(label) }
        // one item for VoiceOver, its name then its reading, and the problem when there is one
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue((value.map { $0 + NetworkView.levelWords(level) } ?? (waiting ? "Measuring" : "Not yet known")) + (error ? ", a problem" : ""))
    }

    func chip(_ words: String, _ symbol: String) -> some View {
        Label(words, systemImage: symbol).font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }

    /// Everyday tasks, each with a tick, a "laggy" mark or a cross.
    func taskRow(_ r: NetworkCheck.Result?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Good for").textCase(.uppercase).font(.caption.weight(.bold)).tracking(0.5).foregroundStyle(Ink.muted).accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                ForEach(NetworkCheck.tasks, id: \.name) { t in
                    let f = r.map { NetworkCheck.fit(t, $0) }
                    VStack(spacing: 3) {
                        ZStack(alignment: .bottomTrailing) {
                            Image(systemName: t.symbol).font(.system(size: 15)).frame(width: 26, height: 20)
                                .foregroundStyle(f == nil ? Ink.muted : Ink.text)
                            if let f {
                                Image(systemName: f == .fine ? "checkmark.circle.fill" : f == .laggy ? "exclamationmark.circle.fill" : "xmark.circle.fill")
                                    .font(.system(size: 10)).levelInk(f == .laggy ? 1 : 0, otherwise: f == .fine ? Ink.goodText : f == .laggy ? nil : Ink.warnText, filled: true)
                                    .background(Circle().fill(Ink.card)).offset(x: 4, y: 3)
                            }
                        }
                        Text(t.name).font(.caption2).lineLimit(1)
                        Text(f.map { $0 == .fine ? "Fine" : $0 == .laggy ? "Laggy" : "Too slow" } ?? "–").font(.caption2.weight(.semibold))
                            .foregroundStyle(f == nil || f == .fine ? Ink.muted : Ink.warnText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    /// Where the advice goes, there from the moment the page opens so the page doesn't grow or shrink around it: a
    /// faded box saying advice will appear, which pulses while the test runs; then the advice, or the good news that
    /// there's nothing to improve. While Test again runs, the last test's advice stays, faded, paused, and pulsing.
    @ViewBuilder func advice(_ r: NetworkCheck.Result?) -> some View {
        switch tester.phase {
        case .reading, .ready:
            adviceBox(.waiting)
        case .testing:
            // with Whimsy on, a sky in the waiting box's place (PlaneScene); VoiceOver still reads the box's words, and the
            // box under it, there only for its size, doesn't pulse unseen
            if tester.previous.isEmpty {
                Whimsical { adviceBox(.waiting, pulsing: !whimsy) } scene: {
                    Color.clear.accessibilityElement().accessibilityLabel(NetworkView.adviceComes).accessibilityAddTraits(.isStaticText).overlay { PlaneScene() }
                }
            } else { paused(tester.previous) }
        case .done:
            if let r, let s = tester.setup {
                if !tester.advice.isEmpty { fixList(tester.advice) }
                // good news only when the top line names nothing, the signal is strong, and names can be looked up
                // (see nothingToImprove): a fine verdict can still have slow uploads or a weaker signal, with no fixes
                else { adviceBox(NetworkCheck.nothingToImprove(r, s) ? .goodNews : .noAdvice) }
            } else {
                // a test that couldn't finish; its top line says why
                adviceBox(.noAdvice)
            }
        }
    }

    enum AdviceBox { case waiting, goodNews, noAdvice }
    /// What the box says before there is advice, read by VoiceOver while the sky shows in its place too.
    static let adviceComes = "Any advice from the test will appear here."

    /// The box before advice, or in place of it when there's none; the same size whichever it shows (one line each).
    /// The words are never faded, so they stay easy to read; only the box behind them is, and pulses while the test runs.
    func adviceBox(_ kind: AdviceBox, pulsing: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        let (symbol, tint, words): (String, Color, String) = {
            switch kind {
            // no promise that advice will come: a fine verdict can name slow uploads or a weak signal and bring none
            case .waiting: return ("lightbulb", Ink.muted, NetworkView.adviceComes)
            case .goodNews: return ("checkmark.seal.fill", Ink.goodText, "Good news: the test found nothing to improve.")
            case .noAdvice: return ("info.circle", Ink.muted, "No advice for this result.")
            }
        }()
        return HStack(alignment: .top, spacing: 8) {
            // all three symbols under the one shown, so the box is as tall as the tallest of them whichever it shows
            ZStack {
                ForEach(["lightbulb", "checkmark.seal.fill", "info.circle"].filter { $0 != symbol }, id: \.self) { Image(systemName: $0).hidden() }
                if kind == .goodNews {
                    // with Whimsy on, the seal draws itself in (GoodNewsSeal)
                    Whimsical { Image(systemName: symbol).foregroundStyle(tint) } scene: { GoodNewsSeal(tint: tint) }
                } else {
                    Image(systemName: symbol).foregroundStyle(tint)
                }
            }
            .font(.callout).accessibilityHidden(true)
            Text(words).font(.caption).fontWeight(kind == .goodNews ? .semibold : .regular)
                .foregroundStyle(kind == .goodNews ? Ink.text : Ink.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            if kind == .goodNews {
                shape.fill(Color.green.opacity(0.08)).overlay(shape.strokeBorder(Color.green.opacity(0.35), lineWidth: 1))
            } else {
                shape.fill(Color.primary.opacity(0.05)).overlay(shape.strokeBorder(Ink.edge, style: StrokeStyle(lineWidth: 1, dash: kind == .waiting ? [4, 3] : [])))
                    .modifier(Pulse(on: pulsing))
            }
        }
    }

    /// The last test's advice while Test again runs: in place, faded, and not clickable until the new result, with the
    /// box behind it pulsing. The words fade only as far as they stay easy to read; the pulse is on the box, not on
    /// them, so they don't dip in and out, and with Reduce motion they don't sit at half strength.
    func paused(_ fixes: [Fix]) -> some View {
        fixList(fixes).disabled(true).allowsHitTesting(false)
            .opacity(NetworkView.pausedText)
            .background { RoundedRectangle(cornerRadius: 12).fill(Ink.accent.opacity(0.14)).modifier(Pulse(on: true)) }
            .overlay(alignment: .topTrailing) {
                Text("Paused for the test").font(.caption2.weight(.semibold)).foregroundStyle(Ink.muted)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Ink.card, in: Capsule()).overlay(Capsule().strokeBorder(Ink.edge, lineWidth: 1))
                    .padding(.top, 6).padding(.trailing, 28)       // clear of the group's arrow
            }
            // one item for VoiceOver: what it is first, not a list of dimmed buttons
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Advice from the last test, unavailable while the new test runs"
                                + (fixes.first.map { ": " + $0.title } ?? "")
                                + (fixes.count > 1 ? ", and \(fixes.count - 1) more" : ""))
    }

    /// How strong the paused advice's words stay: faded, and its muted lines still 4.5:1 or more on the card.
    static let pausedText = 0.85

    /// The fixes, only when something is wrong, each as an option like a card's.
    @ViewBuilder func fixList(_ fixes: [Fix]) -> some View {
        if !fixes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // the most useful shown first in the group's box, the rest folded under it with how many, as on a card,
                // so a bad result isn't a wall of options
                GroupBar(doer: .you, count: fixes.count - 1, more: true, open: allFixes, toggle: {
                    withAnimation(.easeOut(duration: 0.15)) { allFixes.toggle() }
                }, lead: {
                    FixRow(fix: fixes[0], cooled: false, run: { act($0) }, runUntil: { act($0, until: $1) })
                }, content: {
                    ForEach(fixes.dropFirst()) { f in
                        FixRow(fix: f, cooled: false, run: { act($0) }, runUntil: { act($0, until: $1) })
                    }
                })
                if let note { Text(ui: note).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    func act(_ f: Fix, until: Date? = nil) {
        switch f.kind {
        case .pauseSync(let bundle, let name):
            guard let until else { return }
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: bundle), configuration: NSWorkspace.OpenConfiguration())
            watcher.addSyncPause(name: name, bundle: bundle, until: until)
            note = "Opened \(name). Pause it from its menu bar icon. We'll remind you to resume at \(Fmt.time(until))."
        case .openApp(let bundle, let steps):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: bundle), configuration: NSWorkspace.OpenConfiguration())
            note = "Opened \(((bundle as NSString).lastPathComponent as NSString).deletingPathExtension). \(steps)"
        case .openPage(_, let address):
            // System Settings opens its own pages by address; nothing changes until the person switches something there
            if let u = URL(string: address) { NSWorkspace.shared.open(u) }
            note = "Opened System Settings. \(f.consequence)"
        default:
            break       // guides open their steps under the option itself
        }
        watcher.log(NetworkCheck.logLine(f))         // the fix's id only: a title can name an app
    }

    /// The detail, one plain line each, folded away as on a card.
    func megabitsText(_ bits: Double) -> String {
        let m = bits / 1_000_000
        return m < 10 ? String(format: "%.1f", m) : NetworkCheck.withCommas(Int(m.rounded()))
    }
}

/// Dashes moving across a tile while the test runs, in place of the figure it's measuring: light, and no images.
struct DashWave: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        // a step every 0.3 seconds: slow enough to read as calm; with Reduce motion, still, and no timer
        VStack {
            if still {
                dashes(1)
            } else {
                TimelineView(.periodic(from: .now, by: 0.3)) { t in dashes(Int(t.date.timeIntervalSinceReferenceDate / 0.3) % 4) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Measuring")
    }

    func dashes(_ step: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<4, id: \.self) { i in
                Capsule().fill(Ink.muted.opacity(i == step ? 0.9 : 0.3)).frame(width: 7, height: 3)
            }
        }
    }
}

/// A level's symbol or word: fine and poor in their color (NetworkView.ink); fair on Cool Head's yellow, with the symbol
/// or word in near-black, as road signs and macOS's own warning symbol put black on yellow (10.7:1, where a yellow
/// symbol on the light panel measured 1.5:1, and any yellow deep enough to read read as brown; chosen over white on
/// yellow, 1.7:1, and amber, 1 December 2026). A symbol sits on a small rounded badge, a word on a pill, and a symbol
/// that's already a filled circle (`filled`) has its circle in yellow and its mark in near-black. `otherwise`: the color
/// to use instead, where the level isn't shown.
struct LevelInk: ViewModifier {
    let level: Int
    let otherwise: Color?
    let word: Bool
    let filled: Bool
    static let onYellow = Color(red: 0.1, green: 0.09, blue: 0.05)
    static let yellow = Color(nsColor: Badge.color(.warning))
    func body(content: Content) -> some View {
        if let otherwise {
            content.foregroundStyle(otherwise)
        } else if level == 1 && filled {
            content.symbolRenderingMode(.palette).foregroundStyle(LevelInk.onYellow, LevelInk.yellow)
        } else if level == 1 {
            content.foregroundStyle(LevelInk.onYellow)
                .padding(.horizontal, word ? 7 : 1.5).padding(.vertical, word ? 1 : 1.5)
                .background(RoundedRectangle(cornerRadius: word ? 9 : 5).fill(LevelInk.yellow))
        } else {
            content.foregroundStyle(NetworkView.ink(level))
        }
    }
}

extension View {
    @_spi(CoolHeadEditions) public func levelInk(_ level: Int, otherwise: Color? = nil, word: Bool = false, filled: Bool = false) -> some View {
        modifier(LevelInk(level: level, otherwise: otherwise, word: word, filled: filled))
    }
}
