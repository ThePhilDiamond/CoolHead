import AppKit
import CoolHeadCore
import SwiftUI

/// Settings, in the panel like the other tools' pages, opened by the gear at the right end of the toolbar, in two tabs:
/// General, what Cool Head does, and Look, how it looks, since appearance, the icon style, and tool names are matters of
/// taste and are grouped apart from the other settings; About and Quit on both, so everything is in the panel and the
/// right-click menu is only a shortcut. One page grew taller than the panel on a laptop's screen, so it scrolled.
struct SettingsView: View {
    @ObservedObject var tools = Tools.shared
    @AppStorage("notifications") private var notifications = true
    /// Battery cards were off when Settings opened: only then is there a switch, to turn them back on. It stays until
    /// Settings closes, so a press never takes it away from under the pointer.
    @State private var offersBattery = BatteryCards.off || Snapshot.env["COOLHEAD_SNAPSHOT_BATTERY_OFF"] != nil
    @State private var battery = !BatteryCards.off && Snapshot.env["COOLHEAD_SNAPSHOT_BATTERY_OFF"] == nil
    @AppStorage(Tools.labelsKey) private var labels = true
    @AppStorage("iconStyle") private var iconStyle = "badge"
    @AppStorage(RunningStrip.gaugesKey) private var gauges = false
    @AppStorage(Verbose.key) private var verbose = false
    @AppStorage(AppearanceChoice.key) private var appearance = AppearanceChoice.system.rawValue
    @AppStorage(ChromeLinkServer.autoKey) private var chromeAuto = true
    @State private var login = LoginItem.on
    @State private var automatic = Updater.shared.automatic
    let updater = Updater.shared
    let watcher: Watcher

    var body: some View {
        let open = SettingsView.snapshotTab ?? tools.settingsPage.tab
        VStack(alignment: .leading, spacing: 0) {
            // the tabs on top of the page, the open one joined to it (see FolderTab), and the ✕ at the right
            HStack(alignment: .center, spacing: 2) {
                ForEach(SettingsTab.allCases, id: \.self) { t in
                    FolderTab(tab: t, open: open == t) { tools.settingsPage.tab = t }
                }
                Spacer()
                Button { tools.settings = false } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(Ink.muted).padding(.trailing, 6).accessibilityLabel("Close")
            }
            .zIndex(1)          // in front of the page, so the open tab covers the page's edge where they join
            // the page
            VStack(alignment: .leading, spacing: 12) {
                // both tabs laid out, one shown, so the page is the taller one's height on either and the panel doesn't jump
                // when they're switched (see tabPane)
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 12) {
                        group {
                            SettingSwitch(title: "Notifications", detail: "A quiet note when something needs a look.", on: $notifications)
                            Divider()
                            if offersBattery {
                                SettingSwitch(title: "Battery cards", detail: "A card when a job uses a lot of battery power.",
                                              on: Binding(get: { battery }, set: { on in
                                                  battery = on
                                                  if on { watcher.showBatteryCards() } else { watcher.stopBatteryCards() }
                                              }))
                                Divider()
                            }
                            SettingSwitch(title: "Open at login", detail: nil, on: Binding(get: { login }, set: { LoginItem.set($0); login = LoginItem.on }))
                            Divider()
                            // each line under a setting is short, one line, so the page isn't crowded with explanation
                            // when it checks, on opening and once a day; Updater.schedule: a minute after launch, then every 24 hours
                            SettingSwitch(title: "Check for updates automatically", detail: "When Cool Head opens, then daily.",
                                          on: Binding(get: { automatic }, set: { updater.automatic = $0; automatic = $0 }))
                            Divider()
                            // the version, and checking now, here rather than as an Update button in the toolbar, which had no good
                            // place for the version number; the bar keeps its room for the tools' names
                            HStack {
                                // what the number is, and how old, since a name and a bare number might not be clear to everyone
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Cool Head version \(CoolHead.version)").font(.callout)
                                    Text("Released \(CoolHead.releasedWords)").font(.caption).foregroundStyle(Ink.muted)
                                }
                                Spacer()
                                Text(updateWord).font(.caption).foregroundStyle(Ink.muted)
                                Button("Check Now") {
                                    Task {
                                        await updater.check(quiet: false)
                                        if case .available = updater.phase { await updater.install() }
                                    }
                                }
                                .controlSize(.small).panelButton()
                            }
                            .padding(.vertical, 2)
                            Divider()
                            SlowedScanSection(watcher: watcher)
                        }
                        if ChromeCompanion.status != .noChrome {
                            Text("Chrome").font(.caption.weight(.semibold)).foregroundStyle(Ink.muted)
                            group {
                                CompanionRow()
                                Divider()
                                // whether the extension's Auto may follow Cool Head's reading of memory (sent with each reading as
                                // `auto`, ChromeLinkServer.auto); off, the extension says so and Auto sleeps nothing
                                SettingSwitch(title: "Auto in \(ChromeCompanion.name)", detail: "Off: its Auto puts no tabs to sleep.", on: $chromeAuto)
                            }
                        }
                    }
                    .tabPane(shown: open == .general)
                    VStack(alignment: .leading, spacing: 12) {
                        group {
                            // light or dark for the panel, or the Mac's own (see Look); first, as in System Settings
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Appearance").font(.callout)
                                    Text("System matches your Mac.").font(.caption).foregroundStyle(Ink.muted)
                                }
                                Spacer()
                                // a stored value that isn't one of the three is System, as the panel treats it, so System
                                // shows chosen
                                PillPicker(label: "Appearance", choice: Binding(get: { AppearanceChoice(stored: appearance).rawValue },
                                                                                set: { appearance = $0 }), options: [
                                    .init(id: AppearanceChoice.system.rawValue, name: "System", symbol: "circle.lefthalf.filled"),
                                    .init(id: AppearanceChoice.light.rawValue, name: "Light", symbol: "sun.max"),
                                    .init(id: AppearanceChoice.dark.rawValue, name: "Dark", symbol: "moon")])
                            }
                            Divider()
                            Text("Menu bar icon").font(.callout)
                            IconStylePicker(style: $iconStyle)
                            Divider()
                            SettingSwitch(title: "Show tool names", detail: "Off: point at a tool to see its name.", on: $labels)
                            Divider()
                            // off to start, for less to read at the top: the gauges are clutter to anyone who doesn't know or care
                            // what they mean
                            SettingSwitch(title: "Show usage and temperature",
                                          detail: "Gauges at the top of the panel.", on: $gauges)
                            Divider()
                            // off to start: the one switch for every charming animation, the lake included (docs/ANIMATION.md)
                            WhimsyRow()
                            Divider()
                            // off to start: for power users, who want the figures and sources on the card itself
                            SettingSwitch(title: "Verbose mode", detail: "Key figures in place of each card's explanation.", on: $verbose)
                        }
                    }
                    .tabPane(shown: open == .look)
                }
                HStack {
                    Button("About Cool Head") { About.show() }.buttonStyle(.link).font(.callout)
                    Spacer()
                    Button("Quit Cool Head") { NSApp.terminate(nil) }.controlSize(.small)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // under an open first tab the page's top left corner is square, so the tab's edge runs straight down into it
            .background(Ink.card, in: SettingsView.page(open))
            .overlay(SettingsView.page(open).strokeBorder(Ink.edge, lineWidth: 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings")
        .onChange(of: iconStyle) { NotificationCenter.default.post(name: MenuIcon.changed, object: nil) }
        .onChange(of: appearance) { Look.applyAll() }
    }

    /// Screenshots show General (COOLHEAD_SNAPSHOT_SETTINGS=1 or anything else) or Look (=look), whatever tab is clicked.
    /// The open tab otherwise is Tools.shared.settingsPage.tab, back to General each time Settings opens.
    static let snapshotTab: SettingsTab? = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SETTINGS"].map { $0 == "look" ? .look : .general }

    /// The page's shape: rounded like every page, but square at the top left under an open first tab.
    static func page(_ open: SettingsTab) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: open == SettingsTab.allCases.first ? 0 : 10, bottomLeadingRadius: 10,
                               bottomTrailingRadius: 10, topTrailingRadius: 10)
    }

    /// A group of settings in one bordered box, as in System Settings.
    func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Ink.edge, lineWidth: 1))
    }

    /// What the last check found, in a few words; nothing before a check.
    var updateWord: String {
        switch updater.phase {
        case .checking: return "Checking…"
        case .installing: return "Updating…"
        case .upToDate: return "Up to date"
        case .failed: return "Could not check"
        case .available(let v): return "\(v) ready"
        case .idle: return ""
        }
    }
}

/// A choice of a few, drawn as Cool Head for Chrome draws Effort and Appearance (popup.css, .choices): a pill on the card
/// with an edge 3:1 on it and the choices in a row, each with its symbol. The chosen one is white on the deep blue of the
/// open tool (7:1 or more; in dark, with an edge in the accent, since the deep blue meets the dark card at 2:1). The first is
/// the default, which follows something else (System follows the Mac): it is set apart, as the extension's Auto is, by a
/// faint fill that stays when another is chosen, so its place still shows, and a divider after it. Thin dividers, 3:1
/// on the pill, stand between the others. Each choice is a button, so the keyboard reaches it as it reaches every button
/// in the panel, and VoiceOver hears the group's name and which choice is selected.
struct PillPicker: View {
    struct Option {
        let id: String
        let name: String
        let symbol: String
    }
    let label: String
    @Binding var choice: String
    let options: [Option]

    /// The extension's colors for the pill, so the two look alike: its edge and dividers in its control-edge gray (--control),
    /// 3:1 or more on the card in light and dark, and the default's faint fill.
    static let edge = Ink.dynamic(0x8A8A8A, 0x8C8C8C)
    static let divider = edge
    static let defaultFill = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.085) : NSColor(white: 0, alpha: 0.06)
    })

    /// The button as drawn, with nothing dimmed while it's pressed.
    struct Plain: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label }
    }

    /// A choice's symbol and name; VoiceOver hears the name alone, not the symbol's ("moon").
    static func name(_ option: Option, bold: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: option.symbol).font(.system(size: 11, weight: bold ? .semibold : .regular)).accessibilityHidden(true)
            Text(option.name).font(.callout.weight(bold ? .semibold : .regular))
        }
    }

    // circular ends, as CSS draws the extension's pill; the default ends draw partly flat, and at the pill's edge the flat
    // part showed as a short line at each end
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                let chosen = option.id == choice
                if i == 1 {
                    // after the default, a stronger divider, always shown
                    Capsule(style: .circular).fill(PillPicker.divider).frame(width: 1.5, height: 16).padding(.horizontal, 2.5)
                } else if i > 1 {
                    // between two others, a thin one, hidden beside the chosen one
                    Rectangle().fill(PillPicker.divider).frame(width: 1, height: 12)
                        .opacity(chosen || options[i - 1].id == choice ? 0 : 1)
                }
                Button { choice = option.id } label: {
                    // the semibold name's room is kept whether or not it's chosen, so the pill keeps one width and
                    // nothing in it moves when another is chosen
                    ZStack {
                        PillPicker.name(option, bold: true).hidden()
                        PillPicker.name(option, bold: chosen)
                    }
                    .foregroundStyle(chosen ? Ink.onFill : Ink.muted)
                    .frame(minHeight: 24).padding(.horizontal, i == 0 ? 10 : 8)
                    .background(Capsule(style: .circular).fill(chosen ? Ink.fill : i == 0 ? PillPicker.defaultFill : .clear))
                    .overlay(Capsule(style: .circular).strokeBorder(chosen ? Ink.fillEdge : .clear, lineWidth: 1))
                    .contentShape(Capsule(style: .circular))
                }
                .buttonStyle(PillPicker.Plain())
                .accessibilityAddTraits(chosen ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(Capsule(style: .circular).fill(Ink.card))
        .overlay(Capsule(style: .circular).strokeBorder(PillPicker.edge, lineWidth: 1))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A setting that's on or off: its name, a line on what it means where that isn't plain, and a switch.
struct SettingSwitch: View {
    let title: String
    let detail: String?
    @Binding var on: Bool

    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout)
                if let detail { Text(detail).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Cool Head's own switch, filled when on whether or not Cool Head is the app in front, like every other switch
        // in the panel; macOS's own switch turns gray whenever another app is in front
        .toggleStyle(PanelSwitch())
        // VoiceOver says the setting's name, then whether it's on; the line under it comes after, as a hint, since some
        // begin "Off:" and would read as the switch's state
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
    }
}

/// The two menu bar icons, each at all three levels, to pick one by sight rather than by name. The columns say what each
/// level means.
struct IconStylePicker: View {
    @Binding var style: String
    // the previews are drawn in the panel's own look: read here, so a switch of Appearance draws them again in the new one
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                ForEach(IconPickerWords.levels, id: \.word) { column in
                    Text(column.word).font(.caption2).foregroundStyle(Ink.muted).frame(width: 66)
                }
            }
            // each row says its levels' words itself, so VoiceOver skips the headings rather than reading them as stray text
            .accessibilityHidden(true)
            // each style's name, how it shows the level besides color (the badge by its shapes, the melting snowflake by its
            // drawings), and what it draws at each level, which VoiceOver reads since it can't see the drawings
            ForEach(IconPickerWords.styles, id: \.key) { s in
                let on = style == s.key
                // a button, so VoiceOver, Voice Control, and the keyboard can choose it, drawn as is (nothing dimmed)
                Button { style = s.key } label: {
                    HStack(spacing: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: on ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(on ? Ink.accent : Ink.muted)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.name).font(.callout)
                                Text(s.how).font(.caption2).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(IconPickerWords.levels, id: \.word) { column in
                            Image(nsImage: MenuIcon.image(level: column.level, style: s.key, appearance: NSAppearance(
                                named: AppearanceChoice.drawing(dark: scheme == .dark, highContrast: contrast == .increased))))
                                .frame(width: 66, height: 22)
                        }
                    }
                    .padding(.vertical, 3).padding(.leading, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(on ? Ink.accent.opacity(0.12) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PillPicker.Plain())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Menu bar icon: \(s.name). \(s.how)")
                // the drawings, in words (IconPickerWords): a value, which VoiceOver always reads, unlike a hint
                .accessibilityValue(IconPickerWords.spoken(s))
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// Cool Head for Chrome: whether it's working with Cool Head, or how to set it up (see ChromeCompanion). The two-arrow
/// sign is the one Chrome's one-click options carry too, so "working together" reads the same everywhere.
struct CompanionRow: View {
    @State private var status = ChromeCompanion.status
    @State private var level = ChromeLinkServer.shared.summary.level
    @AppStorage(ChromeLinkServer.autoKey) private var chromeAuto = true
    @State private var setUp = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: status == .connected ? "arrow.triangle.2.circlepath" : "puzzlepiece.extension")
                .foregroundStyle(Ink.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(ChromeCompanion.name).font(.callout)
                // what it does at the level it reports, in its own words (ChromeCompanion.workingLine)
                Text(status == .connected ? ChromeCompanion.workingLine(level, auto: chromeAuto)
                     : setUp ? "Set up. If it is not in Chrome yet, press Add to Chrome on the page that opened; it links by itself."
                     : ChromeCompanion.notLinkedLine)
                    .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if status == .connected {
                Label("Connected", systemImage: "checkmark.circle.fill").font(.caption.weight(.medium)).foregroundStyle(Ink.text)
                    .accessibilityLabel("\(ChromeCompanion.name) is connected")
            } else {
                // the one file Chrome needs to start Cool Head's helper for the extension, then its store page in Chrome
                Button("Set up") {
                    setUp = ChromeCompanion.installHostFile()
                    ChromeCompanion.openStorePage()
                }
                .controlSize(.small).panelButton()
                .help("Lets Chrome start Cool Head's helper for this extension only, then opens its page in the Chrome Web Store, in Chrome.")
                .accessibilityLabel("Set up \(ChromeCompanion.name)")
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        // it links within 10 seconds of being added, so the row looks again while it's on screen
        .task { while !Task.isCancelled { status = ChromeCompanion.status; level = ChromeLinkServer.shared.summary.level; try? await Task.sleep(for: .seconds(3)) } }
    }
}


/// A tab on top of a page, like a folder's: the open one is the page's own color and edge, open at the bottom into the
/// page, with its name in Cool Head blue and a short blue bar under it, inset from the tab's sides and above its foot so it
/// doesn't read as a line between the tab and the page; the others are just their symbol and name, in gray.
struct FolderTab: View {
    let tab: SettingsTab
    let open: Bool
    let choose: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 6) {
                Image(systemName: tab.symbol).font(.system(size: 12, weight: .medium))
                // the name's room is the bold one's either way, so the tabs beside it don't move on switching
                ZStack {
                    Text(tab.name).font(.callout.weight(.semibold)).hidden()
                    Text(tab.name).font(.callout.weight(open ? .semibold : .regular))
                }
            }
            .foregroundStyle(open ? Ink.accentText : hovering ? Ink.text : Ink.muted)
            .fixedSize()
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 13)
            .overlay(alignment: .bottom) {
                if open { Capsule().fill(Ink.accent).frame(height: 3).padding(.horizontal, 8).padding(.bottom, 3) }
            }
            .background {
                if open {
                    // a point lower than the tab, over the page's edge, so the two are one shape; its sides end at the
                    // edge (at 1.5 they ran half a point into the page)
                    UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9).fill(Ink.card).padding(.bottom, -1)
                        .overlay(OpenBottom(radius: 9).stroke(Ink.edge, lineWidth: 1).padding(.bottom, -1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(tab.name)
        .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)
    }
}

/// A tab's outline: up its left side, around the top corners, and down its right side, with no line along the bottom.
struct OpenBottom: Shape {
    let radius: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.5, dy: 0.5), c = radius
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY + 0.5))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY + 0.5))
        return p
    }
}

extension View {
    /// One of a page's tabs, laid out whether or not it's shown (so the page keeps the taller one's height). Hidden, it
    /// isn't seen and takes no clicks (SwiftUI doesn't send clicks to a view at no opacity; tested in an invisible copy),
    /// and disabled and hidden from VoiceOver, so the keyboard and VoiceOver don't reach what can't be seen.
    func tabPane(shown: Bool) -> some View {
        opacity(shown ? 1 : 0).disabled(!shown).accessibilityHidden(!shown)
    }
}
