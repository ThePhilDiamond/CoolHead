import Foundation

/// The control that opens a card to its information and options, and closes it again: its words, how it reads aloud, and
/// where it is a button (outlined, bold, full width) rather than a small blue link. It has no fill: a tint over the card
/// took the blue text under 4.5 to 1 on the folded top card, which is itself tinted blue.
///
/// The three controls on a card (the folded card's, the open card's Show less, and the one under the first step of a card
/// inside a group) are buttons, because the small link under the recommended option was easy to miss. The same view serves
/// other lists (See all rules, the Energy week's top three), which keep the link.
public enum MoreButton {
    /// Where the control is.
    public enum Place: Equatable, CaseIterable {
        /// On a folded card, under its recommended option.
        case cardOpens
        /// On an open card, at its end.
        case cardCloses
        /// On a card inside a group, under its first step.
        case groupedCardOpens
        /// Anywhere else a list is shortened (the words are the caller's).
        case list
    }

    public static let showMore = "Show more info and options"
    public static let showLess = "Show less"

    /// The words on the button for a card; nil for a list, whose caller gives them.
    public static func title(_ place: Place) -> String? {
        switch place {
        case .cardOpens, .groupedCardOpens: return showMore
        case .cardCloses: return showLess
        case .list: return nil
        }
    }

    /// A button, not a link.
    public static func isButton(_ place: Place) -> Bool { place != .list }

    /// What the button is, in points: tall enough to aim at (macOS's own large controls are 28 to 32; this is bigger than
    /// the card's other rows), text a step above the card's callout text, a border that shows against the card.
    public static let minHeight: Double = 40
    public static let textSize: Double = 15
    public static let borderWidth: Double = 1.5
    public static let cornerRadius: Double = 10

    /// What VoiceOver says: the words, then what it opens ("Show more info and options: The Python script gen32.py is still
    /// busy"), since several cards each have one and the words alone do not say which.
    public static func voiceOver(title: String, about: String?) -> String { about.map { "\(title): \($0)" } ?? title }

    /// Whether it is open, for VoiceOver's value.
    public static func state(open: Bool) -> String { open ? "Open" : "Closed" }
}
