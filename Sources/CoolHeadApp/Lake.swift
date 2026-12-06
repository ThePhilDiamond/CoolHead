import SwiftUI
import QuartzCore
import CoolHeadCore

/// The lake at the top of the panel, while nothing needs a look (LakeRule), in the house style of docs/ANIMATION.md: a
/// stone skipping across a curved lake from the near shore, wooded hills on the far shore, grass at the left and reeds at
/// the right, the water lapping at the shore, and, in light mode, a low sun setting behind the hills, or in dark mode, a
/// crescent moon with a few stars. A path of light sways on the water under the sun or moon, only while some of it shows.
/// Moved by Core Animation (LakeLayers), so the app does no work per frame; it runs only while the panel shows it, and
/// stands still, drawn once, with Reduce motion on and in a screenshot. Under it, what Cool Head is doing.
struct LakeView: View {
    var firstLook: Bool
    /// During the first look: what it is reading, or the busy programs it is checking.
    var detail: String? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 4) {
            let colors = Lake.Colors(dark: scheme == .dark)
            MovingScene(still: Lake.still, scene: LakeLayers(), moment: Lake.snapshotT) { t in Lake.picture(at: t.truncatingRemainder(dividingBy: Lake.period), colors: colors) }
                .frame(height: Lake.height)
                .accessibilityHidden(true)
            Text(LakeRule.caption(firstLook: firstLook)).font(.callout.weight(.medium)).foregroundStyle(Ink.muted)
            if let detail {
                Text(detail).font(.callout).foregroundStyle(Ink.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 6)
        .accessibilityElement(children: .combine)
    }
}

enum Lake {
    static let height: CGFloat = 48
    /// One throw, and its ripples settling, in seconds (LakeRule.period).
    static let period = LakeRule.period
    /// The moment shown with Reduce motion on: the stone between its first and second touches, ripples behind it.
    static let still = 0.95
    /// For screenshots: one moment of the throw (COOLHEAD_SNAPSHOT_LAKE_T), so a render shows the stone where it is wanted.
    static let snapshotT = SceneTime.moment("COOLHEAD_SNAPSHOT_LAKE_T", upTo: period)
    /// No hard edges: the scene fades in over this much of its height at the top, and of its width at each side.
    static let fade = (top: 0.14, sides: 0.06)
    /// How many moments of the throw the layers are given, evenly spaced (20 a second); Core Animation moves each thing
    /// smoothly from one to the next.
    static let keys = LakeRule.keys

    /// Cool Head blue for the water, light #1769D1 or dark #4A9EFF, given as fixed colors: Canvas drew the dynamic one in its
    /// light blue on a dark panel. `warm` is the sun's orange, or at night the moon's silver; `card` is the panel behind,
    /// which the hills are filled with so the sun sets behind them; `cattail` is the reeds' brown tops; `sand`, `wetSand`,
    /// `pebble`, and `foam` are the beach and the water's edge on it.
    struct Colors {
        let water, stone, green, bank, warm, card, cattail, sand, wetSand, pebble, foam: Color
        let night: Bool
        init(dark: Bool) {
            night = dark
            water = dark ? Color(red: 0.290, green: 0.620, blue: 1.0) : Color(red: 0.090, green: 0.412, blue: 0.820)
            stone = dark ? Color(white: 0.85) : Color(white: 0.25)
            green = dark ? Color(red: 0.42, green: 0.64, blue: 0.48) : Color(red: 0.24, green: 0.45, blue: 0.33)
            bank = dark ? Color(red: 0.26, green: 0.29, blue: 0.27) : Color(red: 0.80, green: 0.83, blue: 0.80)
            warm = dark ? Color(red: 0.86, green: 0.90, blue: 0.98) : Color(red: 0.96, green: 0.62, blue: 0.20)
            card = dark ? Color(red: 0.13, green: 0.13, blue: 0.14) : Color(red: 0.985, green: 0.985, blue: 0.99)
            cattail = dark ? Color(red: 0.66, green: 0.52, blue: 0.38) : Color(red: 0.47, green: 0.33, blue: 0.21)
            sand = dark ? Color(red: 0.33, green: 0.31, blue: 0.27) : Color(red: 0.89, green: 0.84, blue: 0.72)
            wetSand = dark ? Color(red: 0.25, green: 0.24, blue: 0.22) : Color(red: 0.76, green: 0.70, blue: 0.58)
            pebble = dark ? Color(red: 0.50, green: 0.50, blue: 0.48) : Color(red: 0.58, green: 0.57, blue: 0.54)
            foam = dark ? Color(red: 0.85, green: 0.90, blue: 1.0) : .white
        }
    }

    struct Hop { let from: Double, to: Double, height: Double, seconds: Double, half: Bool }
    /// Each hop, along the throw (0 at the bank, 1 far out): the first starts at the top of its arc, as if thrown.
    static let hops = [Hop(from: 0.00, to: 0.30, height: 18, seconds: 0.55, half: true),
                       Hop(from: 0.30, to: 0.56, height: 12, seconds: 0.5, half: false),
                       Hop(from: 0.56, to: 0.76, height: 7, seconds: 0.4, half: false),
                       Hop(from: 0.76, to: 0.90, height: 4, seconds: 0.32, half: false),
                       Hop(from: 0.90, to: 0.98, height: 2, seconds: 0.25, half: false)]
    static let touches: [(at: Double, p: Double)] = { var t = 0.0; return hops.map { t += $0.seconds; return (t, $0.to) } }()

    /// The whole lake still at `t` seconds into the throw, with its soft edges (Reduce motion and screenshots; LakeLayers
    /// moves the same pieces).
    static func picture(at t: Double, colors: Colors) -> some View {
        Canvas { c, size in draw(&c, size: size, t: t, colors: colors) }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade.top), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade.sides), .init(color: .black, location: 1 - fade.sides), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
    }

    /// The whole lake at `t`: what stands still, then the water, then everything that moves over it, as the layers stack
    /// them.
    static func draw(_ c: inout GraphicsContext, size: CGSize, t: Double, colors: Colors) {
        let plan = Plan(size: size, colors: colors)
        plan.drawStill(&c)
        let water = plan.water(at: t)
        c.fill(water, with: .linearGradient(Gradient(colors: plan.waterWash), startPoint: CGPoint(x: 0, y: plan.sky.shore), endPoint: CGPoint(x: 0, y: size.height)))
        for m in plan.marks(at: t) {
            var g = c
            if m.onWater { g.clip(to: water) }
            g.translateBy(x: m.at.x, y: m.at.y)
            if m.blur > 0 { g.addFilter(.blur(radius: m.blur)) }
            switch m.ink {
            case .fill: g.fill(m.path, with: .color(m.color.opacity(m.strength)))
            case .stroke(let w): g.stroke(m.path, with: .color(m.color.opacity(m.strength)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// Something drawn over the still picture at one moment: a path, set at `at`, filled or stroked in a color at a
    /// strength, over everything or on the water only (clipped to the water as it is then), and softened by `blur` points.
    /// The moving part of the lake is a list of these, the same things in the same order at every moment, so the layers
    /// can move each one from moment to moment.
    struct Mark {
        enum Ink: Equatable { case fill, stroke(Double) }
        var path: Path
        var at: CGPoint = .zero
        var color: Color
        var strength: Double
        var ink: Ink
        var onWater = false
        var blur = 0.0
    }

    /// Whether two moments of one thing can be moved between: drawn the same way, and its shape made of the same kinds
    /// of steps in the same order (lines, curves, and closes), which Core Animation needs to move one shape into another.
    static func alike(_ a: Mark, _ b: Mark) -> Bool {
        a.ink == b.ink && a.onWater == b.onWater && a.blur == b.blur && steps(a.path) == steps(b.path)
    }
    /// The kinds of steps a shape is drawn in, in order.
    static func steps(_ p: Path) -> [CGPathElementType] {
        var out: [CGPathElementType] = []; p.cgPath.applyWithBlock { out.append($0.pointee.type) }; return out
    }

    /// The stone, `s` times its size near the shore, tilted a little, its middle at x, y.
    static func stone(x: Double, y: Double, s: Double) -> Path {
        Path(ellipseIn: CGRect(x: -3.6, y: -2.0, width: 7.2, height: 4.0))
            .applying(CGAffineTransform(scaleX: s, y: s).concatenating(CGAffineTransform(rotationAngle: -10 * .pi / 180)).concatenating(CGAffineTransform(translationX: x, y: y)))
    }

    /// The lake laid out for one size, light or dark: where the sky, the water, and the path of light are.
    struct Plan {
        let k: Colors
        let sky: LakeRule.Sky
        let lake: LakeRule.Water
        let light: LakeRule.Light?
        let W: Double, H: Double

        init(size: CGSize, colors: Colors) {
            k = colors; W = size.width; H = size.height
            sky = LakeRule.Sky(width: W, height: H, night: colors.night)
            lake = LakeRule.Water(sky)
            light = LakeRule.Light(LakeRule.reflection(sky), radius: sky.radius)
        }

        /// The water's wash, darker at the far shore and paler toward the viewer.
        var waterWash: [Color] { [k.water.opacity(0.26), k.water.opacity(0.12)] }

        /// The near edge, along the water from end to end, at the height `y` gives for each point.
        func edge(_ y: (Double) -> Double) -> Path {
            var p = Path(); p.move(to: CGPoint(x: lake.left, y: y(lake.left)))
            for x in stride(from: lake.left, through: lake.right, by: 2) { p.addLine(to: CGPoint(x: x, y: y(x))) }
            return p
        }

        /// The water at t: one curved shape inside its shores, its near edge where the lapping has it then.
        func water(at t: Double) -> Path {
            var p = Path(); p.move(to: CGPoint(x: lake.left, y: sky.shore)); p.addLine(to: CGPoint(x: lake.right, y: sky.shore))
            for x in stride(from: lake.right, through: lake.left, by: -2) { p.addLine(to: CGPoint(x: x, y: lake.near(x, at: t))) }
            p.closeSubpath()
            return p
        }

        /// Drawn as the other scenes are (docs/ANIMATION.md): a pencil line, then a faint second pass set off a little.
        static func pencil(_ g: GraphicsContext, _ p: Path, _ col: Color, _ w: Double = 1.0, _ a: Double = 0.9) {
            g.stroke(p, with: .color(col.opacity(a)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            var o = g; o.translateBy(x: pencilOffset.x, y: pencilOffset.y)
            o.stroke(p, with: .color(col.opacity(a * 0.35)), style: StrokeStyle(lineWidth: w * 0.7, lineCap: .round, lineJoin: .round))
        }
        static let pencilOffset = CGPoint(x: 0.5, y: -0.35)

        /// What stands still, drawn once: the sky's warmth, the sun or moon, the far hills with their pines, and the land
        /// round the lake with its beach of sand and pebbles.
        func drawStill(_ c: inout GraphicsContext) {
            let shore = sky.shore
            var skyLayer = c
            skyLayer.clip(to: Path(CGRect(x: 0, y: 0, width: W, height: shore)))
            var warmth = skyLayer; warmth.addFilter(.blur(radius: 8))
            warmth.fill(Path(ellipseIn: CGRect(x: sky.x - 40, y: sky.y - 26, width: 80, height: 40)), with: .color(k.warm.opacity(k.night ? 0.12 : 0.22)))
            // the sun, or a crescent moon (the disc less a second one set off to the upper right), set where the hills dip
            let disc = Path(ellipseIn: CGRect(x: sky.x - sky.radius, y: sky.y - sky.radius, width: sky.radius * 2, height: sky.radius * 2))
            if k.night {
                var moon = skyLayer
                moon.clip(to: Path(ellipseIn: CGRect(x: sky.x - sky.radius + LakeRule.crescent.dx, y: sky.y - sky.radius + LakeRule.crescent.dy, width: sky.radius * 2, height: sky.radius * 2)), options: .inverse)
                moon.fill(disc, with: .color(k.warm.opacity(0.85)))
            } else {
                skyLayer.fill(disc, with: .color(k.warm.opacity(0.6)))
                skyLayer.stroke(disc, with: .color(k.warm.opacity(0.8)), lineWidth: 0.8)
            }
            // the far hills hide what is behind them, so the sun sets behind them: a green wash, the ridge in pencil, pines
            var hills = Path(); hills.move(to: CGPoint(x: 0, y: shore))
            for x in stride(from: 0.0, through: W, by: 3) { hills.addLine(to: CGPoint(x: x, y: LakeRule.horizon(x, shore: shore))) }
            hills.addLine(to: CGPoint(x: W, y: shore)); hills.closeSubpath()
            c.fill(hills, with: .color(k.card)); c.fill(hills, with: .color(k.green.opacity(0.26)))
            var ridge = Path(); ridge.move(to: CGPoint(x: 0, y: LakeRule.horizon(0, shore: shore)))
            for x in stride(from: 0.0, through: W, by: 3) { ridge.addLine(to: CGPoint(x: x, y: LakeRule.horizon(x, shore: shore))) }
            Self.pencil(c, ridge, k.green, 0.8, 0.7)
            for p in LakeRule.pines {
                let tr = LakeRule.pine(p, sky)
                var tri = Path(); tri.move(to: CGPoint(x: tr.x, y: tr.top)); tri.addLine(to: CGPoint(x: tr.x + tr.halfWidth, y: tr.base)); tri.addLine(to: CGPoint(x: tr.x - tr.halfWidth, y: tr.base)); tri.closeSubpath()
                c.fill(tri, with: .color(k.green.opacity(0.8))); Self.pencil(c, tri, k.green, 0.6, 0.5)
            }
            // the land round the lake, to the front of the scene: grass, then at the water a beach of sand with pebbles,
            // darker where the water has wet it
            var land = Path(); land.move(to: CGPoint(x: 0, y: shore)); land.addLine(to: CGPoint(x: lake.left, y: shore))
            for x in stride(from: lake.left, through: lake.right, by: 2) { land.addLine(to: CGPoint(x: x, y: lake.near(x, reach: 0))) }
            land.addLine(to: CGPoint(x: lake.right, y: shore)); land.addLine(to: CGPoint(x: W, y: shore))
            land.addLine(to: CGPoint(x: W, y: H)); land.addLine(to: CGPoint(x: 0, y: H)); land.closeSubpath()
            c.fill(land, with: .color(k.bank.opacity(0.75)))
            c.fill(land, with: .linearGradient(Gradient(colors: [k.green.opacity(0.14), k.green.opacity(0.30)]), startPoint: CGPoint(x: 0, y: shore), endPoint: CGPoint(x: 0, y: H)))
            var beach = c; beach.clip(to: land)
            let rest = edge { lake.near($0, reach: 0) }
            beach.stroke(rest, with: .color(k.sand.opacity(0.55)), style: StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round))
            beach.stroke(rest, with: .color(k.sand), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            beach.stroke(edge { lake.near($0, reach: 1) - 0.4 }, with: .color(k.wetSand), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            var pebbleSeed = UInt64(3)
            func pr() -> Double { pebbleSeed = pebbleSeed &* 6364136223846793005 &+ 1442695040888963407; return Double(pebbleSeed >> 11) / Double(1 << 53) }
            for _ in 0..<Int(W / 14) {
                let x = lake.left + 4 + (lake.right - lake.left - 8) * pr(), out = 1 + 4.5 * pr(), w = 1.3 + 1.4 * pr(), h = w * (0.55 + 0.2 * pr()), tone = pr()
                let y = lake.near(x, reach: 0) + out * (0.4 + 0.6 * lake.depth(x))
                guard y < H - 0.6 else { continue }
                beach.fill(Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)), with: .color(k.pebble.opacity(0.55 + 0.35 * tone)))
            }
        }

        /// Everything over the still picture at t, in the order it's drawn: the stars, the path of light and the wavelets
        /// on the water, the shores in pencil with the foam, the stone and its ripples, and the rocks, grass, and reeds.
        /// The same things in the same order at every t, each at strength 0 while it isn't seen.
        func marks(at t: Double) -> [Mark] {
            let shore = sky.shore, phase = LakeRule.phase(t)
            var out: [Mark] = []
            func line(_ x0: Double, _ x1: Double) -> Path { Path { p in p.move(to: CGPoint(x: x0, y: 0)); p.addLine(to: CGPoint(x: x1, y: 0)) } }
            func pencil(_ p: Path, at: CGPoint = .zero, _ col: Color, _ w: Double = 1.0, _ a: Double = 0.9, onWater: Bool = false) {
                out.append(Mark(path: p, at: at, color: col, strength: a, ink: .stroke(w), onWater: onWater))
                out.append(Mark(path: p, at: CGPoint(x: at.x + Self.pencilOffset.x, y: at.y + Self.pencilOffset.y), color: col, strength: a * 0.35, ink: .stroke(w * 0.7), onWater: onWater))
            }
            /// A short dash's strength as it was drawn when dashes were gathered into one stroke per eighth of strength:
            /// the middle of its eighth, or nothing while it isn't seen.
            func dash(_ a: Double, seen: Bool = true) -> Double { seen ? (Double(max(0, min(7, Int(a * 8)))) + 0.5) / 8 : 0 }

            // at night, a few stars, twinkling slowly, none in front of the hills
            if k.night {
                for (i, star) in [(0.08, 0.30), (0.21, 0.16), (0.33, 0.38), (0.45, 0.20), (0.53, 0.42), (0.74, 0.18), (0.83, 0.34), (0.94, 0.24)].enumerated() {
                    let x = star.0 * W, y = star.1 * shore
                    guard y < LakeRule.horizon(x, shore: shore) - 1.5 else { continue }
                    let tw = 0.55 + 0.45 * sin(phase + Double(i) * 2.1)
                    out.append(Mark(path: Path(ellipseIn: CGRect(x: -0.7, y: -0.7, width: 1.4, height: 1.4)), at: CGPoint(x: x, y: y), color: k.warm, strength: 0.8 * tw, ink: .fill))
                }
            }

            // on the open water a few wavelets, drifting, none in the path of light, which has many more of its own
            var wavelets: [Mark] = []
            for row in 0..<3 {
                let d = Double(row) / 2, y = H - 6 - (H - 6 - shore - 5) * d
                for j in 0..<Int(W / 48) {
                    let x = (Double(j) * 49 + Double(row) * 21 + 5 * sin(phase + Double(row))).truncatingRemainder(dividingBy: W)
                    let clear = light.map { abs(x - $0.centre) > 28 } ?? true
                    wavelets.append(Mark(path: line(0, 7 - 3 * d), at: CGPoint(x: x, y: y), color: k.water, strength: dash(0.28 - 0.1 * d, seen: clear), ink: .stroke(0.8), onWater: true))
                }
            }
            // the path of light, as on a lake at sunset (LakeRule.bands): a faint warm wash, many short glints in its color,
            // brightest down the middle, each drifting and coming and going, and darker wavelets at its edges
            if let light {
                let bands = LakeRule.bands(light, sky, at: t), rows = bands.count
                if let last = bands.last {
                    var path = Path(); path.move(to: CGPoint(x: light.centre - 2, y: shore))
                    for b in bands { path.addLine(to: CGPoint(x: b.mid - b.left, y: b.y)) }
                    path.addLine(to: CGPoint(x: last.mid - last.left, y: H)); path.addLine(to: CGPoint(x: last.mid + last.right, y: H))
                    for b in bands.reversed() { path.addLine(to: CGPoint(x: b.mid + b.right, y: b.y)) }
                    path.addLine(to: CGPoint(x: light.centre + 2, y: shore)); path.closeSubpath()
                    out.append(Mark(path: path, color: k.warm, strength: (k.night ? 0.10 : 0.13) * light.shows, ink: .fill, onWater: true, blur: 2.5))
                }
                var seed = UInt64(11)
                func n() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
                for (row, b) in bands.enumerated() {
                    let d = Double(row) / Double(rows - 1)
                    for _ in 0..<(2 + Int(4 * d)) {
                        let r1 = n(), r2 = n(), r3 = n()
                        let off = -b.left + (b.left + b.right) * r1 + 1.5 * sin(phase * 2 + r2 * 6.3)
                        let len = (1.4 + 4.5 * d) * (0.6 + 0.8 * r3)
                        let middle = max(0, 1 - abs(off) / (max(b.left, b.right) + 1))
                        let glint = 0.5 + 0.5 * sin(phase * 2 + r2 * 6.3)
                        let a = (0.3 + 0.6 * middle) * (0.4 + 0.6 * glint) * (k.night ? 0.8 : 1) * (0.35 + 0.65 * light.shows)
                        out.append(Mark(path: line(-len / 2, len / 2), at: CGPoint(x: b.mid + off, y: b.y), color: k.warm, strength: dash(a), ink: .stroke(0.9), onWater: true))
                    }
                    if row % 2 == 1 {
                        for x in [b.mid - b.left - 2 - 2 * n(), b.mid + b.right + 2 + 2 * n()] {
                            let len = 3 + 4 * d
                            wavelets.append(Mark(path: line(-len / 2, len / 2), at: CGPoint(x: x, y: b.y), color: k.water, strength: dash(0.32 - 0.1 * (1 - d)), ink: .stroke(0.8), onWater: true))
                        }
                    }
                }
            }
            out += wavelets

            // the shores in pencil: the near edge, with a line of foam along each stretch as it runs in up the shore, gone
            // as it draws back, and the far waterline
            pencil(edge { lake.near($0, at: t) }, k.water, 0.8, 0.55)
            for x in stride(from: lake.left + 2, to: lake.right - 2, by: 3) {
                let running = lake.running(x, t), depth = lake.depth(x)
                guard depth > 0.15 else { continue }
                out.append(Mark(path: line(-1.6, 1.6), at: CGPoint(x: x, y: lake.near(x, at: t) + 0.2), color: k.foam,
                                strength: dash((k.night ? 0.35 : 0.85) * running * depth, seen: running > 0.1), ink: .stroke(0.9)))
            }
            pencil(Path { p in p.move(to: CGPoint(x: lake.left, y: shore)); p.addLine(to: CGPoint(x: lake.right, y: shore)) }, k.water, 0.9, 0.75)

            // the throw, from the near shore, going a little away; its ripples in pencil, on the water only, each from
            // where the stone touches and gone once it has spread and faded
            func ground(_ p: Double) -> (x: Double, y: Double, s: Double) { (W * (0.16 + 0.72 * p), (H - 7) + (shore + 6 - (H - 7)) * p, 1 - 0.3 * p) }
            for touch in touches {
                let g = ground(touch.p)
                for lag in [0.0, 0.25] {
                    let age = t - touch.at - lag, spread = min(max(age, 0), 1.3), fade = max(0, 1 - age / 1.3)
                    let rx = (2.5 + 15 * spread) * g.s, ry = rx * 0.36
                    pencil(Path(ellipseIn: CGRect(x: g.x - rx, y: g.y - ry, width: rx * 2, height: ry * 2)), k.water, 0.9 * g.s, age > 0 ? 0.8 * fade : 0, onWater: true)
                }
            }
            // the stone over the water, with its shadow on it while it hops, sinking once it stops
            var start = 0.0, stoneAt: (shadow: Path, shadowStrength: Double, stone: Path, shows: Double)?
            for hop in hops where stoneAt == nil {
                if t < start + hop.seconds {
                    let u = (t - start) / hop.seconds, g = ground(hop.from + (hop.to - hop.from) * u)
                    let lift = (hop.half ? hop.height * (1 - u * u) : hop.height * 4 * u * (1 - u)) * g.s
                    let sh = 1.8 * g.s * 0.86
                    stoneAt = (Path(ellipseIn: CGRect(x: g.x - 3.2 * g.s, y: g.y - sh / 2, width: 6.4 * g.s, height: sh)), 0.35 * max(0.2, 1 - lift / 24),
                               stone(x: g.x, y: g.y - 2.5 * g.s - lift, s: g.s), 1)
                }
                start += hop.seconds
            }
            if stoneAt == nil {
                let sinking = min(1, (t - start) / 0.2), g = ground(hops.last!.to), sh = 1.8 * g.s * 0.86
                stoneAt = (Path(ellipseIn: CGRect(x: g.x - 3.2 * g.s, y: g.y - sh / 2, width: 6.4 * g.s, height: sh)), 0,
                           stone(x: g.x, y: g.y - 2.5 * g.s + 2.5 * g.s * sinking, s: g.s), 1 - sinking)
            }
            if let s = stoneAt {
                out.append(Mark(path: s.shadow, color: k.water, strength: s.shadowStrength, ink: .fill, onWater: true))
                out.append(Mark(path: s.stone, color: k.stone, strength: s.shows, ink: .fill))
            }

            // on the near shore: at the left, where the throw starts, two rocks at the water and clumps of long grass on the
            // bank behind; at the right, reeds with their brown tops; all smaller farther back, stirring a little in the breeze
            for (x, w, h) in [(31.0, 5.2, 3.0), (36.5, 3.4, 2.2)] {
                let y = lake.near(x, reach: 0.5) + 1.2
                let rock = Path(roundedRect: CGRect(x: x - w / 2, y: y - h, width: w, height: h + 0.6), cornerRadius: h * 0.6)
                out.append(Mark(path: rock, color: k.pebble, strength: 0.9, ink: .fill)); pencil(rock, k.stone, 0.5, 0.45)
            }
            for (i, spot) in [(6.0, H - 4), (14, H - 11), (21, H - 2), (27, H - 14)].enumerated() {
                let y = lake.onShore(spot.0, spot.1)
                let s = 0.7 + 0.5 * (y - shore) / (H - shore), stir = 0.6 * sin(phase + Double(i) * 1.3)
                for (lean, tall) in [(-3.4, 5.5), (-1.8, 7.5), (-0.4, 9.0), (1.2, 8.0), (2.8, 6.0), (4.0, 4.5)] {
                    let top = CGPoint(x: spot.0 + (lean + stir * tall / 8) * s, y: y - tall * s)
                    pencil(Path { q in q.move(to: CGPoint(x: spot.0 + lean * 0.15, y: y)); q.addQuadCurve(to: top, control: CGPoint(x: spot.0 + lean * 0.25 * s, y: y - tall * 0.65 * s)) }, k.green, 0.75, 0.9)
                }
            }
            for (i, spot) in [(W - 27, H - 2), (W - 22, H - 6), (W - 17, H - 1), (W - 13, H - 8), (W - 8, H - 3), (W - 4, H - 10)].enumerated() {
                let y = lake.onShore(spot.0, spot.1)
                let s = 0.6 + 0.4 * (y - shore) / (H - shore), sway = 1.2 * sin(phase + Double(i))
                let top = max(shore + 3, y - (12 + 3 * Double(i % 3)) * s), tip = CGPoint(x: spot.0 + sway, y: top)
                pencil(Path { p in p.move(to: CGPoint(x: spot.0, y: y)); p.addQuadCurve(to: tip, control: CGPoint(x: spot.0, y: (y + top) / 2)) }, k.green, 0.9, 0.85)
                // a leaf from the foot, bending away
                pencil(Path { p in p.move(to: CGPoint(x: spot.0, y: y)); p.addQuadCurve(to: CGPoint(x: spot.0 - 3 * s + sway * 0.5, y: y - 7 * s), control: CGPoint(x: spot.0 - 0.5, y: y - 4 * s)) }, k.green, 0.7, 0.7)
                if i % 3 != 2 {
                    let head = Path(roundedRect: CGRect(x: tip.x - 1.1 * s, y: top + 1.2 * s, width: 2.2 * s, height: 4.6 * s), cornerRadius: 1.1 * s)
                    out.append(Mark(path: head, color: k.cattail, strength: 1, ink: .fill)); pencil(head, k.cattail, 0.5, 0.6)
                }
            }
            return out
        }
    }
}

/// The lake's layers: what stands still drawn once as one picture, the water's wash under a shape that laps, and each
/// thing that moves (Lake.Plan.marks) its own layer, given its places, shapes, and strengths at Lake.keys moments of the
/// throw, which Core Animation moves between, over and over.
struct LakeLayers: LayerScene {
    func build(_ root: CALayer, size: CGSize, scale: CGFloat, dark: Bool) {
        let plan = Lake.Plan(size: size, colors: Lake.Colors(dark: dark)), period = Lake.period
        let scene = SceneLayers.fades(root, top: Lake.fade.top, sides: Lake.fade.sides)
        scene.addSublayer(SceneLayers.image(size: size, scale: scale) { c, _ in plan.drawStill(&c) })

        let times = (0...Lake.keys).map { Double($0) * period / Double(Lake.keys) }
        let frames = times.map { plan.marks(at: $0) }
        let waters = times.map { plan.water(at: $0).cgPath }
        let whole = CGRect(origin: .zero, size: size)
        /// `keyPath` held at its first value, or moved through them all if they differ.
        func move(_ l: CALayer, _ keyPath: String, _ values: [Any], same: Bool) {
            l.setValue(values[0], forKeyPath: keyPath)
            if !same { l.add(SceneLayers.keys(keyPath, period: period, values: values), forKey: keyPath) }
        }
        /// The water's shape as it laps, to show only what is on the water.
        func waterShape() -> CAShapeLayer {
            let l = CAShapeLayer(); l.frame = whole
            move(l, "path", waters, same: false)
            return l
        }
        let wash = CAGradientLayer()
        wash.frame = whole
        wash.colors = plan.waterWash.map { NSColor($0).cgColor }
        wash.startPoint = CGPoint(x: 0.5, y: plan.sky.shore / size.height); wash.endPoint = CGPoint(x: 0.5, y: 1)
        wash.mask = waterShape()
        scene.addSublayer(wash)

        // every moment must have the same things in the same order, each shape made of the same kinds of steps (or Core
        // Animation jumps it from one moment to the next rather than moving it): if not, a mistake in Lake.Plan, stopped
        // in a debug build and said on standard error, and the lake stands as it is at the start of the throw
        let count = frames[0].count
        let unlike = frames.indices.lazy.compactMap { k -> String? in
            guard frames[k].count == count else { return "\(frames[k].count) things at moment \(k), \(count) at the start" }
            return zip(frames[k], frames[0]).enumerated().first { !Lake.alike($0.element.0, $0.element.1) }.map { "thing \($0.offset) at moment \(k)" }
        }.first
        let alike = unlike == nil
        if let unlike {
            let said = "Cool Head: the lake's moving parts differ from moment to moment (\(unlike), \(Int(size.width)) points wide); it stands still.\n"
            FileHandle.standardError.write(Data(said.utf8)); assertionFailure(said)
        }
        var onWater: CALayer?
        for i in 0..<count {
            let m = frames[0][i]
            let l = CAShapeLayer()
            l.anchorPoint = .zero; l.bounds = whole
            switch m.ink {
            case .fill: l.fillColor = NSColor(m.color).cgColor; l.strokeColor = nil
            case .stroke(let w): l.fillColor = nil; l.strokeColor = NSColor(m.color).cgColor; l.lineWidth = w; l.lineCap = .round; l.lineJoin = .round
            }
            if m.blur > 0 {
                if let soft = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: m.blur * Double(scale)]) { l.filters = [soft] }
                else { FileHandle.standardError.write(Data("Cool Head: macOS has no Gaussian blur; the lake's light is drawn unsoftened.\n".utf8)) }
            }
            let these = alike ? frames.map { $0[i] } : [m]
            let paths = these.map { $0.path.cgPath }, places = these.map { $0.at }, strengths = these.map { $0.strength }
            move(l, "path", paths, same: paths.allSatisfy { $0 == paths[0] })
            move(l, "position", places.map { NSValue(point: $0) }, same: places.allSatisfy { $0 == places[0] })
            move(l, "opacity", strengths.map { Float($0) }, same: strengths.allSatisfy { $0 == strengths[0] })
            if m.onWater {
                // things on the water one after another share one layer, cut to the water as it laps
                if onWater == nil { let g = CALayer(); g.frame = whole; g.mask = waterShape(); scene.addSublayer(g); onWater = g }
                onWater?.addSublayer(l)
            } else {
                onWater = nil
                scene.addSublayer(l)
            }
        }
    }
}
