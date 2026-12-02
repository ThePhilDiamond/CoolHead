import SwiftUI
import QuartzCore
import CoolHeadCore

/// The wind farm in the Power page's waiting box while macOS's power log is read (WindRule; docs/ANIMATION.md), in the
/// lake's pencil-and-watercolor style: snowy mountains far off with their faces away from the sun in shadow, a blue ridge,
/// and green rolling hills, each layer paler toward its foot as mist settles; tall white turbines on the crests, small on
/// the far ridge and tall on the near hills, starting one after another and coming up to a slow, steady turn; wind curls
/// and two birds drifting across; the sun high, or a crescent moon. Moved by Core Animation (WindLayers), so the app does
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
    }

    /// The layers of land, from the back.
    static let layers: [WindRule.Layer] = [.ridge, .backHills, .frontHills]

    /// What stands still, in order from the back: the sky (with the sun or moon and the mountains), then for each layer
    /// of land its land and its turbines' towers, and, over its turbines' rotors, its pines. Drawn once, as images, while
    /// the scene moves (WindLayers).
    enum Piece: Equatable { case sky, land(WindRule.Layer), pines(WindRule.Layer) }
    static func draw(_ c: inout GraphicsContext, size: CGSize, k: Palette, piece: Piece) {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        let kit = Kit(c: c, W: W, H: H, k: k)
        switch piece {
        case .sky:
            kit.sky()
            let sun = WindRule.sun(width: W, height: H); kit.sun(CGPoint(x: sun.x, y: sun.y))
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
        let blades = (0..<3).map { b -> Path in
            let a = Double(b) * 2 * .pi / 3, n = a + .pi / 2
            var blade = Path(); blade.move(to: CGPoint(x: wide * 0.5 * cos(n), y: wide * 0.5 * sin(n)))
            blade.addQuadCurve(to: CGPoint(x: L * cos(a), y: L * sin(a)), control: CGPoint(x: L * 0.3 * cos(a) + wide * cos(n), y: L * 0.3 * sin(a) + wide * sin(n)))
            blade.addLine(to: CGPoint(x: -wide * 0.3 * cos(n), y: -wide * 0.3 * sin(n))); blade.closeSubpath()
            return blade
        }
        return (blades, Path(ellipseIn: CGRect(x: -h * 0.035, y: -h * 0.035, width: h * 0.07, height: h * 0.07)), h > 30 ? 0.7 : 0.5)
    }

    /// The wind: three curls drifting left to right, and two birds gliding across, flapping and bobbing.
    static let curls = 3, birds = 2, curlSpeed = 18.0, birdSpeed = 26.0
    /// Curl `i` around its own center.
    static func curl(_ i: Int) -> Path {
        let r = 4.5 + Double(i % 2) * 1.5
        var curl = Path(); curl.move(to: CGPoint(x: -22, y: r))
        curl.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: -11, y: r + 2))
        curl.addArc(center: .zero, radius: r, startAngle: .degrees(90), endAngle: .degrees(-200), clockwise: true)
        return curl
    }
    /// Where curl `i`'s center is at `t` seconds: drifting right, and in again from the left.
    static func curlCenter(_ i: Int, at t: Double, width W: Double, height H: Double) -> CGPoint {
        CGPoint(x: (t * curlSpeed + Double(i) * 113).truncatingRemainder(dividingBy: W + 60) - 30, y: H * (0.12 + 0.07 * Double(i % 3)))
    }
    /// A bird, its body at the center, its wings up by `flap`.
    static func bird(flap: Double) -> Path {
        var bird = Path(); bird.move(to: CGPoint(x: -6, y: -flap)); bird.addQuadCurve(to: .zero, control: CGPoint(x: -3, y: -flap - 1))
        bird.addQuadCurve(to: CGPoint(x: 6, y: -flap), control: CGPoint(x: 3, y: -flap - 1))
        return bird
    }
    /// Where bird `i` is at `t` seconds, gliding right and bobbing, and how high its wings are.
    static func birdCenter(_ i: Int, at t: Double, width W: Double, height H: Double) -> CGPoint {
        CGPoint(x: (t * birdSpeed + Double(i) * 170).truncatingRemainder(dividingBy: W + 40) - 20, y: H * (0.17 + 0.06 * Double(i)) + 2 * sin(t * 2 + Double(i)))
    }
    static func flap(_ i: Int, at t: Double) -> Double { 2.5 + 1.5 * sin(t * 6 + Double(i) * 2) }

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

        /// Wind at `t` seconds: three curls drifting left to right, and two birds gliding across, in the sky above the
        /// mountains.
        func wind(_ t: Double) {
            for i in 0..<WindScene.curls {
                let at = WindScene.curlCenter(i, at: t, width: W, height: H)
                c.stroke(WindScene.curl(i).applying(CGAffineTransform(translationX: at.x, y: at.y)), with: .color(k.ink.opacity(0.5)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
            for i in 0..<WindScene.birds {
                let at = WindScene.birdCenter(i, at: t, width: W, height: H)
                c.stroke(WindScene.bird(flap: WindScene.flap(i, at: t)).applying(CGAffineTransform(translationX: at.x, y: at.y)), with: .color(k.ink.opacity(0.85)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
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
            up.duration = keys.delay + WindRule.spinUp; up.beginTime = SceneLayers.at(0)
            up.fillMode = .both
            turn.add(SceneLayers.kept(up), forKey: "up")
            let on = CABasicAnimation(keyPath: "transform.rotation.z")
            on.fromValue = keys.ramped; on.toValue = keys.ramped + 2 * .pi; on.duration = keys.turn; on.repeatCount = .infinity
            on.beginTime = SceneLayers.at(keys.delay + WindRule.spinUp)
            turn.add(SceneLayers.kept(on), forKey: "on")
            into.addSublayer(turn)
        }
        for faint in [false, true] {
            let disc = faint ? SceneLayers.shape(r.hub, stroke: k.ink.opacity(0.9 * 0.35), width: 0.6 * 0.7)
                             : SceneLayers.shape(r.hub, fill: k.tower, stroke: k.ink.opacity(0.9), width: 0.6)
            disc.position = faint ? CGPoint(x: hub.at.x + 0.5, y: hub.at.y - 0.35) : hub.at
            into.addSublayer(disc)
        }
    }

    /// The curls drifting across, and the birds gliding, bobbing, and flapping, each from where WindScene puts it at the
    /// scene's start.
    func wind(_ into: CALayer, k: WindScene.Palette, W: Double, H: Double) {
        for i in 0..<WindScene.curls {
            let curl = SceneLayers.shape(WindScene.curl(i), stroke: k.ink.opacity(0.5), width: 1, roundJoin: false)
            let at = WindScene.curlCenter(i, at: 0, width: W, height: H)
            curl.position = at
            curl.add(SceneLayers.slide("position.x", from: -30, to: W + 30, period: (W + 60) / WindScene.curlSpeed, phase: (at.x + 30) / WindScene.curlSpeed), forKey: "drift")
            into.addSublayer(curl)
        }
        for i in 0..<WindScene.birds {
            let at = WindScene.birdCenter(i, at: 0, width: W, height: H)
            let across = CALayer(); across.bounds = .zero; across.position = CGPoint(x: at.x, y: 0)
            across.add(SceneLayers.slide("position.x", from: -20, to: W + 20, period: (W + 40) / WindScene.birdSpeed, phase: (at.x + 20) / WindScene.birdSpeed), forKey: "glide")
            // the bob repeats every pi seconds and the flap every pi / 3: each sampled finely enough that straight lines
            // between samples stay within a hundredth of a point of the curve
            let bob = CALayer(); bob.bounds = .zero; bob.position = CGPoint(x: 0, y: at.y)
            bob.add(SceneLayers.keys("position.y", period: .pi, values: (0...48).map { WindScene.birdCenter(i, at: Double($0) * .pi / 48, width: W, height: H).y }), forKey: "bob")
            let wing = SceneLayers.shape(WindScene.bird(flap: WindScene.flap(i, at: 0)), stroke: k.ink.opacity(0.85), width: 1.2)
            wing.add(SceneLayers.keys("path", period: .pi / 3, values: (0...24).map { WindScene.bird(flap: WindScene.flap(i, at: Double($0) * .pi / 72)).cgPath }), forKey: "flap")
            bob.addSublayer(wing); across.addSublayer(bob); into.addSublayer(across)
        }
    }
}
