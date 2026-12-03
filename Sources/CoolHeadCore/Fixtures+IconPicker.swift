import Foundation

/// Checks for IconPickerWords: VoiceOver reads, for each menu bar icon style, what it draws at each of the three levels,
/// in the columns' order, so a person who can't see the drawings can still compare the styles.
extension Fixture {
    static func iconPickerSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconPickerChecks(_ now: Date) -> [(String, Bool, String)] {
        let levels = IconPickerWords.levels
        var wrong: [String] = []
        // each column's level and its word, pinned: the picker draws the column from this pairing
        let pairs = levels.map { "\($0.level):\($0.word)" }
        if pairs != ["good:All good", "warning:Needs a look", "issue:Problem"] { wrong.append("the columns are \(pairs)") }
        if IconPickerWords.styles.map(\.key) != ["badge", "melting"] {
            wrong.append("the styles are \(IconPickerWords.styles.map(\.key))")
        }
        for style in IconPickerWords.styles {
            let looks = style.looks
            if looks.count != levels.count { wrong.append("\(style.key) has \(looks.count) drawings for \(levels.count) levels") }
            if looks.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) { wrong.append("\(style.key) has an empty drawing") }
            if Set(looks).count != looks.count { wrong.append("\(style.key) says the same of two levels") }
            if style.name.isEmpty || style.how.isEmpty { wrong.append("\(style.key) has no name or no reason") }
        }
        // what VoiceOver reads, word for word
        let said = Dictionary(uniqueKeysWithValues: IconPickerWords.styles.map { ($0.key, IconPickerWords.spoken($0)) })
        let want = [
            "badge": "A dripping snowflake with a mark at its top right. All good: a green circle. Needs a look: a yellow triangle. Problem: a red octagon.",
            "melting": "All good: a whole snowflake. Needs a look: a melting snowflake. Problem: a snowflake in flames.",
        ]
        for (key, text) in want where said[key] != text { wrong.append("\(key) reads \"\(said[key] ?? "nothing")\"") }
        let detail = wrong.isEmpty ? "\(IconPickerWords.styles.count) styles at \(levels.count) levels; the badge reads \"\(said["badge"] ?? "")\""
            : wrong.joined(separator: "; ")
        return [("icon-picker-says-each-level", wrong.isEmpty, detail)]
    }
}
