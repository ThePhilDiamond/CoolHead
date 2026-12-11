import Foundation

/// Where the free and Pro line sits for what Cool Head reads about the sources of heat and slowdown (research of
/// 10 December 2026: notes in the owner's side-session folder, slowdown-sources.md). Like `Stranded.available`: one set, so
/// moving a part in or out of it moves every screen that asks `available`. Phil's split (10 December 2026): the explanations
/// are free; the list of past bursts is Pro. Cool Head has no Pro build to ask, so the caller says whether this copy is Pro.
public enum SlowdownSources {
    public enum Part: Hashable, CaseIterable {
        /// The network extensions installed and VPNs connected, on the card of macOS's `nehelper` (NetworkExtensions).
        case networkExtensionFacts
        /// The "Earlier today" list of programs that were busy and are not now.
        case earlierBursts
    }

    /// The parts that need Pro.
    public static let proOnly: Set<Part> = [.earlierBursts]

    public static func available(_ part: Part, pro: Bool, proOnly: Set<Part> = SlowdownSources.proOnly) -> Bool {
        pro || !proOnly.contains(part)
    }
}
