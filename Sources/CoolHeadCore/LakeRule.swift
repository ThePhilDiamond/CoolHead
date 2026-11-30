import Foundation

/// The lake at the top of the panel (drawn by CoolHeadApp's Lake.swift): when it shows, what it says, and where its sun or
/// moon sits and what the water reflects, kept here so the selftest can check them (Fixtures+Lake.swift).
///
/// It shows while nothing needs a look, as the calm state: during the first look it says Cool Head is scanning, then that it
/// is monitoring. A card that needs a look hides it. Light mode has a setting sun; dark mode, a crescent moon.
public enum LakeRule {
    /// The setting under Look; on to start.
    public static let settingKey = "lakeShown"

    /// Shown while the setting is on, nothing needs a look, and no tool or page fills the middle.
    public static func shows(enabled: Bool, calm: Bool, toolOpen: Bool) -> Bool { enabled && calm && !toolOpen }

    /// The line under it: scanning while Cool Head takes its first look, then monitoring.
    public static func caption(firstLook: Bool) -> String { firstLook ? "Scanning your Mac…" : "Monitoring your Mac" }

    /// Under it during the first look: what Cool Head is reading, or the busy programs it is checking for a minute.
    public static func firstLookDetail(judging: Int) -> String {
        judging == 0 ? "Reading memory, heat, and what's running. This takes about 10 seconds."
            : "Checking \(judging == 1 ? "a busy program" : "\(judging) busy programs") for up to a minute, so a short burst of work is not flagged."
    }

    /// The top row's count of cards that need a look ("1 needs a look", "2 need a look").
    public static func needALook(_ n: Int) -> String { n == 1 ? "1 needs a look" : "\(n) need a look" }
    /// The top row's count, the cards that are probably stuck first, in the card's own words ("1 is probably stuck, 2
    /// need a look"); nil when no card needs a look.
    public static func count(stuck: Int, cards n: Int) -> String? {
        if stuck > 0 { return (stuck == 1 ? "1 is probably stuck" : "\(stuck) are probably stuck") + (n > stuck ? ", " + needALook(n - stuck) : "") }
        return n > 0 ? needALook(n) : nil
    }
    /// The bar back to the cards, when none recommends a fix ("1 card needs a look").
    public static func cardsNeedALook(_ n: Int) -> String { n == 1 ? "1 card needs a look" : "\(n) cards need a look" }

    /// Seconds between frames: 30 a second for the first look, 20 after, while the panel is open; none while it is closed.
    public static func frameInterval(firstLook: Bool) -> Double { firstLook ? 1.0 / 30 : 1.0 / 20 }

    // MARK: - The sky and its reflection

    /// Where things sit in a lake of this size: the far waterline, and the sun or moon, set where the hills dip lowest a
    /// little right of center, its lower part behind them.
    public struct Sky {
        public let width: Double, height: Double, shore: Double
        public let x: Double, y: Double, radius: Double
        public let night: Bool
        public init(width: Double, height: Double, night: Bool, x: Double? = nil, y: Double? = nil) {
            self.width = width; self.height = height; self.night = night
            shore = height * 0.46
            radius = 6.5
            let s = shore
            let dip = stride(from: width * 0.55, through: width * 0.7, by: 1).max { LakeRule.horizon($0, shore: s) < LakeRule.horizon($1, shore: s) } ?? width * 0.62
            self.x = x ?? dip
            self.y = y ?? LakeRule.horizon(dip, shore: s) + 1
        }
    }

    /// The top of the far shore at x: the wooded hills, or, where they dip below it, just above the far waterline.
    public static func horizon(_ x: Double, shore: Double) -> Double { min(shore - 1, shore - 6 - 5 * sin(x / 37) - 3 * sin(x / 13)) }

    /// The moon's shadow: a second disc set off to the upper right, which leaves a crescent.
    public static let crescent = (dx: 3.6, dy: -1.6)

    /// Pines along the far shore: where each stands, as a fraction of the width, and its height in points at 64 tall; the
    /// same every time.
    public static let pines: [(x: Double, height: Double)] = {
        var r = UInt64(5)
        func n() -> Double { r = r &* 6364136223846793005 &+ 1442695040888963407; return Double(r >> 11) / Double(1 << 53) }
        var x = -0.02, out: [(x: Double, height: Double)] = []
        while x < 1.03 { out.append((x, 7 + n() * 8)); x += (5 + n() * 7) / 420 }
        return out
    }()

    /// A pine as drawn: its tip, and its base on the far waterline, half as wide as it is tall and a little more.
    public static func pine(_ p: (x: Double, height: Double), _ s: Sky) -> (x: Double, top: Double, base: Double, halfWidth: Double) {
        let h = p.height * s.height / 64
        return (p.x * s.width, s.shore - h, s.shore, h * 0.275)
    }

    /// Whether a pine stands in front of a point of the sky.
    public static func behindPine(_ x: Double, _ y: Double, _ s: Sky) -> Bool {
        pines.contains { p in
            let t = pine(p, s)
            guard y >= t.top, y <= t.base else { return false }
            return abs(x - t.x) <= t.halfWidth * (y - t.top) / (t.base - t.top)
        }
    }

    /// Whether a point of the sky shows the sun or moon: inside its disc (the crescent at night), above the horizon, and
    /// not behind a pine.
    public static func lit(_ x: Double, _ y: Double, _ s: Sky) -> Bool {
        let inDisc = (x - s.x) * (x - s.x) + (y - s.y) * (y - s.y) <= s.radius * s.radius
        let dx = x - s.x - crescent.dx, dy = y - s.y - crescent.dy
        let inShadow = s.night && dx * dx + dy * dy <= s.radius * s.radius
        return inDisc && !inShadow && y < horizon(x, shore: s.shore) && !behindPine(x, y, s)
    }

    /// One line of the reflection, before the ripples move it.
    public struct Span: Equatable { public let y: Double, x0: Double, x1: Double }

    /// The reflection: only what shows of the sun or moon, flipped about the far waterline, row by row. A point of the sky
    /// at a height above the waterline is reflected the same distance below it; what the hills hide is not reflected.
    public static func reflection(_ s: Sky, rowStep: Double = 1.1, xStep: Double = 0.25) -> [Span] {
        let depth = s.shore - (s.y - s.radius)
        guard depth > 0 else { return [] }
        var spans: [Span] = []
        for y in stride(from: s.shore + 0.8, through: s.shore + depth, by: rowStep) {
            let source = 2 * s.shore - y
            var start: Double?
            for x in stride(from: s.x - s.radius - 0.5, through: s.x + s.radius + 0.5, by: xStep) {
                let on = lit(x, source, s)
                if on && start == nil { start = x }
                if let a = start, !on || x + xStep > s.x + s.radius + 0.5 {
                    spans.append(Span(y: y, x0: a, x1: x))
                    start = nil
                }
            }
        }
        return spans
    }
}
