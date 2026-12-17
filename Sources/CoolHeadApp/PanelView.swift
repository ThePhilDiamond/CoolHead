import AppKit
import CoolHeadCore
import SwiftUI
import CoolHeadChromeLink

struct PanelView: View {
    let watcher: Watcher
    @ObservedObject private var network = NetworkTester.shared
    @ObservedObject private var tools = Tools.shared
    @ObservedObject private var tidyNotes = TidyNotes.shared
    @AppStorage("welcomed") private var welcomed = false
    @AppStorage(Whimsy.key) private var whimsy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // a screenshot limited to some cards shows neither, so it shows the cards as anyone would see them day to day
    @State private var whatsNew = PanelView.limitedSnapshot ? nil : WhatsNew.pending
    /// Whimsy's card for someone updating, until they choose (COOLHEAD_SNAPSHOT_WHIMSY_ASK=1 shows it in a screenshot).
    @State private var askWhimsy = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_WHIMSY_ASK"] != nil
        || (ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] == nil && Whimsy.asks())
    /// A screenshot limited to some cards (COOLHEAD_SNAPSHOT_ONLY), to example cards (COOLHEAD_SNAPSHOT_SAMPLES), or to a
    /// made-up panel (COOLHEAD_SNAPSHOT_SCENE):
    /// no welcome or What's new, and the header follows only the cards shown.
    static let limitedSnapshot = ["COOLHEAD_SNAPSHOT_ONLY", "COOLHEAD_SNAPSHOT_SAMPLES", "COOLHEAD_SNAPSHOT_SCENE"].contains { ProcessInfo.processInfo.environment[$0] != nil }
    static let sampleSnapshot = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SAMPLES"] != nil
    /// In a screenshot limited to some of this Mac's cards (COOLHEAD_SNAPSHOT_ONLY), the processes they're about.
    static func onlyPIDs(_ w: Watcher) -> Set<pid_t>? {
        guard let only = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ONLY"] else { return nil }
        let phrases = only.split(separator: "|").map(String.init)
        return Set(w.cards.filter { c in phrases.contains { c.card.headline.contains($0) } }.compactMap(\.pid))
    }

    /// The middle scrolls; the panel grows with it up to this height, so it stays easy to read. High enough for all of
    /// Test my network, results and an option included (it was 560, or 62% of the screen, which cut the network page
    /// short), and on a short screen, the screen less the top row, the tools, and a margin.
    static var maxMiddle: CGFloat {
        // screenshots of a whole long card (COOLHEAD_SNAPSHOT_TALL, 1600 points, or the height it gives) aren't held to the screen's height
        if let t = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_TALL"] { return Double(t).map { CGFloat($0) } ?? 1600 }
        return min(720, (NSScreen.main?.visibleFrame.height ?? 900) - 220)
    }
    @State private var middleHeight: CGFloat = 0

    /// The panel's width: a little wider than the 412 it was, to give the cards and tools more room.
    static let width: CGFloat = 440

    /// With scroll bars that take room (System Settings ▸ Appearance ▸ Show scroll bars: Always, or with a mouse plugged in),
    /// the panel grows by the scroll bar's width while the middle scrolls, so the scroll bar sits beside what's in the
    /// middle and never narrows it; a scroll bar inside the panel squeezed the content, so opening or closing a card
    /// changed the height of On hold above it. With scroll bars that float over the content, there's nothing to make
    /// room for.
    static var scrollerRoom: CGFloat {
        NSScroller.preferredScrollerStyle == .legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    }
    /// How much wider the panel is now: the scroll bar's room while the middle scrolls (it scrolls once it's taller than
    /// maxMiddle).
    var extra: CGFloat { middleHeight > PanelView.maxMiddle ? PanelView.scrollerRoom : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // fixed at the top: the snowflake, what's happening and how busy the chip and memory are, in one row; the
            // status is its title. There's no separate title bar above it, so the top is just the large icon, what's
            // happening, and the chip and memory figures. The version is in the toolbar along the bottom.
            RunningStrip(watcher: watcher, cards: shownCards, title: status, level: level, extra: extra, cardsInView: !toolOpen)
                // with a tool open, clicking the top goes back to the cards: the top names any problem, so a click on
                // it leads to the cards about it
                .contentShape(Rectangle())
                .onTapGesture { if toolOpen { withAnimation(.easeOut(duration: 0.15)) { Tools.closeAll(watcher) } } }
                .help(toolOpen ? "Back to the cards" : "")
                .accessibilityAddTraits(toolOpen ? .isButton : [])
            Divider()
            // with a tool open and cards waiting, a full-width bar back to them, fixed between the top row and the
            // page so it's always in view. It was a pill under the top row's words, which beside the gauges made the
            // row wider than the panel, so everything shifted left; here it never changes the panel's width.
            // only while the cards need a look (yellow or red); cards that only need watching don't call anyone back
            if let backTo, level != .good {
                BackBar(words: backTo, level: level) { withAnimation(.easeOut(duration: 0.15)) { Tools.closeAll(watcher) } }
            }
            // the lake, pinned under the top row while nothing needs a look (LakeRule); it slides up out of the way when a
            // card needs one, and with nothing under it the middle closes
            if lakeShown {
                LakeView(firstLook: watcher.firstLook, detail: watcher.firstLook ? LakeRule.firstLookDetail(judging: watcher.firstLookJudging) : nil)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                if !emptyMiddle { Divider() }
            }
            // scrolls once it is taller than the limit
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // screenshots can show the welcome beside made-up cards (COOLHEAD_SNAPSHOT_WELCOME)
                    if showsWelcome {
                        WelcomeCard { Whimsy.decide(); welcomed = true; WhatsNew.markSeen() }
                    }
                    else if let notes = whatsNew { WhatsNewCard(notes: notes) { WhatsNew.markSeen(); whatsNew = nil } }
                    // someone updating from before Whimsy chooses it once (Whimsy.asks)
                    if askWhimsy && !showsWelcome { WhimsyCard { Whimsy.decide(); askWhimsy = false } }
                    UpdateBanner()
                    ForEach(watcher.notices, id: \.self) { n in
                        Label(n, systemImage: "hare").font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    // everything Cool Head is holding back, one line each, then a line before the cards
                    if !FrozenItem.all(watcher).isEmpty {
                        FrozenList(watcher: watcher)
                        Divider()
                    }
                    // the tools along the bottom open here, one at a time
                    if network.shown {
                        NetworkView(tester: network, watcher: watcher)
                    } else if tools.settings {
                        SettingsView(watcher: watcher)
                    } else if tools.trusted {
                        TrustedView(watcher: watcher)
                    } else if tools.battery {
                        BatteryView(watcher: watcher, close: { tools.battery = false })
                    } else if tools.hardware {
                        HardwareView(close: { tools.hardware = false })
                    } else if tools.cleaner {
                        CleanerView(close: { tools.cleaner = false })
                    } else if watcher.showReport {
                        ProblemView(watcher: watcher)
                    } else if !watcher.firstLook && shownCards.isEmpty && !watcher.syncPauses.contains(where: { $0.until <= Date() }) {
                        // memory cleared while its card was open here: said in place of "Nothing needs a look."
                        if batteryCardsOff { BatteryCardsOffNote(watcher: watcher) }
                        if let m = memoryCleared { MemoryClearedLine(cleared: m) }
                        // the lake says it; with the lake turned off, these words do
                        else if !lakeShown, !batteryCardsOff { Text("Nothing needs a look.").foregroundStyle(Ink.muted) }
                        tidyCard
                    } else {
                        // with other cards still showing, the line sits above them (not during the first look)
                        if !watcher.firstLook, let m = memoryCleared { MemoryClearedLine(cleared: m) }
                        if batteryCardsOff { BatteryCardsOffNote(watcher: watcher) }
                        // what to do first, then the rest to act on, then what's being monitored (see Triage); in
                        // one place for the first look and after, so the cards keep what a press did as the first
                        // look ends
                        TriageList(plan: plan, watcher: watcher)
                        // the monthly tidy-up, under the cards and never counted with them: nothing on it is urgent
                        tidyCard
                        TermsFooter(cards: shownCards.map(\.card))
                        // what's already known shows at once (tight memory, say), with the first look under it
                        if watcher.firstLook && !lakeShown { FirstLookView(judging: watcher.firstLookJudging) }
                    }
                }
                .padding(16)
                // never wider than the panel, at its left: while the panel widens for a scroll bar that macOS hasn't
                // drawn yet (a few hundredths of a second), the text keeps its lines rather than spreading into the room
                .frame(maxWidth: PanelView.width, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(watcher.panelSession)          // rebuilt after each close, so everything starts collapsed
                .background(GeometryReader { g in Color.clear.preference(key: MiddleHeight.self, value: g.size.height) })
            }
            .frame(height: emptyMiddle ? 0 : min(max(middleHeight, 40), PanelView.maxMiddle))
            // a scroll bar only while the middle scrolls: as Nerdy stuff or a card closes, what's inside is taller than
            // the middle until the animation ends, and macOS showed a scroll bar for that moment, which with scroll bars
            // that take room narrowed the cards and rewrapped their text, then widened them again
            .scrollIndicators(middleHeight > PanelView.maxMiddle ? .automatic : .never)
            .onPreferenceChange(MiddleHeight.self) { middleHeight = $0 }
            // with nothing else open, Managed by Cool Head is: each time the panel opens, and when the last tool closes
            .onChange(of: watcher.panelSession) { PanelFocus.shared.open = PanelFocus.onHold }
            .onChange(of: toolOpen) { if !toolOpen { PanelFocus.shared.openSection() } }
            Divider()
            // fixed at the bottom
            VStack(alignment: .leading, spacing: 10) {
                // the battery's health is on the Battery tool's page now, not a line here
                ToolsBar(watcher: watcher)
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
            .padding(.trailing, extra)           // the tools stay where they were while the panel is wider
            // the same wash of the level's color as the top, so the two bars match as the frame outside the active
            // items in the middle
            .background(Color(nsColor: Badge.color(level)).opacity(looking ? 0 : 0.10))
            .background(BarFrost.bar)
        }
        .frame(width: PanelView.width + extra)
        // macOS's own controls (filled buttons) in Cool Head blue too, not the Mac's accent color (see Ink.accent)
        .tint(Ink.accent)
        // the panel's window takes exactly this size, growing and shrinking with it (see PanelSize)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { PanelSize.report?($0) }
        // the lake slides up out of the way when a card needs a look, and back when none does; with Reduce motion, at once
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: lakeShown)
        // at the window's top left whatever its size: for the turn before the window catches up with a change, and when
        // the content is taller than the screen, where the window stops at the screen's height; centered, the top row
        // went out of view
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
    }

    /// For screenshots: COOLHEAD_SNAPSHOT_ONLY shows only cards whose headline contains that phrase (or any of several, separated by |),
    /// so a screenshot never shows the person's own processes.
    /// The header's level: the same rule, and the same cards, as the snowflake below it and the menu bar icon.
    var level: Watcher.Level { watcher.level(shownCards, thermal: RunningStrip.snapshotThermal) }
    /// The first look with nothing yet needing a look: no green, since nothing has said all is well (see Watcher.firstLook).
    var looking: Bool { watcher.firstLook && level == .good }

    /// The cards laid out: the action at the top, the rest to act on, and what's being monitored (see Triage).
    var plan: Triage.Plan {
        let held = PanelFocus.shared.held(in: watcher.panelSession)
        return Triage.plan(shownCards, cooled: watcher.isCooled, held: held.ids, heldLead: held.lead)
    }

    /// With a tool open and something to act on, the bar back to the cards, saying what's there: the action at the
    /// top ("Do this first: Sleep 14 Chrome tabs"), or a task of yours ("To do: Restart your Mac"), or how many cards
    /// need a look (see Triage.bar). Nothing to act on (only waiting, or work going as expected), no bar, so it never
    /// calls someone back to nothing they can press.
    var backTo: String? {
        guard toolOpen else { return nil }
        return Triage.bar(plan, cooled: watcher.isCooled)
    }

    /// The lake shows while its setting is on, nothing needs a look (the top row is green, or has no color during the first
    /// look), and no tool or page fills the middle.
    var lakeShown: Bool { LakeRule.shows(enabled: whimsy, calm: level == .good, toolOpen: toolOpen) }
    /// With the lake showing and nothing at all under it, the middle closes, so no empty space sits between the lake and the
    /// tools.
    var emptyMiddle: Bool {
        lakeShown && shownCards.isEmpty && tidy == nil && FrozenItem.all(watcher).isEmpty && watcher.notices.isEmpty && memoryCleared == nil
            && !watcher.syncPauses.contains(where: { $0.until <= Date() }) && whatsNew == nil && !batteryCardsOff
            && !showsWelcome && !askWhimsy && !Updater.shared.phase.showsBanner
    }
    /// The monthly tidy-up under the cards (RuleTidy), with what a press on it did this session; nil when there's
    /// nothing to offer or say. Not during the first look, nor in a screenshot limited to some cards, which never shows
    /// this Mac's rules: COOLHEAD_SNAPSHOT_TIDY=1 shows a made-up one (=open with See all rules open, =tidied as after
    /// Tidy was pressed).
    var tidy: (plan: RuleTidy.Plan, notes: [String: TidyNotes.Note], madeUp: Bool)? {
        guard !watcher.firstLook else { return nil }
        let notes = tidyNotes.notes(in: watcher.panelSession)
        if let made = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_TIDY"] {
            var p = Fixture.tidyScene(Date())
            guard made == "tidied" else { return (p, notes, true) }
            let names = p.unused.map(\.name)
            p.unused = []
            return (p, ["unused": .init(text: RuleTidy.tidied(names))], true)
        }
        guard !PanelView.limitedSnapshot else { return nil }
        let p = watcher.tidy
        return p.isEmpty && notes.isEmpty ? nil : (p, notes, false)
    }
    @ViewBuilder var tidyCard: some View {
        if let t = tidy { RuleTidyCard(watcher: watcher, plan: t.plan, notes: t.notes, madeUp: t.madeUp) }
    }
    /// Memory cleared while its card was open (Watcher.MemoryCleared); screenshots can show it with made-up words
    /// (COOLHEAD_SNAPSHOT_MEMORY_CLEARED=none, or used for an option used before it cleared).
    var memoryCleared: Watcher.MemoryCleared? {
        switch Snapshot.env["COOLHEAD_SNAPSHOT_MEMORY_CLEARED"] {
        case "none": Watcher.MemoryCleared(at: Date(), before: nil)
        case "used": Watcher.MemoryCleared(at: Date(), before: "Folded 2 tab groups you have not used today and put 14 tabs in them to sleep.")
        default: watcher.memoryCleared
        }
    }
    /// Battery cards were just turned off in the open panel (Watcher.stopBatteryCards); COOLHEAD_SNAPSHOT_BATTERY_OFF shows
    /// its note in a screenshot.
    var batteryCardsOff: Bool { watcher.batteryCardsHidden != nil || Snapshot.env["COOLHEAD_SNAPSHOT_BATTERY_OFF"] != nil }
    /// The welcome card, the first time, or in screenshots that ask for it (COOLHEAD_SNAPSHOT_WELCOME).
    var showsWelcome: Bool {
        (!welcomed && !PanelView.limitedSnapshot) || Snapshot.env["COOLHEAD_SNAPSHOT_WELCOME"] != nil
    }

    var toolOpen: Bool {
        network.shown || tools.settings || tools.trusted || tools.battery || tools.hardware || tools.cleaner
            || watcher.showReport
    }

    var shownCards: [LiveCard] {
        // COOLHEAD_SNAPSHOT_SCENE=triage: a whole made-up panel (Fixture.triageScene), with copies of one program;
        // triage-task leaves out memory, so a task of yours is all there is to act on, and triage-calm the stuck card too
        if let scene = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SCENE"] {
            let left: Set<String> = scene == "triage-task" ? ["memory-warning"] : scene == "triage-calm" ? ["memory-warning", "pid-90004"] : []
            return Fixture.triageScene(Date()).filter { !left.contains($0.id) }
        }
        // COOLHEAD_SNAPSHOT_SAMPLES shows example cards (as `coolhead wording` names them, separated by |) in place of
        // this Mac's, so a screenshot can show any kind of card and never the person's own processes
        if let names = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SAMPLES"] {
            let wanted = names.split(separator: "|").map(String.init)
            let samples = Wording.samples()
            return wanted.compactMap { w in samples.first { $0.0 == w }.map { s in
                // the night card's Nerdy stuff, made up to match its sample, so a screenshot shows the terminal filled
                // a hardware card carries what its report gives it (red, a safety matter), under the sample's own name,
                // so two samples of one kind never share an ID or a cause
                if s.0.hasPrefix("hardware-"), let made = Fixture.hardwareReports(Date()).first(where: { "hardware-\($0.0)" == s.0 })?
                    .1.cards().first(where: { $0.card.headline == s.1.headline }) {
                    var c = LiveCard.sample(s.0, s.1, details: made.details); c.nerdy = made.nerdy; c.serious = made.serious; c.safety = made.safety; c.causeKey = s.0
                    return c
                }
                // Nerdy stuff as the app writes it, from the samples' made-up readings
                if let n = Wording.nerdySamples()[s.0] { var c = LiveCard.sample(s.0, s.1); c.nerdy = n; return c }
                if let live = Fixture.nerdyLiveSamples(Date()).first(where: { $0.0 == s.0 })?.1 {
                    var c = LiveCard.sample(s.0, s.1, details: live.details); c.nerdy = live.nerdy; c.heatCause = live.heatCause; c.slowsMac = live.slowsMac; c.aboutTheMac = live.aboutTheMac; return c
                }
                return LiveCard.sample(s.0, s.1)
            } }
        }
        guard let only = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ONLY"] else { return watcher.cards + CardSources.all.flatMap { $0.cards(for: watcher) } }
        let phrases = only.split(separator: "|").map(String.init)      // several phrases, separated by |
        return watcher.cards.filter { c in phrases.contains { c.card.headline.contains($0) } }   // see onlyPIDs
    }

    /// The heat word appears only when the Mac is warm or hot; otherwise the line is about what needs watching.
    var status: String {
        // what there is to act on: the cards (see Triage), and syncing to resume
        let n = plan.toActOn + watcher.syncPauses.filter { $0.until <= Date() }.count
        // the chip's heat as macOS judges it; with the chip calm, the battery's or drive's own ("Battery hot"), so a hot
        // battery never sits under "All calm" (with its card set aside, say): heat is a safety matter
        let heatWord = HardwarePage.heatTitle(thermal: RunningStrip.snapshotThermal ?? watcher.mac.thermal, partHeat: watcher.partHeat)
        // not measured enough to say all is calm (see Watcher.firstLook), unless something already needs a look; heat is
        // read at once, so it still says so
        if watcher.firstLook && n == 0 { return heatWord.map { "\($0) · taking a first look" } ?? "Taking a first look" }
        let jobs = shownCards.filter { ($0.card.state == .working || $0.card.state == .starting) && !$0.id.hasPrefix("memory") && !$0.aboutTheMac }.count
        let watch = Triage.count(n)
        let heat = heatWord
        switch (heat, watch) {
        case let (h?, w?): return "\(h) · \(w)"
        case let (nil, w?): return w.prefix(1).uppercased() + w.dropFirst()
        case let (h?, nil): return jobs > 0 ? "\(h) · \(jobs == 1 ? "1 job" : "\(jobs) jobs") running" : h
        default: return jobs > 0 ? "All calm · \(jobs == 1 ? "1 job" : "\(jobs) jobs") running" : "All calm"
        }
    }

}

/// Under the cards while Cool Head takes its first look after launch (see Watcher.firstLook), with the lake turned off:
/// what it's doing and how long; with the lake on, the lake says it. `judging`: programs busy since the first reading,
/// checked for a minute.
struct FirstLookView: View {
    var judging = 0
    var body: some View {
        VStack(spacing: 6) {
            Text(LakeRule.caption(firstLook: true)).font(.body.weight(.medium))
            Text(LakeRule.firstLookDetail(judging: judging))
                .font(.callout).foregroundStyle(Ink.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// The cards laid out so the first thing seen is what to do (Triage.Plan): the action at the top, the one click that
/// helps most now; under it anything else to act on, one row each, verb first, opening to its card; then everything
/// monitored, folded into one line that opens to a line each.
struct TriageList: View {
    let plan: Triage.Plan
    let watcher: Watcher
    /// Monitoring, opened; screenshots open it (COOLHEAD_SNAPSHOT_OPEN=expected). Folded again each time the
    /// panel opens, as the cards are.
    @State private var expectedOpen = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_OPEN"] == "expected"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // keyed by the card, so another card taking the top never inherits this one's note, presses, or dialog
            if let lead = plan.lead { CardView(live: lead, watcher: watcher, style: .lead).id(lead.id) }
            if !plan.rows.isEmpty { rows }
            if !plan.expected.isEmpty { expected }
        }
        // what's at the top and in the rows keeps its place until the panel closes (see PanelFocus.held)
        .onAppear { hold() }
        .onChange(of: placed) { hold() }
        .onChange(of: present) { hold() }
    }

    /// The cards at the top and in the rows, the top one first; and every card shown.
    var placed: [String] { [plan.lead?.id].compactMap { $0 } + plan.rows.map(\.id) }
    var present: Set<String> { Set(placed + plan.expected.flatMap { $0.map(\.id) }) }
    func hold() { PanelFocus.shared.hold(lead: plan.lead?.id, rows: plan.rows.map(\.id), present: present, in: watcher.panelSession) }

    /// Anything else to act on. "No rush" beside the heading only while none of it is red, which can't wait; with one
    /// red, the heading says how many are serious instead, in words as well as by the rows' red marks.
    var rows: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        let redCount = plan.rows.filter { $0.serious || $0.safety }.count
        let red = redCount > 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "list.bullet").accessibilityHidden(true)
                Text(plan.lead == nil ? "TO DO" : "ALSO WORTH DOING").fontWeight(.bold).tracking(0.5)
                if red { Text(redCount == 1 ? "1 is serious" : "\(redCount) are serious").foregroundStyle(Ink.alertText) }
                else if plan.lead != nil { Text("no rush").foregroundStyle(Ink.muted) }
            }
            .font(.caption).foregroundStyle(Ink.text)
            .padding(.horizontal, 10).padding(.top, 9)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            ForEach(Array(plan.rows.enumerated()), id: \.element.id) { i, c in
                if i > 0 { Divider().padding(.horizontal, 10) }
                CardView(live: c, watcher: watcher, style: .row)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: shape)
        .overlay(shape.strokeBorder(Ink.edge, lineWidth: 1))
    }

    /// Everything monitored: one line, counting programs (copies of one program are one), that opens to a
    /// line each.
    var expected: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { expectedOpen.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "eye").accessibilityHidden(true)
                    Text(Triage.monitoringLine(plan.expected.count))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).rotationEffect(.degrees(expectedOpen ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .font(.callout).foregroundStyle(Ink.muted)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expectedOpen ? "Open" : "Closed")
            if expectedOpen {
                VStack(alignment: .leading, spacing: 10) {
                    Text(Triage.monitoringNote)
                        .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    // each program's first card stands for its copies, keyed by that card: if it ends, the next copy's
                    // line starts afresh (closed), rather than inherit another process's presses
                    ForEach(plan.expected.compactMap { g in g.first.map { (first: $0, group: g) } }, id: \.first.id) { g in
                        CardView(live: g.first, watcher: watcher, style: .quiet, copies: Triage.copies(g.group))
                    }
                }
                .padding([.horizontal, .bottom], 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: shape)
        .overlay(shape.strokeBorder(Ink.edge, lineWidth: 1))
    }
}

/// Over each group of options: what pressing one means, in words, once for the group.
struct GroupHeading: View {
    let doer: Fix.Doer
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: doer == .coolHead ? "bolt.fill" : "hand.point.up.left.fill")
            Text(doer == .coolHead ? "ONE CLICK" : "DO IT YOURSELF").fontWeight(.bold).tracking(0.5)
            Text(doer == .coolHead ? "Cool Head does it for you" : "Cool Head takes you there and shows how").foregroundStyle(Ink.muted)
        }
        .font(.caption)
        .foregroundStyle(Ink.text)
    }
}

/// One thing open at a time in the middle: a card, or Managed by Cool Head. Opening one closes the other, so the panel
/// rarely needs to scroll.
final class PanelFocus: ObservableObject {
    static let shared = PanelFocus()
    /// The open card's id, or `onHold`; nil when everything is closed. Managed by Cool Head starts open, and opens
    /// again whenever nothing else is: each time the panel opens, and when the last tool or Settings closes, since that
    /// saves a click and shows more with nothing else using the room. Folding a card doesn't open it, so the cards
    /// don't move from under the pointer just after a click. Screenshots that open the first card
    /// (COOLHEAD_SNAPSHOT_OPEN) start with it folded, unless COOLHEAD_SNAPSHOT_ONHOLD_OPEN is set.
    @Published var open: String? = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ONHOLD_OPEN"] != nil
        || !PanelFocus.snapshotCard ? PanelFocus.onHold : nil
    static let onHold = "on-hold"
    /// Counts the panel's openings, so the frost is drawn fresh each time it opens.
    @Published var opened = 0
    /// Whether the panel is on screen: the lake, the drawings, the test ring, and the dials' readings run only while it is,
    /// as the panel's content stays in its window for a while after it closes, where an animation would keep drawing.
    @Published var visible = false
    /// Screenshots open the first card (COOLHEAD_SNAPSHOT_OPEN), unless Managed by Cool Head is shown open.
    static let snapshotCard = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_OPEN"] != nil
    /// Screenshots open the option groups too (COOLHEAD_SNAPSHOT_GROUPS=one-click or you).
    static let snapshotGroup = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_GROUPS"]
    /// The cards shown at the top or as rows while the panel is open (one `Watcher.panelSession`), and the one at the
    /// top: they keep their places until it closes (see Triage.plan's `held`). Recorded by TriageList as it shows them;
    /// read when the panel lays out its cards; belonging to one session, so a new session starts with none, whichever
    /// runs first as the panel opens. Not published: recording the places shown changes nothing on screen.
    private var heldIn = -1
    private var heldIDs: Set<String> = []
    private var heldTop: String? = nil
    func held(in session: Int) -> (ids: Set<String>, lead: String?) { heldIn == session ? (heldIDs, heldTop) : ([], nil) }
    /// Records what's at the top and in the rows now. A held top card that's still shown is at the top already (the
    /// layout puts it there), so the top differs from it only once it's gone: then the top is whatever is there now. A
    /// card that has left the panel (`present`: every card shown) is let go, so if it comes back (set aside for a while,
    /// say), the rules place it afresh.
    func hold(lead: String?, rows: [String], present: Set<String>, in session: Int) {
        if heldIn != session { heldIn = session; heldIDs = []; heldTop = nil }
        heldIDs = heldIDs.intersection(present).union([lead].compactMap { $0 } + rows)
        heldTop = lead
    }
    /// Which card a screenshot opens: the first shown, or, with COOLHEAD_SNAPSHOT_OPEN=row or expected, the first row
    /// under the action at the top, or the first line in Monitoring (which the screenshot opens too).
    static func snapshotOpens(_ s: CardView.Style) -> Bool {
        switch ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_OPEN"] {
        case "row": return s == .row
        case "expected": return s == .quiet
        default: return true
        }
    }
    func toggle(_ id: String) { withAnimation(.easeOut(duration: 0.15)) { open = open == id ? nil : id } }
    /// A tool opening folds Managed by Cool Head, and opening the section closes the tool, as one tool closes another,
    /// so the section and a tool are never open at once.
    func foldSection() { if open == PanelFocus.onHold { open = nil } }
    /// Opens Managed by Cool Head if nothing else is open: a card left open while a tool was shown stays open.
    func openSection() { if open == nil { withAnimation(.easeOut(duration: 0.15)) { open = PanelFocus.onHold } } }
}

/// What's typed in Report a problem, and what's picked, kept while the form closes, the panel closes, or another tool
/// opens, until the report is sent or Cancel is pressed, so a stray click or close doesn't lose what was written. In
/// memory only, like the activity it's sent with; quitting
/// Cool Head drops it.
final class ReportDraft: ObservableObject {
    static let shared = ReportDraft()
    @Published var kind = ProblemReport.kinds[0]
    @Published var words = ""
    /// A few words for the issue's title (see ProblemReport.title).
    @Published var summary = ""
    /// What went wrong with a managed item the report is about (see ProblemReport.heldProblems).
    @Published var heldProblem = ProblemReport.heldProblems[0]
    @Published var about: String?
    func clear() { kind = ProblemReport.kinds[0]; words = ""; summary = ""; heldProblem = ProblemReport.heldProblems[0]; about = nil }
}

/// A group of options in one box: its heading is the box's top line, quieter than the options, and a click anywhere on
/// that line, edge to edge and down to the options, opens or folds the group. Folded, the box is that one line with how
/// many options it holds; open, the options sit inside it under the heading, which then says only what the group is,
/// since nothing is hidden any more. One box open or folded, so the two read as the same thing; the options inside, not
/// a second box beside them. The recommended option sits first in its own group's box and is always shown, folded or
/// not, so it reads as one of that group (one click, or yours to do) and the rest fold under it.
struct GroupBar<Lead: View, Content: View>: View {
    let doer: Fix.Doer
    /// How many options fold: the group's options less the recommended one.
    let count: Int
    /// The group holds the recommended option, shown at its top whether or not the group is open, so the folded count
    /// is how many more.
    let more: Bool
    let open: Bool
    let toggle: () -> Void
    @ViewBuilder let lead: () -> Lead
    @ViewBuilder let content: () -> Content
    var name: String { doer == .coolHead ? "ONE CLICK" : "DO IT YOURSELF" }
    var howMany: String { "\(count)\(more ? " more" : "") option\(count == 1 ? "" : "s")" }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 5) {
                    Image(systemName: doer == .coolHead ? "bolt.fill" : "hand.point.up.left.fill")
                    Text(name).fontWeight(.bold).tracking(0.5)
                    if !open && count > 0 { Text(howMany).foregroundStyle(Ink.muted) }
                    Spacer(minLength: 0)
                    // lighter than an option's arrow: this one opens the group, an option's acts; none where nothing folds
                    if count > 0 {
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Color.primary.opacity(0.55))
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                }
                .font(.caption)
                .foregroundStyle(Ink.text)
                // the box's own margin is part of the button, so a click near its edge opens the group rather than
                // falling through to the card, which would fold it
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(count == 0)
            .accessibilityLabel(open || count == 0 ? (doer == .coolHead ? "One click" : "Do it yourself")
                                     : "\(doer == .coolHead ? "One click" : "Do it yourself"): \(howMany)")
            .accessibilityValue(count == 0 ? "" : open ? "shown" : "hidden")
            if more || open {
                VStack(alignment: .leading, spacing: 6) {
                    lead()
                    if open { content() }
                }
                .padding([.horizontal, .bottom], 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: shape)
        .overlay(shape.strokeBorder(Ink.edge, lineWidth: 1))
    }
}

struct CardView: View {
    let live: LiveCard
    let watcher: Watcher
    /// How it's drawn: as the action at the top, as a row, or as a line in Monitoring (see `Style`).
    let style: Style
    /// In Monitoring, for a card standing for several copies of one program (Triage.copies).
    var copies: String? = nil
    /// A row opened past its face to the whole card (Show more info and options); folded again when the row closes.
    @State private var more = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var focus = PanelFocus.shared
    var open: Bool { focus.open == live.id }
    /// The option group that's open, one at a time; the recommendation is always shown.
    @State private var shownGroup: Fix.Doer? = PanelFocus.snapshotGroup.map { $0 == "you" ? .you : .coolHead }
    @State private var facts = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_FACTS"] != nil  // screenshots show it open
    @AppStorage(Verbose.key) private var verboseSetting = false
    var verbose: Bool { Verbose.on(verboseSetting) }
    @State private var confirmStop: Fix?
    @State private var note: String?          // what happened after a button, when it didn't simply work
    @State private var noteFor: String?       // the option it's about, so it shows right under that button
    @State private var copiedFacts = false
    @State private var noteFailed = false      // the note reports a failure (orange, with a way to report it)
    /// The note says a press worked and did nothing (ChromeLinkServer.didNothing): information in the text color, not a
    /// success in green. Cleared with the note at the next press.
    @State private var noteInfo = false
    /// The note is a reading still to be made again ("measuring again in 45 seconds…"): only its first line is kept for
    /// the panel's line after memory clears.
    @State private var noteInterim = false
    // Once an option has done something, its note says what was done, and after `doneWait` the option goes, since it
    // can't be done again, and the next option is recommended (see `Card.after`). `acted` is set by the press that
    // worked and cleared when its option goes, and while it's set the options can't be pressed, so one press is
    // finished before the next; `done` holds the options gone. Both live as long as this card's view, so they're
    // worked out afresh the next time the panel opens; an id in `done` that the card no longer offers is ignored.
    @State private var acted = false
    @State private var done: Set<String> = []
    /// The option last pressed, by what it acts on (`Fix.doneKey`), so the one that goes is the one pressed.
    @State private var pressedKey: String?
    /// A press whose answer comes later (Cool Head for Chrome, a restart): its option doesn't go until the answer has
    /// come and says it worked. Set when such a press starts, cleared when its answer comes.
    @State private var pending = false
    /// How long a note shows under its option before the option goes: long enough to read one line. Screenshots can
    /// set it (COOLHEAD_SNAPSHOT_DONE_WAIT, in seconds), to show the note before the option goes.
    static let doneWait = Double(ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_DONE_WAIT"] ?? "") ?? 4
    /// For screenshots, which draw the card afresh and so never see the wait end (COOLHEAD_SNAPSHOT_GONE): the pressed
    /// option already gone, the next one recommended.
    static let snapshotGone = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_GONE"] != nil
    func presetGone() {
        if CardView.snapshotGone, acted, let f = live.card.fixes.first(where: { $0.id == noteFor }) { done.insert(f.doneKey); acted = false }
    }
    /// The option pressed goes once its answer says it worked: after `doneWait`, or, while the answer hasn't come, a
    /// second after it does. A failure, or another press since, leaves it where it is.
    func settle(_ key: String, after wait: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            if pending { settle(key, after: 1); return }
            guard acted, !noteFailed, pressedKey == key else { return }
            withAnimation(.easeOut(duration: 0.25)) { done.insert(key); acted = false }
        }
    }
    /// The card as shown: without the options done, the next one recommended.
    var shown: Card { live.card.after(done) }
    @State private var sharing = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SHARE"] != nil  // screenshots

    /// The options in two groups: what Cool Head does in one click, then what you do, with Cool Head taking you there
    /// or showing the steps; one click comes first, since it's the least effort, unless the recommendation is a task
    /// (no option in one click helps), whose group then comes first so the recommendation is the first option. Each
    /// group keeps the card's order: the recommendation, then what does most about the problem.
    var groups: [(Fix.Doer, [Fix])] {
        let first = shown.recommended?.doer ?? .coolHead
        return [first, first == .coolHead ? .you : .coolHead].compactMap { d in
            let fs = shown.fixes.filter { $0.doer == d }
            return fs.isEmpty ? nil : (d, fs)
        }
    }

    var body: some View {
        content.onAppear { presetEveryTime(); presetSleep() }
            .onChange(of: note) { recordMemoryNote() }
            .onChange(of: noteInterim) { recordMemoryNote() }
    }

    /// The memory card's note, kept by the watcher, so the panel can say what was done once memory clears and the card
    /// has gone (Watcher.memoryNote). A reading still to be made again keeps only its first line.
    func recordMemoryNote() {
        guard live.causeKey == "memory", let n = note else { return }
        watcher.memoryNote = noteInterim ? n.components(separatedBy: "\n").first : n
    }

    /// For screenshots (COOLHEAD_SNAPSHOT_SLEEP=measuring, after, small, flat, up, quit, or none): the card just after "Sleep
    /// tabs you aren't looking at", with made-up figures, never this Mac's; none: it slept no tabs, with 42 asleep and 3
    /// kept awake for sound.
    func presetSleep() {
        let before: UInt64 = 5_480_000_000
        let afters: [String: UInt64?] = ["after": 3_330_000_000, "small": before - 55_000_000, "flat": before - 20_000_000,
                                         "up": before + 210_000_000, "quit": nil]
        guard let shot = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SLEEP"], shot == "measuring" || afters[shot] != nil,
              live.card.fixes.contains(where: { $0.id == "sleep" }) else {
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SLEEP"] == "none", live.card.fixes.contains(where: { $0.id == "sleep" }) {
                let report = ChromeLink.Report(asleep: 42, held: ["sound": 2, "pinned": 1], session: .init(active: false, tabs: 0), duplicates: 0,
                                               extensionsResting: 0, level: .balanced, toSleep: 0)
                note = ChromeLinkServer.nothingSlept(ChromeLinkServer.Summary(connected: true, report: report, toSleep: 0, reports: [report]))
                noteFor = "sleep"; noteFailed = false; noteInfo = true; acted = true; presetGone()
            }
            return
        }
        note = ChromeParts.gaveBack(count: 12, done: "", before: before, after: afters[shot] ?? nil, measuring: shot == "measuring")
        noteFor = "sleep"; noteFailed = false; acted = true; presetGone()
    }

    /// For screenshots (COOLHEAD_SNAPSHOT_EVERY_OFFER): a card with Run it cooler as it looks just after it worked.
    func presetEveryTime() {
        guard EveryTimeOffer.snapshot, live.card.fixes.contains(where: { $0.kind == .cooler }) else { return }
        note = "Slowing \(EveryTimeOffer.name(live)) to keep your Mac cool. It's still working, just more slowly. Speed it up any time from the top of this panel."
        noteFor = "cooler"; noteFailed = false; acted = true; presetGone()
    }

    /// How the card is drawn (see Triage): as the one action at the top of the panel, as a row under it, or as a line in
    /// Monitoring. Every form opens to the same card, and its options run through `act`, so a press works the
    /// same wherever it's made.
    enum Style { case lead, row, quiet }

    var content: some View {
        Group {
            switch style {
            case .lead: leadForm
            case .row: rowForm
            case .quiet: quietForm
            }
        }
        // a press settles (its option goes once it worked) in every form, open or folded, since the action at the top
        // and a row's face press options without the card open
        .onChange(of: acted, initial: true) { _, now in
            // screenshots set a note without a press, so the option pressed is found by its id
            guard now, let key = pressedKey ?? live.card.fixes.first(where: { $0.id == noteFor })?.doneKey else { return }
            settle(key, after: CardView.doneWait)
        }
        .onChange(of: open) { if !open { more = false } }
        .confirmationDialog(stopTitle, isPresented: Binding(get: { confirmStop != nil }, set: { if !$0 { confirmStop = nil } })) {
            Button(confirmStop?.title ?? "Stop it", role: .destructive) {
                if case .stopAndTrash(let paths, let plist) = confirmStop?.kind {
                    show(watcher.stopAndTrash(live, paths: paths, launchItem: plist))
                } else if case .deleteBuildData(let folder) = confirmStop?.kind {
                    show(watcher.deleteBuildData(folder))
                } else {
                    show(confirmStop?.kind == .forceQuit ? watcher.forceQuit(live) : watcher.stop(live))
                }
                confirmStop = nil
            }
            Button("Cancel", role: .cancel) { confirmStop = nil }
        } message: {
            Text(ui: confirmStop?.consequence ?? "")
        }
    }

    /// Check back later, and trust, behind the clock beside the headline.
    @ViewBuilder var clockMenu: some View {
        if Watcher.canWait(live) {
            Menu {
                Text("Check back in…")
                ForEach([(10, "10 minutes"), (30, "30 minutes"), (60, "1 hour")], id: \.0) { m, label in
                    Button(label) { watcher.snooze(live, until: Date().addingTimeInterval(Double(m) * 60)) }
                }
                // the memory card offers no trust, which can't calm it (see Watcher.applyMemoryTrust), but undoes it
                if live.trustKey != nil, live.causeKey != "memory" || Trust.contains(live.trustKey) {
                    Divider()
                    if Trust.contains(live.trustKey) {
                        Button("Stop trusting \(live.trustName)") { watcher.setTrusted(live, false) }
                    } else {
                        Button("Always trust \(live.trustName)") { watcher.setTrusted(live, true) }
                    }
                }
            } label: { Image(systemName: "clock").foregroundStyle(Ink.muted) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Check back later")
            .accessibilityLabel("Check back later")
        }
    }

    var headlineRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbose ? live.card.verboseHeadline : live.card.headline)
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            clockMenu
        }
    }

    /// The promise while it's trusted, or why it's flagged anyway.
    @ViewBuilder var trustLine: some View {
        if let t = live.trustNote {
            Label(t, systemImage: live.trusted ? "checkmark.shield" : "exclamationmark.shield")
                .font(.caption)
                .foregroundStyle(live.trusted ? Ink.muted : Ink.warnText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The card opened: its explanation, its options in their groups, Nerdy stuff, and Show less, which does `close`.
    @ViewBuilder func details(close: @escaping () -> Void) -> some View {
        let explanation = verbose ? live.card.verboseExplanation : live.card.explanation
        // verbose mode: the key readings from Nerdy stuff in place of the explanation, where the card has them
        if verbose, let key = live.nerdy?.key(), !key.isEmpty {
            KeyReadings(rows: key)
        } else if !explanation.isEmpty {
            Text(explanation)
                .font(.callout).foregroundStyle(Ink.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        // a script or command-line tool: what it is in plain words, before the options (see Provenance)
        if let story = live.card.provenance { ProgramStory(paragraphs: story.paragraphs) }
        VStack(alignment: .leading, spacing: 8) {
            let card = shown
            // the note of an option that has gone (done, or the card changed) stays above the rest, so what
            // was done, and any steps it gave, can still be read
            if note != nil, !card.fixes.contains(where: { $0.id == noteFor }) { noteView }
            let rec = card.recommended
            ForEach(groups, id: \.0) { doer, fixes in
                let lead = fixes.first { $0.id == rec?.id }
                let rest = fixes.filter { $0.id != rec?.id }
                GroupBar(doer: doer, count: rest.count, more: lead != nil, open: shownGroup == doer, toggle: {
                    withAnimation(.easeOut(duration: 0.15)) { shownGroup = shownGroup == doer ? nil : doer }
                }, lead: { if let lead { row(lead) } }, content: { ForEach(rest) { row($0) } })
            }
        }
        // a card that shows only for the battery can be turned off for good. Not with a unit of another build, whose own
        // option answers the card
        if live.card.batteryAlone, Units.count == 0 {
            Divider()
            Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { watcher.stopBatteryCards() } } label: {
                Label("Stop showing battery cards", systemImage: "bell.slash")
            }
            .buttonStyle(.link).font(.callout)
        }
        if sharing, let r = live.report { ShareView(title: r.title, report: r.body) { sharing = false } }
        // the whole line opens it, not just the arrow
        HStack(spacing: 6) {
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .rotationEffect(.degrees(facts ? 90 : 0))
            Text("Nerdy stuff (detailed info)").font(.caption)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Ink.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        // a taller place to click than the caption itself, into the space above and below it, which is the
        // card's and closes it: a click just off the line closed the card. The card's spacing is unchanged.
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { facts.toggle() } }
        .padding(.vertical, -8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(facts ? "Hide the nerdy stuff" : "Show the nerdy stuff")
        // open, the details are a little terminal that copies them on a click (which doesn't close the card);
        // folded, nothing to copy
        if facts {
            TerminalPane(lines: live.details, copied: copiedFacts) {
                NSPasteboard.general.clearContents()
                // the Mac itself first, for a forum post or an issue: what a helper asks first
                NSPasteboard.general.setString((NerdyStuff.yourMac(watcher.mac) + [""] + live.details).joined(separator: "\n"), forType: .string)
                copiedFacts = true
            }
        }
        // in blue like the label that opened it, apart from Nerdy stuff by a line and space, so the two
        // aren't mistaken for each other; close together and styled alike, they were hard to click apart
        Divider().padding(.top, 4)
        Disclosure(place: .cardCloses, open: true, about: live.card.headline) { close() }
    }

    /// The one action at the top (Triage.Plan.lead): what it's about, then its recommendation on its face, with what it
    /// does under it; Show more info and options opens the whole card in its place. Once the option is done the next recommendation
    /// takes its place, as inside the card (see `Card.after`).
    var leadForm: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        let card = shown
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill").accessibilityHidden(true)
                Text("DO THIS FIRST").fontWeight(.bold).tracking(0.5)
                // once nothing is left to recommend (its option done), no claim about one
                if let r = card.recommended {
                    Text(r.doer == .you ? "the step that helps most now" : "the one click that helps most now").foregroundStyle(Ink.muted)
                }
            }
            .font(.caption).foregroundStyle(Ink.text)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            headlineRow
            trustLine
            if open {
                details(close: toggle)
            } else {
                if note != nil, noteFor != card.recommended?.id { noteView }   // a press not on the button below: its note here
                if let rec = card.recommended { row(rec, compact: true) }
                if canOpen { Disclosure(place: .cardOpens, open: false, about: live.card.headline) { toggle() } }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(shape)
        .onTapGesture { toggle() }
        .onAppear { snapshotOpen() }
        .hoverHighlight(canOpen)
        .background(Ink.tint.opacity(0.35), in: shape)
        .overlay(shape.strokeBorder(Ink.accent, lineWidth: 1.5))
    }

    /// The option a row names: the recommendation; none for a card that recommends nothing, nor for Run it cooler once
    /// it already runs cooler, where that option reads Back to full speed (see FixRow).
    var rowTask: Fix? {
        guard let r = shown.recommended, !(r.kind == .cooler && watcher.isCooled(live)) else { return nil }
        return r
    }

    /// A row under the action at the top (Triage.Plan.rows): what to do, verb first, with what it's about under it.
    /// Opened, the card's face: what it's about as the row's line, its recommendation under it, and Show more info and options for
    /// the whole card.
    var rowForm: some View {
        let task = rowTask
        let headline = verbose ? live.card.verboseHeadline : live.card.headline
        // red (as bad as its cause gets) or a safety matter: marked in red, and said first to VoiceOver
        let red = live.serious || live.safety
        let line = open ? headline : task?.title ?? headline
        // what VoiceOver says of the folded row: named pieces, so the compiler can type-check this view
        let flagged: String = live.card.provenance?.flagLine.map { " \($0)" } ?? ""
        let grown: String = open ? "" : live.card.grew.map { " \($0.closed)" } ?? ""
        let said: String = task != nil && !open ? "\(line). \(headline)" + flagged : line
        let closedGrowth: String? = open ? nil : live.card.grew?.closed
        let spoken: String = (red ? "Serious. " : "") + said + grown
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button { toggle() } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: red ? "exclamationmark.triangle.fill" : task?.symbol(cooled: watcher.isCooled(live)) ?? "exclamationmark.circle")
                            .foregroundStyle(red ? Ink.alertText : Ink.muted).frame(width: 16)
                            .accessibilityHidden(true)
                        // folded, what to do with what it's about under it; open, what it's about, with what to do
                        // on the option under it, so the action isn't said twice
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                            if task != nil, !open {
                                Text(headline).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                            }
                            // a program that looks suspicious: why Stop it is the recommendation, on the folded card too
                            if !open, let flag = live.card.provenance?.flagLine {
                                Text(flag).font(.caption).foregroundStyle(Ink.alertText).fixedSize(horizontal: false, vertical: true)
                            }
                            // a program whose memory kept growing for hours, on the folded card too (see MemoryGrowth)
                            if let grew = closedGrowth {
                                Text(grew).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // what to do, then what it's about, as two sentences; who does it in the hint
                .accessibilityLabel(spoken)
                .accessibilityHint(task.map { $0.doer == .coolHead ? "Cool Head does it in one click." : "You do it, and Cool Head shows how." } ?? "")
                .accessibilityValue(open ? "Open" : "Closed")
                if open { clockMenu }
                if canOpen {
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Ink.muted)
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .onTapGesture { toggle() }
                        .accessibilityHidden(true)
                }
            }
            // folded, what the last press did still shows, so a note is never out of sight
            if !open, note != nil { noteView.padding(.leading, 24) }
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    trustLine
                    if more {
                        details(close: { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { more = false } })
                    } else {
                        if note != nil, noteFor != task?.id { noteView }   // a press not on the button below: its note here
                        if let task { row(task, compact: true) }
                        Disclosure(place: .groupedCardOpens, open: false, about: headline) { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { more = true } }
                    }
                }
                .padding(.leading, 24)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { snapshotOpen() }
    }

    /// A line in Monitoring (Triage.Plan.expected): what it's about, opening to the whole card. `copies` says
    /// when it stands for several copies of one program.
    var quietForm: some View {
        let words = VStack(alignment: .leading, spacing: 2) {
            Text(verbose ? live.card.verboseHeadline : live.card.headline).font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if let copies { Text(copies).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // nothing to open (no options, no explanation): words, not a button that does nothing
                if canOpen {
                    Button { toggle() } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) { words; Spacer(minLength: 0) }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(open ? "Open" : "Closed")
                } else {
                    words.accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                }
                if open { clockMenu }
                if canOpen {
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Ink.accentText)
                        .onTapGesture { toggle() }
                        .accessibilityHidden(true)
                }
            }
            if open {
                trustLine
                details(close: toggle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { snapshotOpen() }
    }

    /// Screenshots open a card (COOLHEAD_SNAPSHOT_OPEN): the first shown, or the form it names (see PanelFocus).
    func snapshotOpen() { if PanelFocus.snapshotCard, focus.open == nil, canOpen, PanelFocus.snapshotOpens(style) { focus.open = live.id } }

    var canOpen: Bool { !live.card.fixes.isEmpty || !live.card.explanation.isEmpty }
    func toggle() { if canOpen { focus.toggle(live.id) } }

    /// One option, with what happened under it once pressed; `compact` on a card's face (see FixRow.compact).
    @ViewBuilder func row(_ f: Fix, compact: Bool = false) -> some View {
        let card = shown
        FixRow(fix: f, cooled: watcher.isCooled(live), betterThanRecommended: card.betterThanRecommended.contains { $0.id == f.id },
               why: f.recommended ? card.why : nil, compact: compact,
               run: { act($0) }, runUntil: { act($0, until: $1) }, runLimit: { act($0, level: $1) })
            .disabled(acted)    // one press finished, its option gone, before the next
        if noteFor == f.id { noteView }
    }

    /// What a button did, in green (or orange when it didn't work), right under the button pressed.
    @ViewBuilder var noteView: some View {
        if let n = note {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: noteFailed ? "exclamationmark.circle" : noteInfo ? "info.circle" : "checkmark.circle")
                Text(ui: n).fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(noteFailed ? Ink.warnText : noteInfo ? Ink.text : Ink.goodText)
            // after Run it cooler worked: the offer to do it every time, for something that can have a rule
            // after Run it cooler, or after a limit: Every time, which then carries the limit's level too
            if !noteFailed, noteFor == "cooler" || noteFor == "cpucap", (watcher.isCooled(live) && live.trustKey != nil) || EveryTimeOffer.snapshot {
                EveryTimeOffer(live: live, watcher: watcher)
            }
            if noteFailed {
                Button("Report a problem") { watcher.showReport = true }.buttonStyle(.link).font(.callout)
            }
        }
    }

    /// Names the process, so the person knows exactly what they are stopping.
    var stopTitle: String {
        // a browser tab or extension: say exactly that, not "Stop Google Chrome?"
        if let t = confirmStop?.title, t != "Stop it" { return t + "?" }
        let s = live.displaySubject
        guard !s.isEmpty else { return "Stop this process?" }
        return "Stop " + (s.hasPrefix("Your ") ? "your " + s.dropFirst(5) : s) + "?"
    }

    func show(_ o: Watcher.Outcome) {
        switch o {
        case .done(let what): note = what; noteFailed = false; acted = true
        case .gone: note = "It already finished, so nothing was done."; noteFailed = false; acted = true
        case .failed(let why): note = "That did not work: \(why)."; noteFailed = true
        }
    }

    func act(_ fix: Fix, until: Date? = nil, level: CPUCap.Level? = nil) {
        // a new press: the last one's note goes, so it never shows under an option that says nothing of its own
        note = nil; noteFailed = false; noteInfo = false; noteInterim = false
        noteFor = fix.id; pressedKey = fix.doneKey
        // on the memory card, a press is kept by its title until its note says more, so an option that sets no note (its
        // steps open under it) is still said once memory clears (Watcher.memoryNote)
        if live.causeKey == "memory" { watcher.memoryNote = "You chose \(fix.title)." }
        let id = fix.id
        // never quit or restart security software or Cool Head itself (Protected): cards leave such options out, so
        // this only guards against one that doesn't
        if let r = Protected.refusesQuit(fix.kind) {
            // the option's title would name the app, which the log keeps out (see Protected.Reason.why)
            watcher.log("Quit pressed for \(live.reportSubject): not done, \(r.why)", about: live.cause)
            show(.failed(r.why)); return
        }
        switch fix.kind {
        case .unit(let o):
            // carried out by the unit that added it (see EditionUnit); one that offers times waits for one to be chosen
            if !o.choices.isEmpty && until == nil { return }
            show(watcher.performUnit(o, on: live, until: until))
        case .pauseSync(let bundle, let name):
            // Cool Head can't pause a sync app itself: it opens it, and reminds you to resume (saved, so it survives a restart)
            guard let until else { return }
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: bundle), configuration: NSWorkspace.OpenConfiguration())
            watcher.addSyncPause(name: name, bundle: bundle, until: until)
            note = "Opened \(name). Pause it from its menu bar icon. We'll remind you to resume at \(Fmt.time(until))."; noteFailed = false; acted = true
        case .wait(let until):
            watcher.snooze(live, until: until)
        // Stop and Force Quit warn about unsaved work on the option itself before this runs (see FixRow)
        case .stop:
            show(watcher.stop(live))
        case .forceQuit:
            show(watcher.forceQuit(live))
        case .stopAndTrash, .deleteBuildData:
            confirmStop = fix
        case .chromeCompanion(let action):
            if action == "setup" {
                // the one file Chrome needs to start Cool Head's helper for the extension, then its store page in Chrome
                let ok = ChromeCompanion.installHostFile()
                ChromeCompanion.openStorePage()
                note = ok ? "Set up. If \(ChromeCompanion.name) is not in Chrome yet, press Add to Chrome on the page that opened; it links to Cool Head by itself."
                          : "That did not work: Cool Head could not write Chrome's file for its helper."
                noteFailed = !ok; acted = ok
                watcher.log("Set up Cool Head for Chrome pressed: " + (ok ? "done" : "failed"))
            } else if let a = ChromeLink.Action(rawValue: action) {
                // asked of the extension, which says what it did (see ChromeLinkServer)
                note = "Asked \(ChromeCompanion.name)."; noteFailed = false; acted = true; pending = true
                watcher.log("Asked \(ChromeCompanion.name): \(fix.title)", about: live.cause)
                // sleeping tabs: Chrome's memory read before, and again once Chrome has closed the slept tabs' processes,
                // so the card says what it gave back, measured, never a promise beforehand
                let before = a == .sleepHidden ? ChromeParts.footprintNow() : nil
                Task {
                    // opening the extensions list asks one profile, so it opens once, not in every profile's window
                    let r = await withCheckedContinuation { c in ChromeLinkServer.shared.request(a, one: a == .openExtensionsList) { c.resume(returning: $0) } }
                    pending = false
                    watcher.log("\(ChromeCompanion.name) answered \(fix.title): " + ChromeLinkServer.note(a, r), about: live.cause)
                    // a later press has its own note: this answer is only written while its option is the one pressed
                    guard noteFor == id else { return }
                    // its own sentence, or Cool Head's when it gave none (ChromeLinkServer.note)
                    note = ChromeLinkServer.note(a, r)
                    noteFailed = r?.ok != true; acted = r?.ok == true
                    // worked and did nothing: said as information; for Sleep, in Cool Head's words from the extension's counts
                    noteInfo = ChromeLinkServer.didNothing(a, r)
                    if a == .sleepHidden, noteInfo { note = ChromeLinkServer.nothingSlept(ChromeLinkServer.shared.summary) }
                    guard a == .sleepHidden, let r, r.ok, let n = r.count, n > 0 else { return }
                    noteInterim = true
                    note = ChromeParts.gaveBack(count: n, done: r.done, before: before, after: nil, measuring: true)
                    try? await Task.sleep(for: .seconds(ChromeParts.measureAfter))
                    guard noteFor == id else { return }
                    note = ChromeParts.gaveBack(count: n, done: r.done, before: before, after: ChromeParts.footprintNow(), measuring: false)
                    noteInterim = false
                }
            }
        case .unloadModels(let names):
            show(watcher.unloadModels(names))
        case .resume:
            show(watcher.resumeStopped(live))
        case .lookUp(let name):
            watcher.log("Search the web pressed for \(live.reportSubject)", about: live.cause)
            // only the process name is searched for: no paths, nothing about this Mac
            var u = URLComponents(string: "https://duckduckgo.com/")!
            // a stuck process is searched for as stuck, not as busy
            u.queryItems = [URLQueryItem(name: "q", value: "macOS \(name) " + (live.id.hasPrefix("hang-") ? "stuck not responding" : "high CPU"))]
            if let url = u.url { NSWorkspace.shared.open(url) }
        case .cpuCap:
            // the slider acts at once; a level, or Full speed to lift the limit
            guard let level else { return }
            show(watcher.limit(live, level: level))
        case .cooler:
            // background priority: macOS runs it on the efficiency cores and slows its disk use; checked and undoable
            show(watcher.setCooler(live, on: !watcher.isCooled(live)))
        case .coolerGroup(let app, let members):
            // the app's busy tools, each through the watcher's own check; the top of the panel undoes it
            show(watcher.setCoolerGroup(app: app, members: members))
        case .coolerBusiest(let targets):
            // the busiest programs together, each through the watcher's own check; the top of the panel undoes it
            show(watcher.setCoolerBusiest(targets))
        case .quitApp(let bundle):
            // found by where the app is installed, not by its display name (which can differ, or be shared)
            if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL?.path == bundle }) {
                let ok = app.terminate()
                let name = app.localizedName ?? "The app"
                if ok { note = "Asked \(name) to quit. If anything is unsaved, it asks you first."; noteFailed = false; acted = true }
                else { note = "\(name) did not quit. It may be asking you something."; noteFailed = true }
                watcher.log("Quit pressed for \(live.reportSubject): " + (ok ? "asked to quit" : "did not quit"), about: live.cause)
            } else { note = "It's already closed."; noteFailed = false; acted = true }
        case .restartBrowser(let bundle):
            // a normal quit (so it can ask about downloads), up to 20 seconds for it to close, then reopened with its
            // last session; the waiting happens off the main thread, and the note says how it went
            let name = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            note = "Asked \(name) to quit. It reopens with your tabs once it has closed."; noteFailed = false; acted = true; pending = true
            // Set Memory Saver to Maximum: written while Chrome is closed (see ChromeMemorySaver)
            let saver = fix.id == "saver-max"
            let wrote = SaverResult()
            var whileClosed: (@Sendable () -> Void)? = nil
            if saver { whileClosed = { SaverResult.write(into: wrote) } }
            Task {
                let w = watcher
                let o = await BrowserRestart.restart(bundle: bundle, whileClosed: whileClosed, log: { step in w.log("Restart \(name) pressed: \(step)") })
                var n = BrowserRestart.note(o, name: name)
                if saver, !n.failed {
                    if wrote.value == .set { n.text += " Memory Saver is now at Maximum; change it any time in Chrome's Performance settings." }
                    else { n.text += " Memory Saver did not change, since Chrome's settings could not be written safely; set it in Chrome's Performance settings."; n.failed = true }
                    let result = wrote.value.map { "\($0)" } ?? "not run"
                    w.log("Memory Saver at Maximum: " + result)
                }
                pending = false
                if noteFor == id { note = n.text; noteFailed = n.failed; acted = !n.failed }
                // the panel may have closed while the browser came to the front: a failure is also a notification
                if n.failed { Alerts.remind(n.text) }
            }
        case .restartApp(let bundle):
            // the same quit, wait and reopen as a browser, without the browser's switch: the app reopens what it keeps
            let name = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            note = "Asked \(name) to quit. It opens again once it has closed."; noteFailed = false; acted = true; pending = true
            Task {
                let w = watcher
                let o = await BrowserRestart.restart(bundle: bundle, arguments: [], log: { step in w.log("Quit and reopen \(name) pressed: \(step)") })
                let n: (text: String, failed: Bool) = {
                    if case .restarted = o { return ("Reopened \(name). The memory it had built up is free.", false) }
                    if case .stillOpen = o { return ("\(name) is still open after \(Int(BrowserRestart.wait)) seconds, so it was not reopened. It may be asking you something.", true) }
                    if case .reopenFailed(let why) = o { return ("\(name) closed but did not reopen: \(why). Open it again from Applications.", true) }
                    return BrowserRestart.note(o, name: name)
                }()
                pending = false
                if noteFor == id { note = n.text; noteFailed = n.failed; acted = !n.failed }
                if n.failed { Alerts.remind(n.text) }
            }
        case .restartCoolHead:
            // Cool Head cannot open itself once it has quit, so a small shell waits for this copy to close, then opens
            // the app again, as an update does (by its place on disk, or failing that by its bundle id); if it is still
            // open after 30 seconds, nothing is opened, so two never run. Not while one of its own tasks runs, which the
            // restart would cut short, and not from a copy macOS runs from a hidden place (App Translocation), which
            // would open that hidden copy again
            let path = Bundle.main.bundlePath
            let refused = Overhead.restartRefused(busy: Overhead.Tasks.shared.busy, path: path)
            if case .busy(let busy) = refused {
                watcher.log("Restart Cool Head pressed, and not done: its own task is still running (\(busy))", about: live.cause)
                note = "Cool Head did not restart: one of its own tasks is still running, and a restart would cut it short. Try again in a minute."
                noteFailed = true
            } else if refused == .place {
                watcher.log("Restart Cool Head pressed, and not done: it runs " + (path.contains("/AppTranslocation/") ? "from a copy macOS moved to a hidden place (App Translocation)"
                                                                                       : "from outside an app bundle"), about: live.cause)
                note = "Cool Head cannot restart itself from where it runs now. Quit it from this card, then open it again from Applications."
                noteFailed = true
            } else {
                watcher.log("Restart Cool Head pressed", about: live.cause)
                let reopen = Process()
                reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
                reopen.arguments = ["-c", "i=0; while /bin/kill -0 \"$1\" 2>/dev/null; do i=$((i+1)); [ $i -ge 150 ] && exit 0; sleep 0.2; done; "
                                    + "/usr/bin/open \"$0\" || { [ -n \"$2\" ] && /usr/bin/open -b \"$2\"; } "
                                    // neither opened it: Cool Head has quit, so a notification says so
                                    + "|| /usr/bin/osascript -e 'display notification \"Cool Head did not open again. Open it from Applications.\" with title \"Cool Head\"'",
                                    path, String(getpid()), Bundle.main.bundleIdentifier ?? ""]
                do {
                    try reopen.run()
                    note = "Restarting Cool Head. It opens again in a moment."; noteFailed = false; acted = true
                    // the quit carries what's held for now to the copy that opens (Watcher.beforeQuit)
                    watcher.quittingToReopen = true
                    NSApp.terminate(nil)
                    watcher.quittingToReopen = false
                    // still here: the quit was turned down; the shell is stopped, so a Quit pressed within its 30 seconds
                    // does not open Cool Head again
                    reopen.terminate()
                    watcher.log("Restart Cool Head: the quit was turned down, so Cool Head did not restart", about: live.cause)
                    note = "Cool Head did not restart: it could not close. Quit it from this card, then open it again from Applications."
                    noteFailed = true; acted = false
                } catch {
                    watcher.log("Restart Cool Head: the shell that opens it again did not start (\(error.localizedDescription))", about: live.cause)
                    note = "Cool Head could not restart itself. Quit it from this card, then open it again from Applications."; noteFailed = true
                }
            }
        case .quitCoolHead:
            if let busy = Overhead.Tasks.shared.busy {
                watcher.log("Quit Cool Head pressed, and not done: its own task is still running (\(busy))", about: live.cause)
                note = "Cool Head did not quit: one of its own tasks is still running, and quitting would cut it short. Try again in a minute."
                noteFailed = true
            } else {
                watcher.log("Quit Cool Head pressed", about: live.cause)
                NSApp.terminate(nil)
            }
        case .share:
            if !sharing { watcher.log("Send this case opened for \(live.reportSubject)", about: live.cause) }
            withAnimation(.easeOut(duration: 0.15)) { sharing.toggle() }
        case .openPage(_, let address) where address.hasPrefix("x-apple.systempreferences:"):
            // System Settings opens its own pages from another app; it has no address bar to paste into (Command-L does
            // nothing there)
            let ok = URL(string: address).map { NSWorkspace.shared.open($0) } ?? false
            note = ok ? "Opened System Settings." : "That did not work: System Settings did not open."
            noteFailed = !ok; acted = ok
            watcher.log("Opened a System Settings page for \(live.reportSubject): " + (ok ? "opened" : "failed"), about: live.cause)
        case .openPage(let bundle, let address):
            // Chrome refuses chrome:// addresses opened from another app (Chromium's url_util.cc allows only one), so the
            // address is copied and the browser brought forward, with the keys to press. Nothing changes until the
            // person switches something on that page.
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(address, forType: .string)
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: bundle), configuration: NSWorkspace.OpenConfiguration())
            let app = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            note = "Copied the address and opened \(app). There, press ⌘L, then ⌘V, then Return."; noteFailed = false; acted = true
            watcher.log("Copied a settings address for \(live.reportSubject)", about: live.cause)
        case .openApp(let bundle, let steps):
            // what Cool Head can't do itself: it opens the app where it's done, and says how
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: bundle), configuration: NSWorkspace.OpenConfiguration())
            let app = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            note = "Opened \(app). \(steps)"; noteFailed = false; acted = true
            watcher.log("Opened an app to help with \(live.reportSubject)", about: live.cause)
        case .reveal(let path, let steps):
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            note = "Showed \((path as NSString).lastPathComponent) in Finder. \(steps)"; noteFailed = false; acted = true
            watcher.log("Showed a folder in Finder for \(live.reportSubject)", about: live.cause)
        case .guide:
            break              // the steps open under the option itself (FixRow)
        }
    }
}

/// Exactly what would be shared, before anything happens. Opening it in GitHub is the person's choice, and they
/// can still edit or abandon the issue there; Cool Head sends nothing itself.
struct ShareView: View {
    let title: String
    let report: String
    let done: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This is everything we would share:")
                .font(.caption.weight(.semibold))
            ScrollView {
                Text(report.replacingOccurrences(of: "**", with: ""))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 150)
            .padding(8)
            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
            HStack(spacing: 8) {
                Button("Open in GitHub") {
                    if let u = CaseReport.issueURL(title: title, report: report) { NSWorkspace.shared.open(u) }
                    done()
                }
                .panelButton(prominent: true).controlSize(.small)
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(title)\n\n\(report)", forType: .string)
                    copied = true
                }
                .panelButton().controlSize(.small)
                Button("Cancel", action: done).buttonStyle(.plain).font(.caption).foregroundStyle(Ink.muted)
            }
            Text("Nothing is posted until you press Submit on GitHub. No GitHub account? Use Copy.")
                .font(.caption2).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Ink.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// "Report a problem": what kind, what happened in the person's words, and the full report shown before anything
/// leaves. Open in GitHub sends it to GitHub in the link and opens the form there; Copy keeps it on the Mac.
struct ProblemView: View {
    let watcher: Watcher
    @ObservedObject private var draft = ReportDraft.shared
    @State private var copied = false

    /// Opened from Report a problem under what Cool Head is holding back: the form opens in that section, under the
    /// button, with no title of its own, and closes with `close`.
    var inline = false
    var close: (() -> Void)? = nil
    /// Which of the things held back caused it: asked first whenever something is held back, since that's what a report
    /// about a hold most needs to say. Opened from under them, the first is picked to start; opened from the tools,
    /// None of these is, so a report isn't pinned on a hold by default.
    static let somethingElse = "None of these"
    var freezes: [String] { FrozenItem.all(watcher).map(\.line) }
    var pick: String {
        if let about = draft.about, about == ProblemView.somethingElse || freezes.contains(about) { return about }
        return inline ? (freezes.first ?? ProblemView.somethingElse) : ProblemView.somethingElse
    }
    /// Sent or cancelled: the draft goes, and the form closes.
    func finish() { draft.clear(); if let close { close() } else { watcher.showReport = false } }
    /// Screenshots can show the first choice open (COOLHEAD_SNAPSHOT_CHOICE_OPEN).
    static let choiceOpen = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_CHOICE_OPEN"] != nil
    /// The hold it's about, if one was picked; then a fix caused the trouble, so that isn't asked.
    var chosen: String? { freezes.isEmpty || pick == ProblemView.somethingElse ? nil : pick }
    var problem: String { chosen == nil ? draft.kind : ProblemReport.kinds[0] }
    /// The picked hold as the report says it (see `FrozenItem.reportLine`).
    var chosenForReport: String? { chosenItem?.reportLine }
    var chosenItem: FrozenItem? { chosen.flatMap { c in FrozenItem.all(watcher).first { $0.line == c } } }
    /// About a managed item, the few words are asked only for Something else.
    var asksSummary: Bool { chosen == nil || draft.heldProblem == ProblemReport.heldProblems.last }

    /// The issue's title: about a managed item, what Cool Head did and what went wrong ("Problem: Chrome's memory
    /// limit caused an app to crash or quit"); otherwise the person's few words.
    var issueTitle: String {
        if let item = chosenItem { return ProblemReport.heldTitle(doing: item.reportDoing, problem: draft.heldProblem, summary: draft.summary) }
        return ProblemReport.title(kind: problem, summary: draft.summary)
    }
    /// Nothing for the title yet: sending waits, so every report has its own title.
    var noSummary: Bool { asksSummary && draft.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var report: String { ProblemReport.make(kind: problem, words: draft.words, activity: watcher.activity, cards: watcher.cards, mac: watcher.mac, about: chosenForReport,
                                                problem: chosen == nil ? nil : draft.heldProblem) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !inline { Text("Report a problem").font(.body.weight(.semibold)) }
            // each question on its own line, its choices in a field under it that opens in place
            if !freezes.isEmpty {
                Text("Which of these caused it?").font(.callout.weight(.medium))
                SelectField(options: freezes + [ProblemView.somethingElse], selection: Binding(get: { pick }, set: { draft.about = $0 }),
                            open: ProblemView.choiceOpen)
            }
            if chosen == nil {
                Text("What went wrong?").font(.callout.weight(.medium))
                SelectField(options: ProblemReport.kinds, selection: $draft.kind, open: ProblemView.choiceOpen && freezes.isEmpty)
            } else {
                Text("What went wrong?").font(.callout.weight(.medium))
                SelectField(options: ProblemReport.heldProblems, selection: $draft.heldProblem, open: false)
            }
            // the issue's title, so no two reports share one; sending waits for at least a word. Any number of words, up
            // to the limit, with the count in the field's corner; about a managed item, only for Something else
            if asksSummary {
            Text("In a few words, what happened?").font(.callout.weight(.medium))
            TextField("For example: Chrome's limit did not lift", text: $draft.summary)
                .textFieldStyle(.plain)
                .font(.callout)
                .padding(6).padding(.trailing, 44)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.edge, lineWidth: 1))
                .overlay(alignment: .trailing) {
                    let n = draft.summary.count, limit = ProblemReport.summaryLimit
                    Text("\(n)/\(limit)").font(.caption2).monospacedDigit()
                        .foregroundStyle(n >= limit ? Ink.warnText : Ink.muted)
                        .padding(.trailing, 8)
                        .accessibilityLabel("\(n) of \(limit) characters")
                }
                .onChange(of: draft.summary) {
                    if draft.summary.count > ProblemReport.summaryLimit { draft.summary = String(draft.summary.prefix(ProblemReport.summaryLimit)) }
                }
            }
            Text("Tell us more (optional). It's public, so skip anything private.")
                .font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $draft.words)
                .font(.callout)
                .frame(height: 64)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.edge, lineWidth: 1))
            Text("We'll also send what Cool Head did lately:")
                .font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(report.replacingOccurrences(of: "**", with: ""))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Ink.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 130)
            .padding(8)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 6))
            HStack(spacing: 8) {
                Button("Open in GitHub") {
                    watcher.log("Report a problem sent to GitHub")
                    if let u = ProblemReport.issueURL(title: issueTitle, words: draft.words, report: report) { NSWorkspace.shared.open(u) }
                    finish()
                }
                .panelButton(prominent: true).controlSize(.small)
                .disabled(noSummary)
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(issueTitle)\n\n\(draft.words)\n\n\(report)", forType: .string)
                    copied = true
                }
                .panelButton().controlSize(.small)
                .disabled(noSummary)
                Button("Cancel") { finish() }.buttonStyle(.plain).font(.callout).foregroundStyle(Ink.muted)
            }
            Text("Nothing is posted until you press Submit on GitHub. No GitHub account? Use Copy.")
                .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(inline ? 4 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(inline ? Color.clear : Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(inline ? Color.clear : Ink.edge, lineWidth: 1))
    }
}

/// What's new in this version, shown once after an update that brought something worth telling.
struct WhatsNewCard: View {
    let notes: [String]
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("What's new in \(CoolHead.version)", systemImage: "sparkles").font(.body.weight(.semibold))
            VStack(alignment: .leading, spacing: 5) {
                ForEach(notes, id: \.self) { n in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•").foregroundStyle(Ink.muted)
                        Text(n).font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(spacing: 10) {
                Button("Got it", action: done).panelButton(prominent: true).controlSize(.small)
                Button("All notes") {
                    NSWorkspace.shared.open(Edition.current.notes)
                }
                .buttonStyle(.link).font(.callout)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }
}

/// The notes the app shows after updating: only versions worth telling about have an entry. They're the short
/// versions of CHANGELOG.md.
enum WhatsNew {
    static let notes: [String: [String]] = [
        "0.23.0": [
            "The panel puts what to do first: Do this first at the top, then anything else to act on. Whimsy, a switch in Settings under Look, adds an animation for calm moments.",
            "A storage card says when free storage will run low, a monthly tidy-up lists rules you no longer need, and a card says when Cool Head itself uses more than its share.",
            "Settings, General, has a Check for slowed programs row, with an Undo for each program running slowed by something else.",
            "Programs Cool Head slowed are set back to full speed at the next launch, including after a crash, and no rule or limit can hold security software or a VPN.",
        ],
        "0.22.0": [
            "Every card is written to one template in simple English, and each option has a tag for what it does: Fixes the cause, Helps, Helps later, or Tells you more.",
            "Nerdy stuff has the same five parts on every card, each figure with where it came from in macOS. Verbose mode, in Settings, shows a card's key figures in place of its explanation.",
            "Settings is in two tabs, General and Look, with Appearance: System, Light, or Dark. The gauges at the top are now three dials.",
            "Cool Head for Chrome's next update lists tabs open for days to reload, says when Gmail's Chat is loaded, and saves a window to reopen later.",
        ],
        "0.21.0": [
            "Limit it: when an app is still busy a few minutes after Run it cooler, a slider holds it to Barely running, Slow and steady, or Half speed, and it runs at full speed while you're using it.",
            "Managed by Cool Head has one slider for anything slowed and a This once | Every time switch; Full speed on an Every time line lasts until the app quits.",
            "Pause until you plug in waits while a job plays sound or downloads, and a job's card says what it's doing when its log says so.",
            "Cool Head for Chrome's next update has a toolbar icon like Cool Head's, a welcome page, and an offer to turn off extensions you do not need.",
        ],
        "0.20.0": [
            "Run it cooler can be every time: an app is slowed whenever you are not using it and is back to full speed when you switch to it. Rules are under Always cooler in Trusted.",
            "The open tool along the bottom is white on Cool Head's deep blue, and the top and bottom bars stay readable over a bright desktop.",
            "Chrome's memory card offers to sleep tabs you are not looking at whenever Chrome is among the apps using the most memory.",
            "Cool Head for Chrome's next update has a bottom bar like Cool Head's, sleep shortcuts, sites that stay awake, and a way to take over a tab suspender's tabs.",
        ],
        "0.19.0": [
            "Explore fixes and Show less are in Cool Head blue, like every link, and a network test shows a small neon rainbow while it runs.",
            "The panel no longer stays wider than its content after a long section closes.",
        ],
        "0.18.0": [
            "The recommended option is easier to read: a deeper blue with full-strength white text, in light and dark.",
            "Cool Head for Chrome installed from the Chrome Web Store links with Cool Head too. If you set it up before, the link updates by itself.",
        ],
        "0.17.0": [
            "A new icon: Cool Head's own melting snowflake. The Status badge menu bar icon shows it too, with only the badge changing.",
            "Cool Head for Chrome, a free companion extension, puts Chrome tabs you are not using to sleep. Set it up from Settings.",
            "With it, Chrome's memory card works in one click, and the extension follows Cool Head's reading of your Mac's memory.",
        ],
        "0.16.0": [
            "Cool Head has a color of its own now, Cool Head blue, the same on every Mac and easier to read.",
            "Chrome's memory card says how much is in tabs you are not looking at and in its extensions, and when a restart would help.",
            "When memory keeps slowing your Mac, Chrome's card can set Memory Saver to Maximum as your own setting.",
            "Limit Chrome is gone: Chrome never applied it on your Mac. Cool Head removes what it set, so Chrome stops saying it's managed.",
        ],
        "0.15.0": [
            "The tools are now This Mac, Power, Network, and Cleaner: the three that show how your Mac is, then the one that changes things.",
            "Battery is now Power. It shows the three apps that used the most energy this week, and a Mac with no battery gets it too.",
            "Hardware is now This Mac, with your Mac's model, serial number, and how much of the disk is free.",
            "With a tool open, a pill at the top such as \"2 fixes recommended\" takes you back to the cards.",
        ],
        "0.14.1": [
            "Trusted is now at the right of the bar, with Report and Settings, since it's Cool Head's own list.",
            "Hardware shows your Mac, drawn as a laptop or a desktop, and Cleaner shows a hard disk with sparkles.",
            "While a network test runs out of sight, orange dashes circle the globe. A poor result is now red.",
        ],
        "0.14.0": [
            "The gauges at the top are off to start, for less to read. To see them, turn on Show usage and temperature in Settings.",
            "A network test keeps running when you open another tool or close the panel. Dashes circle the Network globe until it's done, then it shows the result's mark.",
            "Trends is gone: what used the most energy this week is on the Battery page.",
            "Battery Saver is not a switch any more: on battery, a really hungry job always gets its card.",
            "Report a problem titles each report from a few words of yours, or from what went wrong with something Cool Head is managing.",
        ],
        "0.13.0": [
            "The gauges at the top are grouped under Usage and Temperature, and the temperature ring shows the battery or drive when one is nearer its own limit.",
            "Test my network keeps its results for 30 minutes, with the time of the test beside Test again.",
            "Managed by Cool Head is open whenever nothing else is: when the panel opens, and when you close a tool or Settings.",
            "Options that open System Settings, such as Change Low Power Mode, go straight to the page.",
            "Nerdy stuff opens as a small terminal, and a click anywhere on it copies the details.",
        ],
        "0.12.0": [
            "What Cool Head is slowing, limiting, pausing, or has turned off is now Managed by Cool Head, and each line says what it is without a click.",
            "Cleaner checks any folder you choose for identical copies, and the folders inside it, starting with Downloads.",
            "Trends shows why your Mac woke as one bar split by reason, and says what each line means without a click.",
            "What you type in Report a problem is kept until you send it or press Cancel.",
            "About opens in front of the panel.",
        ],
        "0.11.0": [
            "One thing opens at a time: a card, or Managed by Cool Head, which folds to one line with its count. An open card shows its recommended option, with the others folded below it.",
            "The panel is a little wider, and tall enough for all of Test my network.",
            "Cleaner shows each item's size, checks Downloads for identical copies as part of Quick clean, and folds items under 20 MB into one line.",
            "About and the folder chooser open in front of the panel.",
        ],
        "0.10.0": [
            "Cleaner, the bubbles and sparkles along the bottom, finds what deleted apps left behind and what rebuilds itself, and moves what you choose to the Trash.",
            "When Chrome uses the most memory, its card can turn on Chrome's own memory display, so pointing at a tab shows how much it uses.",
            "Steps that send you somewhere say exactly where to click, with menu items and buttons underlined.",
            "Test my network's tiles have bigger symbols.",
        ],
        "0.9.0": [
            "Settings are in the panel, behind the gear at the right of the toolbar, with the menu bar icon to pick by sight.",
            "The top of the panel shows how your Mac is running, with gauges for the chip, memory, and heat.",
            "Each card says why it recommends what it does, and what that costs, under Nerdy stuff.",
            "Test my network shows your VPN, who looks website names up, and the country websites see you in.",
            "What Cool Head is holding back is one section, Managed by Cool Head, with one Report a problem for all of it.",
        ],
        "0.8.0": [
            "Cards for sleep and power: an app keeping your Mac awake, Low Power Mode left on while it's busy, and a battery that drained while asleep.",
            "A program pretending to be part of macOS says so, and one click moves it to the Trash.",
            "New cards for browser settings you did not make, an app that keeps crashing, and an app using far more memory than it usually does.",
            "A Hardware tool along the bottom, and how your Mac is running at the top of the panel.",
            "Stop and Force Quit warn that anything unsaved will be lost. Rest the pointer on Caution to see why an option is risky.",
        ],
        "0.7.0": [
            "Options come in two groups: One click, which Cool Head does for you, then Do it yourself. Risky ones say Caution.",
            "Tools along the bottom: Test my network and Battery, each with its own page, and Trends for the past week's energy use.",
            "Hardware checks with no password: the drive, the battery and charging, crash restarts, and USB-C ports.",
            "The memory card notices memory moved to disk, and a startup disk that's nearly full.",
            "Turn off another app's background helper, or keep a build's output out of Time Machine, in one click.",
        ],
        // 0.6.1 repeats 0.6.0's notes without the Melting Snowflake bar, which 0.6.1 removed: only the newest version's
        // notes are shown, so someone updating from 0.5.0 straight to 0.6.1 still hears what 0.6.0 brought
        "0.6.1": [
            "Every option is a button. What Cool Head cannot do itself, it opens or shows you, step by step.",
            "Stuck processes count too: paused, waiting on a drive, or Not Responding.",
            "Restart Chrome, keeping your tabs, to free the memory it builds up.",
            "An app keeping the graphics chip busy gets a card, even when it uses little CPU.",
        ],
        "0.6.0": [
            "Every option is a button. What Cool Head cannot do itself, it opens or shows you, step by step.",
            "Stuck processes count too: paused, waiting on a drive, or Not Responding.",
            "Restart Chrome, keeping your tabs, to free the memory it builds up.",
            "An app keeping the graphics chip busy gets a card, even when it uses little CPU.",
            "The Melting Snowflake gets a yellow or red bar when something needs a look.",
        ],
        "0.5.0": [
            "Click anywhere on a card to open it, and again to close it. Each option is a clear button that says what it does.",
            "After an option works, it says what was done, instead of leaving the options to press again.",
            "Anything Cool Head is slowing, pausing, or limiting is one line at the top, with Speed up, Resume, or Remove.",
            "When memory is tight, Limit Chrome sets Chrome's own memory limit.",
        ],
        "0.4.4": [
            "Security software is never stopped or slowed.",
            "Pause syncing for a set time, with a reminder to resume.",
            "On battery, pause a heavy job until you plug in. Nothing is lost. Turn this off from the right-click menu.",
        ],
        "0.4.3": [
            "Chrome without quitting it: slow just the busy tab, turn on Energy Saver, or turn off an extension.",
            "Close just one tab before ever quitting the whole browser.",
        ],
        "0.4.2": [
            "Games are recognised as games, and never slowed down.",
            "While you play, other busy work is offered to run cooler, to leave the game more power.",
        ],
        "0.4.1": [
            "A warm Mac now shows what's warming it, with something to do.",
            "The recommended option comes first and is marked.",
            "Check back later from the clock on any card.",
            "Always trust an app or job from the clock. It's still flagged if it looks stuck, your Mac gets hot, or it runs for 8 hours.",
        ],
        "0.4.0": [
            "Shorter cards: one sentence, then Explore fixes or Learn more.",
            "A green note says what changed after you act.",
            "Things you slow down stay pinned at the top, frosted.",
            "Better memory advice: close heavy tabs, Memory Saver, or quit, with what each costs.",
            "Try the Melting Snowflake icon: right-click the menu bar icon.",
        ],
    ]

    /// Notes for this version, if it's newer than the last version seen and has any.
    static var pending: [String]? {
        guard UserDefaults.standard.bool(forKey: "welcomed") else { return nil }          // new users get the welcome
        let last = UserDefaults.standard.string(forKey: "lastSeenVersion") ?? "0"
        guard Updater.newer(CoolHead.version, than: last) else { return nil }
        guard let n = notes[CoolHead.version] else { markSeen(); return nil }             // nothing worth telling
        return n
    }

    static func markSeen() { UserDefaults.standard.set(CoolHead.version, forKey: "lastSeenVersion") }
}

/// Shown once, on first launch, when the panel opens by itself: Cool Head has no window, and this is where it lives.
struct WelcomeCard: View {
    let done: () -> Void
    @AppStorage("iconStyle") private var iconStyle = "badge"
    @State private var login = LoginItem.on

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "snowflake").font(.title3).foregroundStyle(Ink.accent)
                Text("Cool Head lives up here, in your menu bar.").font(.body.weight(.semibold))
            }
            Text("No window to keep open. It quietly watches your Mac and tells you why it's hot or slow.")
                .font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            // the two icons at each level, to pick one by sight; the columns say what each level means, so the
            // welcome shows the icon options before the person has to choose
            Text("Pick your menu bar icon").font(.callout.weight(.medium))
            IconStylePicker(style: $iconStyle)
                .onChange(of: iconStyle) { NotificationCenter.default.post(name: MenuIcon.changed, object: nil) }
            SettingSwitch(title: "Open at login", detail: nil, on: Binding(get: { login }, set: { LoginItem.set($0); login = LoginItem.on }))
            WhimsyRow()
            // offered at the start to people who use Chrome, so they find the extension while setting up Cool Head
            if ChromeCompanion.status == .notInstalled { CompanionRow() }
            Text("Click the snowflake to open. Change these and more any time with the gear below.")
                .font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: done).panelButton(prominent: true).controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }
}

extension Updater.Phase {
    /// Whether the panel shows a line about it (UpdateBanner): an update to install, or one that failed.
    var showsBanner: Bool {
        switch self { case .available, .failed: return true; default: return false }
    }
}

/// A line at the top of the panel about updates: shown only when there is something to say.
struct UpdateBanner: View {
    let updater = Updater.shared

    var body: some View {
        switch updater.phase {
        case .available(let v):
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle").foregroundStyle(Ink.accent)
                Text("Cool Head \(v) is available.").font(.callout.weight(.medium))
                Spacer()
                if let page = updater.releasePage {
                    Button("What's new") { NSWorkspace.shared.open(page) }.buttonStyle(.plain).font(.callout).foregroundStyle(Ink.muted)
                }
                Button("Install") { Task { await updater.install() } }.panelButton(prominent: true).controlSize(.small)
            }
        case .installing, .checking, .upToDate:
            EmptyView()          // the Settings page, beside the version, says these
        case .failed(let why):
            Label(why, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(Ink.warnText).fixedSize(horizontal: false, vertical: true)
        case .idle:
            EmptyView()
        }
    }
}

/// Memory cleared while its card was open in the panel (Watcher.MemoryCleared): when, then what was done on the card
/// before it did, in a lighter line.
struct MemoryClearedLine: View {
    let cleared: Watcher.MemoryCleared
    var body: some View {
        let lines = cleared.lines
        VStack(alignment: .leading, spacing: 4) {
            Text(lines[0]).foregroundStyle(Ink.text)
            ForEach(lines.dropFirst(), id: \.self) { Text(ui: $0).foregroundStyle(Ink.muted) }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// What the panel says once battery cards are turned off: what still shows, where to turn them back on, and Undo, until
/// the panel closes.
struct BatteryCardsOffNote: View {
    let watcher: Watcher
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Battery cards are off.").font(.body.weight(.medium)).foregroundStyle(Ink.text)
            Text("If a job heats your Mac, it still gets a card. You can turn battery cards back on in Settings.")
                .font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 2)
            Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { watcher.showBatteryCards() } } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.link).font(.callout)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.card))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PillPicker.edge, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// A process running cooler because the person chose it: pinned at the top until it ends or is set back, so it
/// is clear what Cool Head has changed. Reporting a problem with it sits beside it.
/// The terms footer: what a word the cards use means, for a reader who doesn't know it (CardTemplate.terms). One
/// visible line under the cards, said once however many cards use the word, so no card carries the definition. Text,
/// not a button that hides it: the readers who need it most are the least likely to open one. Secondary text, after
/// the cards in VoiceOver's order, read as one element.
struct TermsFooter: View {
    let cards: [Card]
    @AppStorage(Verbose.key) private var verbose = false
    var body: some View {
        let terms = CardTemplate.terms(for: cards)
        // not in verbose mode, whose reader knows the words
        if !terms.isEmpty, !Verbose.on(verbose) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "info.circle").accessibilityHidden(true)
                Text(terms.map(\.definition).joined(separator: " ")).fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption)
            .foregroundStyle(Ink.muted)
            .padding(.horizontal, 2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("About these words: " + terms.map(\.definition).joined(separator: " "))
        }
    }
}

/// Verbose mode's key readings, in place of a card's explanation: each name in muted text and its figure beside it,
/// one row each, in a table that VoiceOver reads row by row.
struct KeyReadings: View {
    let rows: [(name: String, value: String)]
    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 4) {
            ForEach(rows.indices, id: \.self) { i in
                GridRow {
                    // a long name ("Times it lost power without shutting down") wraps in its column, never cut short
                    Text(rows[i].name).foregroundStyle(Ink.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 150, alignment: .leading)
                    Text(rows[i].value).foregroundStyle(Ink.text).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.callout)
    }
}

/// Verbose mode, a setting for power users: every card shows its key readings from Nerdy stuff in place of its
/// explanation (`KeyReadings`), a figure in the headline where its reading has one, and the terms footer is not shown
/// (docs/CARD-TEMPLATE.md, Verbose mode). Off to start. Screenshots turn it on with
/// COOLHEAD_SNAPSHOT_VERBOSE.
enum Verbose {
    static let key = "verboseMode"
    static let snapshot = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_VERBOSE"] != nil
    static func on(_ setting: Bool) -> Bool { setting || snapshot }
}

/// What opens a card or a line, in words with an arrow pointing the way it opens (down to open, up to close), not an
/// arrow alone, since a chevron in the corner was hard to see and didn't say what it did. A real button, so the
/// keyboard reaches it and VoiceOver reads it as one, with whether it's open; a click anywhere on the card does the
/// same.
struct Disclosure: View {
    let title: String
    let open: Bool
    /// What it opens, for VoiceOver ("Show more info and options: Apps and programs are using…"), since several cards each
    /// have one and the words alone don't say which.
    var about: String? = nil
    /// A card's control is a button (see MoreButton); a list's is the small blue link.
    var place: MoreButton.Place = .list
    let action: () -> Void

    init(title: String, open: Bool, about: String? = nil, action: @escaping () -> Void) {
        self.title = title; self.open = open; self.about = about; self.action = action
    }

    /// A card's control: the words and the button come from MoreButton.
    init(place: MoreButton.Place, open: Bool, about: String? = nil, action: @escaping () -> Void) {
        self.title = MoreButton.title(place) ?? ""; self.open = open; self.about = about; self.place = place; self.action = action
    }

    private var button: Bool { MoreButton.isButton(place) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: button ? 8 : 4) {
                Text(title)
                Image(systemName: open ? "chevron.up" : "chevron.down").font(button ? .footnote.weight(.heavy) : .caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(button ? .system(size: MoreButton.textSize, weight: .bold) : .callout.weight(.semibold))
            .foregroundStyle(Ink.accentText)          // a link, so always Cool Head blue, never a status color
            .frame(maxWidth: button ? .infinity : nil, minHeight: button ? MoreButton.minHeight : nil)
            .overlay {
                if button { RoundedRectangle(cornerRadius: MoreButton.cornerRadius).strokeBorder(Ink.accent, lineWidth: MoreButton.borderWidth) }
            }
            .contentShape(RoundedRectangle(cornerRadius: button ? MoreButton.cornerRadius : 0))      // the button's own shape for its hit area and focus ring
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MoreButton.voiceOver(title: title, about: about))
        .accessibilityValue(MoreButton.state(open: open))
        .frame(maxWidth: .infinity)          // centered under the card's text
    }
}

/// The panel's size, as SwiftUI lays it out: its width (wider by the scroll bar's room while the middle scrolls) and its
/// height. The window takes it each time it changes. The hosting controller's `preferredContentSize` was observed for
/// this, but it never reported a change, so after opening, the window followed Auto Layout alone, which could leave it
/// wider than its content once the middle stopped scrolling, with the panel's edge showing at the sides.
@MainActor enum PanelSize {
    static var report: ((CGSize) -> Void)?
}

/// The bar back to the cards while a tool is open: the whole width, in the level's color at full strength so it can't
/// be missed, with what the cards hold ("2 fixes recommended") and where it goes. Dark words on yellow and white on a
/// deeper red than macOS's (systemRed with white is under 4.5 to 1). Shown only at yellow and red. Set in under the top
/// row, with shadows falling on it, so it has weight without moving and catches the eye without nagging.
struct BackBar: View {
    let words: String
    let level: Watcher.Level
    let action: () -> Void
    @State private var hovering = false

    var fill: Color {
        switch level {
        case .warning: return Color(nsColor: Badge.color(.warning))
        case .issue, .good: return Color(red: 0.776, green: 0.157, blue: 0.157)          // #C62828 (never shown at good)
        }
    }
    var ink: Color { level == .warning ? Color(red: 0.1, green: 0.09, blue: 0.05) : .white }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left").font(.callout.weight(.bold))
                Text(words).font(.callout.weight(.semibold))
                Text("·").font(.callout)
                Text("Back to the cards").font(.callout)
                Spacer(minLength: 0)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill.opacity(hovering ? 0.85 : 1))
            // set in, under the top row and the page: the top row casts a shadow down onto it, the page a lighter one
            // up, and a faint light edge along its foot catches the light, as a recessed strip does
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.38), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 7)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.black.opacity(0), .black.opacity(0.2)], startPoint: .top, endPoint: .bottom).frame(height: 4)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.18)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in hovering = h; if h { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
        .accessibilityLabel("\(words). Back to the cards")
    }
}

/// A card or line that opens on a click shows it: a light wash and the pointing-hand cursor under the mouse.
struct HoverHighlight: ViewModifier {
    let on: Bool
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .overlay(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(on && hovering ? 0.05 : 0)).allowsHitTesting(false))
            .onHover { h in
                guard on else { return }
                hovering = h
                if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
    }
}

extension View { func hoverHighlight(_ on: Bool) -> some View { modifier(HoverHighlight(on: on)) } }

extension View {
    /// A label for VoiceOver when `only` is true; otherwise the label the view already has. `only` must not change
    /// while the view is shown: the two are different views, so a change would lose its state and the keyboard's place.
    @ViewBuilder func accessibilityLabel(only: Bool, _ words: String) -> some View {
        if only { accessibilityLabel(words) } else { self }
    }
}

/// Something Cool Head is holding back, with its undo: a job running cooler, a sync app paused, Chrome's memory limit.
enum FrozenItem: Identifiable {
    case cooled(Watcher.CooledItem), sync(SyncPause), chrome(Int), agent(BackgroundAgents.Agent), backup(String)
    /// Something a unit of another build holds back (see EditionUnit): the line carries its own words and undo.
    case unit(ManagedLine)
    /// Something a rule is slowing: one line per rule, however many of its processes are slowed (an app's helpers count
    /// as the app). `every` is false once it's switched to This once (until it quits).
    case rule(Watcher.CooledItem, app: Bool, every: Bool)

    /// Slowed just this once (by a card, or a rule switched to This once), and every time, one line for each rule; a
    /// rule at full speed for now keeps its line (`spedUp`).
    static func split(_ list: [Watcher.CooledItem], spedUp: [Watcher.CooledItem] = []) -> (once: [FrozenItem], rules: [FrozenItem]) {
        var seen = Set<String>()
        let ruled = (list + spedUp).filter { $0.rule.map { seen.insert($0).inserted } ?? false }
            .map { FrozenItem.rule($0, app: CoolerRules.isApp($0.rule ?? ""), every: CoolerRules.contains($0.rule)) }
        return (list.filter { $0.rule == nil }.map { .cooled($0) } + ruled.filter { !$0.isRule }, ruled.filter(\.isRule))
    }
    /// Kept every time, so listed under Every time.
    var isRule: Bool { if case .rule(_, _, let every) = self { return every }; return false }
    /// On the This once | Every time switch.
    var everyTime: Bool { isRule }
    /// For screenshots: COOLHEAD_SNAPSHOT_SAMPLES naming "every-time" shows made-up lines slowed just this once and by
    /// rules, so they can be seen without slowing anything on this Mac.
    static var everyTimeSamples: [FrozenItem] {
        guard Snapshot.env["COOLHEAD_SNAPSHOT_SAMPLES"]?.split(separator: "|").contains("every-time") ?? false else { return [] }
        let at = Calendar.current.date(bySettingHour: 21, minute: 40, second: 0, of: Date()) ?? Date()
        func item(_ name: String, _ rule: String?) -> Watcher.CooledItem {
            Watcher.CooledItem(key: "sample-" + name, pid: 0, start: nil, name: name, reportSubject: "a sample", since: at, before: nil, after: nil, rule: rule)
        }
        // with "cpu-cap" too: the exporter at Easy pace this once, Huddle's rule at Slow and steady, and Site at full speed
        let cap = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SAMPLES"]?.split(separator: "|").contains("cpu-cap") ?? false
        var exporter = item("Exporter", nil), huddle = item("Huddle", "app:com.example.huddle")
        var site = item("Site", "script:/Users/you/Sites/site/server.js")
        exporter.trustKey = "script:/Users/you/export.py"
        // with "cpu-cap", the Site rule is at full speed for now, an exception until it quits
        if cap { exporter.capLevel = .easy; huddle.capLevel = .slow; site.fullSpeed = true }
        return [.cooled(exporter), .rule(huddle, app: true, every: true), .rule(site, app: false, every: true)]
    }

    static func all(_ w: Watcher) -> [FrozenItem] {
        // a screenshot shows nothing of this Mac's own: with example cards, only made-up lines; limited to some of this
        // Mac's cards, only what Cool Head is doing to those (see COOLHEAD_SNAPSHOT_COOL and _PAUSE)
        if PanelView.sampleSnapshot {
            return (heldBackSamples ? [.agent(Fixture.updaterAgent), .backup(NSHomeDirectory() + "/Library/Developer/Xcode/DerivedData")] : []) + everyTimeSamples
        }
        if let pids = PanelView.onlyPIDs(w) {
            let cooled = split(w.cooledList.filter { pids.contains($0.pid) })
            return cooled.once + cooled.rules
        }
        // slowed just this once, and the rest of what's held back, first; what rules slow after, as its own group
        let cooled = split(w.cooledList + w.toolsItems, spedUp: w.spedUpItems)
        // built a step at a time: one long chain of + is too slow for the compiler to type-check
        var items: [FrozenItem] = cooled.once
        items += w.syncPauses.map { FrozenItem.sync($0) }
        if let mb = w.chromeLimitMB { items.append(.chrome(mb)) }
        items += w.agentsOff.map { FrozenItem.agent($0) }
        items += w.backupExcluded.map { FrozenItem.backup($0) }
        items += w.unitLines.map { FrozenItem.unit($0) }
        items += cooled.rules
        return items
    }
    /// For screenshots: COOLHEAD_SNAPSHOT_SAMPLES naming "held-back" shows a made-up turned-off helper and a made-up
    /// folder left out of Time Machine, so the lines can be seen without changing anything on this Mac.
    static var heldBackSamples: Bool {
        Snapshot.env["COOLHEAD_SNAPSHOT_SAMPLES"]?.split(separator: "|").contains("held-back") ?? false
    }
    static func name(_ path: String) -> String { (path as NSString).lastPathComponent }
    static func phrase(_ l: CPUCap.Level) -> String { CPUCap.phrase(l) }
    /// A limited item's level, for the gauge on its line.
    var capLevel: CPUCap.Level? { cooledItem?.capLevel }
    var cooledItem: Watcher.CooledItem? {
        switch self { case .cooled(let c), .rule(let c, _, _): return c; default: return nil }
    }
    static func project(_ path: String) -> String { ((path as NSString).deletingLastPathComponent as NSString).lastPathComponent }

    var id: String {
        switch self {
        case .cooled(let c): return "cooled-" + c.key
        case .sync(let s): return "sync-" + s.name
        case .chrome: return "chrome"
        case .agent(let a): return "agent-" + a.label
        case .backup(let p): return "backup-" + p
        case .unit(let l): return l.id
        case .rule(let c, _, _): return "rule-" + (c.rule ?? c.key)
        }
    }
    var due: Bool { if case .sync(let s) = self { return s.until <= Date() }; return false }
    var icon: String {
        switch self {
        case .cooled(let c): return FrozenItem.icon(c.level)
        case .sync: return due ? "exclamationmark.circle" : "pause.circle"
        case .chrome: return "memorychip"
        case .agent: return "power.circle"
        case .backup: return "clock.arrow.circlepath"
        case .unit(let l): return l.icon
        case .rule(let c, _, _): return FrozenItem.icon(c.level)
        }
    }
    static func icon(_ l: CPUCap.Level) -> String {
        switch l { case .full: return "hare.fill"; case .cooler: return "tortoise.fill"; default: return "gauge.with.dots.needle.33percent" }
    }
    var line: String {
        switch self {
        // says what's happening, in the present tense, so a slowed job never reads as frozen or stuck: "Running cooler"
        // beside ice and a restore button looked like a job that had stopped
        case .cooled(let c): return c.capLevel.map { "\(c.name) \(FrozenItem.phrase($0))" } ?? "Slowing \(c.name) to keep your Mac cool"
        case .sync(let s): return due ? "Time to resume \(s.name) syncing" : "\(s.name) syncing is paused"
        case .chrome(let mb): return "Cool Head's \(ChromeLimit.gb(mb)) limit for Chrome is still set"
        case .agent(let a): return a.owner == a.label ? "A background helper is turned off" : "\(a.owner)'s background helper is turned off"
        case .backup(let p): return "Time Machine skips \(FrozenItem.name(p)) in \(FrozenItem.project(p))"
        case .unit(let l): return l.shown
        case .rule(let c, let app, let every):
            if c.fullSpeed { return "\(c.name) is at full speed until it quits" }
            if !every { return c.capLevel.map { "\(c.name) \(FrozenItem.phrase($0)) until it quits" } ?? "Slowing \(c.name) until it quits" }
            if let l = c.capLevel { return "\(c.name) \(FrozenItem.phrase(l)) " + (app ? "while you are not using it" : "every time it runs") }
            return app ? "Slowing \(c.name) while you are not using it" : "Slowing \(c.name) every time it runs"
        }
    }
    /// The line as a problem report says it: anonymised as the activity log is, with no file, folder or project names
    /// (the README's promise for reports); the person sees it before anything leaves.
    /// What Cool Head did, as the start of a report's title, anonymised as `reportLine` is: "Chrome's memory limit"
    /// caused an app to crash or quit (see ProblemReport.heldTitle).
    var reportDoing: String {
        switch self {
        case .cooled(let c): return "Running \(c.reportSubject) cooler"
        case .sync(let s): return "Pausing \(s.name) syncing"
        case .chrome: return "Chrome's memory limit"
        case .agent(let a): return a.owner == a.label ? "Turning off a background helper" : "Turning off \(a.owner)'s background helper"
        case .backup: return "Skipping a build folder in Time Machine"
        case .unit(let l): return l.reportDoing
        case .rule: return "Running something cooler every time"
        }
    }
    var reportLine: String {
        switch self {
        case .cooled(let c): return "Slowing \(c.reportSubject)"
        case .backup: return "Time Machine skips a build folder"
        case .rule: return "Slowing something on Always cooler"
        case .unit(let l): return l.reportLine
        case .sync, .chrome, .agent: return line
        }
    }
    var detail: String {
        switch self {
        case .cooled(let c):
            if c.toolsOf != nil {
                if c.toolsReleasing { return "Going back to full speed: macOS kept \(c.toolsRunning == 1 ? "one" : "\(c.toolsRunning)") slow for now, and Cool Head keeps trying." }
                if c.programsOnly { return c.toolsRunning == 0 ? "None of them is still running." : "They're still working, just more slowly, since \(Fmt.time(c.since)), and so is what they start." }
                return c.toolsRunning == 0 ? "None of them is working hard now. Any that starts working hard runs cooler too, until you speed them up."
                    : "They're still working, just more slowly, since \(Fmt.time(c.since)), and so is what they start."
            }
            if c.capLevel != nil { return "Limited since \(Fmt.time(c.since)). Full speed while it plays sound, records, or downloads." }
            return "It's still working, just more slowly, since \(Fmt.time(c.since))."
        case .sync(let s): return due ? "Resume it from its menu bar icon, then press Resumed."
                                      : "We'll remind you to resume at \(Fmt.time(s.until)). Resume it from its menu bar icon."
        case .chrome: return "Chrome only applies it when an organization manages this Mac, so it does nothing here, and it makes Chrome say it's \u{201C}managed by your organization\u{201D}. Removing it changes nothing else."
        case .agent(let a): return "\(a.label) does not start by itself, even after a restart. Turning it back on starts it now if it's set to."
        case .backup(let p): return "It's build output, so it is not backed up. Backing it up again makes the next backup larger. \((p as NSString).abbreviatingWithTildeInPath)"
        case .unit(let l): return l.detail
        case .rule(let c, _, true) where c.fullSpeed:
            return "Just for now: back to \((c.capLevel ?? .cooler).name) the next time it starts, or as soon as you move the slider."
        case .rule(let c, _, false):
            return c.capLevel != nil ? "Just this once: back to normal the next time it starts. Full speed while it plays sound, records, or downloads."
                                     : "Just this once: back to normal the next time it starts. It's still working, just more slowly."
        case .rule(let c, let app, _) where c.capLevel != nil:
            return (app ? "Every time you switch away from it, as you chose. Full speed again the moment you switch to it"
                        : "Every time it runs, as you chose. Full speed") + ", and while it plays sound, records, or downloads."
        case .rule(_, let app, _): return app ? "Every time you switch away from it, as you chose. Full speed again the moment you switch to it."
                                           : "Every time it runs, as you chose. It's still working, just more slowly."
        }
    }
    var undo: (title: String, icon: String) {
        switch self {
        case .cooled: return ("Back to full speed", "hare")
        case .sync: return ("I resumed it", "checkmark")
        case .chrome: return ("Remove the limit", "xmark")
        case .agent: return ("Turn it back on", "power")
        case .backup: return ("Back it up again", "arrow.uturn.backward")
        case .unit(let l): return (l.undoTitle, l.undoIcon)
        case .rule: return ("Back to full speed until it quits", "hare")
        }
    }
    /// The undo, as a button on the line itself, so it's one click and nobody has to work out that the line opens
    /// first. It names what it does, not a general "Restore", in a few words so the line keeps its room.
    /// A sync app can't be resumed from here, so its button says it was.
    var button: String {
        switch self {
        case .cooled: return "Speed up"
        case .sync: return "I resumed it"
        case .chrome: return "Remove limit"
        case .agent: return "Turn on"
        case .backup: return "Back it up"
        case .unit(let l): return l.button
        case .rule: return "Speed up for now"
        }
    }
}

/// Everything Cool Head is holding back, one line each at the top of the panel, in one frosted frame: a click opens a
/// line for more, with its button to undo it. Undo lives here, never on the Settings page or in the right-click menu.
struct FrozenList: View {
    /// Once a rule is slowing something: two frosted boxes, each under its own heading. Just this once first, since
    /// those need more attention than what someone set up to happen every time.
    @ViewBuilder static func groups(_ items: [FrozenItem], watcher: Watcher) -> some View {
        let once = items.filter { !$0.isRule }, every = items.filter(\.isRule)
        let allSlowed = once.allSatisfy { if case .cooled = $0 { return true }; return false }
        VStack(alignment: .leading, spacing: 8) {
            ForEach([(once, "Just this once", "clock", allSlowed ? "Until it quits or you change it" : "Until you undo it"),
                     (every, "Every time", "repeat", "Each time it runs, until you change it")], id: \.1) { group, title, icon, hint in
                if !group.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: icon).font(.caption.weight(.bold))
                        Text(title).font(.callout.weight(.semibold))
                        Text(hint).font(.caption).foregroundStyle(Ink.muted)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).padding(.top, group.first?.id == items.first?.id ? 0 : 6)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(group.enumerated()), id: \.element.id) { i, item in
                            if i > 0 { Divider().opacity(0.6).padding(.horizontal, FrozenList.inset) }
                            FrozenLine(item: item, watcher: watcher, inset: FrozenList.inset, top: i == 0 ? 26 : 0, bottom: i == group.count - 1 ? FrozenList.foot : 0)
                        }
                    }
                    .frozen()
                }
            }
        }
    }

    let watcher: Watcher
    @ObservedObject private var tools = Tools.shared
    /// Folded to one frosted line with a count until clicked, and closed when a card opens, so it takes little room. A
    /// labelled line, not an icon in the top row: these are changes Cool Head made, such as Chrome's limit, which makes
    /// Chrome say it's managed, so they stay easy to notice.
    @ObservedObject private var focus = PanelFocus.shared
    var open: Bool { focus.open == PanelFocus.onHold }
    /// The lines' text in from the frost's sides: inside the section's own margin, a little less than on the panel, so
    /// the words keep the width they had.
    static let inset: CGFloat = 24
    /// Room below the last line, past the frost's foot: its haze and specks reach about 25 points up, so the words sit
    /// clear of them, 28 points up (8 of the line's own and 20 more; 32 in the single list), the same with Whimsy on or off so switching it never
    /// moves the page. At 10 more, the last line's words in dark mode measured as low as 1:1 where the frost lay behind
    /// them (1 December 2026).
    static let foot: CGFloat = 20

    var body: some View {
        let items = FrozenItem.all(watcher)
        let rows = VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                if i > 0 { Divider().opacity(0.6).padding(.horizontal, FrozenList.inset) }
                // the same margin above the first line and below the last, so the lines sit centered in the frame.
                // The margin is inside each line, so a click anywhere in the frame opens the line it's beside, and the
                // whole area is the target
                FrozenLine(item: item, watcher: watcher, inset: FrozenList.inset, top: i == 0 ? 26 : 0, bottom: i == items.count - 1 ? FrozenList.foot + 4 : 0)
            }
        }
        // one titled section: the frosted lines, then Report a problem, outside the lines but inside the section, whose
        // form opens under it, within the section
        if !open {
            // the words on a dark band, like the lines' own buttons, so they read clearly over the frost; the count on
            // the frost alone was too low in contrast to read
            HStack(spacing: 8) {
                Image(systemName: "snowflake").font(.callout.weight(.semibold))
                FrozenTitle(count: items.count, open: false)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.6)))
            .environment(\.colorScheme, .dark)
            .padding(.horizontal, FrozenList.inset - 8).padding(.vertical, 16)
            .frozen()
            .contentShape(Rectangle())
            .onTapGesture { Tools.closeAll(watcher); focus.toggle(PanelFocus.onHold) }
            .hoverHighlight(true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Shows what Cool Head is slowing, limiting, pausing, or has turned off")
        } else {
        VStack(alignment: .leading, spacing: 10) {
            FrozenTitle(count: items.count, open: true).padding(.horizontal, 8).padding(.top, 4)
                .contentShape(Rectangle())
                .onTapGesture { focus.toggle(PanelFocus.onHold) }
            if items.contains(where: \.isRule) {
                FrozenList.groups(items, watcher: watcher)
            } else {
                rows.frozen()
            }
            FrozenReportButton(watcher: watcher, count: items.count)
            if tools.reportAboutHeld { ProblemView(watcher: watcher, inline: true) { tools.reportAboutHeld = false } }
        }
        .padding(6)
        // the section takes the frost's colors at its edge, so the button and form read as part of it
        .background(RoundedRectangle(cornerRadius: 13).fill(IceTint.color.opacity(0.12)))
        .background(RoundedRectangle(cornerRadius: 13).fill(Ink.card))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Frozen.ice.opacity(0.55), lineWidth: 1))
        }
    }
}

/// What a script or command-line tool is, in two or three short paragraphs under a small heading (see Provenance): what it
/// does and whether anything needs it, where it came from, and a safety line only where there is something to flag.
struct ProgramStory: View {
    let paragraphs: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            Text("ABOUT THIS PROGRAM").font(.caption2.weight(.bold)).tracking(0.5).foregroundStyle(Ink.muted)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, p in
                Text(p).font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
        }
    }
}

/// Nerdy stuff, open: the details in a small terminal, green on near-black in light and dark mode alike, with scan
/// lines, and Copy in its title bar: a bit of fun, as Managed by Cool Head has its frost. The dots are dim, so they
/// don't pass for a window's buttons. A click anywhere on it copies the details, which is what people open it to do,
/// so the whole pane is the button; no cursor, since nothing can be typed here.
struct TerminalPane: View {
    /// Its title bar: "nerdy stuff" for Nerdy stuff, "Terminal" for a command in a guide, "Path" for a folder's path in one.
    var title = "nerdy stuff"
    var hint = "Copies the details."
    let lines: [String]
    let copied: Bool
    let copy: () -> Void
    static let screen = Color(red: 0.035, green: 0.065, blue: 0.045)
    static let phosphor = Color(red: 0.45, green: 0.95, blue: 0.56)
    /// The border's flash on a click (see CopyFlash), so the copy shows when the title bar's Copy is scrolled out of view.
    @State private var flash = CopyFlash.State()
    /// Whether the flash's clock is running: set by a click, cleared by the `.task` below when the flash is over, so the pane
    /// is not redrawn every frame at rest.
    @State private var flashing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The card's own scheme; the pane itself is dark in both, set below for what is inside it.
    @Environment(\.colorScheme) private var cardScheme

    private func click() {
        flash.click(at: ProcessInfo.processInfo.systemUptime)
        flashing = true
        copy()
    }

    /// What restarts the wait for the end of the flash: a click, or Reduce Motion turning on or off (which changes how long it lasts).
    private struct FlashKey: Equatable { let click: Double; let reduceMotion: Bool }
    private var flashKey: FlashKey { FlashKey(click: flash.lastClick ?? -1, reduceMotion: reduceMotion) }

    /// The strength of the flash now: 1 at the click, 0 when it is over.
    private func flashStrength() -> Double {
        flash.strength(now: ProcessInfo.processInfo.systemUptime, reduceMotion: reduceMotion)
    }

    /// The border: resting, or flashing after a click; its clock runs only while it flashes.
    private var flashBorder: some View {
        TimelineView(.animation(paused: !flashing)) { _ in
            let s: Double = flashStrength()
            let color: Color = TerminalPane.phosphor.opacity(CopyFlash.borderOpacity(strength: s))
            let glowColor: Color = TerminalPane.phosphor.opacity(0.55 * s)
            let glowRadius: CGFloat = CGFloat(CopyFlash.glow(strength: s, reduceMotion: reduceMotion))
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(color, lineWidth: CGFloat(CopyFlash.borderWidth(strength: s)))
                .shadow(color: glowColor, radius: glowRadius)
        }
        .allowsHitTesting(false)
    }

    /// A dark underlay behind the pane on a light card, where green alone barely shows; nothing at all on a dark card.
    @ViewBuilder private var flashUnderlay: some View {
        if cardScheme == .light {
            TimelineView(.animation(paused: !flashing)) { _ in
                let s: Double = flashStrength()
                let opacity: Double = CopyFlash.underlayOpacity(strength: s, lightCard: true)
                let blur: CGFloat = CGFloat(CopyFlash.underlayBlurRadius(reduceMotion: reduceMotion))
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.black.opacity(opacity))
                    .padding(-2)
                    .blur(radius: blur)
            }
            .allowsHitTesting(false)
        }
    }

    /// Waits until the flash is over, then stops the clock. Cancelled by a newer click or a change of Reduce Motion (the key), so
    /// the newer wait owns the clock. It waits in short steps while the flash is still on, so a wait that ends just as a new
    /// click arrives (a sleep can return normally though cancelled) never stops the clock under the new flash.
    @MainActor private func waitOutFlash() async {
        guard flash.lastClick != nil else { return }
        do {
            while flash.isFlashing(now: ProcessInfo.processInfo.systemUptime, reduceMotion: reduceMotion) {
                try await Task.sleep(for: .milliseconds(100))
            }
            try Task.checkCancellation()
            flashing = false
        } catch {
            // cancelled: the newer wait owns the clock
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.white.opacity(0.16)).frame(width: 7, height: 7) }
                Text(title).font(.system(size: 10, design: .monospaced)).foregroundStyle(Color.white.opacity(0.45)).padding(.leading, 4)
                Spacer(minLength: 0)
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "square.on.square")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(TerminalPane.phosphor.opacity(0.85))
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(Color.white.opacity(0.06))
            VStack(alignment: .leading, spacing: 3) {
                // the slots' headings in bold; by position, since two lines may read the same
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(l).fontWeight(NerdyStuff.headings.contains(l) || l == NerdyStuff.plainHeading ? .bold : .regular)
                }
            }
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(TerminalPane.phosphor)
            .fixedSize(horizontal: false, vertical: true)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                // faint scan lines, every third point
                Canvas { ctx, size in
                    var y: CGFloat = 0
                    while y < size.height {
                        ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.035)))
                        y += 3
                    }
                }
            )
        }
        .background(TerminalPane.screen)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(flashBorder)
        .background(flashUnderlay)
        // the clock stops once the flash is over, after the frame that draws the resting border; see waitOutFlash
        .task(id: flashKey) { await waitOutFlash() }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture(perform: click)
        .onHover { h in if h { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
        .help(copied ? "Copied" : "Click to copy the details")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(copied ? "Copied." : hint)
        .accessibilityAction(.default, click)
    }
}

/// The section's title: what these are, and how many, with a chevron that folds or opens it.
struct FrozenTitle: View {
    let count: Int
    var open = true
    var body: some View {
        HStack(spacing: 6) {
            // not "On hold", which could read as turned off when several are only slowed or limited
            Text("Managed by Cool Head").font(.callout.weight(.semibold))
            // folded, the count is dark on white, to read at a glance over the frost
            Text("\(count)").font(.caption.weight(.bold)).monospacedDigit()
                .foregroundStyle(open ? Ink.text : Color.black)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Capsule().fill(open ? Frozen.ice.opacity(0.3) : Color.white.opacity(0.92)))
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .rotationEffect(.degrees(open ? 90 : 0))
        }
        .foregroundStyle(Ink.text)
        .accessibilityElement(children: .combine)
    }
}

/// One line: its undo as a button on the line, one click, and what it is and since when, always shown: the section is
/// the only thing open, so there's room. Every undo puts things back as they were and can be redone from the card, so
/// it asks nothing first.
struct FrozenLine: View {
    let item: FrozenItem
    let watcher: Watcher
    /// How far the text sits in from the frost's sides.
    var inset: CGFloat = 30
    /// Extra room above and below: the frame's own margin for the first and last line.
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    @State private var failed: String?
    /// With Whimsy on the lines sit on the frost, where a reminder that's due is in the deeper orange that reads there;
    /// with it off, on a plain card, its words are in ink and only its icon is orange (Phil, 1 December 2026: the deeper
    /// orange looks brownish on the plain card and orange on the frost).
    @AppStorage(Whimsy.key) private var whimsy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // the headline has the line's whole width, so it's never cut short (25 November 2026: beside the switch,
            // "Busy Test is running slow and steady while you aren't using it" lost its middle)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: item.icon).frame(width: 18)
                    .foregroundStyle(item.due ? (whimsy ? Ink.warnOnFrost : Ink.warnText) : Ink.text)
                    // on the frost, a due line's icon on a disc of the ice's color: a corner fern can reach under it
                    .background { if whimsy && item.due { Circle().fill(IceTint.color).padding(-2) } }
                Text(item.line).font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                // an app's tools run cooler together have no limit: one button puts them back
                if item.cooledItem == nil || item.cooledItem?.toolsOf != nil {
                    Button(item.button) { undo() }
                        .buttonStyle(IceButton()).font(.subheadline)
                        .fixedSize()
                        .help(item.undo.title)
                }
            }
            .foregroundStyle(item.due && whimsy ? Ink.warnOnFrost : Ink.text)
            // every word in full-strength ink, over the lighter glass (25 November 2026: hard to read over the frost)
            Text(item.detail).font(.caption).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            keep
            // from Barely running to Full speed, either way at once
            if let c = item.cooledItem, c.toolsOf == nil {
                LimitGauge(offer: CPUCap.Offer(current: c.level, suggested: c.level, now: nil, app: true), words: false, onIce: true) { level in
                    // a pick that didn't take says so, which also puts the slider back on its level
                    switch watcher.setLimit(c, level: level) {
                    case .failed(let why): failed = "That did not work: \(why)."
                    case .gone: failed = "It already quit, so nothing changed."
                    case .done: failed = nil
                    }
                }
                .padding(.vertical, 2)
            }
            if let f = failed {
                // on the frost, on a band of the ice's own color: as the last line it sits over the frost's specks and the
                // haze at its foot, which left it about 2.7:1 in dark mode (measured 1 December 2026). The band reaches past
                // the words without taking room, so the line is the same size with Whimsy on or off
                Text(f).font(.caption).foregroundStyle(whimsy ? Ink.warnOnFrost : Ink.warnText).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background { if whimsy { RoundedRectangle(cornerRadius: 5).fill(IceTint.color) } }
                    .padding(.horizontal, -5).padding(.vertical, -2)
            }
        }
        .padding(.horizontal, inset).padding(.top, 8 + top).padding(.bottom, 8 + bottom)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Something slowed: the slider is its only range, and Just this once | Every time on a row of its own under the
    /// words says whether it's kept for next time. On its own row (25 November 2026), so the headline keeps the line's
    /// whole width; drawn for the frost (FrostSwitch), since macOS's own switch showed its chosen half only faintly on
    /// the ice. A checkbox, a move button, and a menu were each rendered and set aside (notes/cpu-cap.md).
    @ViewBuilder var keep: some View {
        if let c = item.cooledItem, c.rule != nil || c.trustKey != nil {
            FrostSwitch(every: item.everyTime) { on in set(c, on) }.padding(.top, 2)
        }
    }

    func set(_ c: Watcher.CooledItem, _ on: Bool) {
        if case .failed(let why) = watcher.setEveryTime(c, on) { failed = "That did not work: \(why)." }
    }

    func undo() {
        switch item {
        case .cooled(let c): if case .failed(let why) = watcher.restore(c) { failed = "That did not work: \(why)." }
        case .sync(let s): watcher.syncResumed(s.name)
        case .chrome: if !watcher.removeChromeLimit() { failed = "That did not work: Chrome's settings did not change." }
        case .agent(let a): if !watcher.turnOnAgent(a) { failed = "That did not work: macOS did not turn it back on." }
        case .backup(let p): if !watcher.backUpAgain(p) { failed = "That did not work: Time Machine's setting did not change." }
        case .unit(let l): if case .failed(let why) = watcher.releaseUnit(l) { failed = "That did not work: \(why)." }
        case .rule(let c, _, _): if case .failed(let why) = watcher.speedUpForNow(c) { failed = "That did not work: \(why)." }
        }
    }
}

/// Report a problem, once, for everything held back, instead of under each line; the form then starts by asking which
/// one, which keeps each line uncluttered. One wide button, text and icon together, not a row: it's related to the
/// lines, but it doesn't read as another thing held back.
struct FrozenReportButton: View {
    let watcher: Watcher
    /// How many things are held back, so one reads "this", not "one of these".
    let count: Int
    @ObservedObject private var tools = Tools.shared
    var body: some View {
        Button {
            let open = !tools.reportAboutHeld
            Tools.closeAll(watcher)
            withAnimation(.easeOut(duration: 0.15)) { tools.reportAboutHeld = open }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.bubble")
                Text(count == 1 ? "Report a problem with this" : "Report a problem with one of these")
                Image(systemName: tools.reportAboutHeld ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
        }
        .buttonStyle(IceButton(tinted: true)).font(.subheadline)
        .accessibilityValue(tools.reportAboutHeld ? "Open" : "Closed")
    }
}

/// A choice as a field that opens in place to a list, the chosen one ticked: cleaner than radio buttons, and every
/// choice shows at once when open, in a more modern style than a column of radio buttons.
struct SelectField: View {
    let options: [String]
    @Binding var selection: String
    @State private var open: Bool
    init(options: [String], selection: Binding<String>, open: Bool = false) {
        self.options = options; _selection = selection; _open = State(initialValue: open)
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        VStack(spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.12)) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(selection).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Ink.muted)
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Divider()
                ForEach(options, id: \.self) { o in
                    Choice(text: o, on: o == selection) {
                        selection = o
                        withAnimation(.easeOut(duration: 0.12)) { open = false }
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .font(.callout)
        .foregroundStyle(Ink.text)
        .background(shape.fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(shape.strokeBorder(open ? Ink.accent.opacity(0.6) : Color.primary.opacity(0.15), lineWidth: 1))
        .clipShape(shape)
    }

    struct Choice: View {
        let text: String
        let on: Bool
        let action: () -> Void
        @State private var hovering = false
        var body: some View {
            Button(action: action) {
                HStack(spacing: 6) {
                    Text(text).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if on { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Ink.accent) }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.primary.opacity(hovering ? 0.06 : 0))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
        }
    }
}

/// A "frozen" frame for things Cool Head has cooled: frost growing in from the edges, as on a cold window, on an ice
/// tint. No snowflake symbols, which would look like Christmas decorations rather than cold and frozen. All vector
/// lines, drawn from a fixed pattern, so it looks the same every time and costs almost nothing.
struct Frozen: ViewModifier {
    static let ice = Color(red: 0.55, green: 0.82, blue: 1.0)
    @AppStorage(Whimsy.key) private var whimsy = false

    /// With Whimsy off, a plain card like any other: the Managed by Cool Head heading says these are held.
    /// The switch changes only what is behind and around the lines, never the lines themselves, so they keep their own
    /// state (a failed action's message, say) when Whimsy is turned on or off.
    func body(content: Content) -> some View {
        content
            .background {
                if whimsy {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(IceTint.color)
                        Frost().clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                } else {
                    RoundedRectangle(cornerRadius: 10).fill(Ink.card)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(whimsy ? Color(red: 0.70, green: 0.88, blue: 1.0).opacity(0.9) : Ink.edge, lineWidth: 1)
            }
    }
}

extension View { func frozen() -> some View { modifier(Frozen()) } }

/// Pale ice blue, still deep enough in light mode for white frost to show, and a deep slate in dark mode: both
/// lightened or deepened (25 November 2026) so the words over them have more contrast.
enum IceTint {
    static let color = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.20, green: 0.30, blue: 0.40, alpha: 1)
            : NSColor(srgbRed: 0.72, green: 0.85, blue: 0.97, alpha: 1)
    })
}

/// This once | Every time, drawn for the frost rather than macOS's own switch: on the ice, macOS's chosen half was only
/// faintly lighter than the other in dark mode. The chosen side is a solid tile that slides across, in full ink, with
/// the icon of the heading the line sits under (a clock for Just this once, two arrows for Every time).
struct FrostSwitch: View {
    let every: Bool
    let set: (Bool) -> Void
    @Namespace private var space
    /// With Whimsy off, on a plain card: the panel's own pale blue track, and the chosen side in white with the blue
    /// edge every control has, so it stands out by more than its weight.
    @AppStorage(Whimsy.key) private var whimsy = false
    static let track = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.08, green: 0.13, blue: 0.19, alpha: 0.55)
            : NSColor(srgbRed: 0.25, green: 0.42, blue: 0.62, alpha: 0.16)
    })
    static let thumb = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.40, green: 0.53, blue: 0.67, alpha: 1)
            : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    })
    var body: some View {
        HStack(spacing: 0) {
            side(false, "Just this once", "clock")
            side(true, "Every time", "repeat")
        }
        .padding(2)
        .background(Capsule().fill(whimsy ? FrostSwitch.track : Ink.tint))
        .overlay(Capsule().strokeBorder(whimsy ? Color.primary.opacity(0.14) : Ink.tintEdge, lineWidth: 1))
        .fixedSize()
        .accessibilityElement(children: .contain).accessibilityLabel("Keep it")
        .help("Just this once: back to normal the next time it starts. Every time: the same each time it runs.")
    }
    func side(_ value: Bool, _ title: String, _ icon: String) -> some View {
        let chosen = every == value
        return Button { if !chosen { withAnimation(.easeInOut(duration: 0.2)) { set(value) } } } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption.weight(.semibold)).accessibilityHidden(true)
                Text(title)
            }
            .font(.subheadline.weight(chosen ? .semibold : .regular))
            .foregroundStyle(Color.primary.opacity(chosen ? 1 : 0.72))
            .padding(.horizontal, 10).padding(.vertical, 3.5)
            .background {
                if chosen {
                    Capsule().fill(whimsy ? FrostSwitch.thumb : Ink.card)
                        .overlay { if !whimsy { Capsule().strokeBorder(Ink.tintEdge, lineWidth: 1) } }
                        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 0.5)
                        .matchedGeometryEffect(id: "chosen", in: space)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A button on the frosted frame: a pale backing, so it has better contrast and stands out from the ice instead of
/// blending into it. Lighter under the mouse, darker when pressed.
struct IceButton: ButtonStyle {
    /// Off the frost (Report a problem, under it): the frost's tint and edge, so it reads as part of the same section.
    var tinted = false
    func makeBody(configuration: Configuration) -> some View { Tile(configuration: configuration, tinted: tinted) }
    struct Tile: View {
        let configuration: ButtonStyleConfiguration
        let tinted: Bool
        @State private var hovering = false
        @AppStorage(Whimsy.key) private var whimsy = false
        @Environment(\.isEnabled) private var enabled
        /// With Whimsy off there is no frost to match: the panel's own colors and 3:1 edge, at the same size, so the
        /// card does not reflow when Whimsy changes; dimmed when disabled, as the panel's buttons are.
        @ViewBuilder var body: some View {
            let shape = RoundedRectangle(cornerRadius: 6)
            let wash = configuration.isPressed ? 0.5 : hovering ? 0.85 : 0.7
            configuration.label
                .foregroundStyle(Ink.text)
                .padding(.horizontal, 9).padding(.vertical, 3.5)
                .background(shape.fill(!whimsy ? AnyShapeStyle(configuration.isPressed ? Ink.tintPressed : hovering && enabled ? Ink.tintHover : Ink.tint)
                                        : tinted ? AnyShapeStyle(IceTint.color.opacity(wash * 0.5)) : AnyShapeStyle(Color(nsColor: .controlBackgroundColor).opacity(wash))))
                .overlay(shape.strokeBorder(!whimsy ? Ink.tintEdge : tinted ? Frozen.ice.opacity(0.7) : Color.primary.opacity(0.12), lineWidth: 1))
                .opacity(enabled ? 1 : 0.5)
                .contentShape(shape)
                .onHover { hovering = $0 }
        }
    }
}

/// Frost on a cold window, as people know it: a frosted rim hugging the edges of the glass, thickest in the corners
/// and fading through a soft, uneven inner edge into clear glass, with a few feather-like crystals reaching in and
/// some sparkles. Vector shapes from a fixed pattern, so it never shimmers and costs almost nothing.
struct Frost: View {
    var style = FrostStyle.current
    @ObservedObject private var focus = PanelFocus.shared
    var body: some View {
        // drawn anew whenever the row's size changes: a row that grew as the panel opened kept the frost drawn for its
        // first, shorter size, with its bottom edge across the middle, until On hold was folded and opened again;
        // and each time the panel opens: after closing and reopening it quickly, the frost again stopped short of
        // the row's bottom
        GeometryReader { g in
            frost.id("\(Int(g.size.width))x\(Int(g.size.height))-\(focus.opened)")
        }
    }

    var frost: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            var seed: UInt64 = style.seed
            func rnd() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            let phases = (0..<4).map { _ in rnd() * 6.28 }
            // smooth, uneven variation along the edge, 0 to 1
            func wobble(_ s: CGFloat) -> CGFloat {
                // long drifts plus smaller bumps, so the frost line rises and dips along each side
                let v = 0.4 * sin(s * 0.05 + phases[3]) + 0.3 * sin(s * 0.17 + phases[0]) + 0.2 * sin(s * 0.43 + phases[1]) + 0.1 * sin(s * 1.07 + phases[2])
                return (v + 1) / 2
            }
            // closeness to the nearest corner, 1 at the corner, 0 beyond `reach`
            func cornerness(_ x: CGFloat, _ y: CGFloat, reach: CGFloat) -> CGFloat {
                let d = min(hypot(x, y), hypot(w - x, y), hypot(x, h - y), hypot(w - x, h - y))
                return max(0, 1 - d / reach)
            }
            // the inner edge of a frost band: walk round the rectangle, pushing inward by an uneven amount
            func band(base: CGFloat, vary: CGFloat, corner: CGFloat, bottomExtra: CGFloat) -> Path {
                var pts: [CGPoint] = []
                let step: CGFloat = 3
                var s: CGFloat = 0
                func add(_ x: CGFloat, _ y: CGFloat, _ nx: CGFloat, _ ny: CGFloat) {
                    let c = cornerness(x, y, reach: 34)
                    let extra = ny < 0 ? bottomExtra : 0                    // frost settles thicker at the bottom
                    let d = base + vary * wobble(s) + corner * c * c + extra
                    pts.append(CGPoint(x: x + nx * d, y: y + ny * d))
                    s += step
                }
                var x: CGFloat = 0, y: CGFloat = 0
                while x < w { add(x, 0, 0, 1); x += step }
                while y < h { add(w, y, -1, 0); y += step }
                while x > 0 { add(x, h, 0, -1); x -= step }
                while y > 0 { add(0, y, 1, 0); y -= step }
                var p = Path(CGRect(origin: .zero, size: size))
                // a smooth curve through the midpoints, so the edge is soft rather than jagged
                guard pts.count > 2 else { return p }
                let mid = { (a: CGPoint, b: CGPoint) in CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
                p.move(to: mid(pts[pts.count - 1], pts[0]))
                for i in 0..<pts.count { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % pts.count]), control: pts[i]) }
                p.closeSubpath()
                return p
            }
            let even = FillStyle(eoFill: true)
            // blurred, so the frost fades into the glass instead of stepping like a contour map
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 3))
                layer.fill(band(base: 8, vary: 11, corner: 24, bottomExtra: 6), with: .color(.white.opacity(0.32)), style: even)   // haze
                layer.fill(band(base: 4, vary: 8, corner: 18, bottomExtra: 3), with: .color(.white.opacity(0.5)), style: even)
            }
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 0.8))
                layer.fill(band(base: 2, vary: 6, corner: 12, bottomExtra: 2), with: .color(.white.opacity(0.92)), style: even) // the rim
            }

            // fern frost: a gently curving stem with side branches that alternate and shorten toward the tip, each
            // branch feathered with fine barbs, as frost grows across a cold pane
            func feather(_ from: CGPoint, _ angle: CGFloat, _ length: CGFloat, into path: inout Path) {
                let n = max(2, Int(length / 1.4))
                var p = from
                path.move(to: p)
                for i in 0..<n {
                    let t = CGFloat(i) / CGFloat(n)
                    let next = CGPoint(x: p.x + cos(angle) * 1.4, y: p.y + sin(angle) * 1.4)
                    path.addLine(to: next)
                    if i > 0 {
                        let barb = (1 - t) * length * 0.36 + 0.6
                        for side in [-1.0, 1.0] as [CGFloat] {
                            let ba = angle + side * 0.7
                            path.move(to: next)
                            path.addLine(to: CGPoint(x: next.x + cos(ba) * barb, y: next.y + sin(ba) * barb))
                            path.move(to: next)
                        }
                    }
                    p = next
                }
            }
            func fern(from: CGPoint, angle: CGFloat, length: CGFloat, curl: CGFloat, opacity o: Double = 1) {
                var stem = Path(), branches = Path()
                let n = Int(length / 1.6)
                var p = from, a = angle
                stem.move(to: p)
                for i in 0..<n {
                    let t = CGFloat(i) / CGFloat(n)
                    a += curl / CGFloat(n)
                    let next = CGPoint(x: p.x + cos(a) * 1.6, y: p.y + sin(a) * 1.6)
                    stem.addLine(to: next)
                    if i % 2 == 1 && t < 0.94 {
                        for side in [-1.0, 1.0] as [CGFloat] {
                            let len = ((1 - t) * length * 0.4 + 2) * (0.7 + rnd() * 0.3)
                            feather(next, a + side * (0.7 + rnd() * 0.25), len, into: &branches)
                        }
                    }
                    p = next
                }
                ctx.drawLayer { glow in
                    glow.addFilter(.blur(radius: 1.4))
                    glow.stroke(branches, with: .color(.white.opacity(0.55 * o)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                }
                ctx.stroke(branches, with: .color(.white.opacity(0.8 * o)), style: StrokeStyle(lineWidth: 0.5, lineCap: .round))
                ctx.stroke(stem, with: .color(.white.opacity(0.95 * o)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
            }
            // ferns grow all along the edges, more and longer in the corners, and one or two reach further in, as ice
            // builds up most in a window's corners. Placed from the style's own seed, so the pattern looks random but
            // is the same every time it's drawn. The bottom edge and its corners keep their ferns short, where text sits: a corner
            // fern at full length reached the last line's first words.
            let st = style
            let scale = min(1, h / 90)
            func range(_ r: ClosedRange<CGFloat>) -> CGFloat { r.lowerBound + rnd() * (r.upperBound - r.lowerBound) }
            // along each edge: (start, end, inward angle, whether it's the bottom)
            let edges: [(CGPoint, CGPoint, CGFloat, Bool)] = [
                (CGPoint(x: 0, y: 2), CGPoint(x: w, y: 2), .pi / 2, false),          // top, growing down
                (CGPoint(x: w - 2, y: 0), CGPoint(x: w - 2, y: h), .pi, false),      // right, growing left
                (CGPoint(x: w, y: h - 2), CGPoint(x: 0, y: h - 2), -.pi / 2, true),  // bottom, growing up
                (CGPoint(x: 2, y: h), CGPoint(x: 2, y: 0), 0, false),                // left, growing right
            ]
            for (a, b, inward, bottom) in edges {
                let len = hypot(b.x - a.x, b.y - a.y)
                var d = st.edgeSpacing * rnd()
                while d < len {
                    let t = d / len
                    let corner = min(t, 1 - t) * len < 26
                    if !corner {
                        let pt = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                        // hug the edge: lean well over to one side or the other
                        let lean = (rnd() < 0.5 ? -1 : 1) * (0.5 + rnd() * 0.6)
                        let l = range(st.edgeLength) * (bottom ? 0.6 : 1) * max(scale, 0.6)
                        fern(from: pt, angle: inward + lean, length: l, curl: (rnd() - 0.5) * st.curl)
                    }
                    d += st.edgeSpacing * (0.5 + rnd())
                }
            }
            // the corners, where frost gathers: several ferns fanning out from each
            let q: CGFloat = .pi / 4
            let corners: [(CGFloat, CGFloat, CGFloat, Bool)] = [(3, 3, q, false), (w - 3, 3, 3 * q, false), (w - 3, h - 3, -3 * q, true), (3, h - 3, -q, true)]
            for (cx, cy, diag, bottom) in corners {
                for k in 0..<st.cornerFerns {
                    let fan: CGFloat = CGFloat(k) / CGFloat(max(st.cornerFerns - 1, 1)) - 0.5
                    let spread: CGFloat = fan * 1.3 + (rnd() - 0.5) * 0.3
                    fern(from: CGPoint(x: cx + (rnd() - 0.5) * 6, y: cy + (rnd() - 0.5) * 6), angle: diag + spread,
                         length: range(st.cornerLength) * scale * (bottom ? 0.55 : 1), curl: (rnd() - 0.5) * st.curl)
                }
            }
            // one or two that reach further in, from the sides or the top (never the bottom, where text sits)
            for _ in 0..<st.reachers {
                let side = rnd()
                let (pt, inward): (CGPoint, CGFloat) = side < 0.35 ? (CGPoint(x: 2, y: h * (0.2 + rnd() * 0.5)), 0)
                    : side < 0.7 ? (CGPoint(x: w - 2, y: h * (0.2 + rnd() * 0.5)), .pi)
                    : (CGPoint(x: w * (0.15 + rnd() * 0.7), y: 2), .pi / 2)
                let along = (rnd() < 0.5 ? -1 : 1) * (0.35 + rnd() * 0.4)
                fern(from: pt, angle: inward + along, length: st.reachLength * (0.8 + rnd() * 0.4) * max(scale, 0.7), curl: (rnd() - 0.5) * st.curl * 1.5)
            }
            // one or two wild ferns, placed by hand along an edge away from the corners, fading a little so text over
            // them stays readable
            for f in st.wild {
                let (pt, inward): (CGPoint, CGFloat) = switch f.edge {
                case .top: (CGPoint(x: w * f.at, y: 2), .pi / 2)
                case .left: (CGPoint(x: 2, y: h * f.at), 0)
                case .right: (CGPoint(x: w - 2, y: h * f.at), .pi)
                }
                fern(from: pt, angle: inward + f.lean, length: f.length * max(scale, 0.75), curl: f.curl, opacity: 0.75)
            }
            // texture: fine needles and specks of frost scattered through the frosted rim, densest in the corners
            for _ in 0..<st.grain {
                let e = rnd()
                var pt: CGPoint
                let depth = pow(rnd(), 1.6) * 18
                if e < 0.3 { pt = CGPoint(x: rnd() * w, y: 2 + depth) }
                else if e < 0.55 { pt = CGPoint(x: rnd() * w, y: h - 2 - depth * 1.2) }
                else if e < 0.78 { pt = CGPoint(x: 2 + depth, y: rnd() * h) }
                else { pt = CGPoint(x: w - 2 - depth, y: rnd() * h) }
                if rnd() < 0.55 {
                    let a = rnd() * .pi, l = 1.5 + rnd() * 3.5
                    var needle = Path()
                    needle.move(to: CGPoint(x: pt.x - cos(a) * l / 2, y: pt.y - sin(a) * l / 2))
                    needle.addLine(to: CGPoint(x: pt.x + cos(a) * l / 2, y: pt.y + sin(a) * l / 2))
                    ctx.stroke(needle, with: .color(.white.opacity(0.45 + rnd() * 0.35)), style: StrokeStyle(lineWidth: 0.6, lineCap: .round))
                } else {
                    let r = 0.35 + rnd() * 0.5
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.5 + rnd() * 0.4)))
                }
            }

            // sparkles near the frost: dots, and a few four-pointed glints
            for i in 0..<14 {
                let side = rnd()
                let pt = side < 0.45 ? CGPoint(x: rnd() * w, y: h - 6 - rnd() * 12)
                    : side < 0.6 ? CGPoint(x: rnd() * w, y: 4 + rnd() * 8)
                    : CGPoint(x: side < 0.8 ? 4 + rnd() * 12 : w - 4 - rnd() * 12, y: rnd() * h)
                if i % 7 == 6 {
                    let r = 1.6 + rnd() * 0.8
                    var star = Path()
                    star.move(to: CGPoint(x: pt.x, y: pt.y - r))
                    star.addQuadCurve(to: CGPoint(x: pt.x + r, y: pt.y), control: pt)
                    star.addQuadCurve(to: CGPoint(x: pt.x, y: pt.y + r), control: pt)
                    star.addQuadCurve(to: CGPoint(x: pt.x - r, y: pt.y), control: pt)
                    star.addQuadCurve(to: CGPoint(x: pt.x, y: pt.y - r), control: pt)
                    ctx.fill(star, with: .color(.white.opacity(0.95)))
                } else {
                    let r = 0.6 + rnd() * 0.9
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.9)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The frost's ferns, as a few numbers, so the pattern can be tuned without redrawing it by hand: how far apart the
/// ferns along the edges are, how long they grow, how many fan out of each corner and how long, how many reach further
/// in, and how much they curl. `seed` picks the random pattern; the same seed draws the same frost every time.
struct FrostStyle {
    var seed: UInt64
    var edgeSpacing: CGFloat
    var edgeLength: ClosedRange<CGFloat>
    var cornerFerns: Int
    var cornerLength: ClosedRange<CGFloat>
    var reachers: Int = 0
    var reachLength: CGFloat = 0
    var curl: CGFloat
    /// Fine needles and specks of frost in the rim: how many.
    var grain = 0
    /// Ferns placed by hand: which edge, how far along it (0 to 1), how far they lean off straight in, how long, and
    /// how much they curl.
    var wild: [Wild] = []
    struct Wild { enum Edge { case top, left, right }; var edge: Edge; var at: CGFloat; var lean: CGFloat; var length: CGFloat; var curl: CGFloat }

    /// The frost in use, chosen from two batches of renders: ferns fanning from the corners, short ones along the
    /// edges, the most texture, and two short wild ferns from the top. Change a number here and render to tune it.
    static let current = FrostStyle(seed: 0x1CE, edgeSpacing: 26, edgeLength: 6...14, cornerFerns: 4, cornerLength: 26...50,
                                    curl: 0.5, grain: 320,
                                    wild: [Wild(edge: .top, at: 0.3, lean: 0.6, length: 46, curl: 0.9),
                                           Wild(edge: .top, at: 0.78, lean: -0.5, length: 40, curl: -0.7)])
}

/// One option: a button with what it would cause underneath. The recommended one stands out.
struct FixRow: View {
    let fix: Fix
    let cooled: Bool
    /// A task that does more about the problem than the recommended option: its Fixes the cause tag says so when the
    /// pointer rests on it.
    var betterThanRecommended = false
    /// Why the recommended option is the recommendation (see `Card.why`), in a line under it; nil on the others.
    var why: String? = nil
    /// On a card's face (the action at the top, a row opened): only the name and the arrow on the tile, with what it
    /// does under it, as a button rather than a whole option. It presses, asks, and shows its steps or choices the same.
    var compact = false
    /// The small labels, top right or under the name: what it does about the problem on every option (see
    /// `Fix.impact`), in the text color, since the status colors never mean "click here"; then Caution, in red, for
    /// what has consequences that can't be undone or known.
    var tags: [OptionTag] {
        let symbol: String
        switch fix.impact {
        case "Fixes the cause": symbol = "checkmark.seal.fill"
        case "Helps": symbol = "arrow.down.circle.fill"
        case "Helps later": symbol = "clock.fill"
        case "Improves Cool Head": symbol = "wrench.and.screwdriver.fill"   // its makers' tools: it helps them, not this card
        default: symbol = "info.circle.fill"
        }
        var t = [OptionTag(words: fix.impact.uppercased(), symbol: symbol, color: Ink.text,
                           help: betterThanRecommended ? "This does more about the problem than the recommended option, but you do it yourself." : nil)]
        if fix.caution { t.append(OptionTag(words: "CAUTION", symbol: "exclamationmark.triangle.fill", color: .white, solid: Ink.cautionFill)) }
        return t
    }
    let run: (Fix) -> Void

    /// A picture for each kind of option, so the list scans at a glance (Fix.symbol, in CoolHeadCore, where the selftest checks it).
    var icon: String { fix.symbol(cooled: cooled) }
    /// For Pause syncing: how long, before anything happens.
    var runUntil: (Fix, Date) -> Void = { _, _ in }
    /// For the CPU limit: the level chosen on its gauge.
    var runLimit: (Fix, CPUCap.Level) -> Void = { _, _ in }
    /// Screenshots can show the choices open (COOLHEAD_SNAPSHOT_CHOICES).
    @State private var choosing = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_CHOICES"] != nil
    /// Every Caution option asks twice: the first click shows why it's risky on the option itself, and a second click
    /// within 5 seconds goes ahead; a tooltip on the label was easy to miss. The guard began with Stop and Force Quit,
    /// which end a program at once with no chance to save, so the first click warns that unsaved work will be lost and
    /// gives the person a moment to save first. A normal quit needs no guard: the app asks.
    @State private var armed = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ARMED"] != nil
    var guarded: Bool { fix.caution }
    /// What the first click says: for Stop and Force Quit, that anything unsaved goes; otherwise why it's Caution.
    var warning: String {
        fix.kind == .stop || fix.kind == .forceQuit ? "Anything unsaved will be lost." : (fix.cautionReason ?? "This cannot be undone.")
    }
    var isSyncPause: Bool { if case .pauseSync = fix.kind { return true }; return false }
    /// The times under an option that asks how long: pausing syncing, or a unit's option that offers times.
    var timeChoices: [(String, Date)] {
        if isSyncPause { return pauseChoices }
        if case .unit(let o) = fix.kind { return o.choices.map { ($0.title, $0.until) } }
        return []
    }
    /// An option with a choice under it, shown as buttons once it's pressed: how long to pause syncing, or how far to limit.
    var hasChoices: Bool { !timeChoices.isEmpty }
    /// The CPU limit's gauge, shown under its option.
    var capOffer: CPUCap.Offer? { if case .cpuCap(let o) = fix.kind { return o }; return nil }
    /// For an option that shows how: the steps, shown under it once pressed.
    var guideSteps: [String]? { if case .guide(let steps) = fix.kind { return steps }; return nil }
    @State private var showingSteps = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_STEPS"] != nil   // screenshots show the guides
    /// The guide's command copied last, by its step, so its pane says Copied.
    @State private var copiedCommand: Int? = nil
    /// 1 hour, 3 hours, and until 8pm while that is more than an hour away.
    var pauseChoices: [(String, Date)] {
        let now = Date()
        var out: [(String, Date)] = [("1 hour", now.addingTimeInterval(3600)), ("3 hours", now.addingTimeInterval(3 * 3600))]
        if let eight = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: now), eight.timeIntervalSince(now) > 3600 * 3.5 {
            out.append(("Until \(Fmt.time(eight))", eight))
        }
        return out
    }

    /// Opens something outside Cool Head: an arrow out, not along (Fix.opensElsewhere, in CoolHeadCore).
    var opensElsewhere: Bool { fix.opensElsewhere }
    /// Risky (see `Fix.caution`): its icon in red, so the risk shows at a glance; quitting an app that loses nothing isn't.
    var ends: Bool { fix.caution }

    /// Once it is already running cooler, "Back to full speed" isn't the recommendation.
    var recommended: Bool { fix.kind == .cooler && cooled ? false : fix.recommended }
    var title: String { fix.kind == .cooler && cooled ? "Back to full speed" : fix.title }
    /// The recommended option Cool Head does itself, filled with blue: its text at full strength, since dimmed white on
    /// blue measured 4.0:1, under the 4.5:1 text needs.
    var filledTile: Bool { recommended && fix.doer == .coolHead }
    var line: String { fix.kind == .cooler && cooled ? "Runs at normal speed again." : fix.consequence }

    // Each option is its own bordered tile, title and what it does inside it, with an arrow at the end: plainly a
    // button, plainly separate from the next, since options that run together don't look clickable. Every option is
    // one: what Cool Head can't do itself opens the app where it's done, or shows the steps right under it.
    var body: some View {
        if let o = capOffer { capBody(o) } else { tileBody }
    }

    /// The CPU limit: a heading and what it does, then the slider, which acts at once; not a button tile, since the
    /// slider is the one place to act and the text under it the one recommendation.
    /// The option's picture and name.
    func nameLine(wraps: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            iconView
            Text(title).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: wraps)
        }
        .fixedSize(horizontal: !wraps, vertical: false)
    }
    /// The labels in a row, top right or under the name; none while a Caution option asks for its second click.
    @ViewBuilder var tagRow: some View {
        if !armed {
            HStack(spacing: OptionTag.gap) {
                ForEach(tags, id: \.words) { t in OptionTag(words: t.words, symbol: t.symbol, color: t.color, help: t.help, onAccent: filledTile, solid: t.solid) }
            }
            .fixedSize()
        }
    }
    /// The option's picture, in line with its name: white on the filled tile, red where it's risky, else blue.
    var iconView: some View {
        Image(systemName: icon).font(.callout.weight(.semibold))
            .foregroundStyle(recommended && fix.doer == .coolHead ? Ink.onFill : ends ? Ink.alertText : Ink.accent)
    }

    func capBody(_ o: CPUCap.Offer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(Ink.accent).frame(width: 18)
                Text(fix.title).font(.body.weight(.semibold))
            }
            Text(fix.consequence).font(.callout).foregroundStyle(Ink.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            LimitGauge(offer: o) { level in runLimit(fix, level) }.padding(.top, 2)
            if recommended, let w = why {
                Rectangle().fill(Color.primary.opacity(0.2)).frame(height: 1).padding(.vertical, 3)
                Text(w).font(.callout).foregroundStyle(Ink.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.accent.opacity(0.35), lineWidth: 1))
    }

    /// What a screen reader says after the option's name: its tag, Caution, what it does, and why it's recommended.
    /// Compact, what it does is its own line under the tile, so the hint leaves it out.
    var hint: String {
        var parts: [String] = [fix.impact + "."]
        if fix.caution { parts.append("Caution.") }
        if !compact { parts.append(Fmt.plain(line)) }
        if recommended, let w = why { parts.append(w) }
        return parts.joined(separator: " ")
    }
    /// The option's arrow: out for what opens elsewhere, down while its choices or steps show, else along.
    var arrow: String {
        if opensElsewhere { return "arrow.up.right" }
        return (hasChoices && choosing) || (guideSteps != nil && showingSteps) ? "chevron.down" : "chevron.right"
    }
    /// A Caution option's first click: why it's risky, and that a second click goes ahead.
    var armedLabel: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.body).frame(width: 22)
                .foregroundStyle(filledTile ? Ink.onFill : Color.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(warning).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text("Click again to \(title.prefix(1).lowercased() + title.dropFirst()).").font(.callout).opacity(0.8)
            }
            Spacer(minLength: 6)
        }
    }
    /// The labels top right where they fit beside the name on one line; where the name would wrap, they go on their
    /// own line under it, so a name is never squeezed. No Recommended label: the recommended option is the blue one,
    /// and its line under the rule starts "Cool Head recommends this".
    var nameAndTags: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { nameLine(wraps: false); Spacer(minLength: 8); tagRow }
            VStack(alignment: .leading, spacing: 4) { nameLine(wraps: true); tagRow }
        }
    }
    /// The name and tags, then what it does; the arrow at the right. The icon is in line with the name, not in a
    /// column of its own, so the text under it runs the tile's full width and takes fewer lines.
    var mainRow: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                nameAndTags
                if !line.isEmpty {
                    Text(ui: line)
                        .accessibilityLabel(Fmt.plain(line))
                        .font(.callout).opacity(filledTile ? 1 : 0.8).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            Image(systemName: arrow)
                .font(.callout.weight(.bold)).opacity(0.75)
                .padding(.top, 2)
                .help(opensElsewhere ? "Opens another app or your browser" : "")
        }
    }
    /// Why it was chosen, apart from what it does by a thin line across the whole tile; only on the recommended option.
    @ViewBuilder var whyRow: some View {
        if recommended, let w = why {
            Rectangle().fill(filledTile ? Ink.onFill.opacity(0.35) : Color.primary.opacity(0.18)).frame(height: 1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            Text(w)
                .accessibilityLabel(w)
                .font(.callout).opacity(filledTile ? 1 : 0.8).fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder var tileLabel: some View {
        if guarded && armed {
            armedLabel
        } else if compact {
            // on a card's face: the name and the arrow; what it does goes under the tile (see tileBody)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                nameLine(wraps: true)
                Spacer(minLength: 6)
                Image(systemName: arrow).font(.callout.weight(.bold)).opacity(0.75)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) { mainRow; whyRow }
                .multilineTextAlignment(.leading)
        }
    }

    /// The first click on a Caution option: it says why it's risky, and a second click within 5 seconds goes ahead.
    func arm() {
        withAnimation(.easeOut(duration: 0.15)) { armed = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { withAnimation(.easeOut(duration: 0.15)) { armed = false } }
    }

    var tileBody: some View {
        VStack(alignment: .leading, spacing: 6) {
                Button {
                    // a Caution option with times to choose warns first too: its times show at the second click
                    if hasChoices && guarded && !armed { arm() }
                    else if hasChoices { withAnimation(.easeOut(duration: 0.15)) { choosing.toggle() } }
                    else if guideSteps != nil { withAnimation(.easeOut(duration: 0.15)) { showingSteps.toggle() } }
                    else if guarded && !armed { arm() }
                    else { armed = false; run(fix) }
                } label: { tileLabel }
                .buttonStyle(OptionStyle(recommended: recommended, yours: fix.doer == .you))
                .accessibilityHint(hint)
                // compact: its name, with Caution in it, so VoiceOver says it even with hints turned off, and while it
                // asks for its second click, what that click costs; set on `compact`, which never changes while it's
                // shown, so the button keeps its identity, and the keyboard's place, as it arms
                .accessibilityLabel(only: compact, guarded && armed ? "\(warning) Click again to \(title.prefix(1).lowercased() + title.dropFirst())."
                                                    : fix.caution ? "\(title), caution" : title)
                // compact: what it does, under the tile, in the panel's muted words, read by VoiceOver as its own
                // line (the hint leaves it out then); the tag and why it's recommended are inside the card (Show more info and options)
                if compact, !(guarded && armed), !line.isEmpty {
                    Text(ui: line)
                        .accessibilityLabel(Fmt.plain(line))
                        .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
                if choosing && hasChoices {
                    HStack(spacing: 6) {
                        Text("For").font(.callout).foregroundStyle(Ink.muted)
                        ForEach(timeChoices, id: \.0) { label, until in
                            Button(label) { choosing = false; runUntil(fix, until) }.panelButton().controlSize(.regular)
                        }
                    }
                    .padding(.leading, 11)
                }
                // the mini-guide, for what Cool Head can't do itself: numbered steps under the option
                if showingSteps, let steps = guideSteps {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(i + 1).").monospacedDigit().foregroundStyle(Ink.muted)
                                Text(ui: step).fixedSize(horizontal: false, vertical: true)
                            }
                            // a command to type in Terminal: shown exactly, and copied on a click, so nobody types it
                            if let command = fix.commands[i] {
                                TerminalPane(title: fix.copiesPaths ? "Path" : "Terminal", hint: fix.copiesPaths ? "Copies the path." : "Copies the command.", lines: [command], copied: copiedCommand == i) {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(command, forType: .string)
                                    copiedCommand = i
                                }
                                .padding(.leading, 18).padding(.vertical, 2)
                            }
                        }
                    }
                    .font(.callout).foregroundStyle(Ink.text)
                    .padding(.horizontal, 11).padding(.vertical, 2)
                    .accessibilityElement(children: fix.commands.isEmpty ? .combine : .contain)
                    .onTapGesture {}              // reading the steps doesn't close the card
                }
        }
    }
}

/// An option's tile: a filled, bordered, full-width button that lightens under the mouse (with the pointing hand) and
/// darkens when pressed. The recommended one is filled with the accent color, in white; the others Cool Head does are
/// tinted with it (tonal), so none looks switched off.
struct OptionStyle: ButtonStyle {
    let recommended: Bool
    /// A task for you (Cool Head opens the place or shows the steps): an outline with a dashed border and no fill.
    /// What Cool Head does itself stays a filled, solid tile.
    let yours: Bool
    func makeBody(configuration: Configuration) -> some View { OptionTile(configuration: configuration, recommended: recommended, yours: yours) }

    struct OptionTile: View {
        let configuration: ButtonStyleConfiguration
        let recommended: Bool
        let yours: Bool
        @State private var hovering = false
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 9)
            let line = Color.primary.opacity(hovering ? 0.55 : 0.4)
            let filled = recommended && !yours
            configuration.label
                .foregroundStyle(filled ? Ink.onFill : Ink.text)
                .padding(.horizontal, 11).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(filled ? AnyShapeStyle(Ink.fill.opacity(configuration.isPressed ? 0.85 : 1))
                                       : yours ? AnyShapeStyle(Color.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.05 : 0))
                                       : AnyShapeStyle(configuration.isPressed ? Ink.tintPressed : hovering ? Ink.tintHover : Ink.tint)))
                .overlay {
                    if yours {
                        shape.strokeBorder(recommended ? Ink.accent : line, style: StrokeStyle(lineWidth: recommended ? 1.6 : 1.3, dash: [4, 3]))
                    } else {
                        shape.strokeBorder(filled ? Ink.fillEdge : Ink.tintEdge, lineWidth: 1)
                    }
                }
                .contentShape(shape)
                .onHover { h in
                    hovering = h
                    if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
        }
    }
}

/// A button on the panel's pages (Choose a folder…, Check Now, Open Storage, Test again) in the cards' option colors:
/// the clear light blue with a blue edge and words in the text color (Ink.tint, Ink.tintEdge), and the main one in the
/// deep blue with white (Ink.fill, 7.4:1). macOS's own bordered button, tinted Cool Head blue, drew blue words on a pale
/// blue, too faint in light and dark alike; and the colors don't depend on the panel being the window in front.
struct PanelButtonStyle: ButtonStyle {
    let prominent: Bool
    func makeBody(configuration: Configuration) -> some View { Tile(configuration: configuration, prominent: prominent) }

    struct Tile: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.controlSize) private var size
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false
        var body: some View {
            let small = size == .small || size == .mini
            let shape = RoundedRectangle(cornerRadius: small ? 6 : 7)
            configuration.label
                .font(small ? .callout : .body)
                .foregroundStyle(prominent ? Ink.onFill : Ink.text)
                .padding(.horizontal, small ? 9 : 12).padding(.vertical, small ? 3 : 5)
                .background(shape.fill(prominent ? AnyShapeStyle(Ink.fill.opacity(configuration.isPressed ? 0.85 : 1))
                                       : AnyShapeStyle(configuration.isPressed ? Ink.tintPressed : hovering && enabled ? Ink.tintHover : Ink.tint)))
                .overlay(shape.strokeBorder(prominent ? Ink.fillEdge : Ink.tintEdge, lineWidth: 1))
                .opacity(enabled ? 1 : 0.5)
                .contentShape(shape)
                .onHover { hovering = $0 }
        }
    }
}

extension View {
    /// The panel's own button (PanelButtonStyle); `prominent` for the page's main action.
    func panelButton(prominent: Bool = false) -> some View { buttonStyle(PanelButtonStyle(prominent: prominent)) }
}

/// A small label on an option, top right or under its name, with a symbol, in its color.
struct OptionTag: View {
    let words: String
    let symbol: String
    let color: Color
    /// Why it's there, shown when the pointer rests on it (see `Fix.cautionReason`).
    var help: String? = nil
    var onAccent = false
    /// A tag that carries its own background (Caution): its words in `color` on it, the same on any tile.
    var solid: Color? = nil
    static let font = NSFont.systemFont(ofSize: 8.5, weight: .bold)
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(words).tracking(0.5)
        }
        .font(Font(OptionTag.font))
        .foregroundStyle(solid != nil ? color : onAccent ? Ink.onFill : color)
        .padding(.horizontal, 5).padding(.vertical, 1.5)
        .background(Capsule().fill(solid ?? (onAccent ? Color.white.opacity(0.22) : Ink.text.opacity(0.13))))
        .fixedSize()
        .help(help ?? "")
    }
    /// The space between two labels.
    static let gap: CGFloat = 4
}

/// A line-icon button with its tooltip centred above it on hover (the system tooltip appears at the pointer instead).
struct IconButton: View {
    let symbol: String
    let tip: String
    let action: () -> Void
    @State private var hovering = false

    init(symbol: String, tip: String, action: @escaping () -> Void) {
        self.symbol = symbol; self.tip = tip; self.action = action
        // screenshots: COOLHEAD_SNAPSHOT_HOVER names a tooltip to show
        _hovering = State(initialValue: ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_HOVER"] == tip)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(hovering ? Ink.text : Ink.muted)
        .onHover { hovering = $0 }
        .overlay(alignment: .top) {
            if hovering {
                Text(tip)
                    .font(.caption)
                    .foregroundStyle(Ink.text)
                    .fixedSize()
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Ink.card, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Ink.edge, lineWidth: 1))
                    .offset(y: -26)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(tip)
    }
}

/// Behind the top and bottom bars: a light wash of the window's own color, under the level's tint, over the panel's glass.
enum BarFrost {
    /// The top and bottom bars: a wash of the window color over the panel's glass, so the whole panel reads as one sheet
    /// of glass, the bars set apart by their level tint and the dividers. 20% in light; 45% in dark, where bare glass over
    /// a bright desktop turns mid-gray and gray text on it fell to about 3:1, and 20% was estimated at 4.0 to 4.5:1 for
    /// the bars' small gray text, against about 5:1 at 45%. At 75%, as before, the bars hid the glass.
    static let bar = Color(nsColor: NSColor(name: nil) { a in
        NSColor.windowBackgroundColor.withAlphaComponent(a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 0.45 : 0.2)
    })
}

/// Text and surface colors chosen for contrast in both light and dark, instead of macOS's paler secondary greys.
/// The two a unit's own section uses are open to Cool Head's editions (see ThisMacUnit).
@_spi(CoolHeadEditions) public enum Ink {
    /// Main text.
    static let text = Color.primary
    /// Cool Head blue, its own color on every Mac and in its Chrome extension, rather than the Mac's accent color, which
    /// is blue, orange, or another on each Mac and which Chrome hides from extensions, so Cool Head looks the same on
    /// every computer. Light #1769D1, white text on it 5.3:1 and as text on the panel 4.9:1; dark #4A9EFF, near-black
    /// text on it 7.6:1 and as text 6.1:1. A blue also keeps "do this" apart from the yellow, orange, and red that say
    /// "watch out". See docs/BRAND.md.
    @_spi(CoolHeadEditions) public static let accent = dynamic(0x1769D1, 0x4A9EFF)
    /// Blue behind text (the recommended option): one deep blue with white text in light and dark,
    /// 7.4:1, the stricter AAA level, where the accent with dimmed text measured 4.0:1 and was harder to read.
    /// Tonal: the other options Cool Head does, a clear light blue (dark blue in dark), not the accent over the gray card,
    /// which read as switched off. Text stays in the text color: blue text on it falls under 4.5:1.
    /// The Caution tag: white words on one red, the same in light and dark, 5.6:1. Red words on a gray or pink tag
    /// measured 2.0:1 to 2.4:1.
    static let cautionFill = Color(nsColor: rgb(0xC62828))
    /// Red words on the panel, for an error said in text: light #C62828 and dark #FF8A80, 4.5:1 or more on the card
    /// and on a tile in each, where the system red measured 3.4:1 and 3.7:1. Icons can keep the system red (3:1 is
    /// enough for a shape).
    static let alertText = dynamic(0xC62828, 0xFF8A80)
    /// Orange words on the panel, for a warning said in text ("Too slow", a metered connection, a reminder that's due):
    /// light #8A4B00 and dark #FFB04D, where the system orange is about 2:1 in light. Light measures 6.3:1 on the card,
    /// 5.6:1 on a tile's gray, and 4.6:1 on the ice of Managed by Cool Head (the earlier #A15C00 was 4.3:1 on a tile and
    /// 3.5:1 on the ice, review of 1 December 2026).
    static let warnText = dynamic(0x8A4B00, 0xFFB04D)
    /// Warning words on the frost of Managed by Cool Head, with Whimsy on: light #7A4200, deeper than `warnText`, which is
    /// 4.6:1 on the ice; this is 5.5:1 on the ice, and the frost's white only raises it. Dark #FFB04D is 4.8:1 on the ice,
    /// and the frost's white lowers it, so where the texture reaches a warning (a due line's icon, a failed action's message)
    /// it sits on the ice's own color (measured at widths 300 to 440, 1 December 2026, coolhead-test-dueline).
    static let warnOnFrost = dynamic(0x7A4200, 0xFFB04D)
    /// Green words and symbols on the panel, for the fine level (NetworkView.ink): light #1A6E2E, 5.3:1 or more even on
    /// a tile's gray, where macOS's green measured 2.2:1 on white; dark, macOS's own #30D158, 5.5:1 or more on the card.
    /// The fair level has no text color: it's shown dark on a yellow badge (LevelInk).
    static let goodText = dynamic(0x1A6E2E, 0x30D158)
    static let tint = dynamic(0xD1E1F6, 0x1A3759)
    static let tintHover = dynamic(0xC2D7F3, 0x20416A)
    static let tintPressed = dynamic(0xB0CBEF, 0x274C7A)
    /// Its edge: 3:1 or more on the panel's cards, as a control's edge (3.1 to 3.5:1). On the gray boxes inside a page in
    /// dark (the Cleaner's, This Mac's) it measures 2.8:1; there the words (9:1 or more) set it apart, and the fill only
    /// by its blue tint (1.06:1).
    static let tintEdge = dynamic(0x5585CC, 0x4F7FC0)
    static let fill = Color(nsColor: rgb(0x0F52AD))
    static let onFill = Color.white
    /// On a dark card the deep blue stands apart only 1.9:1, so it gets an edge in the accent there (5.1:1).
    static let fillEdge = Color(nsColor: NSColor(name: nil) { a in a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? rgb(0x4A9EFF) : .clear })
    /// Text on a filled accent: white in light mode, near-black in dark, where the lighter blue needs it.
    static let onAccent = Color(nsColor: NSColor(name: nil) { a in a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? rgb(0x1A1A1A) : .white })
    /// Text in the accent color on the panel.
    static let accentText = accent
    static func rgb(_ h: Int) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    static func dynamic(_ light: Int, _ dark: Int) -> Color { Color(nsColor: dynamicNS(light, dark)) }
    static func dynamicNS(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { a in a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? rgb(dark) : rgb(light) }
    }
    /// Cool Head blue for AppKit controls, which don't take SwiftUI's tint (the CPU limit's slider would otherwise fill
    /// in the Mac's own accent color: orange on one Mac, 25 November 2026).
    static let accentNS = dynamicNS(0x1769D1, 0x4A9EFF)
    /// Supporting text: still well above 7:1 contrast on the card in light and dark.
    @_spi(CoolHeadEditions) public static let muted = Color.primary.opacity(0.82)
    /// A card: a slightly raised surface with a visible edge.
    static let card = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.19, alpha: 1) : NSColor(white: 0.965, alpha: 1)
    })
    static let edge = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.14) : NSColor(white: 0, alpha: 0.08)
    })
}

/// The scrolling middle's natural height, so the panel can fit it exactly until it reaches the limit.
struct MiddleHeight: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// What the Memory Saver write returned, from the restart's background thread.
final class SaverResult: @unchecked Sendable {
    var value: ChromeMemorySaver.Write?
    /// Sets Maximum, and notes when, so a person who lowers it again isn't asked for 30 days.
    static func write(into r: SaverResult) {
        r.value = ChromeMemorySaver.setMaximum()
        if r.value == .set { UserDefaults.standard.set(Date(), forKey: ChromeMemorySaver.setKey) }
    }
}


/// After Run it cooler works on a card: the offer to do it every time, then what was done.
struct EveryTimeOffer: View {
    static let snapshot = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_EVERY_OFFER"] != nil
    let live: LiveCard
    let watcher: Watcher
    @State private var added = false
    var name: String { EveryTimeOffer.name(live) }
    /// What the offer calls it: the name trusting would use, else the card's subject; a screenshot's made-up card has
    /// neither, so it takes the headline's first word.
    static func name(_ live: LiveCard) -> String {
        if !live.trustName.isEmpty { return live.trustName }
        if !live.displaySubject.isEmpty { return live.displaySubject }
        return snapshot ? String(live.card.headline.split(separator: " ").first ?? "it") : "it"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if added {
                Label("\(name) runs cooler every time now.", systemImage: "repeat")
                    .font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Slow \(name) every time it runs?").font(.callout).foregroundStyle(Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("Every time") { added = watcher.addRule(live) }
                        .buttonStyle(.plain).font(.callout.weight(.semibold)).foregroundStyle(Ink.onFill)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Ink.fill))
                        .overlay(Capsule().strokeBorder(Ink.fillEdge, lineWidth: 1))
                        .fixedSize()
                        .help(CoolerRules.isApp(live.trustKey ?? "") ? "Slowed whenever you are not using it; full speed when you are" : "Slowed whenever it runs")
                }
            }
            Text("Stop any time from Trusted, under Always cooler.")
                .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.edge, lineWidth: 1))
    }
}
