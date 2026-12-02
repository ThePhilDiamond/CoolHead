import Foundation

/// The second click of a double click. Test my network's Start test, Stop, and Test again take each other's place in
/// one spot, so a double click's second click would land on the button that just appeared. The click itself says
/// whether it's a second one (its count); a press without a click (the keyboard, VoiceOver, Voice Control, a switch)
/// always counts, however soon after the last.
public enum Clicks {
    /// Whether a press counts: `clickCount` nil for a press without a mouse click; a key held down until it repeats
    /// doesn't press again, as focus has moved to the button that took the pressed one's place.
    public static func counts(clickCount: Int?, keyRepeat: Bool = false) -> Bool { !keyRepeat && (clickCount ?? 1) <= 1 }
}

/// A click on Cool Head's menu bar icon while the panel is open. The panel closes on a click anywhere else, which it
/// watches for as a click in another app; a click on the icon reaches that watcher too, so the panel closed on the
/// press and the icon's own click opened it again on the release: a flicker, and the panel never closed. A click on
/// the icon is left to the icon, which closes the panel. Edges count, since a click at the very top of the screen lands
/// on the icon's top edge; with no icon on screen (an empty frame), every click is somewhere else.
public enum IconClick {
    public static func onIcon(_ point: CGPoint, icon: CGRect) -> Bool {
        guard !icon.isNull, !icon.isEmpty else { return false }
        return point.x >= icon.minX && point.x <= icon.maxX && point.y >= icon.minY && point.y <= icon.maxY
    }
}
