import Foundation

/// Checks for IconClick: a click on the menu bar icon is the icon's own, so a second click closes the panel rather than
/// closing it on the press and opening it again on the release.
extension Fixture {
    static func iconClickSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconClickChecks(_ now: Date) -> [(String, Bool, String)] {
        // an icon 30 points wide at the top of a 1440 by 900 screen, and one on a display to the left (negative x)
        let icon = CGRect(x: 1200, y: 876, width: 30, height: 24), left = CGRect(x: -400, y: 1056, width: 30, height: 24)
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
        let wrongOn = on.filter { !IconClick.onIcon($0.1, icon: $0.2) }.map(\.0)
        let wrongOff = off.filter { IconClick.onIcon($0.1, icon: $0.2) }.map(\.0)
        let detail = wrongOn.isEmpty && wrongOff.isEmpty ? "\(on.count) on the icon, \(off.count) elsewhere"
            : "missed on the icon: \(wrongOn.joined(separator: ", ")); taken as the icon: \(wrongOff.joined(separator: ", "))"
        return [("icon-click-is-the-icons", wrongOn.isEmpty && wrongOff.isEmpty, detail)]
    }
}
