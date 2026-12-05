import AppKit
import CoolHeadChromeLink
import CoolHeadCore
import ImageIO
import ServiceManagement
import SwiftUI
import UserNotifications

/// Started by the launcher (Sources/CoolHeadAppLauncher) through CoolHeadLaunch.
struct CoolHeadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    // The menu bar item is AppKit's NSStatusItem (in AppDelegate), not SwiftUI's MenuBarExtra,
    // because only the status item can tell a left-click (the panel) from a right-click (a small menu).
    // SwiftUI needs a scene, so an empty Settings one stands in; Cool Head's settings are a page in the panel. macOS 27
    // opened that empty window at launch, so it never opens at launch (macOS 15 and later; macOS 14 never opened it),
    // and Settings… (Command-comma) opens the panel's Settings page instead.
    var body: some Scene {
        if #available(macOS 15, *) {
            Settings { EmptyView() }
                .defaultLaunchBehavior(.suppressed)
                .commands {
                    CommandGroup(replacing: .appSettings) {
                        Button("Settings…") { delegate.openSettings() }.keyboardShortcut(",")
                    }
                }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var item: NSStatusItem!
    private let panel = MenuPanel()
    private var lastLevel: Watcher.Level?
    private var lastLooking = true
    /// While Cool Head takes its first look: the turning dashed ring in place of the badge (see MenuIcon.badged).
    private var lookTimer: Timer?
    private var lookPhase: CGFloat = 0
    /// Sees a press on the icon (see applicationDidFinishLaunching); kept for the app's life.
    private var iconPress: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)          // menu bar only, no Dock icon
        if Bundle.main.bundleIdentifier != nil { UNUserNotificationCenter.current().delegate = self }  // crashes outside an app bundle
        let watcher = Watcher.shared
        watcher.onAlert = { card in Alerts.send(card) }
        watcher.onReminder = { text in Alerts.remind(text) }
        // a warm or hot battery or drive counts toward the level from the start (made up in a screenshot; this Mac's once
        // its hardware report is read, see HardwareWatch.refresh)
        watcher.partHeat = RunningStrip.partHeat()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuIcon.image(level: .good, looking: true)     // no verdict before the first reading
        turnLookRing(true)
        item.button?.setAccessibilityLabel("Cool Head")
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        // a screenshot copy draws off screen and quits; it never appears in the menu bar, where it could be mistaken for
        // the real one (its panel hides every card but the demo, so it showed "Running warm" with nothing listed).
        // It hides under its own name: macOS saves a status item's visibility by name for every copy of the app, and
        // hiding the usual one hid the installed Cool Head too.
        if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] != nil { item.autosaveName = "snapshot"; item.isVisible = false }

        panel.setContent(NSHostingController(rootView: PanelView(watcher: watcher)))
        // a press on the icon puts the panel's content back in its window while the button is held, so the click, which
        // acts as the button comes up, finds it there (MenuPanel.prepare). Queued for the run loop's tracking mode, in
        // which the button follows the press, so the button takes the press first and the work is done before the
        // release (in a scratch copy: 6 ms after the press, against a press of about 100 ms)
        iconPress = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            if let self, event.window != nil, event.window === self.item.button?.window, !event.modifierFlags.contains(.control) {
                RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { self.panel.prepare() } }
            }
            return event
        }

        // redraw the icon when the status level changes
        watcher.onPublish = { [weak self] in
            // the battery's heat follows the watcher's 10-second reading, so the card, the dial, and this icon agree
            HardwareWatch.shared.followLive(watcher.mac)
            watcher.partHeat = RunningStrip.partHeat()
            // every card on screen, the whole-Mac ones too (see CardSources.swift), by the same rule as the panel's snowflake
            let level = watcher.screenLevel, looking = watcher.firstLook && level == .good
            guard let self, self.lastLevel != level || self.lastLooking != looking else { return }
            self.lastLevel = level; self.lastLooking = looking
            self.item.button?.image = MenuIcon.image(level: level, looking: looking)
            self.turnLookRing(looking)
        }
        // the icon picked on the Settings page or the welcome, drawn at once
        NotificationCenter.default.addObserver(forName: MenuIcon.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                let looking = Watcher.shared.firstLook && Watcher.shared.screenLevel == .good
                self?.item.button?.image = MenuIcon.image(level: Watcher.shared.screenLevel, looking: looking)
                self?.turnLookRing(looking)          // the ring turns only in the badge style
            }
        }
        // Reduce motion switched while the ring turns: it stops, or starts, at once
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { guard let self else { return }; self.turnLookRing(self.lastLooking) }
        }
        watcher.start()
        // the link with Cool Head for Chrome, not while taking screenshots (see ChromeLinkServer)
        if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] == nil {
            ChromeLinkServer.shared.start()
            // a Cool Head that moved since Set up, or an update that allows a new extension ID: the file is written again
            if FileManager.default.fileExists(atPath: ChromeCompanion.hostsFolder + "/" + ChromeLink.hostName + ".json"), !ChromeCompanion.hostFileInstalled() {
                ChromeCompanion.installHostFile()
            }
        }
        HardwareWatch.shared.onAlert = { Alerts.remind($0) }
        for source in CardSources.all { source.start(watcher) }    // see CardSources.swift
        Updater.shared.schedule()
        // first launch: there's no window, so open the panel under the icon with a welcome, once; after an update
        // that brought something worth telling, open it once with what's new
        if (!UserDefaults.standard.bool(forKey: "welcomed") || WhatsNew.pending != nil) && ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.showPanel() }
        }
        // for measuring the panel's own load on CI (scripts/check-overhead.sh): open it under the icon at launch and leave
        // it open, as nobody there clicks elsewhere (COOLHEAD_OPEN_PANEL=1); or open it for 10 seconds and close it, as
        // someone who looked and clicked away (COOLHEAD_OPEN_PANEL=brief), then, after the watch of the closed panel, open
        // it three more times with its content out of its window, each for 3 seconds: by a press on the icon held 0.1
        // seconds at 125 seconds, by a tap of 5 ms at 135, and with no press, as from the menu's Settings, at 145
        switch ProcessInfo.processInfo.environment["COOLHEAD_OPEN_PANEL"] {
        case "1": DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.showPanel() }
        case "brief":
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.showPanel() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 11.5) { [weak self] in self?.panel.close() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 125) { [weak self] in self?.pressIcon(for: 0.1) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 128) { [weak self] in self?.panel.close() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 135) { [weak self] in self?.pressIcon(for: 0.005) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 138) { [weak self] in self?.panel.close() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 145) { [weak self] in self?.showPanel() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 148) { [weak self] in self?.panel.close() }
        default: break
        }
        // for testing the whole update path: check and install at launch (COOLHEAD_UPDATE_TEST=1)
        if ProcessInfo.processInfo.environment["COOLHEAD_UPDATE_TEST"] != nil {
            Task { await Updater.shared.check(quiet: false); if case .available = Updater.shared.phase { await Updater.shared.install() } }
        }
        if let path = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] { Snapshot.take(to: path) }
    }

    /// Turns the first look's dashed ring a little at a time, 8 times a second, only while Cool Head looks and the badge
    /// style is chosen, and never with Reduce motion on, where the ring stands still: about 10 seconds after launch, at most
    /// about 70.
    func turnLookRing(_ on: Bool) {
        let turn = on && MenuIcon.style != "melting" && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard turn != (lookTimer != nil) else { return }
        lookTimer?.invalidate(); lookTimer = nil
        guard turn else { return }
        lookTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 8, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.lookPhase = (self.lookPhase + 1.0 / 12).truncatingRemainder(dividingBy: 1)
                self.item.button?.image = MenuIcon.image(level: .good, looking: true, phase: self.lookPhase)
            }
        }
    }

    @objc private func clicked() {
        guard let button = item.button else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            panel.close()
            // a shortcut menu, short: every setting, the version, and updates are on the Settings page in the panel,
            // behind the gear at the right of the toolbar
            // in the Mac's own look, like every menu, whatever Appearance is set to: Appearance is for the panel
            let menu = NSMenu()
            menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "About Cool Head", action: #selector(about), keyEquivalent: "").target = self
            // Cool Head's own action, not NSApplication's terminate:, for which macOS 26 adds an icon that sets this one
            // item apart from the rest; without it, all the menu's items line up
            menu.addItem(withTitle: "Quit Cool Head", action: #selector(quit), keyEquivalent: "q").target = self
            item.menu = menu
            button.performClick(nil)          // shows the menu under the icon
            item.menu = nil                   // so the next left-click opens the panel again
        } else if panel.isVisible {
            panel.close()
        } else {
            panel.show(under: button)
        }
    }

    /// The panel, open on its Settings page.
    @objc func openSettings() {
        // the page first, then the panel, so it's laid out and sized for Settings before it shows (MenuPanel.show)
        Tools.closeAll(Watcher.shared)
        PanelFocus.shared.foldSection()
        Tools.shared.settings = true
        showPanel()
    }

    @objc func about() { About.show() }

    @objc func quit() { NSApp.terminate(nil) }


    /// Nothing is left frozen: paused jobs carry on when Cool Head quits.
    func applicationWillTerminate(_ notification: Notification) {
        Watcher.shared.resumeAllPaused(why: "Cool Head quit")
        // what's held for now and kept by no rule (a limit set from a card, This once, sped up for now): carried for the
        // next launch to put back on the same processes when Cool Head is quitting to open again (an update), so that
        // doesn't end it; ended at a plain Quit (CarriedLimits)
        Watcher.shared.beforeQuit()
        // everything held to a CPU limit runs freely again, so nothing is left stopped
        Watcher.shared.limiter.removeAll()
        // an app's tools run cooler together go back to full speed, or what they start later would stay slow with
        // nothing left to undo it
        Watcher.shared.toolsBackToFullSpeed(why: "Cool Head quit")
        Watcher.shared.closePressureSpell()
        // when each card was last shown, so a card that left within the last minute is not counted again after a restart
        Watcher.shared.cardRecord.flush()
        // a running network test stops with Cool Head (macOS doesn't stop a program's children when it quits)
        MainActor.assumeIsolated { NetworkTester.shared.halt() }
    }


    func showPanel() {
        guard let button = item.button, !panel.isVisible else { return }
        panel.show(under: button)
    }

    /// For CI only (COOLHEAD_OPEN_PANEL=brief): a press on the icon and its release `held` seconds later, given to the app
    /// as a click's would be, so the press is seen (`iconPress`) and the release opens the panel (`clicked`).
    private func pressIcon(for held: TimeInterval) {
        guard let button = item.button, let window = button.window else { return }
        let at = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        func post(_ type: NSEvent.EventType) {
            guard let e = NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                             pressure: type == .leftMouseDown ? 1 : 0) else { return }
            NSApp.postEvent(e, atStart: false)
        }
        post(.leftMouseDown)
        DispatchQueue.main.asyncAfter(deadline: .now() + held) { post(.leftMouseUp) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner])
    }
}

/// At most one quiet notification per card, only for cards that need a look, only when turned on.
enum Alerts {
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "notifications") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "notifications") }
    }

    /// A short reminder (sync to resume, low battery). Never names a project or script.
    static func remind(_ text: String) {
        guard enabled, Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return }
            let c = UNMutableNotificationContent()
            c.title = "Cool Head"
            c.body = text
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
        }
    }

    static func send(_ card: LiveCard) {
        guard enabled, Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return }
            let c = UNMutableNotificationContent()
            c.title = "Cool Head"
            // never the headline: it can hold a project or script name, and macOS keeps notification text
            c.body = card.card.state == .stalled ? "A job is probably stuck. Open Cool Head to see which, and what to do."
                : "Something is busy longer than usual. Open Cool Head to see what, and what to do."
            center.add(UNNotificationRequest(identifier: card.id, content: c, trigger: nil))
        }
    }
}

/// The standard About panel, with what Cool Head is and where its source lives.
@MainActor
enum About {

    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        let body = NSFont.systemFont(ofSize: 11)
        let italic = NSFontManager.shared.convert(NSFont.systemFont(ofSize: 12), toHaveTrait: .italicFontMask)
        let center = NSMutableParagraphStyle(); center.alignment = .center
        let credits = NSMutableAttributedString(string: "Let cooler heads prevail.\n\n", attributes: [.font: italic])
        // the same sentence as the README's opening, the repository's description, and its social card
        credits.append(NSAttributedString(string: "Is your Mac running hot or slow? Cool Head says why in one sentence, with options to act in one click, plus tools to test your network, check your battery and hardware, and clear space.\n\n",
                                          attributes: [.font: body]))
        credits.append(NSAttributedString(string: Edition.current.repositoryName,
                                          attributes: [.font: body, .link: Edition.current.repository]))
        credits.append(NSAttributedString(string: "\n", attributes: [.font: body]))
        credits.append(NSAttributedString(string: "Terms of use",
                                          attributes: [.font: body, .link: Edition.current.terms]))
        credits.addAttribute(.paragraphStyle, value: center, range: NSRange(location: 0, length: credits.length))
        // macOS shows the version and then the build number in brackets; they're the same here, so the build is left out
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits, .applicationName: "Cool Head",
                                                     .applicationVersion: "Version \(CoolHead.version)", .version: ""])
        // in front of the panel, which floats at the menus' level, when it's open; otherwise About opens behind it
        // `NSApp.windows`, not `orderedWindows`, which is empty for an app without a Dock icon, so 0.11.0 found nothing
        // to raise and About still opened behind the panel (tested in a throwaway app)
        if MenuPanel.isOpen {
            for w in NSApp.windows where w is NSPanel && !(w is MenuPanel) && w.isVisible && w.level < .abovePanel { w.level = .abovePanel }
        }
    }
}

/// Appearance from the Settings page (AppearanceChoice), for the panel only, set as it opens and when the choice changes.
/// The right-click menu, About, and the folder choosers keep the Mac's own look, like any other app's menus and windows.
/// Set on the panel's window rather than NSApp.appearance, so nothing else changes, the menu bar icon included, which is
/// drawn in the menu bar's own text color.
@MainActor
enum Look {
    /// nil for System: the window follows the Mac, and changes when the Mac does.
    static var current: NSAppearance? { AppearanceChoice(stored: UserDefaults.standard.string(forKey: AppearanceChoice.key)).appearance }

    /// Light chosen on a Mac in Dark mode, or Dark on a Mac in Light mode. The panel's glass then takes its color from a
    /// desktop in the other look (light glass over a dark desktop came out a flat gray), so the panel is solid instead, in
    /// macOS's window color for its look. Known from the two settings, the choice and the Mac's (NSApp's look, which Cool
    /// Head never sets). The glass still follows what's behind it, so a light Mac with a dark wallpaper keeps light glass
    /// over dark, as macOS's own menus do.
    static var againstMac: Bool {
        guard let chosen = current?.bestMatch(from: [.aqua, .darkAqua]) else { return false }
        return chosen != NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
    }

    /// After a change on the Settings page: the panel, open or not.
    static func applyAll() {
        for case let panel as MenuPanel in NSApp.windows { panel.applyLook() }
    }
}

extension NSWindow.Level {
    /// Just above Cool Head's panel (`.popUpMenu`), for a window opened from it: About, or the folder chooser.
    static let abovePanel = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
}

enum LoginItem {
    static var on: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {}
    }
}

/// The menu bar icon: a melting snowflake with a status badge at its top right. The badge's shape and color both carry
/// the meaning, for people who can't tell the colors apart: green circle, all well; yellow triangle, something needs a
/// look; red octagon, a problem. The flake is drawn in the menu bar's text color at draw time, so it follows light
/// and dark menu bars even though the image isn't a template (templates can't hold color).
enum MenuIcon {
    /// Posted when the icon's style changes, so the menu bar redraws it.
    static let changed = Notification.Name("CoolHeadMenuIconChanged")
    /// "badge": the melting snowflake with a status badge. "melting": the snowflake itself melts as things get worse.
    static var style: String {
        get { UserDefaults.standard.string(forKey: "iconStyle") ?? "badge" }
        set { UserDefaults.standard.set(newValue, forKey: "iconStyle") }
    }

    /// `looking`: Cool Head's first look after launch (see Watcher.firstLook), with nothing yet needing a look: the Status
    /// badge style shows a dashed ring in the circle's place, turning while it looks (a common "working on it" sign), and
    /// the melting style a faint snowflake, so neither says all is well before it was measured. Cool Head for Chrome's icon
    /// shows no badge when it has no reading at all; the ring means one is being taken.
    /// `phase`: how far the first look's dashed ring has turned, 0 to 1.
    /// `appearance`: the look to draw in, for a picture shown in a view (the previews on the Settings page); nil, for the
    /// menu bar, draws in whatever look is current when it draws, which is the menu bar's.
    static func image(level: Watcher.Level, looking: Bool = false, phase: CGFloat = 0, style: String = MenuIcon.style,
                      appearance: NSAppearance? = nil) -> NSImage {
        AppearanceChoice.picture(size: NSSize(width: 20, height: 18), look: appearance) {
            if style == "melting" {
                if looking { flake(center: NSPoint(x: 10, y: 9), r: 7.5, color: NSColor.labelColor.withAlphaComponent(0.4)) } else { melting(level) }
            } else { badged(level, looking: looking, phase: phase) }
        }
    }

    static let ice = ink(IconInk.ice)
    /// Whether the look it's drawing in is light: the menu bar's own look for the menu bar, the panel's for its pictures.
    static var drawingLight: Bool { NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .aqua }
    /// The drops and puddle: deeper in the light look, where the ice blue alone was 1.8:1 (see IconInk).
    static var iceInk: NSColor { drawingLight ? ink(IconInk.iceOnLight) : ice }
    static func ink(_ c: UInt32) -> NSColor { IconInk.color(c) }

    /// The snowflake's spokes; `keep` chooses which spokes are drawn, and `length` how much of each.
    static func flake(center c: NSPoint, r: CGFloat, color: NSColor = .labelColor, width: CGFloat = 1.4, keep: (Int) -> CGFloat = { _ in 1 }) {
        color.setStroke()
        for i in 0..<6 {
            let len = keep(i)
            guard len > 0 else { continue }
            let a = CGFloat(i) * .pi / 3 + .pi / 2
            let spoke = NSBezierPath()
            spoke.move(to: c)
            spoke.line(to: NSPoint(x: c.x + cos(a) * r * len, y: c.y + sin(a) * r * len))
            if len >= 0.7 {
                let m = NSPoint(x: c.x + cos(a) * r * 0.58, y: c.y + sin(a) * r * 0.58)
                for side in [-1.0, 1.0] as [CGFloat] {
                    let b = a + side * .pi / 4
                    spoke.move(to: m)
                    spoke.line(to: NSPoint(x: m.x + cos(b) * r * 0.36, y: m.y + sin(b) * r * 0.36))
                }
            }
            spoke.lineWidth = width
            spoke.lineCapStyle = .round
            spoke.stroke()
        }
    }

    /// The Status badge style: one melting snowflake, the Melting Snowflake's middle drawing with its ice-blue drops and
    /// puddle, the same at every level, so only the badge changes. It ties the style to the app icon's melting snowflake.
    /// The app icon's paler drops and quieter puddle were not used here: they're harder to see at the menu bar's size, so
    /// the ice-blue ones keep the contrast, in a deeper blue in the light look. See docs/BRAND.md.
    static func badged(_ level: Watcher.Level, looking: Bool = false, phase: CGFloat = 0) {
        let tips = droopingFlake(center: NSPoint(x: 8.5, y: 10.2), r: 6.4)
        drips(tips.enumerated().map { (NSPoint(x: $1.x, y: $1.y - 2.2 - CGFloat($0 % 2) * 0.7), 1.0) },
              puddle: NSRect(x: 3.5, y: 0.4, width: 10, height: 1.8))
        // clear a ring for the badge so it stands apart from the flake
        let box = NSRect(x: 12, y: 10.5, width: 7.5, height: 7.5)
        let wide = level == .warning && !looking
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(ovalIn: box.insetBy(dx: wide ? -1.6 : -1, dy: wide ? -1.6 : -1)).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        if looking {
            // the first look: the circle's place, outlined in thick dashes in the menu bar's own ink, and no color, since
            // nothing has been measured to call it green; it turns while Cool Head looks (see AppDelegate.turnLookRing)
            let ring = NSBezierPath(ovalIn: box.insetBy(dx: 1.1, dy: 1.1))
            ring.lineWidth = 1.7
            let dash: [CGFloat] = [2.1, 1.5]
            ring.setLineDash(dash, count: 2, phase: phase * (dash[0] + dash[1]))
            NSColor.labelColor.withAlphaComponent(0.75).setStroke()
            ring.stroke()
            return
        }
        Badge.path(level, in: box).fill(with: level)
    }

    /// Calm: a whole snowflake. Needs a look (something slowing the Mac or needing a look): its lower half has melted,
    /// dripping into a small puddle. A serious problem: it bursts into flames. The level is `Watcher.level(_:)`.
    /// Each drawing fills the whole icon. A yellow or red bar underneath was tried and dropped, because making room for
    /// it shrank the drawings too much; without it they can be bigger.
    static func melting(_ level: Watcher.Level) {
        switch level {
        case .good:
            flake(center: NSPoint(x: 10, y: 9), r: 7.5)
        case .warning:
            // every arm is still there, so it reads as a snowflake: the upper arms sag a little, the lower ones are
            // shorter and droop, and drops fall from their tips into a small puddle
            let tips = droopingFlake(center: NSPoint(x: 10, y: 10.5), r: 6.8)
            drips(tips.enumerated().map { (NSPoint(x: $1.x, y: $1.y - 2.4 - CGFloat($0 % 2) * 0.8), 1.1) },
                  puddle: NSRect(x: 4.5, y: 0.4, width: 11, height: 2.0))
        case .issue:
            onFire()
        }
    }

    /// Problem: it got so hot the snowflake burst into flames. A flame with a wide base, a curving main tip, and two
    /// smaller licks, and inside it the white snowflake it used to be, chosen over several other ideas.
    static func onFire() {
        let f = NSBezierPath()
        f.move(to: NSPoint(x: 10, y: 0.6))
        f.curve(to: NSPoint(x: 3.3, y: 6.6), controlPoint1: NSPoint(x: 5.4, y: 0.6), controlPoint2: NSPoint(x: 3.2, y: 3.2))
        f.curve(to: NSPoint(x: 5.0, y: 13.2), controlPoint1: NSPoint(x: 3.3, y: 9.4), controlPoint2: NSPoint(x: 4.3, y: 11.6))      // left lick
        f.curve(to: NSPoint(x: 7.4, y: 11.0), controlPoint1: NSPoint(x: 5.9, y: 12.0), controlPoint2: NSPoint(x: 6.7, y: 11.2))
        f.curve(to: NSPoint(x: 10.9, y: 17.8), controlPoint1: NSPoint(x: 7.8, y: 13.8), controlPoint2: NSPoint(x: 9.6, y: 15.8))     // main tip
        f.curve(to: NSPoint(x: 13.3, y: 12.4), controlPoint1: NSPoint(x: 12.4, y: 16.2), controlPoint2: NSPoint(x: 13.4, y: 14.4))
        f.curve(to: NSPoint(x: 15.2, y: 14.0), controlPoint1: NSPoint(x: 14.1, y: 12.7), controlPoint2: NSPoint(x: 14.8, y: 13.3))    // right lick
        f.curve(to: NSPoint(x: 16.7, y: 6.6), controlPoint1: NSPoint(x: 16.4, y: 11.6), controlPoint2: NSPoint(x: 16.9, y: 9.2))
        f.curve(to: NSPoint(x: 10, y: 0.6), controlPoint1: NSPoint(x: 16.8, y: 3.2), controlPoint2: NSPoint(x: 14.6, y: 0.6))
        f.close()
        NSGradient(colors: [NSColor.systemRed, NSColor.systemOrange, NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 1)])!.draw(in: f, angle: 90)
        // in the light look the flame's yellow top was 1.3:1, so it gets a dark red edge, deeper at 1x (see IconInk)
        if drawingLight {
            IconInk.strokeInside(f, color: ink(IconInk.flameEdgeOnLightHere), width: 1.0)
        }
        flake(center: NSPoint(x: 10, y: 6.6), r: 4.3, color: .white, width: 1.1)
    }

    /// A snowflake whose arms bend downward as if softening: upper arms sag slightly, lower arms are shorter and droop.
    /// Returns the tips of the three lower arms, where drops form.
    @discardableResult
    static func droopingFlake(center c: NSPoint, r: CGFloat, width: CGFloat = 1.4, color: NSColor = .labelColor, sagScale: CGFloat = 1) -> [NSPoint] {
        color.setStroke()
        var lowerTips: [NSPoint] = []
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3 + .pi / 2
            let lower = sin(a) < -0.1
            let len = r * (lower ? 0.78 : 0.95)
            let sag: CGFloat = (lower ? 1.9 : 0.9) * sagScale
            let end = NSPoint(x: c.x + cos(a) * len, y: c.y + sin(a) * len - sag)
            let control = NSPoint(x: c.x + cos(a) * len * 0.55, y: c.y + sin(a) * len * 0.55)
            let arm = NSBezierPath()
            arm.move(to: c)
            arm.curve(to: end, controlPoint1: control, controlPoint2: control)
            // side branches, also sagging
            let mid = NSPoint(x: c.x + cos(a) * len * 0.58, y: c.y + sin(a) * len * 0.58 - sag * 0.45)
            for side in [-1.0, 1.0] as [CGFloat] {
                let b = a + side * .pi / 4
                arm.move(to: mid)
                arm.line(to: NSPoint(x: mid.x + cos(b) * len * 0.34, y: mid.y + sin(b) * len * 0.34 - sag * 0.5))
            }
            arm.lineWidth = width
            arm.lineCapStyle = .round
            arm.stroke()
            if lower { lowerTips.append(end) }
        }
        return lowerTips
    }

    /// Six plain arms, no side branches: clear even at a few points across.
    static func smallFlake(center c: NSPoint, r: CGFloat) {
        let arms = NSBezierPath()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3 + .pi / 2
            arms.move(to: c)
            arms.line(to: NSPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
        }
        arms.lineWidth = 1.1
        arms.lineCapStyle = .round
        NSColor.white.setStroke()           // white on the flame, in light and dark menu bars alike
        arms.stroke()
    }

    /// The drops falling from the arms' tips (each a place and a size) and the puddle under them, in the ice blue. Where a
    /// point is more than one pixel, a clear gap is cut around each first, so the blue stands apart from the arms (see
    /// IconInk.dropGap); the gap clears what's already drawn, the arms, as the badge's ring does.
    static func drips(_ drops: [(NSPoint, CGFloat)], puddle: NSRect) {
        let shapes = drops.map { drop(at: $0.0, size: $0.1) } + [NSBezierPath(ovalIn: puddle)]
        if IconInk.cutsDropGapHere {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .clear
            for shape in shapes {
                guard let around = shape.copy() as? NSBezierPath else { continue }
                around.lineWidth = IconInk.dropGap * 2; around.lineJoinStyle = .round
                around.fill(); around.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
        }
        iceInk.setFill()
        for shape in shapes { shape.fill() }
    }

    /// A falling drop: round at the bottom, pointed at the top.
    static func drop(at p: NSPoint, size d: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: p.x, y: p.y + d * 1.4))
        path.curve(to: NSPoint(x: p.x, y: p.y - d * 0.5), controlPoint1: NSPoint(x: p.x - d * 0.9, y: p.y), controlPoint2: NSPoint(x: p.x - d * 0.6, y: p.y - d * 0.5))
        path.curve(to: NSPoint(x: p.x, y: p.y + d * 1.4), controlPoint1: NSPoint(x: p.x + d * 0.6, y: p.y - d * 0.5), controlPoint2: NSPoint(x: p.x + d * 0.9, y: p.y))
        return path
    }
}

/// The status badge's shape, shared by the menu bar icon and the panel's status line.
enum Badge {
    static func path(_ level: Watcher.Level, in r: NSRect) -> NSBezierPath {
        switch level {
        case .good:
            return NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5))
        case .warning:
            // an equilateral caution triangle with rounded corners, centred in the box
            // a little larger than the box, so it carries the same weight as the circle and octagon
            let side = r.width * 1.22, h = side * sqrt(3) / 2, cy = r.midY + r.height * 0.04
            let top = NSPoint(x: r.midX, y: cy + h / 2)
            let right = NSPoint(x: r.midX + side / 2, y: cy - h / 2), left = NSPoint(x: r.midX - side / 2, y: cy - h / 2)
            let radius = side * 0.16
            let p = NSBezierPath()
            p.move(to: NSPoint(x: r.midX, y: left.y))
            p.appendArc(from: right, to: top, radius: radius)
            p.appendArc(from: top, to: left, radius: radius)
            p.appendArc(from: left, to: right, radius: radius)
            p.close()
            return p
        case .issue:
            let p = NSBezierPath()
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4 + .pi / 8
                let pt = NSPoint(x: r.midX + cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2)
                i == 0 ? p.move(to: pt) : p.line(to: pt)
            }
            p.close()
            return p
        }
    }

    static func color(_ level: Watcher.Level) -> NSColor {
        IconInk.badgeColor(level)
    }

    /// The panel's version, as SF Symbols with the same shapes.
    static func symbol(_ level: Watcher.Level) -> String {
        switch level { case .good: return "circle.fill"; case .warning: return "exclamationmark.triangle.fill"; case .issue: return "xmark.octagon.fill" }
    }
}

extension NSBezierPath {
    func fill(with level: Watcher.Level) {
        Badge.color(level).setFill(); fill()
        if MenuIcon.drawingLight {
            // in the light look a firm edge in a dark shade of the badge's own color carries the contrast (the yellow
            // alone was 1.4:1), so the color still says the level; a deeper shade at 1x (see IconInk)
            IconInk.strokeInside(self, color: MenuIcon.ink(IconInk.edgeOnLightHere(level)))
        } else {
            // a fine dark edge, as before, in the dark look, where the colors already stand out
            NSColor.black.withAlphaComponent(0.45).setStroke(); lineWidth = 0.6; stroke()
        }
    }
}

/// For screenshots and checks: after 25 seconds of watching, draws the panel in light and dark to PNG files and quits.
/// COOLHEAD_SNAPSHOT=/path/prefix "Cool Head.app/Contents/MacOS/Cool Head"
enum Snapshot {
    /// Cool Head's environment, read once at launch: nothing changes it while Cool Head runs, and reading
    /// ProcessInfo's copies the whole of it each time, which the panel did on every redraw for its screenshot settings.
    static let env = ProcessInfo.processInfo.environment
    /// Behind the panel in a screenshot: the window's color, or nothing with COOLHEAD_SNAPSHOT_CLEAR=1, so the screenshot is
    /// see-through where the panel's glass would be, to lay over a picture of a desktop (screenshots can't capture glass).
    static let behind: AnyShapeStyle = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_CLEAR"] == "1" ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.background)
    static func take(to prefix: String) {
        if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_CHECK"] != nil { Task { await Updater.shared.check(quiet: false) } }
        let after = Double(ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_AFTER"] ?? "") ?? 25
        DispatchQueue.main.asyncAfter(deadline: .now() + after) {
            // the About panel, title bar included, light and dark, to <prefix>-about-light.png and -dark.png
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_ABOUT"] != nil {
                let before = Set(NSApp.windows.map(ObjectIdentifier.init))
                About.show()
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
                if let panel = NSApp.windows.first(where: { !before.contains(ObjectIdentifier($0)) && $0.isVisible }),
                   let frame = panel.contentView?.superview {
                    for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
                        panel.appearance = NSAppearance(named: look)
                        frame.layoutSubtreeIfNeeded()
                        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                        guard let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { continue }
                        frame.cacheDisplay(in: frame.bounds, to: rep)
                        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(prefix)-about-\(name).png"))
                    }
                    panel.close()
                }
            }
            // (COOLHEAD_SNAPSHOT_REPORT=held: opened from the button under what Cool Head is holding back)
            if let how = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_REPORT"] {
                if how == "held" { Tools.shared.reportAboutHeld = true } else { Watcher.shared.showReport = true }
            }
            // the Battery tool's page, with a made-up battery when the screenshot uses example cards
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_BATTERY"] != nil { Tools.shared.battery = true }
            // the Hardware tool's page, with made-up hardware (COOLHEAD_SNAPSHOT_HARDWARE=healthy or issue)
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_HARDWARE"] != nil { Tools.shared.hardware = true }
            // the Cleaner tool's page, with made-up finds
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_CLEANER"] != nil { Tools.shared.cleaner = true }
            // the Settings page
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_SETTINGS"] != nil { Tools.shared.settings = true }
            // Test my network's result, with made-up figures (never this Mac's network)
            // (COOLHEAD_SNAPSHOT_NETWORK=reading, ready, testing or done: the page in that state; fair: a result that is
            // slow to respond, with the fixes it brings; uploads: a fine result but for slow uploads, with the advice for
            // that; failed: a test that could not finish)
            // (COOLHEAD_SNAPSHOT_NETWORK_VPN=all, some or off: a made-up VPN carrying everything, only a few addresses, or
            // none; "done" also shows where websites see you, made up too; nodns: no VPN and no server to look up
            // website names)
            if let state = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_NETWORK"] {
                let kind = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_NETWORK_VPN"] ?? "all"
                let vpn: NetworkCheck.VPN? = kind == "off" || kind == "nodns" ? nil : .init(name: "WireGuard", carries: kind == "some" ? .someAddresses : .everything, lookups: kind != "some")
                let setup = NetworkCheck.Setup(link: .wifi(.init(rssi: -58, noise: -92, rate: 864, channel: 44, band: "5 GHz")), vpn: vpn,
                                               dns: kind == "nodns" ? .none : vpn?.lookups == true ? .internet : .router, dnsName: vpn?.lookups == true ? "Quad9" : nil,
                                               dnsSetBy: vpn?.lookups == true ? .vpn : .network, router: "192.168.1.1", physical: "en0")
                func phase(_ state: String) -> NetworkTester.Phase {
                    state == "reading" ? .reading : state == "ready" ? .ready
                        : state == "testing" ? .testing(started: Date().addingTimeInterval(-9))
                        : state == "fair" ? .done(.done(.init(download: 80_000_000, upload: 20_000_000, rpm: 450)))
                        : state == "uploads" ? .done(.done(.init(download: 300_000_000, upload: 2_000_000, rpm: 1_500)))
                        : state == "failed" ? .done(.failed("The test could not reach Apple's test servers, so the connection may be down."))
                        : .done(.done(.init(download: 240_000_000, upload: 38_000_000, rpm: 1_100)))
                }
                let here = NetworkCheck.Seen(address: "198.51.100.4", country: "US")
                func seen(_ state: String) -> NetworkCheck.Where? {
                    !["done", "fair", "uploads"].contains(state) ? nil
                        : vpn?.carriesWebsites == true ? .seen(.init(address: "203.0.113.7", country: "NL"), around: .other(here))
                        : .seen(here, around: .notAsked)
                }
                // (COOLHEAD_SNAPSHOT_NETWORK_FROM=<a state>: the page in that state first, then in COOLHEAD_SNAPSHOT_NETWORK's
                // as if Start test or Test again had been pressed on it, or with ready, as if Stop had then been pressed;
                // the panel's height before and at moments after, in points, goes to <prefix>-heights.txt)
                if let from = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_NETWORK_FROM"], !from.isEmpty {
                    NetworkTester.shared.show(phase(from), setup: setup, seen: seen(from))
                    let host = NSHostingView(rootView: PanelView(watcher: Watcher.shared).background(Snapshot.behind))
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
                                          backing: .buffered, defer: false)
                    window.contentView = host
                    func settle(_ seconds: Double) -> String {
                        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
                        window.setContentSize(host.fittingSize)
                        host.layoutSubtreeIfNeeded()
                        return String(format: "%.1f (page %.1f)", host.fittingSize.height, MainActor.assumeIsolated { NetworkTester.shared.height })
                    }
                    var lines = ["\(from): " + settle(0.6) + " " + settle(0.2)]
                    NetworkTester.shared.show(phase(state), setup: setup, seen: seen(state), started: true)
                    lines.append("\(state), started from \(from): " + [0.05, 0.3, 1.2].map(settle).joined(separator: " "))
                    try? (lines.joined(separator: "\n") + "\n").write(toFile: "\(prefix)-heights.txt", atomically: true, encoding: .utf8)
                    window.contentView = nil
                } else {
                    NetworkTester.shared.show(phase(state), setup: setup, seen: seen(state))
                }
                // (COOLHEAD_SNAPSHOT_NETWORK_AWAY=1: the view closed, to show the Network tool's running or ready cue)
                if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_NETWORK_AWAY"] != nil { NetworkTester.shared.showAway() }
            }
            // screenshots: run the card whose headline contains this phrase cooler first, to show the pinned row
            if let phrase = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_COOL"],
               let c = Watcher.shared.cards.first(where: { $0.card.headline.contains(phrase) }) {
                _ = Watcher.shared.setCooler(c, on: true)
            }
            // and pause the card whose headline contains this phrase, to show the paused row
            if let phrase = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_PAUSE"],
               let c = Watcher.shared.cards.first(where: { $0.card.headline.contains(phrase) }) {
                _ = Watcher.shared.pauseJob(c)
            }
            for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
                let host = NSHostingView(rootView: PanelView(watcher: Watcher.shared).background(Snapshot.behind))
                host.appearance = NSAppearance(named: look)
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
                                      backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: look)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                // the scrolling middle measures itself after the first layout; let that land, then size again
                RunLoop.current.run(until: Date().addingTimeInterval(0.6))
                window.setContentSize(host.fittingSize)
                host.layoutSubtreeIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(prefix)-\(name).png"))
            }
            // the menu bar icon at each level, on a light and a dark menu bar, at 4x
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 360, pixelsHigh: 320, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            let rows: [(NSColor, NSAppearance.Name, String)] = [(NSColor(white: 0.93, alpha: 1), .aqua, "badge"), (NSColor(white: 0.17, alpha: 1), .darkAqua, "badge"),
                                                                (NSColor(white: 0.93, alpha: 1), .aqua, "melting"), (NSColor(white: 0.17, alpha: 1), .darkAqua, "melting")]
            for (row, (bg, look, style)) in rows.enumerated() {
                bg.setFill(); NSRect(x: 0, y: CGFloat(row) * 80, width: 360, height: 80).fill()
                NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
                    // with COOLHEAD_SNAPSHOT_FIRSTLOOK, the first column is the first look's icon
                    let looking = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_FIRSTLOOK"] != nil
                    for (i, level) in [Watcher.Level.good, .warning, .issue].enumerated() {
                        MenuIcon.image(level: level, looking: looking && i == 0, style: style).draw(in: NSRect(x: 20 + CGFloat(i) * 120, y: CGFloat(row) * 80 + 4, width: 80, height: 72))
                    }
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(prefix)-menu.png"))
            // with COOLHEAD_SNAPSHOT_FIRSTLOOK, the badge style's turning ring beside the three badges, light and dark, as a GIF
            if ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_FIRSTLOOK"] != nil,
               let gif = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(prefix)-menu-look.gif") as CFURL, "com.compuserve.gif" as CFString, 12, nil) {
                CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                for f in 0..<12 {
                    let frame = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 480, pixelsHigh: 160, bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: frame)
                    for (row, (bg, look)) in [(NSColor(white: 0.93, alpha: 1), NSAppearance.Name.aqua), (NSColor(white: 0.17, alpha: 1), .darkAqua)].enumerated() {
                        bg.setFill(); NSRect(x: 0, y: CGFloat(row) * 80, width: 480, height: 80).fill()
                        NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
                            for (i, level) in [Watcher.Level.good, .good, .warning, .issue].enumerated() {
                                MenuIcon.image(level: level, looking: i == 0, phase: CGFloat(f) / 12, style: "badge")
                                    .draw(in: NSRect(x: 20 + CGFloat(i) * 115, y: CGFloat(row) * 80 + 4, width: 80, height: 72))
                            }
                        }
                    }
                    NSGraphicsContext.restoreGraphicsState()
                    if let cg = frame.cgImage { CGImageDestinationAddImage(gif, cg, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.125]] as CFDictionary) }
                }
                CGImageDestinationFinalize(gif)
            }
            NSApp.terminate(nil)
        }
    }
}

/// The panel's frosted background. Its edge is a layer color, which is fixed when set, so it's set again whenever the
/// look changes (Appearance on the Settings page, or the Mac switching between light and dark). In the window's look,
/// not the view's own: a frosted view's look is the vibrant one, where the separator color is an opaque gray (darker
/// than the cards in dark), rather than the faint line the panel has always had.
final class PanelBackground: NSVisualEffectView {
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        edge()
    }

    func edge() {
        (window?.effectiveAppearance ?? effectiveAppearance).performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    /// In place of the glass when Appearance is set against the Mac (Look.againstMac): behind the content, the whole panel.
    private let plain = SolidFill()

    var solid: Bool {
        get { !plain.isHidden }
        set { plain.isHidden = !newValue }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        plain.frame = bounds
        plain.autoresizingMask = [.width, .height]
        plain.isHidden = true
        addSubview(plain)          // first, so the panel's content, added after, is in front of it
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

/// macOS's window color, solid. Drawn in updateLayer, which AppKit calls again whenever the look changes, so the layer's
/// color, fixed once set, follows Light and Dark.
final class SolidFill: NSView {
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor }
}

/// The panel under the menu bar icon: a plain rounded rectangle with the system's translucent menu background, like
/// macOS's own menu bar items (the Battery menu, for one). It replaces NSPopover, which always draws an arrow.
/// It closes when you click elsewhere or press Escape, and follows its content's size up to a maximum height.
@MainActor
final class MenuPanel: NSPanel {
    private let effect = PanelBackground()
    /// Watches the Mac's own look (see Look.againstMac); kept for the panel's life, which is the app's.
    private var macLook: NSKeyValueObservation?

    /// The look from Settings, and the glass or the solid window color under it.
    func applyLook() {
        appearance = Look.current
        effect.solid = Look.againstMac
    }
    private var host: NSHostingController<PanelView>?
    private var monitor: Any?
    private weak var anchor: NSStatusBarButton?

    /// Showing now, so a window opened from it goes in front (`.abovePanel`).
    static var isOpen: Bool { NSApp.windows.contains { $0 is MenuPanel && $0.isVisible } }
    /// While a window opened from the panel is up (the folder chooser), clicks in it don't close the panel: macOS draws
    /// the chooser in its own process, so they arrive as clicks elsewhere, and choosing a folder would close the panel.
    static var keepOpen = false

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: PanelView.width, height: 300), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        hasShadow = true
        backgroundColor = .clear
        isOpaque = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .transient]
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 0.5
        contentView = effect
        applyLook()
        effect.edge()
        // the Mac switching between light and dark can put Appearance against it, or back in step
        macLook = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.applyLook() }
        }
    }

    override var canBecomeKey: Bool { true }      // for typing in Report a problem

    /// The size the content last reported (PanelSize), kept as it arrives, inside a layout pass; the frame follows it
    /// on the next turn of the main queue, or at once when the panel is about to show.
    private var reported: NSSize?

    /// The window's frame has one source, `fit`, from the size the content reports, and never changes inside a layout
    /// pass. Nothing sizes it from constraints: the hosting controller has no sizing options, which would add
    /// constraints for its preferred size (at priority 501, above the window's own 500), and the content fills the
    /// window by its autoresizing mask. With those constraints, AppKit changed the frame inside layout, each change asked
    /// for another layout, and on 29 November 2026 Cool Head 0.21.0 stopped with "more Update Constraints in Window passes
    /// than there are views in the window" (NSWindow _postWindowNeedsUpdateConstraints, under
    /// _changeWindowFrameFromConstraintsIfNecessary) when a card's Nerdy stuff was opened. They also overrode fit's cap at
    /// the screen's height. The content keeps to the window's top left (PanelView), so in the turn before the frame
    /// catches up, only the bottom edge is out of step, and the right edge too when the scroll bar's room comes or goes.
    func setContent(_ controller: NSHostingController<PanelView>) {
        host = controller
        controller.sizingOptions = []
        controller.view.translatesAutoresizingMaskIntoConstraints = true
        controller.view.autoresizingMask = [.width, .height]
        // in the window from launch, so it is built while hidden and the first open finds it ready, then out of it once
        // the panel has been closed a while (see `takeOut`)
        controller.view.frame = effect.bounds
        effect.addSubview(controller.view)
        scheduleTakeOut()
        // keep the top edge under the icon as the content grows or shrinks: after the layout that measured it, at the
        // latest size reported, and only when the frame would change
        PanelSize.report = { [weak self] size in
            self?.reported = size
            DispatchQueue.main.async { MainActor.assumeIsolated { if let self, let s = self.reported { self.fit(s) } } }
        }
    }

    /// How long the panel stays closed before its content leaves the window: 2 minutes, or COOLHEAD_TAKE_OUT_AFTER
    /// seconds on CI (scripts/check-overhead.sh), so a run can watch the panel with its content out.
    static let takeOutAfter = Snapshot.env["COOLHEAD_TAKE_OUT_AFTER"].flatMap(TimeInterval.init).map { max($0, 1) } ?? 120
    /// Set from launch and at each close of the open panel; ended by an open, by a press on the icon (which sets it
    /// again, for a press that doesn't open it), or by firing. Read by nothing else.
    private var takeOutTimer: Timer?
    /// When `prepare` began to put the content back (at the press), for CI's line in `show`; cleared there and by `takeOut`.
    private var preparedAt: UInt64?

    private func scheduleTakeOut() {
        takeOutTimer?.invalidate()
        takeOutTimer = Timer.scheduledTimer(withTimeInterval: Self.takeOutAfter, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.takeOut() }
        }
    }

    /// A SwiftUI view in a window keeps working on what it shows while the window is closed: in a scratch copy of a
    /// panel, 1.3 to 2.0 CPU seconds over 20 seconds of changes, the same with the view hidden, and 0.02 to 0.04 out of
    /// the window (on CI, the closed panel worked about 0.2% to 0.4% of one core less out of it, #206). Out of the window
    /// it does nothing, and its state is kept. But putting it back costs each open about 40 to 70 ms more on CI, and
    /// before #206 the first open's building was done hidden at launch. So it stays in from launch and for 2 minutes
    /// after each close, where an open finds it ready, and leaves only after that; put back, its views' appear runs
    /// again, and one layout brings it up to date (`show`). Laid out once before it leaves, so it takes in what changed
    /// last, as #206 did at the close.
    private func takeOut() {
        takeOutTimer = nil
        preparedAt = nil
        guard !isVisible, let view = host?.view, view.superview != nil else { return }
        view.layoutSubtreeIfNeeded()
        view.removeFromSuperview()
    }

    /// Puts the content back in the window; true if it was out.
    @discardableResult private func attach() -> Bool {
        guard let view = host?.view, view.superview == nil else { return false }
        view.frame = effect.bounds
        effect.addSubview(view)
        return true
    }

    /// From a press on the icon (AppDelegate's `iconPress`): the content goes back before the release opens the panel,
    /// so the open doesn't wait for it. A press that doesn't become a click (dragged off the icon) leaves it in, so it
    /// leaves again after the same wait.
    func prepare() {
        guard !isVisible else { return }
        let pressed = DispatchTime.now().uptimeNanoseconds
        if attach() { preparedAt = pressed }
        scheduleTakeOut()
    }

    func show(under button: NSStatusBarButton) {
        takeOutTimer?.invalidate(); takeOutTimer = nil
        anchor = button
        for source in CardSources.all { source.panelOpened() }     // each at most once a minute
        Watcher.shared.panelOpened()                                // so memory clearing is said only to the open panel
        PanelFocus.shared.opened += 1
        PanelFocus.shared.visible = true
        applyLook()
        PanelReadings.shared.start()                                // the dials' chip temperature, while open
        let began = DispatchTime.now().uptimeNanoseconds
        let putBack = attach()
        // laid out before it shows, so the first frame already has the content's size: show runs from a click or a menu
        // item, never inside a layout pass, so the frame can be set here
        host?.view.layoutSubtreeIfNeeded()
        fit(reported ?? NSSize(width: PanelView.width, height: 300))
        // for CI (scripts/check-overhead.sh): how long the content took to be ready (put back if it was out, laid out, and
        // sized), and to be shown, at the end of this turn of the main thread, where the window is drawn, from the click
        // (or the menu item); and, when the content went back at the press, from the press, which includes that work
        if Snapshot.env["COOLHEAD_OPEN_PANEL"] != nil {
            let ready = Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
            let pressed = preparedAt
            DispatchQueue.main.async {
                let now = DispatchTime.now().uptimeNanoseconds
                let shown = Double(now - began) / 1e6
                let how = putBack ? "its content put back as it opened"
                    : pressed.map { String(format: "its content put back at the press, and shown %.1f ms after the press", Double(now - $0) / 1e6) }
                    ?? "its content in its window"
                FileHandle.standardError.write(String(format: "Cool Head: the panel was ready to show in %.1f ms, and shown in %.1f ms, %@\n",
                                                      ready, shown, how).data(using: .utf8)!)
            }
        }
        preparedAt = nil
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        // close on a click anywhere else; a click on the icon is the icon's own (see IconClick)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let at = event.locationInWindow       // a click in another app has no window here, so this is on the screen
            Task { @MainActor in
                guard let self, !MenuPanel.keepOpen, !self.onIcon(at) else { return }
                self.close()
            }
        }
    }

    /// Whether a point on the screen is on the menu bar icon, where it is now.
    private func onIcon(_ point: NSPoint) -> Bool {
        guard let button = anchor, let bw = button.window else { return false }
        return IconClick.onIcon(point, icon: bw.convertToScreen(button.convert(button.bounds, to: nil)))
    }

    private func fit(_ size: NSSize) {
        guard let button = anchor, let bw = button.window, let screen = bw.screen ?? NSScreen.main else { return }
        let iconFrame = bw.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame
        let w = size.width, h = min(size.height, visible.height - 16)
        // centered under the icon when it opens; while open, its left edge stays put, so when it grows by the scroll
        // bar's room nothing in it moves sideways
        var x = isVisible ? frame.minX : iconFrame.midX - w / 2
        x = min(max(x, visible.minX + 8), visible.maxX - w - 8)
        // whole points, so the frame the window keeps is the one compared: the size rounded up (the content's height is
        // often a half point), the origin rounded, never widened by a half-point x
        let rw = w.rounded(.up), rh = h.rounded(.up)
        let r = NSRect(x: x.rounded(), y: (iconFrame.minY - 6).rounded() - rh, width: rw, height: rh)
        if r != frame { setFrame(r, display: true) }
    }

    override func close() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        // only an open panel's close starts the wait: a right-click closes it whether open or not, which would put off
        // a take-out already due
        if isVisible { Watcher.shared.panelClosed(); scheduleTakeOut() }
        MainActor.assumeIsolated { PanelFocus.shared.visible = false }      // the lake stops
        // every tool closes with the panel, so it always opens with none open; a network test started carries on
        MainActor.assumeIsolated { Tools.closeAll(Watcher.shared) }
        // the content stays in the window for a while, where its views don't disappear, so the dials' readings stop here
        MainActor.assumeIsolated { PanelReadings.shared.stop() }
        super.close()
    }

    override func cancelOperation(_ sender: Any?) { close() }     // Escape
}
