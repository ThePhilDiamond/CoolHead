import Foundation

/// The good news in Test my network's box when a test finds nothing to improve (drawn by CoolHeadApp's GoodNewsSeal, with
/// Whimsy on; docs/ANIMATION.md): the seal's ring drawn round, its check drawn in, and a small sparkle that comes and
/// goes; then it stays still. Its timing is kept here so the selftest can check it (Fixtures+GoodNews.swift).
public enum GoodNewsRule {
    /// The whole drawing, in seconds; after it the seal stays as drawn.
    public static let duration = 1.2

    /// The share of each stroke drawn at `t` seconds: the ring first, the check overlapping its end, then the sparkle,
    /// which rises and falls back to nothing.
    public static func strokes(at t: Double) -> (ring: Double, check: Double, sparkle: Double) {
        let p = max(0, min(1, t / duration))
        func ease(_ x: Double) -> Double { let c = max(0, min(1, x)); return c * c * (3 - 2 * c) }
        return (ease(p / 0.5), ease((p - 0.45) / 0.35), max(0, sin(min(1, max(0, (p - 0.7) / 0.3)) * .pi)))
    }
}
