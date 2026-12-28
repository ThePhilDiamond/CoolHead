import Foundation

/// The wind farm in the Power page's waiting box while macOS's power log is read (drawn by CoolHeadApp's WindScene.swift,
/// docs/ANIMATION.md): snowy mountains far off, a blue ridge, and green hills, with wind turbines standing on the crests
/// that start one after another and come up to a slow, steady turn. Its shapes and timing are kept here so the selftest
/// can check them (Fixtures+Wind.swift): every turbine stands on its crest, nothing is cut off by the scene's soft top
/// edge, the sun or moon clears the mountains, and the turning starts from rest and never speeds past its steady pace.
/// Every place is a fraction of the scene's width and height, so it fits any box.
public enum WindRule {
    /// The scene's tallest height, in points, at the foot of the waiting box.
    public static let height = 180.0
    /// The scene heights the selftest draws at: the tallest, and the shorter ones a kept box of one or two programs gives.
    public static let checkedHeights = [40.0, 60, 80, 100, 120, 150, height]
    /// The share of the scene's height at the top that fades in from nothing (the drawing's soft edge).
    public static let fade = 0.12
    /// The moment shown with Reduce motion on, or in a screenshot without COOLHEAD_SNAPSHOT_SCENE_T: every turbine turning.
    public static let still = 4.0
    /// 20 frames a second, as the lake after its first look.
    public static let frameInterval = 1.0 / 20
    /// Everything that moves repeats every `loop` seconds once the turbines are turning: the blades, the clouds, the
    /// curls, and the birds each on a period that divides it, so the scene never jumps, and a recording of one loop plays
    /// round without a seam.
    public static let loop = 40.0
    /// The blades on each turbine, alike, so the rotor looks the same after a third of a turn.
    public static let blades = 3
    /// The steady turn, in radians a second: one turn every 8 seconds, five in a loop.
    public static let steady = Double.pi / 4
    /// How long a turbine takes from rest to its steady turn.
    public static let spinUp = 1.5
    /// A blade's length, as a share of its turbine's height.
    public static let blade = 0.62
    /// The sun or moon's radius in points: 9, or in a scene under 120 points tall, smaller with it, so it keeps its place
    /// above the mountains, which shrink with the scene; and its center: high in the sky, but low enough to clear the
    /// faded top.
    public static func sunRadius(height h: Double) -> Double { min(9, h * 0.075) }
    public static func sun(width w: Double, height h: Double) -> Point { Point(x: 0.84 * w, y: max(0.13 * h, fade * h * 0.5 + sunRadius(height: h) + 1)) }

    public struct Point: Equatable, Sendable { public var x, y: Double; public init(x: Double, y: Double) { self.x = x; self.y = y } }

    /// A small seeded random source, so the mountains are jagged but the same in every frame and on every Mac.
    struct Seeded { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

    /// A ridgeline through fixed peaks and saddles, made jagged between them by midpoint displacement; the keys stay where
    /// they are, so a peak is exactly where it was placed.
    public static func jaggedRidge(_ keys: [Point], rough: Double, seed: UInt64) -> [Point] {
        guard let first = keys.first else { return [] }
        var rng = Seeded(s: seed), out = [first]
        for k in keys.indices.dropFirst() {
            var seg = [keys[k - 1], keys[k]], amp = rough * abs(keys[k].x - keys[k - 1].x)
            for _ in 0..<4 {
                var next: [Point] = []
                for i in 0..<(seg.count - 1) {
                    let a = seg[i], b = seg[i + 1]
                    next.append(a)
                    next.append(Point(x: (a.x + b.x) / 2 + (rng.next() - 0.5) * amp * 0.3, y: (a.y + b.y) / 2 + (rng.next() - 0.5) * amp))
                }
                next.append(seg[seg.count - 1]); seg = next; amp *= 0.5
            }
            out.append(contentsOf: seg.dropFirst())
        }
        return out
    }

    /// The far mountains' summits and the saddles after each (fractions), from left to right.
    public static let peaks = [Point(x: 0.10, y: 0.34), Point(x: 0.29, y: 0.22), Point(x: 0.47, y: 0.32), Point(x: 0.60, y: 0.15), Point(x: 0.78, y: 0.29), Point(x: 0.94, y: 0.25)]
    static let saddles = [Point(x: 0.18, y: 0.41), Point(x: 0.38, y: 0.38), Point(x: 0.53, y: 0.40), Point(x: 0.69, y: 0.37), Point(x: 0.86, y: 0.39), Point(x: 1, y: 0.37)]
    /// Snow lies above this share of the height, with a ragged edge.
    public static let snowline = 0.27
    /// The far mountains' ridgeline in points, jagged, from the left edge to the right.
    public static func mountains(width w: Double, height h: Double) -> [Point] {
        let keys = [Point(x: 0, y: 0.44)] + zip(peaks, saddles).flatMap { [$0, $1] }
        return jaggedRidge(keys.map { Point(x: $0.x * w, y: $0.y * h) }, rough: 0.28, seed: 7)
    }

    static func bump(_ x: Double, _ c: Double, _ w: Double) -> Double { exp(-pow((x - c) / w, 2)) }

    /// The land in front of the mountains, back to front.
    public enum Layer: Sendable { case ridge, backHills, frontHills }
    /// A layer's crest, in points, at x points from the left.
    public static func crest(_ layer: Layer, _ x: Double, width w: Double, height h: Double) -> Double {
        let u = x / w
        switch layer {
        case .ridge: return h * (0.53 + 0.05 * sin(u * 8.2 + 0.5) + 0.025 * sin(u * 19 + 1.2))
        case .backHills: return h * (0.82 - 0.22 * bump(u, 0.22, 0.17) - 0.17 * bump(u, 0.70, 0.2))
        case .frontHills: return h * (0.97 - 0.17 * bump(u, 0.04, 0.16) - 0.10 * bump(u, 0.50, 0.22) - 0.15 * bump(u, 0.97, 0.14))
        }
    }

    /// A turbine: where it stands (a fraction of the width), on which layer, its height (a fraction of the scene's), and how
    /// long after the scene appears it starts to turn. Near ones are tall, far ones small.
    public struct Turbine: Sendable { public let x: Double; public let layer: Layer; public let height: Double; public let delay: Double }
    public static let turbines = [
        Turbine(x: 0.43, layer: .ridge, height: 0.11, delay: 0.9), Turbine(x: 0.55, layer: .ridge, height: 0.11, delay: 1.15),
        Turbine(x: 0.88, layer: .ridge, height: 0.11, delay: 1.4),
        Turbine(x: 0.22, layer: .backHills, height: 0.28, delay: 0), Turbine(x: 0.32, layer: .backHills, height: 0.22, delay: 0.3),
        Turbine(x: 0.70, layer: .backHills, height: 0.25, delay: 0.55),
    ]
    /// Where a turbine's foot is, in points: on its layer's crest.
    public static func foot(_ t: Turbine, width w: Double, height h: Double) -> Point {
        Point(x: t.x * w, y: crest(t.layer, t.x * w, width: w, height: h) + 0.5)
    }

    /// How far a turbine's blades have turned at `t` seconds after the scene appears: at rest until its delay, then easing
    /// up to the steady turn over `spinUp` seconds; each starts at its own angle so they never turn in step.
    public static func spin(_ t: Double, delay: Double) -> Double {
        let u = max(0, t - delay), a = steady / (2 * spinUp)
        return (u < spinUp ? a * u * u : steady * (u - spinUp / 2)) + delay * 2.3
    }

    /// The turn as Core Animation plays it (CoolHeadApp's WindLayers builds a turbine's rotor from these, so it follows
    /// `spin` by construction): held at `start` until `delay`, then eased up along `ramp` to `ramped` over `spinUp`
    /// seconds, then one whole turn every `turn` seconds, without end. The selftest checks `angle` agrees with `spin`.
    public struct SpinKeys: Sendable, Equatable {
        public let start, delay, ramped, turn: Double
    }
    public static func spinKeys(delay: Double) -> SpinKeys {
        SpinKeys(start: spin(0, delay: delay), delay: delay, ramped: spin(delay + spinUp, delay: delay), turn: 2 * .pi / steady)
    }
    /// The ease-up's timing curve as a cubic Bezier's two control points (time, share of the way): (1/3, 0) and (2/3, 1/3)
    /// make the share exactly the square of the time's share, which is `spin`'s steady push from rest.
    public static let ramp = (x1: 1.0 / 3, y1: 0.0, x2: 2.0 / 3, y2: 1.0 / 3)
    /// Where the keys put the blades at `t` seconds, worked out as Core Animation does: the ramp's curve solved for the
    /// time's share, then its share of the way.
    public static func angle(_ k: SpinKeys, at t: Double) -> Double {
        if t <= k.delay { return k.start }
        if t < k.delay + spinUp {
            let x = (t - k.delay) / spinUp
            // the Bezier's time at parameter s: solve x(s) = x by bisection, then read y(s)
            func bezierValue(_ a: Double, _ b: Double, _ s: Double) -> Double { 3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s }
            var lo = 0.0, hi = 1.0
            for _ in 0..<60 { let m = (lo + hi) / 2; if bezierValue(ramp.x1, ramp.x2, m) < x { lo = m } else { hi = m } }
            return k.start + (k.ramped - k.start) * bezierValue(ramp.y1, ramp.y2, (lo + hi) / 2)
        }
        return k.ramped + (t - k.delay - spinUp) * 2 * .pi / k.turn
    }

    /// A cloud: how high its middle is (a share of the height), its width (a share of the height, so it keeps its size
    /// beside the hills in a short box), where it first shows (a share of the width), how fast it drifts right in points
    /// a second, how long it takes to show, drift, and melt away again before it starts over, where it is in that at the
    /// scene's start (a share), and whether it passes behind the mountains (far) or in front of them (near). Far clouds
    /// sit low among the peaks, small and slow; near ones higher, larger, and faster.
    public struct Cloud: Sendable { public let y, width, x, speed, period, start: Double; public let near: Bool }
    public static let clouds = [
        Cloud(y: 0.27, width: 0.20, x: 0.10, speed: 1.0, period: 40, start: 0.15, near: false),
        Cloud(y: 0.25, width: 0.15, x: 0.48, speed: 1.0, period: 40, start: 0.65, near: false),
        Cloud(y: 0.21, width: 0.32, x: 0.34, speed: 2.4, period: 20, start: 0.40, near: true),
        Cloud(y: 0.15, width: 0.46, x: 0.03, speed: 3.6, period: 40, start: 0.85, near: true),
    ]
    /// A cloud's height as a share of its width.
    public static let cloudDepth = 0.42
    /// How far through a `period` something is at `t` seconds, from 0 up to 1, `start` of the way in at 0 seconds; a
    /// time before the scene's start counts back from it.
    public static func phase(_ t: Double, period: Double, start: Double) -> Double { let v = t / period + start; return v - v.rounded(.down) }
    /// How far through its period a cloud is at `t` seconds (0 to 1).
    public static func cloudPhase(_ c: Cloud, at t: Double) -> Double { phase(t, period: c.period, start: c.start) }
    /// Where cloud `c`'s middle is at `t` seconds, in points.
    public static func cloudCenter(_ c: Cloud, at t: Double, width w: Double, height h: Double) -> Point {
        Point(x: c.x * w + c.speed * c.period * cloudPhase(c, at: t), y: c.y * h)
    }
    /// How much a cloud shows at `t` seconds: it gathers over the first quarter of its period, holds, and melts away
    /// over the last, so it is gone when it starts over.
    public static func cloudVisibility(_ c: Cloud, at t: Double) -> Double { fadeInOut(cloudPhase(c, at: t)) }
    /// Up from 0 over the first quarter, 1 through the middle, down to 0 over the last quarter: straight lines, so
    /// keys at every eighth give it exactly.
    public static func fadeInOut(_ u: Double) -> Double { min(1, max(0, min(u, 1 - u) * 4)) }

    /// The wind's curls: how high (a share of the height), where a curl that stays shows (a share of the width), its
    /// period, where it is in its period at the start, and whether it blows right across (in from the left, out at the
    /// right) or shows where it is, drifts a little, and fades out again.
    public struct Curl: Sendable { public let y, x, period, start: Double; public let across: Bool }
    public static let curls = [
        Curl(y: 0.13, x: 0, period: 20, start: 0.3, across: true),
        Curl(y: 0.20, x: 0.28, period: 10, start: 0.0, across: false),
        Curl(y: 0.26, x: 0.60, period: 20, start: 0.55, across: false),
    ]
    /// How fast a curl that stays drifts, in points a second.
    public static let curlDrift = 5.0
    /// How far through its period curl `c` is at `t` seconds (0 to 1), and how much it shows: a curl blowing across
    /// always, one that stays gathering and melting away as a cloud does.
    public static func curlPhase(_ c: Curl, at t: Double) -> Double { phase(t, period: c.period, start: c.start) }
    public static func curlVisibility(_ c: Curl, at t: Double) -> Double { c.across ? 1 : fadeInOut(curlPhase(c, at: t)) }
    /// The birds' period to cross, to bob once, and to flap once.
    public static let birdCross = 20.0, birdBob = 4.0, birdFlap = 1.0

    /// Pines at the foot of the hills (fractions of the width, a layer, and a seed for their heights).
    public static let pines: [(x: Double, layer: Layer)] = [0.02, 0.06, 0.09, 0.13, 0.84, 0.90, 0.93, 0.97].map { ($0, .frontHills) }
        + [0.48, 0.52, 0.55, 0.60].map { ($0, .backHills) }
}
