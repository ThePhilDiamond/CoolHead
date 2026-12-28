import Foundation

/// The lake at the top of the panel (drawn by CoolHeadApp's Lake.swift): when it shows, what it says, and where its sun or
/// moon sits and what the water reflects, kept here so the selftest can check them (Fixtures+Lake.swift).
///
/// It shows while nothing needs a look, as the calm state: during the first look it says Cool Head is scanning, then that it
/// is monitoring. A card that needs a look hides it. Light mode has a setting sun; dark mode, a crescent moon.
public enum LakeRule {
    /// Shown while Whimsy is on (Whimsy.swift; off to start), nothing needs a look, and no tool or page fills the middle.
    public static func shows(enabled: Bool, calm: Bool, toolOpen: Bool) -> Bool { enabled && calm && !toolOpen }

    /// The line under it: scanning while Cool Head takes its first look, then monitoring.
    public static func caption(firstLook: Bool) -> String { firstLook ? "Scanning your Mac…" : "Monitoring your Mac" }

    /// Under it during the first look: what Cool Head is reading, or the busy programs it is checking for a minute.
    public static func firstLookDetail(judging: Int) -> String {
        judging == 0 ? "Reading memory, heat, and what's running. This takes about 10 seconds."
            : "Checking \(judging == 1 ? "a busy program" : "\(judging) busy programs") for up to a minute, so a short burst of work is not flagged."
    }

    /// The bar back to the cards, when none recommends a fix ("1 card needs a look"). The top row's count is
    /// Triage.count.
    public static func cardsNeedALook(_ n: Int) -> String { n == 1 ? "1 card needs a look" : "\(n) cards need a look" }

    /// One throw of the stone, and its ripples settling, in seconds: everything on the lake repeats on it.
    public static let period = 3.4
    /// How many moments of a throw the lake's layers are given, evenly spaced (20 a second), and the selftest samples.
    public static let keys = 68

    /// The angle a moment is at in the throw, for the motions that go round once (or twice) in it.
    public static func phase(_ t: Double) -> Double { t * 2 * .pi / period }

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
        func randomFraction() -> Double { r = r &* 6364136223846793005 &+ 1442695040888963407; return Double(r >> 11) / Double(1 << 53) }
        var x = -0.02, out: [(x: Double, height: Double)] = []
        while x < 1.03 { out.append((x, 7 + randomFraction() * 8)); x += (5 + randomFraction() * 7) / 420 }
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

    // MARK: - The water, lapping at the near shore

    /// The water's curved shape inside its shores, and how it laps at the near shore: deepest in the middle and rising to
    /// meet the far shore at each end. Each stretch of the near edge runs up the shore and draws back on its own, out of
    /// step with the stretches beside it, twice in each throw, so small waves seem to arrive one after another along it.
    public struct Water {
        public let height: Double, shore: Double, left: Double, right: Double, deepest: Double
        public init(_ s: Sky) { height = s.height; shore = s.shore; left = 14; right = s.width - 16; deepest = s.height - 4 }

        /// How deep the water is at x, from 0 at its ends to 1 in the middle.
        public func depth(_ x: Double) -> Double { sin(.pi * max(0, min(1, (x - left) / (right - left)))) }
        /// Where x's stretch of the edge is in the lapping: stretches near each other are a little apart, so they run up
        /// one after another.
        public func stretch(_ x: Double) -> Double { x / 29 + 1.7 * sin(x / 11) }
        /// How far the water has run up the shore at x, t seconds into the throw, from 0 (drawn back) to 1 (as far as it
        /// reaches).
        public func surge(_ x: Double, _ t: Double) -> Double {
            let u = 0.5 + 0.5 * sin(LakeRule.phase(t) * 2 - stretch(x)); return u * u * (3 - 2 * u)
        }
        /// How fast the water at x is running in up the shore at t, from -1 to 1: above 0 while it runs in, and 0 or
        /// below while it stands or draws back. Foam shows only while it runs in.
        public func running(_ x: Double, _ t: Double) -> Double { cos(LakeRule.phase(t) * 2 - stretch(x)) }
        /// The near edge at x, with the water run up the shore by `reach` (0 drawn back, 1 as far as it goes).
        public func near(_ x: Double, reach: Double) -> Double {
            let d = depth(x)
            return shore + 1 + (deepest - shore - 1) * pow(d, 0.35) + d * (1.7 * reach - 0.4)
        }
        /// The near edge at x, t seconds into the throw.
        public func near(_ x: Double, at t: Double) -> Double { near(x, reach: surge(x, t)) }
        /// Where a thing on the near shore stands: at y, or farther forward, beyond where the water ever reaches, and
        /// never below the scene's foot.
        public func placedOnShore(_ x: Double, _ y: Double) -> Double { min(height - 0.5, max(y, near(x, reach: 1) + 2)) }
    }

    // MARK: - The path of light

    /// The path of light on the water under the sun or moon, as on a lake at sunset: only while some of it shows (its
    /// reflection), and narrower and fainter as less of it shows. `centre` is under what the water reflects; `shows` is
    /// how much of the sun's or moon's width shows, 0 to 1.
    public struct Light: Equatable {
        public let centre: Double, shows: Double
        public init?(_ spans: [Span], radius: Double) {
            guard let lo = spans.map(\.x0).min(), let hi = spans.map(\.x1).max() else { return nil }
            centre = (lo + hi) / 2
            shows = min(1, (spans.map { $0.x1 - $0.x0 }.max() ?? 0) / (2 * radius))
        }
    }

    /// One row of the path of light: its height, its middle, and how far it reaches to each side of it.
    public struct Band: Equatable { public let y: Double, mid: Double, left: Double, right: Double }

    /// The path of light's rows, t seconds into the throw: narrow at the far shore and wider toward the viewer, each row
    /// swaying left and right as a wave runs down it, its two edges uneven and each moving on its own.
    public static func bands(_ l: Light, _ s: Sky, at t: Double) -> [Band] {
        let reach = s.height - s.shore, rows = max(2, Int((reach - 4) / 1.7)), phase = phase(t)
        return (0..<rows).map { row in
            let d = Double(row) / Double(rows - 1), r = Double(row)
            let mid = l.centre + (0.8 + 2.4 * d) * sin(phase - d * 4.5) + 0.7 * sin(phase * 2 + r * 1.9)
            let half = (3 + 14 * d) * (0.5 + 0.5 * l.shows)
            return Band(y: s.shore + 2 + (reach - 5) * d, mid: mid,
                        left: half * (0.7 + 0.45 * (0.5 + 0.5 * sin(phase + r * 1.7))),
                        right: half * (0.7 + 0.45 * (0.5 + 0.5 * sin(phase * 2 + r * 2.3 + 1))))
        }
    }
}
