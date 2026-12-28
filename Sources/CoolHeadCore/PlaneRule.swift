import Foundation

/// The sky in the Network page's advice box while a test runs (drawn by CoolHeadApp's PlaneScene.swift,
/// docs/ANIMATION.md): a folded paper plane crossing on a gentle swell, with clouds, wind curls, and a few small flyers.
/// Where everything is at each moment is kept here, so the still picture and the moving layers agree and the selftest can
/// check them (Fixtures+Plane.swift): nothing jumps when the loop starts over, and neither the bee nor the dragonfly runs
/// into the plane (at night the fireflies drift behind it).
public enum PlaneRule {
    /// Everything repeats exactly every `period` seconds; the plane crosses once in that time.
    public static let period = 12.0
    /// The moment shown with Reduce motion on, or in a screenshot without COOLHEAD_SNAPSHOT_SCENE_T: the plane just past the middle, and the dragonfly hovering.
    public static let still = 6.4
    /// The box the sky was drawn for, one line of advice tall. The flyers keep their size in a taller box; the swells
    /// grow with it.
    public static let height = 34.0
    /// Moments a second at which the flyers' wings and paths are drawn.
    public static let pace = 20
    /// The soft edges: the share of the height at the top and the bottom, and of the width at each side.
    public static let fade = (ends: 0.18, sides: 0.05)
    /// How far each reaches from its middle as PlaneScene draws it, wings up and nose tilted, in points, for keeping them
    /// apart: the plane ahead and behind, the flyers to either side, as they face both ways; and each up and down.
    public static let planeReach = (ahead: 15.0, behind: 9.3, up: 5.2, down: 6.7)
    public static let beeReach = (side: 4.6, up: 5.6, down: 2.4), dragonflyReach = (side: 9.7, up: 7.7, down: 5.3)
    /// How far before the left side the plane starts its crossing, out of sight, and how far past the right side it ends,
    /// where its trail has left too.
    public static let before = 30.0, after = 90.0

    public struct Point: Equatable, Sendable { public var x, y: Double; public init(x: Double, y: Double) { self.x = x; self.y = y } }

    /// How far through the loop `t` is, 0 up to 1, from `phase` of a loop on.
    static func share(_ t: Double, _ phase: Double = 0) -> Double { let s = t / period + phase; return s - s.rounded(.down) }
    static func turn(_ t: Double) -> Double { 2 * .pi * share(t) }

    // MARK: the plane

    /// The plane `u` of the way across, 0 to 1.
    public static func pointAlongPath(_ u: Double, width w: Double, height h: Double) -> Point {
        Point(x: -before + (w + before + after) * u, y: h * 0.5 + 4.5 * h / height * sin(3 * .pi * u + 0.6))
    }
    public static func plane(at t: Double, width w: Double, height h: Double) -> Point { pointAlongPath(share(t), width: w, height: h) }
    /// Which way its nose points there, in radians below level: along its path.
    public static func heading(at t: Double, width w: Double, height h: Double) -> Double {
        atan2(4.5 * h / height * 3 * .pi * cos(3 * .pi * share(t) + 0.6), w + before + after)
    }
    /// The trail it leaves: dashes along its path, each as long as `dash` of the gap from one to the next. They stay
    /// where it left them and fade, the oldest `trailLength` points behind it.
    public static let dashes = 134, dash = 0.45, trailLength = 84.0
    /// How strongly the trail shows `d` points behind the plane: nothing right at its tail, then strong, then fading away.
    public static func trailStrength(_ d: Double) -> Double { d < 4 || d > trailLength ? 0 : pow(1 - d / trailLength, 2) }

    // MARK: the sky

    /// A cloud gathering, drifting 18 points, and melting away once a loop: its middle as shares of the box, and its size.
    public struct Cloud: Sendable { public let x, y, size, phase: Double }
    public static let clouds = [Cloud(x: 0.156, y: 0.38, size: 0.55, phase: 0), Cloud(x: 0.495, y: 0.62, size: 0.45, phase: 0.4), Cloud(x: 0.833, y: 0.35, size: 0.6, phase: 0.72)]
    public static let cloudDrift = 18.0
    public static func cloud(_ c: Cloud, at t: Double, width w: Double, height h: Double) -> Point { Point(x: c.x * w + cloudDrift * (share(t, c.phase) - 0.5), y: c.y * h) }
    /// How much of a thing that comes and goes once a loop shows: none as it starts over, all halfway.
    public static func visibility(_ phase: Double, at t: Double) -> Double { sin(.pi * share(t, phase)) }

    /// A wind curl: one blows right across, the other gathers where it is, drifts a little, and
    /// melts away, gone while the first goes by.
    public struct Curl: Sendable { public let x, y, size, phase: Double; public let across: Bool }
    public static let curls = [Curl(x: 0, y: 0.42, size: 3.6, phase: 0.6, across: true), Curl(x: 0.55, y: 0.55, size: 3.2, phase: 0.05, across: false)]
    public static func curl(_ c: Curl, at t: Double, width w: Double, height h: Double) -> Point {
        let u = share(t, c.phase)
        return Point(x: c.across ? u * (w + 60) - 30 : c.x * w + 22 * u, y: c.y * h)
    }
    public static func curlVisibility(_ c: Curl, at t: Double) -> Double { c.across ? 1 : visibility(c.phase, at: t) }

    /// The sun or the moon: its middle and radius.
    public static func sun(width w: Double, height h: Double) -> (at: Point, radius: Double) { (Point(x: 0.84 * w, y: 0.45 * h), 6.5) }
    /// How long the sun's ray `i` is, as a share of its radius, slowly breathing.
    public static func ray(_ i: Int, at t: Double) -> Double { 0.45 + 0.12 * sin(2 * turn(t) + Double(i)) }
    /// A star's brightness, 0.1 to 1: each twinkles once, twice, or three times a loop.
    public static func twinkle(_ i: Int, at t: Double) -> Double { 0.55 + 0.45 * sin(turn(t) * Double(1 + i % 3) + Double(i)) }

    // MARK: the flyers

    /// The bee, bumbling about the middle; which way it faces (1 right, -1 left).
    public static func bee(at t: Double, width w: Double, height h: Double) -> Point {
        let a = turn(t) + .pi * 7 / 24
        return Point(x: 0.52 * w + 30 * sin(a) + 8 * sin(3 * a), y: h * 0.55 + (10 * sin(2 * a + 0.7) + 1.4 * sin(9 * turn(t))) * h / height)
    }
    public static func beeFaces(at t: Double) -> Double { let a = turn(t) + .pi * 7 / 24; return 30 * cos(a) + 24 * cos(3 * a) >= 0 ? 1 : -1 }

    /// The dragonfly hovers at three places a loop, darting from each to the next in under a second.
    public static let hovers = [Point(x: 0.66, y: 0.36), Point(x: 0.93, y: 0.80), Point(x: 0.14, y: 0.80)]
    static func hover(at t: Double) -> (from: Point, to: Point, dart: Double) {
        let s = (share(t) * 3 + 0.5).truncatingRemainder(dividingBy: 3), i = min(2, Int(s)), part = s - Double(i)
        let d = part < 0.8 ? 0 : (part - 0.8) / 0.2
        return (hovers[i], hovers[(i + 1) % 3], d * d * (3 - 2 * d))
    }
    public static func dragonfly(at t: Double, width w: Double, height h: Double) -> Point {
        let v = hover(at: t), a = turn(t)
        return Point(x: w * (v.from.x + (v.to.x - v.from.x) * v.dart) + 1.2 * sin(11 * a), y: h * (v.from.y + (v.to.y - v.from.y) * v.dart) + sin(7 * a))
    }
    public static func dragonflyFaces(at t: Double) -> Double {
        let v = hover(at: t)
        return v.dart > 0 ? (v.to.x > v.from.x ? 1 : -1) : (v.from.x < 0.5 ? 1 : -1)
    }
    /// The wings' beats, in drawings before they repeat: the bee's two beats in a quarter second, the dragonfly's seven in
    /// a second.
    public static let beeBeats = (beats: 2, drawings: 5), dragonflyBeats = (beats: 7, drawings: 20)

    /// The fireflies at night: where, and how brightly lit, 0 to 1.
    public static let fireflies = 5
    public static func firefly(_ i: Int, at t: Double, width w: Double, height h: Double, noise: (Int, Int) -> Double) -> (at: Point, glow: Double) {
        func fireflyNoise(_ j: Int) -> Double { noise(i * 7 + j, 501) }
        let a = turn(t)
        return (Point(x: w * (0.05 + 0.9 * fireflyNoise(0)) + 14 * sin(a * Double(1 + i % 2) + 6 * fireflyNoise(1)), y: h * (0.25 + 0.5 * fireflyNoise(2)) + 4 * sin(a * Double(2 + i % 3) + 6 * fireflyNoise(3))),
                max(0, sin(a * Double(2 + i % 3) + 6 * fireflyNoise(4))))
    }
}
