import Foundation

/// Checks for IconPickerWords: VoiceOver reads, for each menu bar icon style, what it draws at each of the three levels,
/// in the columns' order, so a person who can't see the drawings can still compare the styles.
extension Fixture {
    static func iconPickerSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconPickerChecks(_ now: Date) -> [(String, Bool, String)] {
        let levels = IconPickerWords.levels
        var wrong: [String] = []
        if levels != ["All good", "Needs a look", "Problem"] { wrong.append("the levels are \(levels)") }
        if IconPickerWords.styles.map(\.key) != ["badge", "melting"] {
            wrong.append("the styles are \(IconPickerWords.styles.map(\.key))")
        }
        for style in IconPickerWords.styles {
            let looks = style.looks
            if looks.count != levels.count { wrong.append("\(style.key) has \(looks.count) drawings for \(levels.count) levels") }
            if looks.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) { wrong.append("\(style.key) has an empty drawing") }
            if Set(looks).count != looks.count { wrong.append("\(style.key) says the same of two levels") }
            // each level's word, then its drawing, in the columns' order
            let said = IconPickerWords.spoken(style)
            var from = said.startIndex
            for (level, look) in zip(levels, looks) {
                guard let l = said.range(of: "\(level): \(look).", range: from..<said.endIndex) else {
                    wrong.append("\(style.key) does not say \"\(level): \(look).\" in order"); break
                }
                from = l.upperBound
            }
            if style.name.isEmpty || style.how.isEmpty { wrong.append("\(style.key) has no name or no reason") }
        }
        let badge = IconPickerWords.styles.first { $0.key == "badge" }.map(IconPickerWords.spoken) ?? ""
        let detail = wrong.isEmpty ? "\(IconPickerWords.styles.count) styles at \(levels.count) levels; the badge reads \"\(badge)\""
            : wrong.joined(separator: "; ")
        return [("icon-picker-says-each-level", wrong.isEmpty, detail)]
    }
}
