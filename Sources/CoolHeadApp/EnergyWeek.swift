import AppKit
import CoolHeadCore
import SwiftUI

/// The past week's energy use, from macOS's own power log, on the Power page, where it replaced the separate Trends
/// tool and its wake history. The three that used the most show without a click; one line opens the others at 5% or
/// more in place; Nerdy stuff lists every one (see PowerHistory.energySplit). Read when the page opens, off the main
/// thread, never on the refresh loop; nothing is kept but the totals. Every sentence comes from PowerHistory, so
/// `coolhead history` prints the same words, and the wake history is still there for anyone who wants it.
struct EnergyWeek: View {
    /// Made-up history for screenshots; nil reads this Mac's power log.
    var sample: PowerHistory? = nil
    /// A screenshot, which never reads this Mac's power log, even while it shows the page loading.
    var screenshot = false
    @State private var more = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ENERGY_MORE"] != nil
    @State private var facts = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ENERGY_ALL"] != nil
    @State private var copied = false
    /// With Whimsy on, the waiting box's plain twin is hidden under the wind farm, so it doesn't pulse there unseen.
    @AppStorage(Whimsy.key) private var whimsy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var history: PowerHistory?
    @State private var loaded = false
    /// What the read found, kept back while the waiting box finishes its minimum (EnergyWeekRule.hold); shown, and
    /// cleared into `history` and `loaded` together, by `release()`.
    @State private var fetched: Fetched?
    private struct Fetched { let history: PowerHistory? }
    /// When the waiting box came up, and which one (Whimsy's animation or the plain box): what `seen` is judged from.
    @State private var appeared: Appeared?
    private struct Appeared { let at: ContinuousClock.Instant; let whimsy: Bool }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // a title, not a button: the top three are already under it
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.xaxis").foregroundStyle(Ink.muted)
                Text("What used the most energy this week").foregroundStyle(Ink.text)
            }
            let shown = sample ?? history
            switch EnergyWeekRule.shows(history: shown, read: loaded || sample != nil) {
            case .week:
                let split = shown?.energySplit() ?? (top: [], more: [], all: [])
                box(split, sample: sample != nil)
                    // its height, closed, for the next wait (see EnergyWeekRule.keeps)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if EnergyWeekRule.keeps(height: Double(height), open: more, own: !screenshot && sample == nil && !EnergyWeek.snapshotRun) {
                            UserDefaults.standard.set(Double(height), forKey: EnergyWeekRule.heightKey)
                        }
                    }
                note
                nerdyLine
                if facts {
                    // five shown, the rest totalled; copying copies every one (see NerdyStuff.energy)
                    let rows = EnergyWeek.lines(split.all)
                    let lines = NerdyStuff.energy(rows, shares: split.all.map(\.share)).lines()
                    TerminalPane(lines: lines, copied: copied) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString((["Energy this week, by app or program (\(NerdyStuff.Source.powerlog.rawValue))"] + rows).joined(separator: "\n"), forType: .string)
                        copied = true
                    }
                }
            case .reading:
                // while the power log is read (slow the first time in a while): a pulsing box in the box's place and at
                // its size, with the note and Nerdy stuff's room, so the page doesn't grow when the week arrives
                // with Whimsy on, the same box, still, with a wind farm turning at its foot (WindScene)
                Whimsical {
                    waitBox(symbol: "hourglass", words: EnergyWeekRule.readingWords, pulsing: !whimsy)
                } scene: {
                    waitBox(symbol: "hourglass", words: EnergyWeekRule.readingWords, pulsing: false, drawing: true)
                }
                note
                nerdyLine.hidden().accessibilityHidden(true)
            case .nothing:
                // the same box, still, saying there's nothing, so the page doesn't shrink after the wait either; the note
                // and Nerdy stuff, which describe a week, keep their room unseen
                waitBox(symbol: "tray", words: EnergyWeekRule.nothingWords, pulsing: false)
                note.hidden().accessibilityHidden(true)
                nerdyLine.hidden().accessibilityHidden(true)
            }
        }
        .task {
            guard sample == nil, !screenshot, !loaded else { return }
            let start = ContinuousClock.now
            appeared = Appeared(at: start, whimsy: Whimsy.on())
            fetched = Fetched(history: await Task.detached(priority: .utility) { PowerHistory.read() }.value)
            // the waiting box stays up for its minimum, so it has time to show (the animation with Whimsy on, the plain
            // box with it off); a read that showed at once, or took that long already, or a box seen this run, waits
            // no longer (EnergyWeekRule.hold)
            let wait = EnergyWeekRule.hold(took: EnergyWeek.seconds(since: start), reduceMotion: EnergyWeek.reduceMotionNow,
                                           seen: EnergyWaitSeen.kinds.contains(Whimsy.on()))
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if !Task.isCancelled { release() }
        }
        // switching Reduce motion on while the week is held back shows it at once; switching Whimsy changes which box
        // is up, which has not been seen yet, so the hold carries on
        .onChange(of: reduceMotion) { _, on in if on { release() } }
    }

    /// Shows what the read found, once, if it is in hand.
    private func release() {
        guard !loaded, let f = fetched else { return }
        history = f.history
        loaded = true
        // a waiting box that was up its whole minimum, with motion on, is not held for again this run: only if the
        // same box was up throughout (Whimsy not switched meanwhile)
        if let a = appeared, a.whimsy == Whimsy.on(), EnergyWeekRule.seen(took: EnergyWeek.seconds(since: a.at), reduceMotion: EnergyWeek.reduceMotionNow) {
            EnergyWaitSeen.kinds.insert(a.whimsy)
        }
    }

    /// Reduce motion and Whimsy are read live when the hold is decided and when it ends, never from the copy of the view
    /// the task captured, which may not see a change made while it waits.
    private static var reduceMotionNow: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Seconds since `start`.
    private static func seconds(since start: ContinuousClock.Instant) -> Double {
        let d = start.duration(to: .now).components
        return Double(d.seconds) + Double(d.attoseconds) / 1e18
    }

    /// The three that used the most, and the line that opens the rest at 5% or more.
    func box(_ split: (top: [PowerHistory.EnergyRow], more: [PowerHistory.EnergyRow], all: [PowerHistory.EnergyRow]), sample: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array((split.top + (more ? split.more : [])).enumerated()), id: \.offset) { _, row in
                Row(row: row, sample: sample)
            }
            // the line says what it opens; none when nothing else reached 5%
            if !split.more.isEmpty {
                Divider()
                Disclosure(title: more ? "Show only the top three"
                                       : "Show everything that used 5% or more this week (\(split.more.count) more)",
                           open: more) { withAnimation(.easeOut(duration: 0.15)) { more.toggle() } }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }

    var note: some View {
        Text(PowerHistory.energyNote + " " + PowerHistory.source)
            .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
    }

    /// Every one, with its share, as the cards' Nerdy stuff shows details: closed until clicked.
    var nerdyLine: some View {
        HStack(spacing: 6) {
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).rotationEffect(.degrees(facts ? 90 : 0))
            Text("Nerdy stuff (detailed info)").font(.caption)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Ink.text)
        // the same taller place to click as on the cards (CardView), with the spacing unchanged
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { facts.toggle() } }
        .padding(.vertical, -8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(facts ? "Hide the nerdy stuff" : "Show the nerdy stuff")
    }

    /// The box in the week's place while the power log is read (faded, dashed, and pulsing, its words at full strength, as
    /// Test my network's box waits for its advice), or, still, when there's nothing to show: at the height the box had the last time it loaded on this
    /// Mac, or before the first time, the height of the made-up week's box as it would show (closed: three, and the line
    /// that opens the rest).
    /// `drawing`: with Whimsy on while the log is read, the wind farm (WindScene) at the box's foot, under its words; the
    /// box doesn't pulse then, since the turbines show it's working.
    func waitBox(symbol: String, words: String, pulsing: Bool, drawing: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return ZStack(alignment: .topLeading) {
            let kept = UserDefaults.standard.object(forKey: EnergyWeekRule.heightKey) as? Double
            if let h = EnergyWeekRule.waitHeight(kept: kept, screenshot: screenshot || EnergyWeek.snapshotRun) {
                Color.clear.frame(height: CGFloat(h))
            } else {
                box(PowerHistory.sample().energySplit(), sample: true).hidden().accessibilityHidden(true)
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: symbol).font(.callout).foregroundStyle(Ink.muted).accessibilityHidden(true)
                Text(words).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // the box fades in and out while it waits, its words at full strength over it, as Test my network's box does
        .background { shape.fill(Color.primary.opacity(0.03)).overlay(shape.strokeBorder(Ink.edge, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))).modifier(Pulse(on: pulsing)) }
        // behind the box's half fade, so the drawing shows at full strength: below the words, up to the scene's height,
        // to the box's edges
        .background(alignment: .bottom) {
            if drawing { WindScene().frame(maxWidth: .infinity, maxHeight: WindRule.height).padding(.top, 34).clipShape(shape) }
        }
        .accessibilityElement(children: .combine)
    }

    /// Any screenshot run (COOLHEAD_SNAPSHOT), with made-up history or this Mac's own: it never keeps a height, and its wait
    /// takes the made-up week's, so it neither changes nor depends on the person's own settings.
    static let snapshotRun = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] != nil

    /// Screenshots only (COOLHEAD_SNAPSHOT_ENERGY_STATE): `loading` holds the page as it is while the power log is read;
    /// `few` shows three that used the most and nothing else at 5% or more; `none` shows a week with nothing to show.
    static var snapshotSample: PowerHistory? {
        let full = PowerHistory.sample()
        switch ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ENERGY_STATE"] {
        case "loading": return nil
        case "few":
            let three = ["com.google.Chrome", "com.apple.WindowServer", "com.docker.docker", "com.apple.kernel_task"]
            return PowerHistory(from: full.from, to: full.to, users: full.users.filter { three.contains($0.id) }, wakes: [])
        case "none": return PowerHistory(from: full.from, to: full.to, users: [], wakes: [])
        default: return full
        }
    }

    /// Nerdy stuff's lines: the share, right-aligned, then the name and what it is.
    static func lines(_ rows: [PowerHistory.EnergyRow]) -> [String] {
        rows.map { r in
            let share = PowerHistory.share(r.share)
            return String(repeating: " ", count: max(0, 9 - share.count)) + share + "  " + r.name + (r.what.map { " (\($0))" } ?? "")
        }
    }

    /// An app or program, or macOS itself: its icon, its name (and what it is, if not an app), its share and a bar out
    /// of the whole, with what the share means and whether to do anything under it, shown without a click, so each item
    /// says more about itself.
    struct Row: View {
        let row: PowerHistory.EnergyRow
        let sample: Bool

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    icon.frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.name).font(.callout).foregroundStyle(Ink.text).lineLimit(1)
                            if let what = row.what { Text(what).font(.caption).foregroundStyle(Ink.muted).lineLimit(1) }
                            Spacer(minLength: 8)
                            Text(PowerHistory.share(row.share)).font(.callout.monospacedDigit()).foregroundStyle(Ink.text)
                        }
                        GeometryReader { g in
                            Capsule().fill(Ink.accent.opacity(0.55))
                                .frame(width: max(3, g.size.width * min(1, row.share)), height: 4)
                        }
                        .frame(height: 4)
                    }
                }
                Text(row.detail).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 32)
            }
            .accessibilityElement(children: .combine)
        }

        /// The app's own icon if it is installed (not in screenshots, which show no one's own apps), else macOS's plain
        /// app icon; the Apple logo for macOS itself, a gear for background programs.
        @ViewBuilder var icon: some View {
            if let user = row.user, user.name.what == .app {
                let url = sample ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier: user.id)
                Image(nsImage: url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .applicationBundle))
                    .resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: row.user == nil ? "apple.logo" : "gearshape").font(.system(size: 14)).foregroundStyle(Ink.muted)
            }
        }
    }

}

/// Which waiting boxes on the Power page (the animation with Whimsy on, the plain box with it off) have been up their
/// whole minimum since the app started: kept in memory only, so a reopen is never held for one already seen, and a
/// relaunch may hold once more (EnergyWeekRule.hold).
@MainActor private enum EnergyWaitSeen {
    static var kinds = Set<Bool>()
}
