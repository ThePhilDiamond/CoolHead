import SwiftUI
import QuartzCore
import CoolHeadCore

/// The wind farm in the Power page's waiting box while macOS's power log is read (WindRule; docs/ANIMATION.md), in the
/// lake's pencil-and-watercolor style: snowy mountains far off with their faces away from the sun in shadow, a blue ridge,
/// and green rolling hills, each layer paler toward its foot as mist settles; tall white turbines on the crests, small on
/// the far ridge and tall on the near hills, starting one after another and coming up to a slow, steady turn; wind curls
/// and two birds drifting across; clouds at different heights and depths, the far ones low among the peaks and passing
/// behind them, the near ones higher, larger, and faster; the sun high, or a crescent moon. Moved by Core Animation (WindLayers), so the app does
/// no work per frame; it runs only while the panel is open, and stands still, drawn once, with Reduce motion on and in a
/// screenshot.
struct WindScene: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let k = WindScene.Palette(dark: scheme == .dark)
        // a screenshot, or Reduce motion: the whole scene, still, at that moment
        MovingScene(still: WindRule.still, scene: WindLayers()) { t in WindScene.picture(at: t, k: k) }
            .accessibilityHidden(true)
    }

    /// The whole scene still at `t` seconds, with its soft edges: no hard edges, it fades in from the top and at both
    /// sides, as the lake does (WindLayers the same).
    static func picture(at t: Double, k: Palette) -> some View {
        Canvas { c, size in WindScene.draw(&c, size: size, t: t, k: k) }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: WindRule.fade), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: sides), .init(color: .black, location: 1 - sides), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
    }

    /// The share of the width over which the scene fades in at each side.
    static let sides = 0.07

    /// Fixed colors, since Canvas needs them: green hills near, blue mountains far, the turbines white with a pencil edge;
    /// in dark mode the snow and the turbines a soft gray, not bright white (docs/ANIMATION.md, Style).
    struct Palette {
        let dark: Bool
        var card: Color { dark ? Color(red: 0.17, green: 0.17, blue: 0.18) : Color(red: 0.95, green: 0.95, blue: 0.96) }
        var sky: Color { dark ? Color(red: 0.30, green: 0.40, blue: 0.60) : Color(red: 0.55, green: 0.78, blue: 0.92) }
        var far: Color { dark ? Color(red: 0.42, green: 0.50, blue: 0.66) : Color(red: 0.52, green: 0.66, blue: 0.84) }
        var mid: Color { dark ? Color(red: 0.30, green: 0.44, blue: 0.54) : Color(red: 0.36, green: 0.60, blue: 0.70) }
        var hill: Color { dark ? Color(red: 0.36, green: 0.56, blue: 0.40) : Color(red: 0.50, green: 0.72, blue: 0.36) }
        var near: Color { dark ? Color(red: 0.26, green: 0.44, blue: 0.32) : Color(red: 0.30, green: 0.56, blue: 0.30) }
        var pine: Color { dark ? Color(red: 0.42, green: 0.64, blue: 0.48) : Color(red: 0.20, green: 0.40, blue: 0.28) }
        var shade: Color { dark ? Color(red: 0.06, green: 0.07, blue: 0.12) : Color(red: 0.20, green: 0.27, blue: 0.42) }
        var snow: Color { dark ? Color(white: 0.72) : .white }
        var warm: Color { dark ? Color(red: 0.86, green: 0.90, blue: 0.98) : Color(red: 0.96, green: 0.62, blue: 0.20) }
        var tower: Color { dark ? Color(white: 0.74) : .white }
        var ink: Color { dark ? Color(white: 0.46) : Color(white: 0.38) }
        var cloud: Color { dark ? Color(red: 0.66, green: 0.69, blue: 0.76) : .white }
        var cloudLine: Color { dark ? Color(white: 0.78).opacity(0.45) : Color(white: 0.38).opacity(0.34) }
    }

    /// The layers of land, from the back.
    static let layers: [WindRule.Layer] = [.ridge, .backHills, .frontHills]

    /// What stands still, in order from the back: the sky (with the sun or moon), the mountains (in front of the far
    /// clouds), then for each layer of land its land and its turbines' towers, and, over its turbines' rotors, its pines.
    /// Drawn once, as images, while the scene moves (WindLayers).
    enum Piece: Equatable { case sky, mountains, land(WindRule.Layer), pines(WindRule.Layer) }
    static func draw(_ c: inout GraphicsContext, size: CGSize, k: Palette, piece: Piece) {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        let kit = Kit(c: c, W: W, H: H, k: k)
        switch piece {
        case .sky:
            kit.sky()
            let sun = WindRule.sun(width: W, height: H); kit.sun(CGPoint(x: sun.x, y: sun.y))
        case .mountains:
            kit.mountains(WindRule.mountains(width: W, height: H))
        case .land(let layer):
            kit.land(layer)
            for turbine in WindRule.turbines where turbine.layer == layer { kit.tower(turbine) }
        case .pines(let layer):
            kit.pines(layer)
        }
    }

    /// The whole scene at `t` seconds: what a screenshot or Reduce motion shows, still; WindLayers moves the same rotors,
    /// curls, and birds, from the same functions, between the same still pieces.
    static func draw(_ c: inout GraphicsContext, size: CGSize, t: Double, k: Palette) {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        let kit = Kit(c: c, W: W, H: H, k: k)
        draw(&c, size: size, k: k, piece: .sky)
        for cl in WindRule.clouds where !cl.near { kit.cloud(cl, at: t) }
        draw(&c, size: size, k: k, piece: .mountains)
        for cl in WindRule.clouds where cl.near { kit.cloud(cl, at: t) }
        kit.wind(t)
        for layer in layers {
            draw(&c, size: size, k: k, piece: .land(layer))
            for turbine in WindRule.turbines where turbine.layer == layer { kit.rotor(turbine, spin: WindRule.spin(t, delay: turbine.delay)) }
            draw(&c, size: size, k: k, piece: .pines(layer))
        }
    }

    /// A turbine's hub, in points, and its height.
    static func hub(_ t: WindRule.Turbine, width W: Double, height H: Double) -> (at: CGPoint, height: Double) {
        let f = WindRule.foot(t, width: W, height: H), h = t.height * H
        return (CGPoint(x: f.x, y: f.y - h), h)
    }
    /// A turbine's rotor at rest, around its hub: three long, slender blades, the first pointing right (turned by the
    /// spin, about the hub), the hub's disc, and the blades' pencil weight.
    static func rotor(height h: Double) -> (blades: [Path], hub: Path, weight: Double) {
        let L = h * WindRule.blade, wide = max(1.6, h * 0.05)
        let blades = (0..<WindRule.blades).map { b -> Path in
            let a = Double(b) * 2 * .pi / Double(WindRule.blades), n = a + .pi / 2
            var blade = Path(); blade.move(to: CGPoint(x: wide * 0.5 * cos(n), y: wide * 0.5 * sin(n)))
            blade.addQuadCurve(to: CGPoint(x: L * cos(a), y: L * sin(a)), control: CGPoint(x: L * 0.3 * cos(a) + wide * cos(n), y: L * 0.3 * sin(a) + wide * sin(n)))
            blade.addLine(to: CGPoint(x: -wide * 0.3 * cos(n), y: -wide * 0.3 * sin(n))); blade.closeSubpath()
            return blade
        }
        return (blades, Path(ellipseIn: CGRect(x: -h * 0.035, y: -h * 0.035, width: h * 0.07, height: h * 0.07)), h > 30 ? 0.7 : 0.5)
    }

    /// A cloud's size in points, and its outline around its middle: a heap of round puffs on a scalloped belly, the tallest a
    /// little left of the middle.
    static func cloudSize(_ cl: WindRule.Cloud, height H: Double) -> CGSize { CGSize(width: cl.width * H, height: cl.width * H * WindRule.cloudDepth) }
    /// Each cloud's own shape, from its place in the rule.
    static func cloudSeed(_ cl: WindRule.Cloud) -> Int { Int(cl.start * 1000) + Int(cl.width * 100) }
    /// How far past its size a cloud's picture must reach to hold all of it: its outline, the soft edge's blur, and the line.
    static func cloudPad(_ cl: WindRule.Cloud, size: CGSize) -> Double {
        let b = cloudShape(size, seed: cloudSeed(cl)).body.boundingRect, w = Double(size.width), h = Double(size.height)
        let over: Double = max(0, Double(-b.minX) - w / 2, Double(b.maxX) - w / 2, Double(-b.minY) - h / 2, Double(b.maxY) - h / 2)
        return max(4, over + 3 * max(0.6, h * 0.04) + 1)
    }
    static func cloudShape(_ size: CGSize, seed: Int) -> (body: Path, puffs: [CGRect], base: CGRect) {
        let w = size.width, h = size.height
        var state = UInt64(truncatingIfNeeded: seed) &* 0x9E3779B97F4A7C15 | 1
        func nextRandom() -> Double { state = state &* 6364136223846793005 &+ 1442695040888963407; return Double(state >> 11) / Double(1 << 53) }
        // the tallest part off to one side, and the heap leaning down toward the other
        let lean = nextRandom() < 0.5 ? -1.0 : 1.0, peak = lean * (0.08 + 0.14 * nextRandom())
        // the belly: two long soft ovals overlapping at different heights and lengths, so the underside is gently uneven
        // and rounds up at each end, never level and never in even scallops
        let bellies = [CGRect(x: w * (-0.47 + 0.04 * nextRandom()), y: h * (0.12 + 0.05 * nextRandom()), width: w * (0.56 + 0.08 * nextRandom()), height: h * (0.30 + 0.04 * nextRandom())),
                       CGRect(x: w * (-0.06 + 0.04 * nextRandom()), y: h * (0.08 + 0.06 * nextRandom()), width: w * (0.50 + 0.04 * nextRandom()), height: h * (0.31 + 0.05 * nextRandom()))]
        // the puffs along the top, unequal and unevenly spaced, larger toward the peak
        let n = 5 + Int(nextRandom() * 2)
        var puffs: [CGRect] = []
        for i in 0..<n {
            let x = -0.36 + 0.72 * Double(i) / Double(n - 1) + 0.05 * (nextRandom() - 0.5)
            // the end puffs kept within the belly's reach, so their cut never shows as a flat ledge
            let R = min(0.205, (0.08 + 0.13 * exp(-pow((x - peak) / 0.3, 2))) * (0.85 + 0.3 * nextRandom()), x + 0.44, 0.46 - x) * w
            let cy = h * (0.28 + 0.06 * nextRandom()) - R * 0.55
            puffs.append(CGRect(x: x * w - R, y: cy - R, width: 2 * R, height: 2 * R))
        }
        var tops = Path(ellipseIn: puffs[0])
        for p in puffs.dropFirst() { tops = tops.union(Path(ellipseIn: p)) }
        // the puffs stop a little above the belly's lowest line, so nothing reaches below the picture
        tops = tops.intersection(Path(CGRect(x: -w, y: -2 * h, width: 2 * w, height: 2 * h + h * 0.3)))
        var body = tops
        for b in bellies { body = body.union(Path(ellipseIn: b)) }
        // where the pencil line stops: it runs over the puffs' tops only
        let base = CGRect(x: -w * 0.5, y: h * 0.05, width: w, height: h * 0.45)
        return (body, puffs, base)
    }

    /// A cloud drawn around its middle at the origin (the Canvas picture and the moving layer's image the same).
    static func drawCloud(_ g: GraphicsContext, _ cl: WindRule.Cloud, size: CGSize, k: Palette) {
        let (body, puffs, base) = cloudShape(size, seed: cloudSeed(cl)), a = cl.near ? 1.0 : 0.6, h = size.height
        var soft = g; soft.addFilter(.blur(radius: max(0.6, h * 0.04)))
        soft.fill(body, with: .color(k.cloud.opacity((k.dark ? 0.5 : 0.92) * a)))
        var under = g; under.clip(to: body); under.addFilter(.blur(radius: max(1, h * 0.12)))
        under.fill(body, with: .linearGradient(Gradient(colors: [k.far.opacity(0), k.far.opacity((k.dark ? 0.2 : 0.5) * a)]), startPoint: CGPoint(x: 0, y: -h * 0.2), endPoint: CGPoint(x: 0, y: h * 0.5)))
        // a faint pencil line along the belly, so the underside reads against a pale sky without a hard edge
        var belly = g; belly.clip(to: Path(CGRect(x: -h * 4, y: base.minY + h * 0.18, width: h * 8, height: h)))
        belly.stroke(body, with: .color(k.cloudLine.opacity((k.dark ? 0.3 : 0.45) * a)), style: StrokeStyle(lineWidth: h > 20 ? 0.6 : 0.45, lineCap: .butt, dash: [h * 0.5, h * 0.12]))
        // a pencil line over the tops of the puffs only: each puff's edge where no other puff or the base covers it
        for (i, p) in puffs.enumerated() {
            var o = g
            for (j, q) in puffs.enumerated() where j != i { o.clip(to: Path(ellipseIn: q), options: .inverse) }
            o.clip(to: Path(CGRect(x: base.minX - h, y: base.minY + h * 0.06, width: base.width + 2 * h, height: h * 2)), options: .inverse)
            o.stroke(Path(ellipseIn: p), with: .color(k.cloudLine.opacity(a)), style: StrokeStyle(lineWidth: h > 20 ? 0.8 : 0.6, lineCap: .round))
        }
    }

    /// The wind (WindRule.curls and the birds' periods): curls, one blowing right across and the others showing where
    /// they are, drifting a little, and fading away; and two birds gliding across, flapping and bobbing.
    static let birds = 2
    /// Curl `i` around its own center.
    static func curl(_ i: Int) -> Path {
        let r = 4.5 + Double(i % 2) * 1.5
        var curl = Path(); curl.move(to: CGPoint(x: -22, y: r))
        curl.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: -11, y: r + 2))
        curl.addArc(center: .zero, radius: r, startAngle: .degrees(90), endAngle: .degrees(-200), clockwise: true)
        return curl
    }
    /// Where curl `i`'s center is at `t` seconds, and how much it shows.
    static func curlCenter(_ i: Int, at t: Double, width W: Double, height H: Double) -> CGPoint {
        let c = WindRule.curls[i], u = WindRule.curlPhase(c, at: t)
        return CGPoint(x: c.across ? u * (W + 60) - 30 : c.x * W + WindRule.curlDrift * c.period * u, y: H * c.y)
    }
    static func curlVisibility(_ i: Int, at t: Double) -> Double {
        WindRule.curlVisibility(WindRule.curls[i], at: t)
    }
    /// A bird far off, as a filled shape around its body at the center: a small body and two wings that bend at the
    /// wrist and taper to a point, the tips `flap` up (1) or down (below 0). In dark mode a bat: pointed ears, and each
    /// wing's back edge scalloped between its fingers. Every flap is the same run of curves, so a layer's path can move
    /// between them.
    static func bird(flap f: Double, bat: Bool) -> Path {
        let wy = -1.1 - 1.9 * f, ty = -0.4 - 3.8 * f
        var p = Path()
        if bat {
            p.move(to: CGPoint(x: -1.1, y: -0.5)); p.addLine(to: CGPoint(x: -0.9, y: -2.1)); p.addLine(to: CGPoint(x: -0.3, y: -1.0))
            p.addLine(to: CGPoint(x: 0.3, y: -1.0)); p.addLine(to: CGPoint(x: 0.9, y: -2.1)); p.addLine(to: CGPoint(x: 1.1, y: -0.5))
        } else {
            p.move(to: CGPoint(x: -0.9, y: -0.6)); p.addQuadCurve(to: CGPoint(x: 0.9, y: -0.6), control: CGPoint(x: 0, y: -1.3))
        }
        // the bird slim, like a gull far off; the bat rounder bodied
        let bx = bat ? 1.2 : 0.7, by = bat ? 1.0 : 0.45, belly = bat ? 1.7 : 0.9, back = bat ? 2.2 : 0.8
        for side in [1.0, -1.0] {
            func mirrored(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: side * x, y: y) }
            if side > 0 {
                // the leading edge out to the wrist and the tip, then the back edge home
                p.addQuadCurve(to: mirrored(3.3, wy), control: mirrored(1.8, wy - 0.4)); p.addQuadCurve(to: mirrored(7.4, ty), control: mirrored(5.6, wy - 0.3))
                if bat {
                    p.addQuadCurve(to: mirrored(5.3, wy + 2.0), control: mirrored(6.0, wy + 0.8)); p.addQuadCurve(to: mirrored(3.0, wy + back), control: mirrored(4.2, wy + 1.2))
                } else {
                    p.addQuadCurve(to: mirrored(3.0, wy + back), control: mirrored(5.4, wy + 0.5))
                }
                p.addQuadCurve(to: mirrored(bx, by), control: mirrored(1.8, wy + back + 0.2))
            } else {
                p.addQuadCurve(to: mirrored(bx, by), control: mirrored(0, belly))
                p.addQuadCurve(to: mirrored(3.0, wy + back), control: mirrored(1.8, wy + back + 0.2))
                if bat {
                    p.addQuadCurve(to: mirrored(5.3, wy + 2.0), control: mirrored(4.2, wy + 1.2)); p.addQuadCurve(to: mirrored(7.4, ty), control: mirrored(6.0, wy + 0.8))
                } else {
                    p.addQuadCurve(to: mirrored(7.4, ty), control: mirrored(5.4, wy + 0.5))
                }
                p.addQuadCurve(to: mirrored(3.3, wy), control: mirrored(5.6, wy - 0.3)); p.addQuadCurve(to: mirrored(bat ? 1.1 : 0.9, bat ? -0.5 : -0.6), control: mirrored(1.8, wy - 0.4))
            }
        }
        p.closeSubpath()
        return p
    }
    /// How a bird or bat is painted: filled in ink by day; by night a dark shape with a faint pale edge against the sky.
    static func flierPaint(_ k: Palette) -> (fill: Color, edge: Color) {
        k.dark ? (Color(white: 0.07).opacity(0.9), k.ink.opacity(0.45)) : (k.ink.opacity(0.8), k.ink.opacity(0.8))
    }
    /// Where bird `i` is at `t` seconds, gliding right and bobbing, and how high its wings are.
    static func birdCenter(_ i: Int, at t: Double, width W: Double, height H: Double) -> CGPoint {
        let u = WindRule.phase(t, period: WindRule.birdCross, start: Double(i) * 0.45)
        return CGPoint(x: u * (W + 40) - 20, y: H * (0.17 + 0.06 * Double(i)) + 2 * sin(2 * .pi * t / WindRule.birdBob + Double(i)))
    }
    static func flap(_ i: Int, at t: Double) -> Double { 0.25 + 0.75 * sin(2 * .pi * t / WindRule.birdFlap + Double(i) * 2) }

    /// The pines' sizes, the same every frame.
    struct Pines { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

    /// The drawing kit: pencil lines with a faint second pass, washes, layers of land, turbines, pines, and wind.
    struct Kit {
        let c: GraphicsContext; let W: Double; let H: Double; let k: Palette

        func pencil(_ p: Path, _ col: Color, _ w: Double = 1.0, _ a: Double = 0.9) {
            c.stroke(p, with: .color(col.opacity(a)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            var o = c; o.translateBy(x: 0.5, y: -0.35)
            o.stroke(p, with: .color(col.opacity(a * 0.35)), style: StrokeStyle(lineWidth: w * 0.7, lineCap: .round, lineJoin: .round))
        }
        func line(_ pts: [CGPoint]) -> Path { var p = Path(); p.move(to: pts[0]); for q in pts.dropFirst() { p.addLine(to: q) }; return p }
        func shape(_ pts: [CGPoint]) -> Path {
            var p = Path(); p.move(to: CGPoint(x: pts[0].x, y: H)); for q in pts { p.addLine(to: q) }
            p.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: H)); p.closeSubpath(); return p
        }

        /// A faint watercolor sky: washes at the top that fade before the land.
        func sky() {
            var l = c; l.addFilter(.blur(radius: 14))
            l.fill(Path(ellipseIn: CGRect(x: -W * 0.1, y: -H * 0.25, width: W * 0.75, height: H * 0.55)), with: .color(k.sky.opacity(k.dark ? 0.18 : 0.22)))
            l.fill(Path(ellipseIn: CGRect(x: W * 0.45, y: -H * 0.2, width: W * 0.7, height: H * 0.45)), with: .color(k.sky.opacity(k.dark ? 0.12 : 0.15)))
        }

        /// The sun high in the sky with a soft wash of warmth, or a crescent moon.
        func sun(_ at: CGPoint) {
            let r = WindRule.sunRadius(height: H)
            var glow = c; glow.addFilter(.blur(radius: 10))
            glow.fill(Path(ellipseIn: CGRect(x: at.x - 34, y: at.y - 22, width: 68, height: 44)), with: .color(k.warm.opacity(k.dark ? 0.12 : 0.22)))
            let disc = Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2))
            if k.dark {
                var m = c; m.clip(to: Path(ellipseIn: CGRect(x: at.x - r + 4, y: at.y - r - 3, width: r * 2, height: r * 2)), options: .inverse)
                m.fill(disc, with: .color(k.warm.opacity(0.85)))
            } else {
                c.fill(disc, with: .color(k.warm.opacity(0.6))); c.stroke(disc, with: .color(k.warm.opacity(0.8)), lineWidth: 0.8)
            }
        }

        /// The far mountains: snow above a ragged line, and each summit's face away from the sun in shadow, fading down.
        func mountains(_ ridge: [WindRule.Point]) {
            let pts = ridge.map { CGPoint(x: $0.x, y: $0.y) }, body = shape(pts)
            c.fill(body, with: .color(k.card))
            c.fill(body, with: .linearGradient(Gradient(colors: [k.far.opacity(0.42), k.far.opacity(0.18)]), startPoint: CGPoint(x: 0, y: H * 0.15), endPoint: CGPoint(x: 0, y: H * 0.6)))
            var rng = Pines(s: 10); var snow = Path(); snow.move(to: .zero)
            for x in stride(from: 0.0, through: W, by: 5) { snow.addLine(to: CGPoint(x: x, y: H * WindRule.snowline + (rng.next() - 0.5) * 7 + (Int(x / 5) % 2 == 0 ? 2.5 : -2.5))) }
            snow.addLine(to: CGPoint(x: W, y: 0)); snow.closeSubpath()
            var inside = c; inside.clip(to: body)
            inside.fill(snow, with: .color(k.snow.opacity(k.dark ? 0.5 : 0.95)))
            for (i, peak) in WindRule.peaks.enumerated() {
                let pk = CGPoint(x: peak.x * W, y: peak.y * H)
                guard let top = pts.firstIndex(where: { abs($0.x - pk.x) < 0.01 }) else { continue }
                let left = pts.lastIndex { $0.x < pk.x - W * 0.08 } ?? 0
                let saddle = pts[left...top].max { $0.y < $1.y } ?? pts[left], from = pts[left...top].firstIndex { $0 == saddle } ?? left
                let foot = CGPoint(x: pk.x + W * 0.012, y: min(H, saddle.y + (H - saddle.y) * 0.5))
                let spine = WindRule.jaggedRidge([WindRule.Point(x: pk.x, y: pk.y), WindRule.Point(x: Double(pk.x) - W * 0.006, y: Double(pk.y + foot.y) / 2), WindRule.Point(x: foot.x, y: foot.y)], rough: 0.35, seed: 47 &+ UInt64(i))
                var f = Path(); f.move(to: saddle)
                for q in pts[from...top] { f.addLine(to: q) }
                for q in spine.dropFirst() { f.addLine(to: CGPoint(x: q.x, y: q.y)) }
                f.closeSubpath()
                inside.fill(f, with: .linearGradient(Gradient(colors: [k.shade.opacity(k.dark ? 0.35 : 0.22), k.shade.opacity(0)]), startPoint: pk, endPoint: CGPoint(x: pk.x, y: foot.y)))
            }
            pencil(line(pts), k.far, 0.8, 0.55)
        }

        /// A layer of land: a wash deeper at its crest and paler toward its foot, and a pencil edge.
        func layer(_ pts: [CGPoint], _ col: Color, top: Double, bottom: Double, edge: Double) {
            let p = shape(pts), crest = pts.map(\.y).min() ?? 0
            c.fill(p, with: .color(k.card))
            c.fill(p, with: .linearGradient(Gradient(colors: [col.opacity(top), col.opacity(bottom)]), startPoint: CGPoint(x: 0, y: crest), endPoint: CGPoint(x: 0, y: min(H, crest + H * 0.45))))
            pencil(line(pts), col, 0.9, edge)
        }

        /// A layer of land with its own wash and edge.
        func land(_ layer: WindRule.Layer) {
            let (col, top, bottom, edge): (Color, Double, Double, Double) = switch layer {
                case .ridge: (k.mid, k.dark ? 0.55 : 0.45, 0.15, 0.7)
                case .backHills: (k.hill, k.dark ? 0.6 : 0.55, 0.25, 0.75)
                case .frontHills: (k.near, k.dark ? 0.7 : 0.6, 0.4, 0.8)
            }
            self.layer(stride(from: 0.0, through: W, by: 2).map { CGPoint(x: $0, y: WindRule.crest(layer, $0, width: W, height: H)) }, col, top: top, bottom: bottom, edge: edge)
        }

        /// A layer's pines along its crest.
        func pines(_ layer: WindRule.Layer) {
            var rng = Pines(s: 11)
            for p in WindRule.pines where p.layer == layer {
                let x = p.x * W + rng.next() * 3, front = layer == .frontHills
                pine(x, WindRule.crest(layer, x, width: W, height: H) + (front ? 3 : 2), (front ? 10 + rng.next() * 6 : 7 + rng.next() * 3) * H / WindRule.height)
            }
        }

        /// A turbine's tower standing at its foot: tall, white, and tapered, in a pencil outline, with its nacelle.
        func tower(_ t: WindRule.Turbine) {
            let f = WindRule.foot(t, width: W, height: H), x = f.x, base = f.y, h = t.height * H
            let top = base - h, wb = max(1.4, h * 0.045), wt = max(0.8, h * 0.018), fine = h > 30
            var m = Path(); m.move(to: CGPoint(x: x - wb, y: base)); m.addLine(to: CGPoint(x: x - wt, y: top)); m.addLine(to: CGPoint(x: x + wt, y: top)); m.addLine(to: CGPoint(x: x + wb, y: base)); m.closeSubpath()
            c.fill(m, with: .color(k.tower)); pencil(m, k.ink, fine ? 0.8 : 0.6, 0.8)
            let nacelle = Path(roundedRect: CGRect(x: x - h * 0.02, y: top - h * 0.035, width: h * 0.10, height: h * 0.06), cornerRadius: h * 0.02)
            c.fill(nacelle, with: .color(k.tower)); pencil(nacelle, k.ink, 0.6, 0.8)
        }

        /// A turbine's rotor turned by `spin`, and its hub over it.
        func rotor(_ t: WindRule.Turbine, spin: Double) {
            let hub = WindScene.hub(t, width: W, height: H), r = WindScene.rotor(height: hub.height)
            let turned = CGAffineTransform(rotationAngle: spin).concatenating(CGAffineTransform(translationX: hub.at.x, y: hub.at.y))
            for blade in r.blades {
                let b = blade.applying(turned)
                c.fill(b, with: .color(k.tower)); pencil(b, k.ink, r.weight, 0.8)
            }
            let disc = r.hub.applying(CGAffineTransform(translationX: hub.at.x, y: hub.at.y))
            c.fill(disc, with: .color(k.tower)); pencil(disc, k.ink, 0.6, 0.9)
        }

        /// A pine in three tiers.
        func pine(_ x: Double, _ base: Double, _ h: Double) {
            var p = Path(); p.move(to: CGPoint(x: x, y: base - h))
            for s in 1...3 {
                let y = base - h + h * Double(s) / 3, w = h * 0.12 * Double(s) + 1
                p.addLine(to: CGPoint(x: x + w, y: y)); if s < 3 { p.addLine(to: CGPoint(x: x + w * 0.45, y: y)) }
            }
            for s in stride(from: 3, through: 1, by: -1) {
                let y = base - h + h * Double(s) / 3, w = h * 0.12 * Double(s) + 1
                if s < 3 { p.addLine(to: CGPoint(x: x - w * 0.45, y: y)) }; p.addLine(to: CGPoint(x: x - w, y: y))
            }
            p.closeSubpath()
            c.fill(p, with: .color(k.pine.opacity(0.85))); pencil(p, k.pine, 0.6, 0.5)
        }

        /// Cloud `cl` where it is at `t` seconds: a soft wash, pale, deeper on its underside, with a faint pencil line
        /// over its puffs; far clouds fainter, as if through more air.
        func cloud(_ cl: WindRule.Cloud, at t: Double) {
            let at = WindRule.cloudCenter(cl, at: t, width: W, height: H)
            // faded as one picture, as its layer is, not stroke by stroke
            var g = c; g.opacity = WindRule.cloudVisibility(cl, at: t)
            g.drawLayer { l in var l = l; l.translateBy(x: at.x, y: at.y); WindScene.drawCloud(l, cl, size: WindScene.cloudSize(cl, height: H), k: k) }
        }

        /// Wind at `t` seconds: the curls and two birds gliding across, in the sky above the mountains.
        func wind(_ t: Double) {
            for i in WindRule.curls.indices {
                let at = WindScene.curlCenter(i, at: t, width: W, height: H)
                c.stroke(WindScene.curl(i).applying(CGAffineTransform(translationX: at.x, y: at.y)), with: .color(k.ink.opacity(0.5 * WindScene.curlVisibility(i, at: t))), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
            for i in 0..<WindScene.birds {
                let at = WindScene.birdCenter(i, at: t, width: W, height: H)
                let shape = WindScene.bird(flap: WindScene.flap(i, at: t), bat: k.dark).applying(CGAffineTransform(translationX: at.x, y: at.y)), paint = WindScene.flierPaint(k)
                c.fill(shape, with: .color(paint.fill)); c.stroke(shape, with: .color(paint.edge), style: StrokeStyle(lineWidth: 0.5, lineJoin: .round))
            }
        }
    }
}

/// The wind farm moved by Core Animation (WindScene; docs/ANIMATION.md): what stands still drawn once, as images, by
/// WindScene's own pieces; between them each layer of land's rotors turning on WindRule's keys, and the curls and birds
/// drifting, each from the same functions the still picture is drawn with, so the two agree at every moment.
struct WindLayers: LayerScene {
    func build(_ root: CALayer, size: CGSize, scale: CGFloat, dark: Bool) {
        let k = WindScene.Palette(dark: dark), W = size.width, H = size.height
        let scene = SceneLayers.fades(root, top: WindRule.fade, sides: WindScene.sides)
        // still pieces next to each other share one image
        var pending: [WindScene.Piece] = [.sky]
        func flush() {
            guard !pending.isEmpty else { return }
            let pieces = pending; pending = []
            scene.addSublayer(SceneLayers.image(size: size, scale: scale) { c, s in for p in pieces { WindScene.draw(&c, size: s, k: k, piece: p) } })
        }
        flush()
        clouds(scene, near: false, k: k, W: W, H: H, scale: scale)
        pending.append(.mountains); flush()
        clouds(scene, near: true, k: k, W: W, H: H, scale: scale)
        wind(scene, k: k, W: W, H: H)
        for layer in WindScene.layers {
            pending.append(.land(layer))
            let here = WindRule.turbines.filter { $0.layer == layer }
            if !here.isEmpty { flush(); for t in here { rotor(scene, t, k: k, W: W, H: H) } }
            pending.append(.pines(layer))
        }
        flush()
    }

    /// A turbine's rotor: its blades on a layer that turns about the hub, their pencil's faint second pass on a twin
    /// turning with it just off the hub (the pass's offset is the page's, not the blade's), and the hub over them.
    func rotor(_ into: CALayer, _ t: WindRule.Turbine, k: WindScene.Palette, W: Double, H: Double) {
        let hub = WindScene.hub(t, width: W, height: H), r = WindScene.rotor(height: hub.height), keys = WindRule.spinKeys(delay: t.delay)
        for faint in [false, true] {
            let turn = CALayer()
            turn.bounds = .zero
            turn.position = faint ? CGPoint(x: hub.at.x + 0.5, y: hub.at.y - 0.35) : hub.at
            for blade in r.blades {
                turn.addSublayer(faint ? SceneLayers.shape(blade, stroke: k.ink.opacity(0.8 * 0.35), width: r.weight * 0.7)
                                       : SceneLayers.shape(blade, fill: k.tower, stroke: k.ink.opacity(0.8), width: r.weight))
            }
            turn.setValue(keys.start, forKeyPath: "transform.rotation.z")
            // at rest until its delay, then easing up from rest (WindRule.ramp), then one turn every `turn` seconds
            let up = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            let ramp = CAMediaTimingFunction(controlPoints: Float(WindRule.ramp.x1), Float(WindRule.ramp.y1), Float(WindRule.ramp.x2), Float(WindRule.ramp.y2))
            if keys.delay > 0 {
                up.values = [keys.start, keys.start, keys.ramped]
                up.keyTimes = [0, NSNumber(value: keys.delay / (keys.delay + WindRule.spinUp)), 1]
                up.timingFunctions = [CAMediaTimingFunction(name: .linear), ramp]
            } else {
                up.values = [keys.start, keys.ramped]; up.timingFunctions = [ramp]
            }
            up.duration = keys.delay + WindRule.spinUp; up.beginTime = SceneLayers.beginTime(0)
            up.fillMode = .both
            turn.add(SceneLayers.keepWhenDone(up), forKey: "up")
            let on = CABasicAnimation(keyPath: "transform.rotation.z")
            on.fromValue = keys.ramped; on.toValue = keys.ramped + 2 * .pi; on.duration = keys.turn; on.repeatCount = .infinity
            on.beginTime = SceneLayers.beginTime(keys.delay + WindRule.spinUp)
            turn.add(SceneLayers.keepWhenDone(on), forKey: "on")
            into.addSublayer(turn)
        }
        for faint in [false, true] {
            let disc = faint ? SceneLayers.shape(r.hub, stroke: k.ink.opacity(0.9 * 0.35), width: 0.6 * 0.7)
                             : SceneLayers.shape(r.hub, fill: k.tower, stroke: k.ink.opacity(0.9), width: 0.6)
            disc.position = faint ? CGPoint(x: hub.at.x + 0.5, y: hub.at.y - 0.35) : hub.at
            into.addSublayer(disc)
        }
    }

    /// The clouds, far or near: each drawn once as a picture, slid steadily along and faded in and out on WindRule's
    /// period for it.
    func clouds(_ into: CALayer, near: Bool, k: WindScene.Palette, W: Double, H: Double, scale: CGFloat) {
        for cl in WindRule.clouds where cl.near == near {
            let size = WindScene.cloudSize(cl, height: H), pad = WindScene.cloudPad(cl, size: size), box = CGSize(width: size.width + 2 * pad, height: size.height + 2 * pad)
            let l = SceneLayers.image(size: box, scale: scale) { c, s in var g = c; g.translateBy(x: s.width / 2, y: s.height / 2); WindScene.drawCloud(g, cl, size: size, k: k) }
            let from = cl.x * W, phase = cl.start * cl.period
            // at rest where the rule has it at the scene's start, so the first frame, before the animations take hold, agrees
            let start = WindRule.cloudCenter(cl, at: 0, width: W, height: H)
            l.position = CGPoint(x: start.x, y: start.y); l.opacity = Float(WindRule.cloudVisibility(cl, at: 0))
            l.add(SceneLayers.slide("position.x", from: from, to: from + cl.speed * cl.period, period: cl.period, phase: phase), forKey: "drift")
            l.add(SceneLayers.fades(period: cl.period, phase: phase), forKey: "shows")
            into.addSublayer(l)
        }
    }

    /// The curls, blowing across or fading in and out where they are, and the birds gliding, bobbing, and flapping, each
    /// from where WindScene puts it at the scene's start.
    func wind(_ into: CALayer, k: WindScene.Palette, W: Double, H: Double) {
        for (i, c) in WindRule.curls.enumerated() {
            let curl = SceneLayers.shape(WindScene.curl(i), stroke: k.ink.opacity(0.5), width: 1, roundJoin: false)
            let from = c.across ? -30 : c.x * W, to = c.across ? W + 30 : c.x * W + WindRule.curlDrift * c.period
            curl.position = WindScene.curlCenter(i, at: 0, width: W, height: H); curl.opacity = Float(WindScene.curlVisibility(i, at: 0))
            curl.add(SceneLayers.slide("position.x", from: from, to: to, period: c.period, phase: c.start * c.period), forKey: "drift")
            if !c.across { curl.add(SceneLayers.fades(period: c.period, phase: c.start * c.period), forKey: "shows") }
            into.addSublayer(curl)
        }
        for i in 0..<WindScene.birds {
            let at = WindScene.birdCenter(i, at: 0, width: W, height: H)
            let across = CALayer(); across.bounds = .zero; across.position = CGPoint(x: at.x, y: 0)
            across.add(SceneLayers.slide("position.x", from: -20, to: W + 20, period: WindRule.birdCross, phase: (at.x + 20) / (W + 40) * WindRule.birdCross), forKey: "glide")
            // the bob and the flap, each sampled finely enough that straight lines between samples stay close to the curve
            let bob = CALayer(); bob.bounds = .zero; bob.position = CGPoint(x: 0, y: at.y)
            bob.add(SceneLayers.keyframes("position.y", period: WindRule.birdBob, values: (0...48).map { WindScene.birdCenter(i, at: Double($0) * WindRule.birdBob / 48, width: W, height: H).y }), forKey: "bob")
            let paint = WindScene.flierPaint(k)
            let wing = SceneLayers.shape(WindScene.bird(flap: WindScene.flap(i, at: 0), bat: k.dark), fill: paint.fill, stroke: paint.edge, width: 0.5)
            wing.add(SceneLayers.keyframes("path", period: WindRule.birdFlap, values: (0...24).map { WindScene.bird(flap: WindScene.flap(i, at: Double($0) * WindRule.birdFlap / 24), bat: k.dark).cgPath }), forKey: "flap")
            bob.addSublayer(wing); across.addSublayer(bob); into.addSublayer(across)
        }
    }
}
