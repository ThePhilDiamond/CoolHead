import Foundation

/// The words of the menu bar icon picker in Settings (SettingsView.swift, IconStylePicker): what each level means, each
/// style's name and how it shows the level besides color, and what each style draws at each level. A sighted person picks
/// a style by comparing its three drawings; VoiceOver reads the same comparison in words, so nobody picks blind. Cool Head
/// for Chrome's popup says the same of these two styles (Extension/chrome/src/logic/words.js, ICON_LOOKS), and its tests
/// read this file to keep the two in step.
public enum IconPickerWords {
    /// The levels in the order the picker's columns show them, by the word above each column.
    public static let levels = ["All good", "Needs a look", "Problem"]

    public struct Style: Equatable {
        public let key: String, name: String, how: String
        /// What the style draws at each level, in the order of `levels`.
        public let looks: [String]
    }

    public static let styles: [Style] = [
        Style(key: "badge", name: "Status badge", how: "Shapes and colors",
              looks: ["a green circle", "a yellow triangle", "a red octagon"]),
        Style(key: "melting", name: "Melting snowflake", how: "Color-blind friendly",
              looks: ["a whole snowflake", "a melting snowflake", "a snowflake in flames"]),
    ]

    /// What VoiceOver reads after the style's name: each level's word and its drawing, in the columns' order, for example
    /// "All good: a green circle. Needs a look: a yellow triangle. Problem: a red octagon."
    public static func spoken(_ style: Style) -> String {
        zip(levels, style.looks).map { "\($0): \($1)." }.joined(separator: " ")
    }
}
