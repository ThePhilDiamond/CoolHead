import AppKit
import CoolHeadCore
import SwiftUI

/// The This Mac tool's page (Hardware until 20 November 2026): a verdict, then a mini-dashboard of small tiles (Storage, the
/// temperatures, the drive, crash restarts, the ports, and Memory this week), where a tile with something to act on opens
/// its details under it, then what another edition adds. The battery has its own page, and how the Mac is running is at
/// the top of the panel. Most problems also get a card in the list; a drive nothing backs up shows only here.
struct HardwareView: View {
    static let memoryKept = "Cool Head keeps when memory was tight on this Mac for 30 days, only to tell whether memory is what slows it. No app names, and nothing leaves your Mac."

    let close: () -> Void
    @State private var showDiagnostics = false
    /// Verbose mode (see Verbose): the figures with nothing to act on show too.
    @AppStorage(Verbose.key) private var verboseSetting = false
    var verbose: Bool { Verbose.isOnOrSnapshot(verboseSetting) }
    @ObservedObject private var load = PanelReadings.shared

    /// This Mac's hardware report, or in a screenshot made-up hardware (never this Mac's own).
    var report: HardwareReport? {
        if let kind = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_HARDWARE"], PanelView.sampleSnapshot || kind == "issue" {
            var r = HardwarePage.sample(kind); if !MacOutline.laptop { r.battery = nil }; return r
        }
        if PanelView.sampleSnapshot { var r = HardwarePage.sample(); if !MacOutline.laptop { r.battery = nil }; return r }
        // the chip's temperature is the heat dial's live one, not the report's (read up to 10 minutes ago), and the
        // battery's the live one the dial uses too, with whether it charges, so each tile takes the dial's color
        var r = HardwareWatch.shared.report
        if let c = load.chipC { r?.chipC = c }
        let mac = Watcher.shared.mac
        if let b = mac.batteryTempC, r?.battery != nil { r?.battery?.temperatureC = b; r?.battery?.charging = mac.charging }
        return r
    }

    /// Made up in a screenshot, never this Mac's own.
    private let model: String? = PanelView.sampleSnapshot ? (MacOutline.laptop ? "MacBook Air (M2, 2022)" : "Mac mini (M2, 2023)") : ThisMac.modelName()
    private let serial: String? = PanelView.sampleSnapshot ? "SAMPLE12345" : ThisMac.serial()
    private let space: ThisMac.Space? = StorageSpace.read()
    @State private var copiedSerial = false
    /// Which tile was pressed open or closed, while the page is open (ThisMacDash.Choice). A screenshot can start with one
    /// open (COOLHEAD_SNAPSHOT_DASH: a tile's id).
    @State private var choice = ThisMacDash.Choice()

    /// The week's spells of tight memory; made-up ones for screenshots (COOLHEAD_SNAPSHOT_PRESSURE).
    var pressureWeek: PressureHistory.Week {
        let list = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_PRESSURE"] != nil ? PressureHistory.sample() : PressureHistory.load()
        return PressureHistory.week(list, now: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label { Text("This Mac") } icon: { ToolIcon(symbol: MacOutline.name, size: 13) }.font(.body.weight(.semibold))
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(Ink.muted).accessibilityLabel("Close")
            }
            // which Mac, and its serial number with a copy button; on the page only
            if model != nil || serial != nil {
                HStack(spacing: 6) {
                    Text([model, serial.map { "Serial \($0)" }].compactMap { $0 }.joined(separator: " · "))
                        .foregroundStyle(Ink.muted).textSelection(.enabled)
                    if let serial {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(serial, forType: .string)
                            copiedSerial = true
                        } label: { Image(systemName: copiedSerial ? "checkmark" : "doc.on.doc").font(.caption) }
                        .buttonStyle(.plain).foregroundStyle(Ink.muted)
                        .help(copiedSerial ? "Copied" : "Copy the serial number")
                        .accessibilityLabel("Copy the serial number")
                    }
                }
                .font(.caption)
            }
            if let r = report {
                let v = HardwarePage.verdict(r)
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: ["checkmark.circle.fill", "minus.circle.fill", "exclamationmark.triangle.fill"][min(v.level, 2)])
                        .font(.title3).levelInk(v.level, filled: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v.title).font(.callout.weight(.semibold))
                        Text(v.meaning).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text("Checking the hardware…").foregroundStyle(Ink.muted)
            }
            dashboard
            // what a unit adds to this page (see ThisMacUnit); nothing in the free build
            ThisMacSections()
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }

    /// The parts, from this Mac's report (or the made-up one in a screenshot); none until the report is read.
    var parts: [HardwarePage.Part] {
        report.map { HardwarePage.parts($0, thermal: RunningStrip.snapshotThermal ?? Watcher.shared.mac.thermal) } ?? []
    }

    /// The mini-dashboard (ThisMacDash): a small tile for each section, three to a row, then the open one's details under
    /// them, so the page reads at a glance and is short enough to leave room below. A tile with something wrong opens by
    /// itself when the page opens; a press opens another, and pressing the open one closes it.
    @ViewBuilder var dashboard: some View {
        let parts = parts, week = pressureWeek
        let tiles = ThisMacDash.tiles(space: space, parts: parts, week: week, verbose: verbose)
        // nothing opens by itself until the report is read; what does then stays (Choice.settle)
        let first = report.flatMap { ThisMacDash.openFirst(tiles, about: HardwarePage.verdict($0).about?.rawValue) }
        let shown = picked(tiles, first: first).shown(tiles, first: first)
        let rows = stride(from: 0, to: tiles.count, by: 3).map { Array(tiles[$0 ..< min($0 + 3, tiles.count)]) }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows, id: \.first?.id) { row in
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        ForEach(row, id: \.id) { t in
                            let tile = DashTile(t: t, open: shown == t.id) { choice.press(t.id, tiles, first: first) }
                            // only where there is a note: an empty one would take the place of the tile's own hint
                            if t.id == "memory" { tile.help(Self.memoryKept) } else { tile }
                        }
                        // a short last row keeps its tiles a third wide
                        ForEach(row.count ..< 3, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                    }
                    // one height for the row, so the open tile reaches the bottom of it and joins its pane
                    .fixedSize(horizontal: false, vertical: true)
                    if let id = shown, let t = row.first(where: { $0.id == id }) {
                        details(id, parts: parts, week: week)
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel("\(t.name) details")
                            .anchorPreference(key: TabbedPane.Anchors.self, value: .bounds) { ["pane": $0] }
                            .padding(.top, 8)
                    }
                }
                .backgroundPreferenceValue(TabbedPane.Anchors.self) { anchors in
                    GeometryReader { g in
                        if let tab = anchors["tab"], let pane = anchors["pane"] {
                            let shape = TabbedPane(tab: g[tab], pane: g[pane])
                            shape.fill(Color.primary.opacity(0.05))
                            shape.stroke(Ink.accent, lineWidth: 1.5)
                        }
                    }
                }
            }
        }
        .onAppear { if report != nil { choice.settle(first) } }
        .onChange(of: report != nil) { read in if read { choice.settle(first) } }
    }

    /// `choice`, or in a screenshot that asks for a tile (COOLHEAD_SNAPSHOT_DASH), the choice after a press on it.
    func picked(_ tiles: [ThisMacDash.Tile], first: String?) -> ThisMacDash.Choice {
        var c = choice
        if PanelView.sampleSnapshot, let id = Snapshot.env["COOLHEAD_SNAPSHOT_DASH"], c.shown(tiles, first: first) != id { c.press(id, tiles, first: first) }
        return c
    }

    /// The open tile's details, under it: only what the tile doesn't already say, so no name or value again.
    @ViewBuilder func details(_ id: String, parts: [HardwarePage.Part], week: PressureHistory.Week) -> some View {
        if id == "storage", let space {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(MemoryAdvice.diskGB(space.free)) free of \(MemoryAdvice.diskGB(space.total)).")
                    .font(.caption).foregroundStyle(Ink.muted)
                // When little is free, the line that says so, with the way from this page to something that can help: Clean up,
                // which opens the Cleaner, or in an edition without it (see CleanerUnit) macOS's Storage settings.
                if space.low {
                    HStack(spacing: 8) {
                        Text("Under \(MemoryAdvice.diskGB(MemoryAdvice.lowDiskBytes)) free can slow the Mac.").font(.caption).foregroundStyle(Ink.muted)
                        Spacer(minLength: 0)
                        if CleanerPage.unit != nil {
                            Button("Clean up") { Tools.shared.hardware = false; Tools.shared.cleaner = true }
                                .panelButton().controlSize(.small)
                                .help("Opens the Cleaner, which finds leftovers that are safe to delete.")
                        } else {
                            // the free build: macOS's own Storage settings (the Cleaner is part of Pro, see CleanerUnit)
                            Button("Open Storage") { CleanerPage.storage.map { _ = NSWorkspace.shared.open($0) } }
                                .panelButton().controlSize(.small)
                                .help("Opens Apple's Storage settings, which sort what takes space by size.")
                        }
                    }
                }
            }
        } else if id == "memory" {
            // from the history kept for that one purpose (see PressureHistory): the tile says how often, so this says how
            // long, and what to do
            VStack(alignment: .leading, spacing: 6) {
                let times = [PressureHistory.timeLine(week), PressureHistory.chromeLine(week)].compactMap { $0 }
                lines([times.joined(separator: " ")].filter { !$0.isEmpty } + ThisMacDash.memoryAdvice(week))
            }
        } else if let p = parts.first(where: { $0.kind.rawValue == id }) {
            part(p)
        }
    }

    /// One part's details: what to know and do, then, for a drive nothing backs up, Set up Time Machine; where Apple
    /// Diagnostics is the next step, how to run it. Verbose mode adds the figures.
    func part(_ p: HardwarePage.Part) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if verbose, !p.tiles.isEmpty { HStack(spacing: 8) { ForEach(p.tiles, id: \.symbol) { FigureTile(t: $0) } } }
            let all = p.lines + (verbose ? p.extra : [])
            if !all.isEmpty { lines(all) }
            if let backup = p.backup {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath").font(.caption).foregroundStyle(Ink.muted)
                    Text(ui: backup).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Set up Time Machine") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension")!)
                    }
                    .panelButton().controlSize(.small).fixedSize()
                }
            }
            // Apple's own test, after a crash or for a failing drive
            if p.test { diagnostics }
        }
    }

    func lines(_ all: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(all, id: \.self) { Text(ui: $0).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    /// How to run Apple Diagnostics, folded: it tests what can't be read from inside macOS, the memory among it.
    @ViewBuilder var diagnostics: some View {
            HStack(spacing: 8) {
                Image(systemName: "memorychip")
                VStack(alignment: .leading, spacing: 1) {
                    Text("Apple Diagnostics")
                    Text("Tests what apps cannot, such as memory.").font(.caption).foregroundStyle(Ink.muted)
                }
                Spacer()
                Button(showDiagnostics ? "Hide" : "How to run it") { showDiagnostics.toggle() }
                    .panelButton().controlSize(.small)
                    .help("Apple Diagnostics tests what Cool Head cannot read from inside macOS, such as the memory.")
            }
            if showDiagnostics {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Hardware.limits(appleSilicon: report?.appleSilicon ?? true), id: \.self) {
                        Text($0).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
    }
}

/// One tile of This Mac's mini-dashboard: its symbol and name small, its value under them in its level's color. A tile
/// with details is a button, with an edge and an arrow; the open one loses its edge to TabbedPane, which draws it and its
/// pane as one tab. A tile with nothing more to say is only a readout.
struct DashTile: View {
    let t: ThisMacDash.Tile
    let open: Bool
    let press: () -> Void
    @State private var hovering = false

    var body: some View {
        if t.more {
            Button(action: press) { face }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                // one element for VoiceOver: what it is, its value and level, and that it's open
                .accessibilityLabel(t.name)
                .accessibilityValue(spoken)
                .accessibilityHint(open ? "Hides the details" : "Shows the details")
                .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)
        } else {
            face.accessibilityElement(children: .ignore).accessibilityLabel(t.name).accessibilityValue(spoken)
        }
    }

    /// No word at level 0: "Not read, good" or "Tight 4 times, good" would say more than the page does.
    var spoken: String { t.value + ["", ", worth a look", ", needs a look"][min(max(t.level, 0), 2)] }

    var face: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: t.symbol).font(.caption.weight(.semibold)).levelInk(t.level)
                Text(t.name).font(.caption).foregroundStyle(Ink.muted).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if t.more {
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Ink.muted).accessibilityHidden(true)
                }
            }
            Text(t.value).font(.callout.weight(.semibold)).levelInk(t.level, otherwise: t.level > 0 ? nil : Ink.text, word: true)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(open ? .clear : Color.primary.opacity(hovering ? 0.08 : 0.05), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(t.more && !open ? Ink.edge : .clear, lineWidth: 1))
        .contentShape(Rectangle())
        .anchorPreference(key: TabbedPane.Anchors.self, value: .bounds) { open ? ["tab": $0] : [:] }
    }
}

/// The open tile and the pane of its details as one outline: a tab standing on the pane, whichever of the three places
/// it is in.
struct TabbedPane: Shape {
    let tab: CGRect
    let pane: CGRect

    struct Anchors: PreferenceKey {
        static let defaultValue: [String: Anchor<CGRect>] = [:]
        static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
            value.merge(nextValue()) { _, new in new }
        }
    }

    func path(in _: CGRect) -> Path {
        // clockwise from the tab's top left; a tab at an end runs straight down into the pane's side
        var corners = [CGPoint(x: tab.minX, y: tab.minY), CGPoint(x: tab.maxX, y: tab.minY)]
        if pane.maxX - tab.maxX > 1 { corners += [CGPoint(x: tab.maxX, y: pane.minY), CGPoint(x: pane.maxX, y: pane.minY)] }
        corners += [CGPoint(x: pane.maxX, y: pane.maxY), CGPoint(x: pane.minX, y: pane.maxY)]
        if tab.minX - pane.minX > 1 { corners += [CGPoint(x: pane.minX, y: pane.minY), CGPoint(x: tab.minX, y: pane.minY)] }
        var path = Path()
        let first = corners[0], last = corners[corners.count - 1]
        path.move(to: CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2))
        for (i, corner) in corners.enumerated() {
            path.addArc(tangent1End: corner, tangent2End: corners[(i + 1) % corners.count], radius: 7)
        }
        path.closeSubpath()
        return path
    }
}

/// How the Mac is running, at the top of the panel whenever it opens, rather than only on the Hardware page: simple
/// visual cues for heat and heavy use that aren't busy or confusing. The menu bar icon's snowflake (whole, melting, in
/// flames) with a few words, and three dials, chip load, memory, and heat, each showing its step. Their meanings are in
/// the tooltips.
struct RunningStrip: View {
    let watcher: Watcher
    // the snowflake is drawn in the panel's own look: read here, so a switch of Appearance draws it again in the new one
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    /// The cards on screen, so the snowflake shows the same level as the menu bar icon.
    let cards: [LiveCard]
    /// The panel's status ("1 needs a look", "All calm"), the row's title, and its level, for VoiceOver.
    let title: String
    let level: Watcher.Level
    /// The scroll bar's room while the panel is wider, so the row's words and dials stay where they were.
    var extra: CGFloat = 0
    /// The cards are on screen, with no tool open over them (HardwarePage.Signs.cardsInView).
    var cardsInView = true
    @ObservedObject private var load = PanelReadings.shared
    /// The dials are a setting, off to start: the snowflake and its words say how the Mac is without them, and someone
    /// who doesn't know or care what the figures mean gets less clutter.
    nonisolated static let gaugesKey = "showGauges"
    @AppStorage(RunningStrip.gaugesKey) private var showGauges = false
    @AppStorage(Whimsy.key) private var whimsy = false

    var snapshot: String? { Snapshot.env["COOLHEAD_SNAPSHOT_RUNNING"] }
    /// In a screenshot, made-up heat (never this Mac's own); nil means this Mac's.
    static var snapshotThermal: String? {
        switch Snapshot.env["COOLHEAD_SNAPSHOT_RUNNING"] {
        case "hot": return "serious"
        case "fire": return "critical"
        case "warm", "warm-medium", "warm-busy": return "fair"
        case .some: return "nominal"
        case nil: return PanelView.limitedSnapshot ? "nominal" : nil
        }
    }
    var running: HardwarePage.Running {
        let fans: HardwarePage.Fans? = switch snapshot {
        case "hot": HardwarePage.Fans.none
        case "fire": .rpm([5_200, 5_350])
        case .some: .rpm([1_200, 1_250])
        case nil: nil
        }
        var signs = watcher.signs(cards)
        signs.cardsInView = cardsInView
        return HardwarePage.running(thermal: RunningStrip.snapshotThermal ?? watcher.mac.thermal, signs: signs, fans: fans)
    }
    /// The three dials: chip load, memory, and the heat of the part nearest its own limit.
    var gauges: [HardwarePage.Gauge] {
        // a screenshot's made-up memory follows its cards, so a "memory is tight" card never sits beside a green dial
        let signs = watcher.signs(cards)
        let memory = signs.memoryCritical ? HardwarePage.memory(pressure: "critical")
            : signs.memoryTight ? HardwarePage.memory(pressure: "warning") : nil
        let thermal = RunningStrip.snapshotThermal ?? watcher.mac.thermal
        // made-up chip temperatures in a screenshot; this Mac's own only once Cool Head reads them (see HardwareReport.chipC)
        let chipC: Double? = switch snapshot {
        case "hot": 92
        case "fire": 104
        case "warm", "warm-medium", "warm-busy": 73
        case .some: 55
        case nil: PanelView.limitedSnapshot ? 55 : load.chipC
        }
        let parts = RunningStrip.partTemperatures()
        let heat = HardwarePage.heat(chipC: chipC, thermal: thermal, batteryC: parts.batteryC, charging: parts.charging,
                                     driveC: parts.driveC).map { [$0] } ?? []
        switch snapshot {
        case "hot": return [HardwarePage.chip(busy: 0.62), memory ?? HardwarePage.memory(pressure: "warning")] + heat
        case "fire": return [HardwarePage.chip(busy: 0.93), memory ?? HardwarePage.memory(pressure: "critical")] + heat
        case "warm-busy": return [HardwarePage.chip(busy: 0.86), memory ?? HardwarePage.memory(pressure: "normal")] + heat
        case "warm-medium": return [HardwarePage.chip(busy: 0.66), memory ?? HardwarePage.memory(pressure: "normal")] + heat
        case "cool-busy": return [HardwarePage.chip(busy: 0.97), memory ?? HardwarePage.memory(pressure: "normal")] + heat
        case .some: return [HardwarePage.chip(busy: 0.18), memory ?? HardwarePage.memory(pressure: "normal")] + heat
        case nil:
            if PanelView.limitedSnapshot { return [HardwarePage.chip(busy: 0.18), memory ?? HardwarePage.memory(pressure: "normal")] + heat }
            return [HardwarePage.chip(busy: watcher.mac.chipLoad), HardwarePage.memory(watcher.mac)] + heat
        }
    }

    /// The battery's and drive's temperatures: the battery's live reading (every 10 seconds, as on the Power page), else
    /// the hardware report's, and the drive's from the report (it changes slowly). Made up in a screenshot: a hot battery
    /// with COOLHEAD_SNAPSHOT_RUNNING=battery or a hardware-battery-hot sample, a warm one with battery-warm or a
    /// hardware-battery-warm sample, so a sample card never sits under a calmer row. One reading for the heat dial, the
    /// snowflake, the title, and the menu bar icon, so they never disagree.
    static func partTemperatures() -> (batteryC: Double?, charging: Bool, driveC: Double?) {
        let env = ProcessInfo.processInfo.environment
        let snap = env["COOLHEAD_SNAPSHOT_RUNNING"], samples = (env["COOLHEAD_SNAPSHOT_SAMPLES"] ?? "").split(separator: "|")
        if snap != nil || PanelView.limitedSnapshot {
            let hot = snap == "battery" || samples.contains("hardware-battery-hot")
            let warm = snap == "battery-warm" || samples.contains("hardware-battery-warm")
            return (hot ? 46 : warm ? 42 : 31, false, 34)
        }
        let report = HardwareWatch.shared.report, mac = Watcher.shared.mac
        return (mac.batteryTempC ?? report?.battery?.temperatureC, mac.batteryTempC != nil ? mac.charging : report?.battery?.charging ?? false,
                report?.drive?.temperatureC.map(Double.init))
    }
    /// The battery's or drive's own heat, for the watcher's level (see HardwarePage.PartHeat).
    static func partHeat() -> HardwarePage.PartHeat? {
        let p = partTemperatures()
        return HardwarePage.partHeat(batteryC: p.batteryC, charging: p.charging, driveC: p.driveC)
    }

    /// The sentence under the status. When the heat dial shows the battery or the drive, it names that part first, so the
    /// line beside a warm dial never says only "a normal temperature" (that sentence is the chip's).
    func meaning(_ r: HardwarePage.Running) -> String {
        guard let g = gauges.last, g.level > 0, g.name == "Battery temperature" || g.name == "Drive temperature" else { return r.meaning }
        let part = g.name == "Battery temperature" ? "The battery" : "The drive"
        let thermal = RunningStrip.snapshotThermal ?? watcher.mac.thermal
        let chip = thermal == "serious" || thermal == "critical" ? "and macOS is slowing the chip to cool it." : "and the chip is at full speed."
        return "\(part) is \(g.level >= 2 ? "hot" : "warm"), \(chip)"
    }

    var body: some View {
        let r = running
        // the first look with nothing yet needing a look: a faint snowflake and no green (see Watcher.firstLook)
        let looking = watcher.firstLook && level == .good
        HStack(spacing: 12) {
            Image(nsImage: Snowflake.image(icon: r.icon, scale: 2.2, appearance: NSAppearance(
                named: AppearanceChoice.drawing(dark: scheme == .dark, highContrast: contrast == .increased))))
                .opacity(looking ? 0.4 : 1)
                .accessibilityLabel(looking ? "Taking a first look" : level == .good ? "All good" : level == .warning ? "Needs a look" : "Problem")
            VStack(alignment: .leading, spacing: 2) {
                // each part kept whole, so a line breaks only at the "·": "Running hot ·" over "1 needs a look", never "1" over "needs a look"
                Text(title.components(separatedBy: " · ").map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: " · "))
                    .font(.headline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(meaning(r)).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            // the three dials side by side, close together, with no headings: each label says what it is ("Chip load",
            // "Memory", "Chip temp"), which leaves the sentence beside them room to stay short
            if showGauges {
                HStack(spacing: 6) { ForEach(gauges, id: \.name) { gauge($0) } }
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
        .padding(.trailing, extra)
        // a gentle wash of the level's color (green, yellow, or red), never the only sign: the snowflake's shape
        // (whole, melting, in flames) and the title's words say the same. None during the first look: no green before a reading
        .background(Color(nsColor: Badge.color(level)).opacity(looking ? 0 : 0.10))
        .background(BarFrost.bar)
        // the strip appears at launch, in the panel's window before it is ever shown, and doesn't disappear when the
        // panel closes: so its readings start here only with the panel open (or for a screenshot), and the panel starts
        // and stops them at each open and close (MenuPanel)
        .onAppear { if PanelFocus.shared.visible || Snapshot.env["COOLHEAD_SNAPSHOT"] != nil { load.start() } }
        .onDisappear { load.stop() }
    }

    /// A top dial: the drawn dial with Whimsy on, plain words with it off (docs/ANIMATION.md); one reading for VoiceOver.
    func gauge(_ g: HardwarePage.Gauge) -> some View {
        Group { if whimsy { dial(g) } else { plainWords(g) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(g.spoken)
        .help(HardwarePage.help(g))
    }

    /// Whimsy off: the part's icon in gray where the dial was, then a dot in the level's color with the word or
    /// temperature, then the label; centered in the dial's own room, laid out hidden under it, so turning Whimsy on or off
    /// never changes the row's height.
    func plainWords(_ g: HardwarePage.Gauge) -> some View {
        // the dial sets the room; the words sit over it and never change it
        dial(g).hidden().overlay { plainStack(g) }
    }

    func plainStack(_ g: HardwarePage.Gauge) -> some View {
        VStack(spacing: 3) {
            if let s = Whimsy.plainSymbol(g) { Image(systemName: s).font(.system(size: 18, weight: .regular)).foregroundStyle(Ink.muted).frame(height: 21) }
            HStack(spacing: 5) {
                LevelMark(level: g.level)
                Text(g.text).font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Ink.text).lineLimit(1).fixedSize()
            }
            Text(g.label).font(.subheadline).foregroundStyle(Ink.muted).fixedSize()
        }
    }

    /// A dial, like a car's temperature gauge: green, yellow, and red zones over the top half, the zone for its level
    /// full strength and the others faint, each with a border in its own color so all three stay distinct; the needle
    /// in the middle of the zone (the zone is the step: no position inside it is claimed, see HardwarePage.Gauge); the
    /// word or temperature under it, and the label under that. Where the needle points carries the level without color.
    /// Before the first reading, no needle and "…".
    func dial(_ g: HardwarePage.Gauge) -> some View {
        let rOut: CGFloat = 23, rIn: CGFloat = 11, needle: CGFloat = 17, center = CGPoint(x: 23, y: 27)
        func band(_ i: Int) -> Path {
            Path { p in
                let a0 = Angle.degrees(180 + 60 * Double(i) + 1.5), a1 = Angle.degrees(180 + 60 * Double(i + 1) - 1.5)
                p.addArc(center: center, radius: rOut, startAngle: a0, endAngle: a1, clockwise: false)
                p.addArc(center: center, radius: rIn, startAngle: a1, endAngle: a0, clockwise: true)
                p.closeSubpath()
            }
        }
        return VStack(spacing: 3) {
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    band(i).fill(NetworkView.color(i).opacity(i == g.level ? 1 : 0.18))
                    band(i).stroke(NetworkView.color(i).opacity(i == g.level ? 1 : 0.7), lineWidth: 1)
                }
                if let at = g.needle {
                    Path { p in
                        let a = Angle.degrees(180 + 180 * at).radians
                        p.move(to: center)
                        p.addLine(to: CGPoint(x: center.x + needle * cos(a), y: center.y + needle * sin(a)))
                    }
                    .stroke(Color.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    Circle().fill(Color.primary).frame(width: 6, height: 6).position(center)
                }
                Text(g.text).font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6).position(x: 23, y: 41)
            }
            .frame(width: 46, height: 46)
            // the part's icon beside its label, so the heat dial says whose heat it is
            HStack(spacing: 3) {
                if let s = g.symbol { Image(systemName: s).font(.system(size: 10, weight: .semibold)) }
                Text(g.label)
            }
            .font(.subheadline).foregroundStyle(Ink.muted).fixedSize()           // grey, like every label: the dial's color carries the level
        }
    }
}

/// The chip's temperature (ChipTemperature), read every 3 seconds while the panel is open and not at all while it's
/// closed. The chip's load is the watcher's (MacState.chipLoad), the number the warm card is made from.
@MainActor
final class PanelReadings: ObservableObject {
    /// One reading for the heat dial and the Hardware page's chip tile, so the two always agree. They didn't
    /// when the page showed the reading from its report, up to 10 minutes old, since the hottest sensor moves several
    /// degrees in seconds.
    static let shared = PanelReadings()
    /// The hottest chip sensor, for the heat dial (see ChipTemperature); nil where it can't be read.
    @Published var chipC: Double?
    private var timer: Timer?

    /// At each open of the panel (MenuPanel.show) and when the dials appear, so never a second timer beside the first;
    /// stopped when the panel closes (MenuPanel.close) and when the dials disappear.
    func start() {
        guard timer == nil else { return }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            Task { @MainActor in if self.timer != nil { self.sample() } }
        }
    }
    func stop() { timer?.invalidate(); timer = nil }

    private func sample() {
        // about a twentieth of a second, so off the main thread
        DispatchQueue.global(qos: .utility).async {
            let c = ChipTemperature.read()
            // a reading that lands after the panel closed is dropped, so the closed panel isn't redrawn for it
            DispatchQueue.main.async { if self.timer != nil { self.chipC = c } }
        }
    }
}

/// The menu bar icon's Melting Snowflake, drawn at any size: 0 whole, 1 melting, 2 in flames.
enum Snowflake {
    /// `appearance`: the look of the view it's shown in, so it changes with Appearance (see AppearanceChoice.picture).
    static func image(icon: Int, scale k: CGFloat, appearance: NSAppearance? = nil) -> NSImage {
        let level: Watcher.Level = icon >= 2 ? .issue : icon == 1 ? .warning : .good
        return AppearanceChoice.picture(size: NSSize(width: 20 * k, height: 18 * k), look: appearance) {
            NSGraphicsContext.current?.cgContext.scaleBy(x: k, y: k)
            MenuIcon.melting(level)
        }
    }
}
