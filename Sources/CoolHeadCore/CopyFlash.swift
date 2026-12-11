import Foundation

/// The cue that a click on a terminal pane (Nerdy stuff, the Energy week's details, a guide's command) copied it: the pane's
/// border flashes bright green and fades back to its resting border. The title bar's "Copied" is at the top of the pane, which
/// can be scrolled out of view when the click lands lower down; the border is the part that is always in view.
///
/// With Reduce Motion on there is no fade and no glow: the border is solid green for a short moment, then back.
///
/// Lifetime of the state: a click sets `lastClick`; nothing clears it, because the strength is a function of the time since
/// it and is 0 once the flash is over (the view stops its clock then); another click replaces it, which restarts the flash
/// from full strength. Only the pane that was clicked holds one.
public enum CopyFlash {
    /// The border's opacity at rest, as the pane has always drawn it, and at the peak of the flash.
    public static let restingOpacity: Double = 0.22
    public static let peakOpacity: Double = 1.0
    /// Its width in points at rest and at the peak (the border is drawn inside the pane, so the width does not move the layout).
    public static let restingWidth: Double = 1
    public static let peakWidth: Double = 2

    /// How long the fade takes, longer than a blink so it is seen, and how long the still variant stays solid.
    public static let fadeSeconds: Double = 1.5
    public static let stillSeconds: Double = 0.5

    /// The glow around the border at the peak, in points; none with Reduce Motion.
    public static let glowRadius: Double = 10
    /// The dark underlay behind the pane, so the flash shows on a light card, where green on a near-white card is only 1.3 to 1:
    /// its opacity at the peak on a light card (none on a dark one, where the green already shows at 9 to 1), and its blur in
    /// points (a hard edge, not a glow, with Reduce Motion).
    public static let lightUnderlayOpacity: Double = 0.8
    public static let underlayBlur: Double = 4

    /// How long a flash lasts, in seconds.
    public static func duration(reduceMotion: Bool) -> Double { reduceMotion ? stillSeconds : fadeSeconds }

    /// How much of the flash is left, from 1 (just clicked) to 0 (over), `elapsed` seconds after the click. The fade starts
    /// quickly and slows (the whole change is in the first half second or so), as a CSS ease-out would. With Reduce Motion it is
    /// 1 for the whole of its short time, then 0.
    public static func strength(elapsed: Double, reduceMotion: Bool) -> Double {
        guard elapsed >= 0 else { return 0 }
        let d = duration(reduceMotion: reduceMotion)
        if elapsed >= d { return 0 }
        if reduceMotion { return 1 }
        let left = 1 - elapsed / d
        return left * left
    }

    /// The border's opacity for a strength: resting at 0, peak at 1.
    public static func borderOpacity(strength: Double) -> Double { restingOpacity + (peakOpacity - restingOpacity) * strength }
    /// The border's width for a strength.
    public static func borderWidth(strength: Double) -> Double { restingWidth + (peakWidth - restingWidth) * strength }
    /// The green glow's radius for a strength; none with Reduce Motion.
    public static func glow(strength: Double, reduceMotion: Bool) -> Double { reduceMotion ? 0 : glowRadius * strength }
    /// The dark underlay's opacity for a strength: only on a light card.
    public static func underlayOpacity(strength: Double, lightCard: Bool) -> Double { lightCard ? lightUnderlayOpacity * strength : 0 }
    /// The underlay's blur: soft, or hard with Reduce Motion.
    public static func underlayBlurRadius(reduceMotion: Bool) -> Double { reduceMotion ? 0 : underlayBlur }

    /// One pane's flash: when it was last clicked, as seconds on any clock the caller uses throughout.
    public struct State: Equatable {
        public private(set) var lastClick: Double?
        public init() {}

        /// A click: restarts the flash, also when the last one is still fading.
        public mutating func click(at now: Double) { lastClick = now }

        /// The strength now; 0 if never clicked, or the flash is over.
        public func strength(now: Double, reduceMotion: Bool) -> Double {
            guard let t = lastClick else { return 0 }
            return CopyFlash.strength(elapsed: now - t, reduceMotion: reduceMotion)
        }

        /// Whether the view needs to keep drawing, so its clock can stop when the flash is over and the pane costs nothing at rest.
        public func isFlashing(now: Double, reduceMotion: Bool) -> Bool {
            guard let t = lastClick else { return false }
            let e = now - t
            return e >= 0 && e < CopyFlash.duration(reduceMotion: reduceMotion)
        }
    }
}
