import Foundation

/// Whimsy, in the welcome and under Settings, Look: the one switch every charming animation checks (docs/ANIMATION.md).
/// Off to start. With it off, each one gives way to its plain version: the lake to words, the frost on held-back items
/// to a plain card, the top dials to words, the network ring's rainbow to blue. Reduce motion is separate: it decides
/// whether a drawing moves, Whimsy whether it is drawn.
public enum Whimsy {
    /// The setting's key in the app's defaults. Unset means off.
    public static let key = "whimsy"
    /// Whether it is on; off until someone turns it on.
    public static func on(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: key) }
    /// The app's mark that the welcome was finished (PanelView's WelcomeCard).
    public static let welcomedKey = "welcomed"
    /// Set when someone is done with Whimsy's question, in the welcome or in its card: a fact of its own, so flipping the
    /// switch without finishing never counts as an answer.
    public static let askedKey = "whimsyAsked"
    /// Someone who finished the welcome before Whimsy existed, and has not yet finished its card: the card in the panel
    /// asks them (WhimsyCard), since the frost, the dials, and the rainbow they know now come with Whimsy.
    public static func asks(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: welcomedKey) && !defaults.bool(forKey: askedKey)
    }
    /// The welcome or the card is done: the card never comes back, and Whimsy stays as they left it, on or off.
    public static func decide(_ defaults: UserDefaults = .standard) { defaults.set(true, forKey: askedKey) }
    /// The line under its name: coy on purpose, since turning it on shows what it does at once.
    public static let line = "Strictly optional. Mildly magical."

    /// The top dials' picture with Whimsy off, over the word: the part's own icon for chip load and memory, and a
    /// thermometer for heat, so the chip's load and the chip's heat don't show the same picture side by side (the
    /// label under it names whose heat).
    public static func plainSymbol(_ g: HardwarePage.Gauge) -> String? { g.isTemperature ? "thermometer.medium" : g.symbol }

    /// The confetti when Whimsy is turned on: a burst from the switch, up and out, then a rain from above, falling and
    /// fading out by `length` seconds. Kept here so the selftest can check every piece falls back down and is gone in time.
    public enum Confetti {
        public static let length = 2.6
        /// Pieces fired from the switch; as many again rain from above.
        public static let burst = 80
        public static let count = 160
        public struct Piece: Equatable {
            public let x, y, angle, flip, width, height, opacity: Double
            /// Which of the six colors, in order.
            public let color: Int
            /// From the switch, rather than the rain.
            public let fromSwitch: Bool
        }
        /// Every piece showing `t` seconds after Whimsy was turned on, in a space `width` by `height` with the switch at
        /// (`width` − 18, `height` / 2). None before 0 or from `length` on.
        public static func pieces(at t: Double, width: Double, height: Double) -> [Piece] {
            guard t >= 0, t < length else { return [] }
            var seed: UInt64 = 0xC0FFEE
            func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double((seed >> 33) % 10_000) / 10_000 }
            let fade = t > length - 0.6 ? (length - t) / 0.6 : 1
            var out: [Piece] = []
            for i in 0..<count {
                let fromSwitch = i < burst
                let angle = (-165 + 150 * rnd()) * .pi / 180, speed = 260 + 320 * rnd()
                let delay = fromSwitch ? 0.0 : 0.1 + 0.9 * rnd()
                let x0 = fromSwitch ? width - 18 : width * rnd(), y0 = fromSwitch ? height / 2 : -10.0
                let vx = fromSwitch ? cos(angle) * speed : 20 * (rnd() - 0.5), vy = fromSwitch ? sin(angle) * speed : 30 * rnd()
                let spin = 4 + 8 * rnd(), w = 4 + 2 * rnd(), h = 7 + 4 * rnd()
                let u = t - delay
                guard u > 0 else { continue }
                // air slows each piece (k), gravity pulls it down (g): it rises, slows, and falls at a steady pace
                let k = 2.4, g = 520.0, e = (1 - exp(-k * u)) / k
                out.append(Piece(x: x0 + vx * e + 14 * sin(u * 5 + Double(i)), y: y0 + (vy - g / k) * e + g * u / k,
                                 angle: spin * u, flip: cos(spin * u * 0.7), width: w, height: h, opacity: 0.95 * fade,
                                 color: i % 6, fromSwitch: fromSwitch))
            }
            return out
        }
    }
}
