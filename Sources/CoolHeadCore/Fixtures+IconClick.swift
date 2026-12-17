import Foundation

/// Checks for IconClick: a click on the menu bar icon is the icon's own, so a second click closes the panel rather than
/// closing it on the press and opening it again on the release.
extension Fixture {
    static func iconClickSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconClickChecks(_ now: Date) -> [(String, Bool, String)] {
        // an icon 30 points wide at the top of a 1440 by 900 screen, and one on a display to the left (negative x)
        let icon = CGRect(x: 1200, y: 876, width: 30, height: 24), left = CGRect(x: -400, y: 1056, width: 30, height: 24)
        let main = CGRect(x: 0, y: 0, width: 1440, height: 900), other = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        func screen(of r: CGRect) -> CGRect { r.minX < 0 ? other : main }
        let on: [(String, CGPoint, CGRect)] = [
            ("middle", CGPoint(x: 1215, y: 888), icon),
            ("top edge", CGPoint(x: 1215, y: 900), icon),          // the very top of the screen
            ("bottom edge", CGPoint(x: 1215, y: 876), icon),
            ("left edge", CGPoint(x: 1200, y: 888), icon),
            ("right edge", CGPoint(x: 1230, y: 888), icon),
            ("top-right corner", CGPoint(x: 1230, y: 900), icon),
            ("other display", CGPoint(x: -385, y: 1070), left),
        ]
        let off: [(String, CGPoint, CGRect)] = [
            ("left of it", CGPoint(x: 1199.5, y: 888), icon),
            ("right of it", CGPoint(x: 1230.5, y: 888), icon),
            ("below it", CGPoint(x: 1215, y: 875.5), icon),
            ("in the panel", CGPoint(x: 1215, y: 600), icon),
            ("another menu bar item", CGPoint(x: 1260, y: 888), icon),
            ("no icon, at the origin", CGPoint(x: 0, y: 0), .zero),
            ("no icon, null frame", CGPoint(x: 0, y: 0), .null),
            ("no icon, zero width", CGPoint(x: 1200, y: 888), CGRect(x: 1200, y: 876, width: 0, height: 24)),
        ]
        let wrongOn = on.filter { !IconClick.onIcon($0.1, icon: $0.2, screen: screen(of: $0.2)) }.map(\.0)
        let wrongOff = off.filter { IconClick.onIcon($0.1, icon: $0.2, screen: screen(of: $0.2)) }.map(\.0)
        let detail = wrongOn.isEmpty && wrongOff.isEmpty ? "\(on.count) on the icon, \(off.count) elsewhere"
            : "missed on the icon: \(wrongOn.joined(separator: ", ")); taken as the icon: \(wrongOff.joined(separator: ", "))"
        // A button lower than the menu bar it sits in: the menu bar reaches from y 870 to the screen's top at 900, the
        // button only to 894. Each check below has a click above the button that must count, so none passes on the
        // button's frame alone.
        let short = CGRect(x: 1200, y: 872, width: 30, height: 22), above = CGPoint(x: 1215, y: 900)
        func hit(_ p: CGPoint, _ i: CGRect, _ s: CGRect) -> Bool { IconClick.onIcon(p, icon: i, screen: s) }

        let reaches = hit(above, short, main) && hit(CGPoint(x: 1215, y: 894.5), short, main)
            && hit(CGPoint(x: 1200, y: 900), short, main) && hit(CGPoint(x: 1230, y: 900), short, main)
        let onlyAsWide = hit(above, short, main) && !hit(CGPoint(x: 1199.5, y: 900), short, main)
            && !hit(CGPoint(x: 1230.5, y: 900), short, main) && !hit(CGPoint(x: 1215, y: 871.5), short, main)
        // the panel hangs below the icon, so a press on it, right under the icon or far down, is not the icon's
        let panelElsewhere = hit(above, short, main) && !hit(CGPoint(x: 1215, y: 866), short, main)
            && !hit(CGPoint(x: 1215, y: 500), short, main)
        // no icon on screen: no strip up to the top either
        let nothing = hit(above, short, main) && !hit(CGPoint(x: 0, y: 500), .zero, main) && !hit(above, .null, main)
            && !hit(above, CGRect(x: 1200, y: 872, width: 30, height: 0), main)
            && !hit(above, CGRect(x: 1215, y: 872, width: 0, height: 22), main)
        // a second screen to the left and higher up: the strip goes to that screen's top, no further (a display stacked
        // above it is elsewhere)
        let high = CGRect(x: -1920, y: 200, width: 1920, height: 1080), there = CGRect(x: -400, y: 1252, width: 30, height: 22)
        let second = hit(CGPoint(x: -385, y: 1280), there, high) && !hit(CGPoint(x: -385, y: 1280.5), there, high)
            && !hit(CGPoint(x: -385, y: 900), there, high)
        // no screen for the icon, or one that ends below it: the icon's own frame, no more and no less
        let noScreen = hit(above, short, main)
            && [CGRect.null, .zero, CGRect(x: 0, y: 0, width: 1440, height: 800)].allSatisfy {
                hit(CGPoint(x: 1215, y: 894), short, $0) && !hit(above, short, $0)
            }
        // the strip is only the menu bar's: an icon far below its screen's top (parked low), or just above its own screen
        // while reporting the display stacked on it, takes no clicks up to that top
        let parked = CGRect(x: 1200, y: -22, width: 30, height: 22), upper = CGRect(x: 0, y: 900, width: 1440, height: 1080)
        let hidden = CGRect(x: 1200, y: 902, width: 30, height: 22)
        let onlyTheBar = hit(above, short, main) && !hit(CGPoint(x: 1215, y: 450), parked, main)
            && !hit(CGPoint(x: 1215, y: 1400), hidden, upper)
        // a press at the very top held for 2 seconds: the press leaves the panel to the icon, and the release closes it
        var gate = PanelGate(); gate.opened()
        if !hit(above, short, main) { gate.closedByClick(at: 100) }
        let held = gate.iconClicked(at: 102)

        return [("icon-click-is-the-icons", wrongOn.isEmpty && wrongOff.isEmpty, detail),
                ("icon-click-reaches-the-screen-top", reaches, "above the button, up to the top of its screen"),
                ("icon-click-strip-is-only-as-wide", onlyAsWide, "beside and below it are elsewhere"),
                ("icon-click-on-the-panel-is-elsewhere", panelElsewhere, "a press under the icon is the panel's"),
                ("icon-click-no-icon-no-strip", nothing, "an empty icon frame has nothing above it either"),
                ("icon-click-second-screen", second, "the strip ends at that screen's top"),
                ("icon-click-without-a-screen", noScreen, "only the icon's own frame counts"),
                ("icon-click-strip-is-only-the-menu-bar", onlyTheBar, "an icon far from its screen's top has no strip"),
                ("icon-click-held-at-the-top-closes", held == .close, "a press held 2 seconds at the top: \(held)")]
    }
}
