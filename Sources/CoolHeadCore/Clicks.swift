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
