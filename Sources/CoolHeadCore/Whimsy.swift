import Foundation

/// Whimsy, in the welcome and under Settings, Look: the one switch every charming animation checks (docs/ANIMATION.md).
/// Off to start. With it off, each one gives way to its plain version: the lake to words, the frost on held-back items
/// to a plain card, the top dials to words, the network ring's rainbow to blue. Reduce motion is separate: it decides
/// whether a drawing moves, Whimsy whether it is drawn.
public enum Whimsy {
    /// The setting's key in the app's defaults. Unset means off.
    public static let key = "whimsy"
    /// Whether it is on; off until someone turns it on.
    public static func isOn(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: key) }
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
    public static func markDecided(_ defaults: UserDefaults = .standard) { defaults.set(true, forKey: askedKey) }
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
            /// Which piece it is, of `count`, whether or not the ones before it show yet: its own for its whole flight.
            public let index: Int
        }
        /// Every piece showing `t` seconds after Whimsy was turned on, in a space `width` by `height` with the switch at
        /// (`width` − 18, `height` / 2). None before 0 or from `length` on.
        public static func pieces(at t: Double, width: Double, height: Double) -> [Piece] {
            let all = flights(width: width, height: height)
            return (0..<count).compactMap { piece($0, all[$0], at: t) }
        }

        /// Each piece's flight: where it starts, how it's thrown, when, how fast it spins, and its size.
        public struct Flight: Sendable { public let fromSwitch: Bool; public let delay, x0, y0, vx, vy, spin, width, height: Double }
        public static func flights(width: Double, height: Double) -> [Flight] {
            var seed: UInt64 = 0xC0FFEE
            func randomFraction() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double((seed >> 33) % 10_000) / 10_000 }
            return (0..<count).map { i in
                let fromSwitch = i < burst
                let angle = (-165 + 150 * randomFraction()) * .pi / 180, speed = 260 + 320 * randomFraction()
                let delay = fromSwitch ? 0.0 : 0.1 + 0.9 * randomFraction()
                let x0 = fromSwitch ? width - 18 : width * randomFraction(), y0 = fromSwitch ? height / 2 : -10.0
                let vx = fromSwitch ? cos(angle) * speed : 20 * (randomFraction() - 0.5), vy = fromSwitch ? sin(angle) * speed : 30 * randomFraction()
                let spin = 4 + 8 * randomFraction(), w = 4 + 2 * randomFraction(), h = 7 + 4 * randomFraction()
                return Flight(fromSwitch: fromSwitch, delay: delay, x0: x0, y0: y0, vx: vx, vy: vy, spin: spin, width: w, height: h)
            }
        }
        /// Piece `i` on its flight `f` at `t` seconds, or nil while it hasn't set off or once the confetti is gone.
        public static func piece(_ i: Int, _ f: Flight, at t: Double) -> Piece? {
            guard t >= 0, t < length else { return nil }
            let u = t - f.delay
            guard u > 0 else { return nil }
            let fade = t > length - 0.6 ? (length - t) / 0.6 : 1
            // air slows each piece (k), gravity pulls it down (g): it rises, slows, and falls at a steady pace
            let k = 2.4, g = 520.0, e = (1 - exp(-k * u)) / k
            return Piece(x: f.x0 + f.vx * e + 14 * sin(u * 5 + Double(i)), y: f.y0 + (f.vy - g / k) * e + g * u / k,
                         angle: f.spin * u, flip: cos(f.spin * u * 0.7), width: f.width, height: f.height, opacity: 0.95 * fade,
                         color: i % 6, fromSwitch: f.fromSwitch, index: i)
        }
    }
}
