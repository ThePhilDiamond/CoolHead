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
/// the icon is left to the icon, which closes the panel.
///
/// The icon counts from its bottom edge to the top of its screen, at its own width: the menu bar can reach higher than
/// the icon's button, so a click at the very top of the screen is above the button's frame and still opens or closes
/// the panel. Edges count. With no icon on screen (an empty frame), every click is somewhere else; with no screen for
/// the icon (a null or empty frame), or one whose top is more than a button's height above it, only the icon's own
/// frame counts.
public enum IconClick {
    public static func onIcon(_ point: CGPoint, icon: CGRect, screen: CGRect) -> Bool {
        guard !icon.isNull, !icon.isEmpty else { return false }
        // only a strip no taller than the button: an icon further from its screen's top is not in a menu bar there (a
        // status item parked low, or one reporting the screen above), and a null screen's top is infinitely far
        let top = screen.maxY - icon.maxY <= icon.height ? max(icon.maxY, screen.maxY) : icon.maxY
        return point.x >= icon.minX && point.x <= icon.maxX && point.y >= icon.minY && point.y <= top
    }
}

/// Whether the panel under the menu bar icon is open, and what a press on the icon does, decided in one place so the
/// ways of closing it (the icon, a click elsewhere, Escape, a right-click, a tool) cannot disagree.
///
/// A click on the icon is two events, the press and the release, and the icon acts on the release. A click that lands
/// on the icon but is taken as "elsewhere" on its press (the press's position read wrongly, or the icon's frame out of
/// date for a moment) closes the panel on the press; the release then finds it closed and opens it again: a flash, and
/// the panel stays open. So a press on the icon right after a click elsewhere closed the panel is the same click, and
/// does nothing. Times are `NSEvent.timestamp` (seconds since the Mac started), the press's and the release's own, so
/// a busy main thread that runs the handlers late does not change the order.
public struct PanelGate: Equatable {
    public enum Action: Equatable { case open, close, ignore }

    /// A click's press and release, with room for a slow one; a second, separate click comes after more than this.
    public static let sameClick: TimeInterval = 0.35

    public private(set) var isOpen = false
    /// Set when a click elsewhere closed the panel; read by `iconClicked`; replaced by the next such close, cleared by an open.
    private var closedByPressAt: TimeInterval?

    public init() {}

    /// The panel is on screen.
    public mutating func opened() { isOpen = true; closedByPressAt = nil }

    /// The panel is off screen, by whatever path; keeps the time a click elsewhere closed it.
    public mutating func closed() { isOpen = false }

    /// A click elsewhere (not on the icon) closed it, pressed at `time`.
    public mutating func closedByClick(at time: TimeInterval) { isOpen = false; closedByPressAt = time }

    /// The icon was clicked, released at `time`.
    public mutating func iconClicked(at time: TimeInterval) -> Action {
        if isOpen { return .close }
        if let pressed = closedByPressAt, time >= pressed, time - pressed <= Self.sameClick { closedByPressAt = nil; return .ignore }
        return .open
    }
}

public extension IconClick {
    /// Where a mouse event is on the screen. A click in another app arrives in screen coordinates, but one on a window
    /// of the Mac's own menu bar can arrive with that window and a position inside it: read as screen coordinates, it
    /// lands near the screen's corner, never on the icon.
    static func screenPoint(location: CGPoint, windowOrigin: CGPoint?) -> CGPoint {
        guard let o = windowOrigin else { return location }
        return CGPoint(x: location.x + o.x, y: location.y + o.y)
    }
}
