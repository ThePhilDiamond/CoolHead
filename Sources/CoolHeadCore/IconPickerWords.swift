import Foundation

/// The words of the menu bar icon picker in Settings (SettingsView.swift, IconStylePicker): what each level means, each
/// style's name and how it shows the level besides color, and what each style draws at each level. A sighted person picks
/// a style by comparing its three drawings; VoiceOver reads the same comparison in words, so nobody picks blind. Cool Head
/// for Chrome's popup says the same of these two styles (Extension/chrome/src/logic/words.js, ICON_LOOKS), and its tests
/// read this file to keep the two in step.
public enum IconPickerWords {
    /// The levels in the order the picker's columns show them, each with the word above its column. The picker draws each
    /// column from this pairing, so a column's drawing and its word can't come apart.
    public static let levels: [(level: Watcher.Level, word: String)] =
        [(.good, "All good"), (.warning, "Needs a look"), (.issue, "Problem")]

    public struct Style: Equatable, Sendable {
        public let key: String, name: String, how: String
        /// What the style draws at every level, said first, or empty when the drawings at each level say it all.
        public let lead: String
        /// What the style draws at each level, in the order of `levels`.
        public let looks: [String]
    }

    public static let styles: [Style] = [
        Style(key: "badge", name: "Status badge", how: "Shapes and colors",
              lead: "A dripping snowflake with a mark at its top right.",
              looks: ["a green circle", "a yellow triangle", "a red octagon"]),
        Style(key: "melting", name: "Melting snowflake", how: "Color-blind friendly",
              lead: "",
              looks: ["a whole snowflake", "a melting snowflake", "a snowflake in flames"]),
    ]

    /// What VoiceOver reads after the style's name: what it always draws, then each level's word and its drawing, in the
    /// columns' order, for example "A dripping snowflake with a mark at its top right. All good: a green circle. Needs a
    /// look: a yellow triangle. Problem: a red octagon."
    public static func spoken(_ style: Style) -> String {
        let each = zip(levels, style.looks).map { "\($0.word): \($1)." }
        return ([style.lead] + each).filter { !$0.isEmpty }.joined(separator: " ")
    }
}
