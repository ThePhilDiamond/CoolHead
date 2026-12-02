import SwiftUI
import CoolHeadCore

/// The wind farm in the Power page's waiting box while macOS's power log is read (WindRule; docs/ANIMATION.md), in the
/// lake's pencil-and-watercolor style: snowy mountains far off with their faces away from the sun in shadow, a blue ridge,
/// and green rolling hills, each layer paler toward its foot as mist settles; tall white turbines on the crests, small on
/// the far ridge and tall on the near hills, starting one after another and coming up to a slow, steady turn; wind curls
/// and two birds drifting across; the sun high, or a crescent moon. Drawn with Canvas on the scene clock, so it adds
/// nothing to the app, runs only while the panel is open, and stands still with Reduce motion on.
struct WindScene: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let k = WindScene.Palette(dark: scheme == .dark)
        // the sky, sun, and mountains, with their soft washes, are drawn once; the rest each frame, over them
        ZStack {
            Canvas { c, size in WindScene.draw(&c, size: size, t: 0, k: k, part: .still) }
            SceneClock(still: WindRule.still, interval: WindRule.frameInterval) { t in
                Canvas { c, size in WindScene.draw(&c, size: size, t: t, k: k, part: .moving) }
            }
        }
        // no hard edges: the scene fades in from the top and at both sides, as the lake does
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: WindRule.fade), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07), .init(color: .black, location: 0.93), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        .accessibilityHidden(true)
    }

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
    }

    /// What to draw: the whole scene, or only what stands still behind everything (the sky, the sun or moon, and the
    /// mountains, with their soft washes), drawn once, or only the rest (the wind, the hills, the turbines, and the pines),
    /// drawn each frame over it.
    enum Part { case all, still, moving }
    static func draw(_ c: inout GraphicsContext, size: CGSize, t: Double, k: Palette, part: Part = .all) {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        let kit = Kit(c: c, W: W, H: H, k: k, t: t)
        if part != .moving {
            kit.sky()
            let sun = WindRule.sun(width: W, height: H); kit.sun(CGPoint(x: sun.x, y: sun.y))
            kit.mountains(WindRule.mountains(width: W, height: H))
        }
        guard part != .still else { return }
        kit.wind()
        for layer in [WindRule.Layer.ridge, .backHills, .frontHills] {
            let (col, top, bottom, edge): (Color, Double, Double, Double) = switch layer {
                case .ridge: (k.mid, k.dark ? 0.55 : 0.45, 0.15, 0.7)
                case .backHills: (k.hill, k.dark ? 0.6 : 0.55, 0.25, 0.75)
                case .frontHills: (k.near, k.dark ? 0.7 : 0.6, 0.4, 0.8)
            }
            kit.layer(stride(from: 0.0, through: W, by: 2).map { CGPoint(x: $0, y: WindRule.crest(layer, $0, width: W, height: H)) }, col, top: top, bottom: bottom, edge: edge)
            for turbine in WindRule.turbines where turbine.layer == layer {
                let f = WindRule.foot(turbine, width: W, height: H)
                kit.turbine(f.x, f.y, turbine.height * H, spin: WindRule.spin(t, delay: turbine.delay))
            }
            var rng = Pines(s: 11)
            for p in WindRule.pines where p.layer == layer {
                let x = p.x * W + rng.next() * 3, front = layer == .frontHills
                kit.pine(x, WindRule.crest(layer, x, width: W, height: H) + (front ? 3 : 2), (front ? 10 + rng.next() * 6 : 7 + rng.next() * 3) * H / WindRule.height)
            }
        }
    }

    /// The pines' sizes, the same every frame.
    struct Pines { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

    /// The drawing kit: pencil lines with a faint second pass, washes, layers of land, turbines, pines, and wind.
    struct Kit {
        let c: GraphicsContext; let W: Double; let H: Double; let k: Palette; let t: Double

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
                let spine = WindRule.jagged([WindRule.Point(x: pk.x, y: pk.y), WindRule.Point(x: pk.x - W * 0.006, y: (pk.y + foot.y) / 2), WindRule.Point(x: foot.x, y: foot.y)], rough: 0.35, seed: 47 &+ UInt64(i))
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

        /// A turbine standing at its foot: a tall white tapered tower in a pencil outline, a nacelle, a hub, and three
        /// long, slender blades turned by `spin`.
        func turbine(_ x: Double, _ base: Double, _ h: Double, spin: Double) {
            let top = base - h, wb = max(1.4, h * 0.045), wt = max(0.8, h * 0.018), L = h * WindRule.blade, fine = h > 30
            var m = Path(); m.move(to: CGPoint(x: x - wb, y: base)); m.addLine(to: CGPoint(x: x - wt, y: top)); m.addLine(to: CGPoint(x: x + wt, y: top)); m.addLine(to: CGPoint(x: x + wb, y: base)); m.closeSubpath()
            c.fill(m, with: .color(k.tower)); pencil(m, k.ink, fine ? 0.8 : 0.6, 0.8)
            let nacelle = Path(roundedRect: CGRect(x: x - h * 0.02, y: top - h * 0.035, width: h * 0.10, height: h * 0.06), cornerRadius: h * 0.02)
            c.fill(nacelle, with: .color(k.tower)); pencil(nacelle, k.ink, 0.6, 0.8)
            for b in 0..<3 {
                let a = spin + Double(b) * 2 * .pi / 3, n = a + .pi / 2, wide = max(1.6, h * 0.05)
                let tip = CGPoint(x: x + L * cos(a), y: top + L * sin(a))
                var blade = Path(); blade.move(to: CGPoint(x: x + wide * 0.5 * cos(n), y: top + wide * 0.5 * sin(n)))
                blade.addQuadCurve(to: tip, control: CGPoint(x: x + L * 0.3 * cos(a) + wide * cos(n), y: top + L * 0.3 * sin(a) + wide * sin(n)))
                blade.addLine(to: CGPoint(x: x - wide * 0.3 * cos(n), y: top - wide * 0.3 * sin(n))); blade.closeSubpath()
                c.fill(blade, with: .color(k.tower)); pencil(blade, k.ink, fine ? 0.7 : 0.5, 0.8)
            }
            let hub = Path(ellipseIn: CGRect(x: x - h * 0.035, y: top - h * 0.035, width: h * 0.07, height: h * 0.07))
            c.fill(hub, with: .color(k.tower)); pencil(hub, k.ink, 0.6, 0.9)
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

        /// Wind: three curls drifting left to right, and two birds gliding across, in the sky above the mountains.
        func wind() {
            for i in 0..<3 {
                let drift = (t * 18 + Double(i) * 113).truncatingRemainder(dividingBy: W + 60) - 30
                let y = H * (0.12 + 0.07 * Double(i % 3)), r = 4.5 + Double(i % 2) * 1.5
                var curl = Path(); curl.move(to: CGPoint(x: drift - 22, y: y + r))
                curl.addQuadCurve(to: CGPoint(x: drift, y: y + r), control: CGPoint(x: drift - 11, y: y + r + 2))
                curl.addArc(center: CGPoint(x: drift, y: y), radius: r, startAngle: .degrees(90), endAngle: .degrees(-200), clockwise: true)
                c.stroke(curl, with: .color(k.ink.opacity(0.5)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
            for i in 0..<2 {
                let x = (t * 26 + Double(i) * 170).truncatingRemainder(dividingBy: W + 40) - 20, y = H * (0.17 + 0.06 * Double(i)) + 2 * sin(t * 2 + Double(i))
                let flap = 2.5 + 1.5 * sin(t * 6 + Double(i) * 2)
                var bird = Path(); bird.move(to: CGPoint(x: x - 6, y: y - flap)); bird.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 3, y: y - flap - 1))
                bird.addQuadCurve(to: CGPoint(x: x + 6, y: y - flap), control: CGPoint(x: x + 3, y: y - flap - 1))
                c.stroke(bird, with: .color(k.ink.opacity(0.85)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
