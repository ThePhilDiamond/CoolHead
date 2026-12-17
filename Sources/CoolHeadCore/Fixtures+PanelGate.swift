import Foundation

/// Checks for PanelGate: the panel's one state, and a click that lands on the icon but is taken as a click elsewhere
/// closes the panel on its press; the icon's release then must not open it again.
extension Fixture {
    static func panelGateSamples(_ now: Date) -> [(String, Card)] { [] }

    static func panelGateChecks(_ now: Date) -> [(String, Bool, String)] {
        let window = PanelGate.sameClick
        func opened() -> PanelGate { var g = PanelGate(); g.opened(); return g }

        // the plain cycle: closed opens, open closes, and again
        var g = PanelGate()
        let cycle = [g.iconClicked(at: 1), { g.opened(); return g.iconClicked(at: 5) }(), { g.closed(); return g.iconClicked(at: 9) }()]
        let plain = cycle == [.open, .close, .open]

        // the bug: pressed at t, a click elsewhere closed it; the release of the same click, a moment later, does nothing
        var a = opened(); a.closedByClick(at: 100)
        let sameClickIgnored = a.iconClicked(at: 100.08) == .ignore
        // and the release is not read twice: a next click, even 0.12 seconds later, opens it
        let thenOpens = a.iconClicked(at: 100.2) == .open

        // the real order: a click elsewhere closes it, and close() then marks it closed by the plain path, which must keep
        // the time of that click
        var real = opened(); real.closedByClick(at: 200); real.closed()
        let closeKeepsTime = real.iconClicked(at: 200.08) == .ignore

        // a slow click (the press held 0.3 seconds) is still one click; a second click after the window opens it
        var slow = opened(); slow.closedByClick(at: 50)
        let slowIgnored = slow.iconClicked(at: 50 + window - 0.01) == .ignore
        var late = opened(); late.closedByClick(at: 50)
        let lateOpens = late.iconClicked(at: 50 + window + 0.01) == .open

        // Escape, a right-click or a tool closing it is no click elsewhere: the next click on the icon opens at once
        var esc = opened(); esc.closed()
        let escOpens = esc.iconClicked(at: 7) == .open
        // a stale click-elsewhere close, then an open and a close by another path, is forgotten
        var stale = opened(); stale.closedByClick(at: 10); stale.opened(); stale.closed()
        let staleForgotten = stale.iconClicked(at: 10.1) == .open
        // an open panel closes on the icon whatever came before
        var open = opened(); open.closedByClick(at: 20); open.opened()
        let openCloses = open.iconClicked(at: 20.1) == .close
        // a release stamped before the press (clocks do not run backwards, but a bad event must not hold the icon dead)
        var odd = opened(); odd.closedByClick(at: 30)
        let oddOpens = odd.iconClicked(at: 29) == .open

        // where a click is: with a window, its position is inside that window; without, on the screen already
        let icon = CGRect(x: 1200, y: 876, width: 30, height: 24)
        let inWindow = IconClick.screenPoint(location: CGPoint(x: 15, y: 12), windowOrigin: CGPoint(x: 1200, y: 876))
        let bare = IconClick.screenPoint(location: CGPoint(x: 1215, y: 888), windowOrigin: nil)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let points = IconClick.onIcon(inWindow, icon: icon, screen: screen) && IconClick.onIcon(bare, icon: icon, screen: screen)
            && !IconClick.onIcon(CGPoint(x: 15, y: 12), icon: icon, screen: screen)     // the same position read as the screen's: the mistake

        return [
            ("panel-gate-plain-cycle", plain, "\(cycle)"),
            ("panel-gate-same-click-does-nothing", sameClickIgnored && thenOpens, "press closed it, release ignored, next click opens"),
            ("panel-gate-window-edges", slowIgnored && lateOpens && oddOpens && closeKeepsTime, "within \(window) seconds ignored, after it opens"),
            ("panel-gate-other-closes-are-not-clicks", escOpens && staleForgotten && openCloses, "Escape, a tool, and a stale close"),
            ("panel-gate-click-position-on-screen", points, "a position inside a window is moved to the screen before it is compared"),
        ]
    }
}
