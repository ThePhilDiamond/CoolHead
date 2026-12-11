import Foundation

/// Checks for the card's Show more info and options button (see MoreButton): its words, where it is a button, how it
/// reads aloud, and that its text and border are readable on the card in light and dark.
extension Fixture {
    static func moreButtonSamples(_ now: Date) -> [(String, Card)] { [] }

    static func moreButtonChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []

        // the words, and which places are buttons: the card's three, never a list
        let titles = MoreButton.Place.allCases.map { MoreButton.title($0) ?? "-" }
        let buttons = MoreButton.Place.allCases.filter(MoreButton.isButton)
        out.append(("more-button-words-and-places",
                    titles == ["Show more info and options", "Show less", "Show more info and options", "-"] && buttons == [.cardOpens, .cardCloses, .groupedCardOpens]
                        && MoreButton.title(.list) == nil,
                    "\(titles) | buttons: \(buttons.count)"))

        // big enough to aim at, bold enough to see, and a border that shows
        out.append(("more-button-size", MoreButton.minHeight >= 40 && MoreButton.textSize >= 15 && MoreButton.borderWidth >= 1.5,
                    "height \(MoreButton.minHeight), text \(MoreButton.textSize), border \(MoreButton.borderWidth)"))

        // VoiceOver: the words and what it opens, and whether it is open; a list's control reads the same way
        let about = "The Python script gen32.py is still busy after 22 minutes."
        let say = MoreButton.voiceOver(title: MoreButton.showMore, about: about)
        out.append(("more-button-voiceover",
                    say == "Show more info and options: \(about)" && MoreButton.voiceOver(title: "See all rules", about: nil) == "See all rules"
                        && MoreButton.state(open: true) == "Open" && MoreButton.state(open: false) == "Closed",
                    say))

        // readable: Cool Head blue (light #1769D1, dark #4A9EFF) as text on each card it sits on, 4.5:1, and as the border, 3:1:
        // the card (light #F6F6F6, dark #303030), the folded top card (the accent's tint at 35% over the card, light #E9EFF6,
        // dark #28323E), and the panel's white and black
        let looks: [(String, UInt32, UInt32)] = [("light card", 0x1769D1, 0xF6F6F6), ("dark card", 0x4A9EFF, 0x303030), ("light top card", 0x1769D1, 0xE9EFF6),
                                                 ("dark top card", 0x4A9EFF, 0x28323E), ("white", 0x1769D1, 0xFFFFFF), ("black", 0x4A9EFF, 0x000000)]
        var low: [String] = []
        var least = Double.infinity
        for (name, accent, card) in looks {
            let r = IconInk.contrast(accent, card)
            least = min(least, r)
            if r < 4.5 { low.append("\(name): \(String(format: "%.2f", r)):1") }
        }
        out.append(("more-button-readable", low.isEmpty, low.isEmpty ? "least \(String(format: "%.2f", least)):1" : low.joined(separator: "; ")))
        return out
    }
}
