import SwiftUI
import QuartzCore
import CoolHeadCore

/// The sky in the Network page's advice box while a test runs (PlaneRule; docs/ANIMATION.md), in the house's pencil and
/// watercolor: a folded paper plane crosses on a gentle swell, leaving a trail of dashes that fades, among small clouds
/// and wind curls; by day a blue sky with the sun, a bee, and a dragonfly, and at night stars, a crescent moon, and
/// fireflies. Moved by Core Animation (PlaneLayers), so the app does no work per frame; it runs only while the panel is
/// open, and stands still, drawn once, with Reduce motion on and in a screenshot.
struct PlaneScene: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        MovingScene(still: PlaneRule.still, scene: PlaneLayers()) { t in PlaneScene.picture(at: t, dark: dark) }
            .accessibilityHidden(true)
    }

    /// The whole scene still at `t` seconds, with its soft edges on every side (PlaneLayers the same).
    static func picture(at t: Double, dark: Bool) -> some View {
        let ends = PlaneRule.fade.ends, sides = PlaneRule.fade.sides
        func soft(_ share: Double) -> [Gradient.Stop] { [.init(color: .clear, location: 0), .init(color: .black, location: share), .init(color: .black, location: 1 - share), .init(color: .clear, location: 1)] }
        return Canvas { c, size in PlaneScene.draw(&c, size: size, t: t, dark: dark) }
            .mask(LinearGradient(stops: soft(ends), startPoint: .top, endPoint: .bottom))
            .mask(LinearGradient(stops: soft(sides), startPoint: .leading, endPoint: .trailing))
    }

    // MARK: the pieces, each drawn about its own middle, so the still picture and the layers draw the same ones

    /// What never moves: the sky, the sun's glow and disc or the moon, and the paper's tooth.
    static func still(_ c: inout GraphicsContext, size: CGSize, dark: Bool) {
        let k = HandDrawn.Palette(dark: dark), h = HandDrawn(c: c, k: k, seed: 40)
        let top = dark ? Color(red: 0.08, green: 0.12, blue: 0.26) : Color(red: 0.47, green: 0.72, blue: 0.93)
        let foot = dark ? Color(red: 0.17, green: 0.22, blue: 0.38) : Color(red: 0.80, green: 0.90, blue: 0.98)
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [top, foot]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        let sun = PlaneRule.sun(width: size.width, height: size.height), r = sun.radius
        func circle(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: sun.at.x - r, y: sun.at.y - r, width: 2 * r, height: 2 * r)) }
        if dark {
            h.glow(circle(r * 2.6), Color(red: 0.75, green: 0.82, blue: 1), 0.22, r)
            let moon = circle(r).subtracting(Path(ellipseIn: CGRect(x: sun.at.x - r * 0.45, y: sun.at.y - r * 1.15, width: 2 * r, height: 2 * r)))
            c.fill(moon, with: .color(Color(red: 0.98, green: 0.94, blue: 0.80)))
            h.ink(moon, Color(red: 0.85, green: 0.80, blue: 0.62), 0.5, 0.6, amp: 0.1, gaps: 0, id: 2)
        } else {
            h.glow(circle(r * 3), Color(red: 1, green: 0.93, blue: 0.70), 0.55, r * 1.2)
            c.fill(circle(r), with: .color(Color(red: 1, green: 0.90, blue: 0.55)))
            h.wash(circle(r), Color(red: 1, green: 0.80, blue: 0.35), 0.7, into: Color(red: 1, green: 0.95, blue: 0.7), id: 1, spread: 0.5)
        }
        HandDrawn(c: c, k: k, seed: 3).paper(size.width, size.height)
    }

    /// The sun's rays at `t`, about its middle.
    static func rays(at t: Double) -> Path {
        let r = PlaneRule.sun(width: 0, height: 0).radius
        return Path { p in
            for i in 0..<10 {
                let a = Double(i) * .pi / 5 + 0.1, l = r * PlaneRule.ray(i, at: t)
                p.move(to: CGPoint(x: cos(a) * (r + 2), y: sin(a) * (r + 2))); p.addLine(to: CGPoint(x: cos(a) * (r + 2 + l), y: sin(a) * (r + 2 + l)))
            }
        }
    }
    static let rayColor = Color(red: 0.95, green: 0.70, blue: 0.25).opacity(0.7), rayWidth = 0.8

    /// The stars, each where a seeded noise puts it, clear of the moon; a larger one with a cross of light.
    static let starBox = CGSize(width: 6, height: 6)
    static func stars(_ size: CGSize) -> [(at: CGPoint, width: Double, id: Int)] {
        let moon = PlaneRule.sun(width: size.width, height: size.height)
        return (0..<18).map { i in
            (CGPoint(x: size.width * HandDrawn.noise(i * 2, 77), y: size.height * (0.1 + 0.75 * HandDrawn.noise(i * 2 + 1, 77))), 0.6 + 0.9 * HandDrawn.noise(i, 78), i)
        }.filter { hypot($0.at.x - moon.at.x, $0.at.y - moon.at.y) > moon.radius + 4 }
    }
    static func star(_ g: GraphicsContext, width d: Double) {
        let light = Color(red: 1, green: 0.97, blue: 0.85)
        g.fill(Path(ellipseIn: CGRect(x: -d / 2, y: -d / 2, width: d, height: d)), with: .color(light.opacity(0.85)))
        if d > 1.2 { for (x, y) in [(d * 1.6, 0.0), (0.0, d * 1.6)] { g.stroke(Path { p in p.move(to: CGPoint(x: -x, y: -y)); p.addLine(to: CGPoint(x: x, y: y)) }, with: .color(light.opacity(0.5)), lineWidth: 0.4) } }
    }

    /// A cloud: one soft heap with a flat foot and rounded tops, as one outline (separate puffs drew rings).
    static func cloudBox(_ cl: PlaneRule.Cloud) -> CGSize { CGSize(width: cl.size * 9 * 4.6 + 6, height: cl.size * 9 * 2.6 + 6) }
    static func cloudStrength(dark: Bool) -> Double { dark ? 0.6 : 0.92 }
    static func cloud(_ g: GraphicsContext, _ cl: PlaneRule.Cloud, id i: Int, dark: Bool) {
        let k = HandDrawn.Palette(dark: dark), s = cl.size * 9, h = HandDrawn(c: g, k: k, seed: 11 + i)
        let edge: [(Double, Double)] = [(-2.0, 0.35), (-0.6, 0.45), (0.8, 0.42), (2.0, 0.32), (2.1, -0.05), (1.6, -0.55), (0.95, -0.62), (0.55, -1.1), (-0.25, -1.05), (-0.75, -0.62), (-1.5, -0.62), (-2.15, -0.12), (-2.0, 0.35)]
        var p = h.curve(edge.map { ($0.0 * s, $0.1 * s) }); p.closeSubpath()
        if dark {
            h.wash(p, Color(red: 0.42, green: 0.48, blue: 0.62), 0.75, into: Color(red: 0.25, green: 0.30, blue: 0.45), id: i, spread: 0.8)
        } else {
            g.fill(p, with: .color(.white.opacity(0.95)))
            h.wash(p, .white, 0.9, into: Color(red: 0.80, green: 0.86, blue: 0.94), id: i, spread: 0.8)
            // a soft gray-blue shade along the foot
            var shade = g; shade.clip(to: p); shade.addFilter(.blur(radius: 1.6))
            shade.fill(Path(CGRect(x: -3 * s, y: 0.05 * s, width: 6 * s, height: s)), with: .color(Color(red: 0.62, green: 0.70, blue: 0.82).opacity(0.45)))
        }
    }

    /// A wind curl, as the wind farm draws them, smaller.
    static func curl(_ c: PlaneRule.Curl) -> Path {
        let r = c.size
        return Path { p in
            p.move(to: CGPoint(x: -22, y: r)); p.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: -11, y: r + 2))
            p.addArc(center: .zero, radius: r, startAngle: .degrees(90), endAngle: .degrees(-200), clockwise: true)
        }.applying(CGAffineTransform(scaleX: 0.7, y: 0.7))
    }
    static func curlColor(dark: Bool) -> Color { dark ? Color(red: 0.80, green: 0.86, blue: 1.0).opacity(0.5) : .white.opacity(0.85) }

    /// The trail's dashes over the whole crossing, in the box's own points; only what is just behind the plane shows.
    static func trail(_ size: CGSize) -> Path {
        Path { p in
            for j in 0..<PlaneRule.dashes {
                let a = Double(j) / Double(PlaneRule.dashes), b = a + PlaneRule.dash / Double(PlaneRule.dashes)
                let from = PlaneRule.pointAlongPath(a, width: size.width, height: size.height), to = PlaneRule.pointAlongPath(b, width: size.width, height: size.height)
                p.move(to: CGPoint(x: from.x, y: from.y)); p.addLine(to: CGPoint(x: to.x, y: to.y))
            }
        }
    }
    static func trailColor(dark: Bool) -> Color { dark ? Color(red: 0.85, green: 0.90, blue: 1.0).opacity(0.9) : .white.opacity(0.95) }
    static let trailWidth = 1.0
    /// How the trail shows, from its oldest end (0) to the plane's middle (1).
    static let trailStops: [(at: Double, shows: Double)] = (0...24).map { let s = Double($0) / 24; return (s, PlaneRule.trailStrength(PlaneRule.trailLength * (1 - s))) }

    /// The plane: a folded dart seen from a little above, its nose to the right.
    static let planeBox = CGSize(width: 32, height: 22)
    static func plane(_ c: GraphicsContext, dark: Bool) {
        let k = HandDrawn.Palette(dark: dark), size = 0.95
        var g = c; g.scaleBy(x: size, y: size)
        let h = HandDrawn(c: g, k: k, seed: 5)
        // a soft shade under it, as a wash would leave
        h.glow(Path(ellipseIn: CGRect(x: -9, y: 3, width: 18, height: 4)), k.deeperTone(k.sky), 0.10, 2)
        let nose = CGPoint(x: 12, y: 0), w = 0.75 / size
        func fold(_ pts: [CGPoint]) -> Path { Path { p in p.addLines(pts); p.closeSubpath() } }
        let far = fold([nose, CGPoint(x: -8, y: -4.2), CGPoint(x: -5, y: -0.4)])
        let keel = fold([CGPoint(x: 11, y: 0.3), CGPoint(x: -5, y: 0.4), CGPoint(x: -6.4, y: 2.8)])
        let near = fold([nose, CGPoint(x: -5, y: 0.3), CGPoint(x: -9, y: 5.6)])
        let paper = dark ? Color(red: 0.86, green: 0.86, blue: 0.84) : Color.white
        g.fill(far, with: .color(paper)); g.fill(far, with: .color(k.sky.opacity(0.35)))
        g.fill(keel, with: .color(k.deeperTone(k.sky).opacity(dark ? 0.6 : 0.45)))
        g.fill(near, with: .color(paper))
        h.wash(near, k.glass, 0.18, into: paper, id: 2, spread: 0.4)
        // a dark edge at night too: the kit's deeper tone is a lighter one there
        let pencil = dark ? Color(red: 0.30, green: 0.34, blue: 0.42) : k.steel
        h.ink(far, pencil, w, 0.85, amp: 0.15, gaps: 0, id: 1)
        h.ink(near, pencil, w, 0.9, amp: 0.15, gaps: 0, id: 2)
        h.ink(Path { p in p.move(to: nose); p.addLine(to: CGPoint(x: -5, y: 0.35)) }, pencil, w * 0.8, 0.7, amp: 0.1, gaps: 0, id: 3)
    }

    static let flyerSize = 0.7
    /// The bee facing right, its wings at drawing `beat` of PlaneRule.beeBeats.
    static let beeBox = CGSize(width: 14, height: 16)
    static func bee(_ c: GraphicsContext, beat: Int) {
        var g = c; g.scaleBy(x: flyerSize, y: flyerSize)
        let flap = sin(2 * .pi * Double(PlaneRule.beeBeats.beats * beat) / Double(PlaneRule.beeBeats.drawings)), dark = Color(red: 0.22, green: 0.18, blue: 0.14)
        for wing in [CGRect(x: -3.5, y: -6 - 1.5 * flap, width: 4.5, height: 4.6), CGRect(x: -1, y: -5.6 - 1.5 * flap, width: 3.6, height: 3.8)].map({ Path(ellipseIn: $0) }) {
            g.fill(wing, with: .color(.white.opacity(0.75))); g.stroke(wing, with: .color(Color(red: 0.45, green: 0.55, blue: 0.65).opacity(0.6)), lineWidth: 0.4)
        }
        let body = Path(ellipseIn: CGRect(x: -4.5, y: -3, width: 9, height: 6))
        g.fill(body, with: .color(Color(red: 0.98, green: 0.78, blue: 0.20)))
        var stripes = g; stripes.clip(to: body)
        for (x, w) in [(-4.6, 1.3), (-2.6, 1.4), (0.2, 1.4)] { stripes.fill(Path(CGRect(x: x, y: -3, width: w, height: 6)), with: .color(dark)) }
        g.fill(Path(ellipseIn: CGRect(x: 3.2, y: -2, width: 3, height: 3)), with: .color(dark))
        g.stroke(body, with: .color(Color(red: 0.40, green: 0.28, blue: 0.10).opacity(0.7)), lineWidth: 0.45)
        g.fill(Path(ellipseIn: CGRect(x: 4.6, y: -1.4, width: 0.8, height: 0.8)), with: .color(.white.opacity(0.9)))
    }

    /// The dragonfly facing right, its wings at drawing `beat` of PlaneRule.dragonflyBeats.
    static let dragonflyBox = CGSize(width: 24, height: 20)
    static func dragonfly(_ c: GraphicsContext, beat: Int) {
        var g = c; g.scaleBy(x: flyerSize, y: flyerSize)
        let turn = 2 * .pi * Double(PlaneRule.dragonflyBeats.beats * beat) / Double(PlaneRule.dragonflyBeats.drawings), blue = Color(red: 0.12, green: 0.55, blue: 0.70)
        for (x, behind) in [(0.6, 0.0), (-1.6, 1.4)] { for side in [-1.0, 1.0] {
            let lift = side < 0 ? 2.5 + 1.8 * sin(turn + behind) : 1.2
            let wing = Path { p in
                p.move(to: CGPoint(x: x, y: 0))
                p.addQuadCurve(to: CGPoint(x: x - 2, y: side * (6 + lift)), control: CGPoint(x: x + 2.4, y: side * 4))
                p.addQuadCurve(to: CGPoint(x: x, y: 0), control: CGPoint(x: x - 3.4, y: side * 3))
            }
            g.fill(wing, with: .color(Color(red: 0.75, green: 0.90, blue: 0.95).opacity(0.55))); g.stroke(wing, with: .color(Color(red: 0.4, green: 0.55, blue: 0.62).opacity(0.55)), lineWidth: 0.35)
        } }
        g.stroke(Path { p in p.move(to: CGPoint(x: -1, y: 0)); p.addLine(to: CGPoint(x: -13, y: 0.6)) }, with: .color(blue), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        for i in 1...4 { let x = -2.5 - Double(i) * 2.4; g.stroke(Path { p in p.move(to: CGPoint(x: x, y: -0.5)); p.addLine(to: CGPoint(x: x, y: 0.9)) }, with: .color(.black.opacity(0.35)), lineWidth: 0.3) }
        g.fill(Path(ellipseIn: CGRect(x: -2, y: -1.4, width: 4.4, height: 2.8)), with: .color(blue))
        g.fill(Path(ellipseIn: CGRect(x: 2, y: -1.7, width: 3.2, height: 3.4)), with: .color(Color(red: 0.10, green: 0.40, blue: 0.48)))
        g.fill(Path(ellipseIn: CGRect(x: 3.4, y: -1.3, width: 1, height: 1)), with: .color(.white.opacity(0.8)))
    }

    /// A firefly: its light, and the spark in it, which never goes quite out.
    static let fireflyBox = CGSize(width: 26, height: 26), fireflyColor = Color(red: 0.92, green: 1.0, blue: 0.45)
    static func fireflyLight(_ g: GraphicsContext) { HandDrawn(c: g, k: .init(dark: true)).glow(Path(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10)), fireflyColor, 0.55, 2.5) }
    static let fireflySpark = Path(ellipseIn: CGRect(x: -1.1, y: -1.1, width: 2.2, height: 2.2))
    static func spark(_ glow: Double) -> Double { 0.25 + 0.75 * glow }
    static func firefly(_ i: Int, at t: Double, _ size: CGSize) -> (at: PlaneRule.Point, glow: Double) { PlaneRule.firefly(i, at: t, width: size.width, height: size.height, noise: HandDrawn.noise) }

    // MARK: the whole scene, still

    static func draw(_ c: inout GraphicsContext, size: CGSize, t: Double, dark: Bool) {
        let W = size.width, H = size.height, page = Int((t * Double(PlaneRule.pace)).rounded(.down))
        still(&c, size: size, dark: dark)
        /// One piece in its place, faded, turned, or facing left.
        func put(_ at: PlaneRule.Point, _ shows: Double = 1, turn: Double = 0, faces: Double = 1, _ draw: (GraphicsContext) -> Void) {
            var g = c; g.opacity = shows
            g.drawLayer { l in l.translateBy(x: at.x, y: at.y); l.rotate(by: .radians(turn)); l.scaleBy(x: faces, y: 1); draw(l) }
        }
        if dark { for s in stars(size) { put(.init(x: s.at.x, y: s.at.y), PlaneRule.twinkle(s.id, at: t)) { star($0, width: s.width) } } }
        else { put(PlaneRule.sun(width: W, height: H).at) { $0.stroke(rays(at: t), with: .color(rayColor), style: StrokeStyle(lineWidth: rayWidth, lineCap: .round)) } }
        for (i, cl) in PlaneRule.clouds.enumerated() { put(PlaneRule.cloud(cl, at: t, width: W, height: H), PlaneRule.visibility(cl.phase, at: t) * cloudStrength(dark: dark)) { cloud($0, cl, id: i, dark: dark) } }
        for cu in PlaneRule.curls { put(PlaneRule.curl(cu, at: t, width: W, height: H), PlaneRule.curlVisibility(cu, at: t)) { $0.stroke(curl(cu), with: .color(curlColor(dark: dark)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round)) } }
        if dark { for i in 0..<PlaneRule.fireflies {
            let f = firefly(i, at: t, size)
            put(f.at, f.glow) { fireflyLight($0) }
            put(f.at, spark(f.glow)) { $0.fill(fireflySpark, with: .color(fireflyColor)) }
        } } else { put(PlaneRule.bee(at: t, width: W, height: H), faces: PlaneRule.beeFaces(at: t)) { bee($0, beat: page % PlaneRule.beeBeats.drawings) } }
        let p = PlaneRule.plane(at: t, width: W, height: H)
        c.drawLayer { l in
            l.stroke(trail(size), with: .color(trailColor(dark: dark)), style: StrokeStyle(lineWidth: trailWidth, lineCap: .round))
            l.blendMode = .destinationIn
            let from = p.x - PlaneRule.trailLength
            l.fill(Path(CGRect(x: -200, y: -50, width: W + 400, height: H + 100)), with: .linearGradient(Gradient(stops: trailStops.map { .init(color: .black.opacity($0.shows), location: $0.at) }), startPoint: CGPoint(x: from, y: 0), endPoint: CGPoint(x: p.x, y: 0)))
        }
        put(p, turn: PlaneRule.heading(at: t, width: W, height: H)) { plane($0, dark: dark) }
        if !dark { put(PlaneRule.dragonfly(at: t, width: W, height: H), faces: PlaneRule.dragonflyFaces(at: t)) { dragonfly($0, beat: page % PlaneRule.dragonflyBeats.drawings) } }
    }
}

/// The scene's layers: what stands still drawn once as one picture, and each thing that moves drawn once as its own small
/// picture (the flyers once for each beat of their wings), which Core Animation moves along PlaneRule's path for it.
struct PlaneLayers: LayerScene {
    func build(_ root: CALayer, size: CGSize, scale: CGFloat, dark: Bool) {
        let W = size.width, H = size.height, P = PlaneRule.period
        let scene = SceneLayers.fades(root, top: PlaneRule.fade.ends, sides: PlaneRule.fade.sides, bottom: PlaneRule.fade.ends)
        scene.addSublayer(SceneLayers.image(size: size, scale: scale) { c, s in PlaneScene.still(&c, size: s, dark: dark) })

        func point(_ p: PlaneRule.Point) -> CGPoint { CGPoint(x: p.x, y: p.y) }
        /// A piece drawn once about its middle.
        func piece(_ box: CGSize, _ draw: @escaping (GraphicsContext) -> Void) -> CALayer {
            SceneLayers.image(size: box, scale: scale) { c, s in var g = c; g.translateBy(x: s.width / 2, y: s.height / 2); draw(g) }
        }
        /// Puts a layer on its path, with how much of it shows, `count` moments a loop, straight between them.
        func move(_ l: CALayer, _ count: Int, at: (Double) -> PlaneRule.Point, shows: ((Double) -> Double)? = nil) {
            let times = (0...count).map { Double($0) * P / Double(count) }
            l.position = point(at(0)); l.add(SceneLayers.keyframes("position", period: P, values: times.map { NSValue(point: point(at($0))) }), forKey: "path")
            if let shows { l.opacity = Float(shows(0)); l.add(SceneLayers.keyframes("opacity", period: P, values: times.map(shows)), forKey: "shows") }
            scene.addSublayer(l)
        }
        /// As `move`, for what crosses or drifts from `phase` of a loop on, starting over while it can't be seen.
        func drift(_ l: CALayer, phase: Double, at: (Double) -> PlaneRule.Point, shows: ((Double) -> Double)?) {
            let begins = (1 - phase) * P, a = at(begins + 1e-6), b = at(begins - 1e-6)
            l.position = point(at(0)); l.add(SceneLayers.slide("position.x", from: a.x, to: b.x, period: P, phase: phase * P), forKey: "drift")
            if let shows {
                let a = SceneLayers.keyframes("opacity", period: P, values: (0...48).map { shows(begins + Double($0) * P / 48) }); a.timeOffset = phase * P
                l.opacity = Float(shows(0)); l.add(a, forKey: "shows")
            }
            scene.addSublayer(l)
        }
        /// Which way a flyer faces, changed at once as it turns.
        func facing(_ l: CALayer, _ faces: (Double) -> Double) {
            let n = Int(P) * PlaneRule.pace, a = SceneLayers.keyframes("transform.scale.x", period: P, values: (0..<n).map { faces(Double($0) / Double(PlaneRule.pace)) })
            a.calculationMode = .discrete
            l.setValue(faces(0), forKeyPath: "transform.scale.x"); l.add(a, forKey: "faces")
        }
        /// A flyer's drawings, one for each beat, shown in turn.
        func beats(_ l: CALayer, _ box: CGSize, _ drawings: Int, _ draw: @escaping (GraphicsContext, Int) -> Void) {
            let pages = (0..<drawings).compactMap { i in SceneLayers.picture(size: box, scale: scale) { c, s in var g = c; g.translateBy(x: s.width / 2, y: s.height / 2); draw(g, i) } }
            if pages.count == drawings {
                l.add(SceneLayers.pages(pages, period: Double(drawings) / Double(PlaneRule.pace)), forKey: "beats")
            } else {
                // a drawing macOS couldn't make: the flyer is left to the next build, as an empty still piece is, rather
                // than shown with its wings stuck
                l.contents = nil; l.name = SceneLayers.stillName
                FileHandle.standardError.write(Data("Cool Head: \(drawings - pages.count) of \(drawings) drawings of a piece of the network animation could not be drawn; trying again.\n".utf8))
            }
        }

        let sun = point(PlaneRule.sun(width: W, height: H).at)
        if dark {
            for s in PlaneScene.stars(size) {
                let star = piece(PlaneScene.starBox) { PlaneScene.star($0, width: s.width) }
                move(star, 48, at: { _ in .init(x: s.at.x, y: s.at.y) }, shows: { PlaneRule.twinkle(s.id, at: $0) })
                star.removeAnimation(forKey: "path")
            }
        } else {
            let rays = SceneLayers.shape(PlaneScene.rays(at: 0), stroke: PlaneScene.rayColor, width: PlaneScene.rayWidth)
            rays.position = sun
            rays.add(SceneLayers.keyframes("path", period: P / 2, values: (0...24).map { PlaneScene.rays(at: Double($0) * P / 48).cgPath }), forKey: "breathe")
            scene.addSublayer(rays)
        }
        for (i, cl) in PlaneRule.clouds.enumerated() {
            drift(piece(PlaneScene.cloudBox(cl)) { PlaneScene.cloud($0, cl, id: i, dark: dark) }, phase: cl.phase, at: { PlaneRule.cloud(cl, at: $0, width: W, height: H) },
                  shows: { PlaneRule.visibility(cl.phase, at: $0) * PlaneScene.cloudStrength(dark: dark) })
        }
        for cu in PlaneRule.curls {
            drift(SceneLayers.shape(PlaneScene.curl(cu), stroke: PlaneScene.curlColor(dark: dark), width: 1.1, roundJoin: false), phase: cu.phase, at: { PlaneRule.curl(cu, at: $0, width: W, height: H) },
                  shows: cu.across ? nil : { PlaneRule.curlVisibility(cu, at: $0) })
        }
        let often = Int(P) * PlaneRule.pace
        if dark {
            for i in 0..<PlaneRule.fireflies {
                move(piece(PlaneScene.fireflyBox) { PlaneScene.fireflyLight($0) }, 120, at: { PlaneScene.firefly(i, at: $0, size).at }, shows: { PlaneScene.firefly(i, at: $0, size).glow })
                move(SceneLayers.shape(PlaneScene.fireflySpark, fill: PlaneScene.fireflyColor), 120, at: { PlaneScene.firefly(i, at: $0, size).at }, shows: { PlaneScene.spark(PlaneScene.firefly(i, at: $0, size).glow) })
            }
        } else {
            let bee = piece(PlaneScene.beeBox) { PlaneScene.bee($0, beat: 0) }
            beats(bee, PlaneScene.beeBox, PlaneRule.beeBeats.drawings) { PlaneScene.bee($0, beat: $1) }
            facing(bee, PlaneRule.beeFaces); move(bee, often, at: { PlaneRule.bee(at: $0, width: W, height: H) })
        }

        // the trail: every dash drawn once, seen through a soft window that follows the plane
        let trail = CALayer(); trail.frame = CGRect(origin: .zero, size: size)
        trail.addSublayer(SceneLayers.image(size: size, scale: scale) { c, s in c.stroke(PlaneScene.trail(s), with: .color(PlaneScene.trailColor(dark: dark)), style: StrokeStyle(lineWidth: PlaneScene.trailWidth, lineCap: .round)) })
        let window = CAGradientLayer(), start = PlaneRule.plane(at: 0, width: W, height: H).x
        window.startPoint = CGPoint(x: 0, y: 0.5); window.endPoint = CGPoint(x: 1, y: 0.5)
        window.colors = PlaneScene.trailStops.map { NSColor.black.withAlphaComponent($0.shows).cgColor }; window.locations = PlaneScene.trailStops.map { NSNumber(value: $0.at) }
        window.anchorPoint = CGPoint(x: 1, y: 0); window.bounds = CGRect(x: 0, y: 0, width: PlaneRule.trailLength, height: H); window.position = CGPoint(x: start, y: 0)
        window.add(SceneLayers.slide("position.x", from: start, to: start + W + PlaneRule.before + PlaneRule.after, period: P, phase: 0), forKey: "follow")
        trail.mask = window
        scene.addSublayer(trail)

        let plane = piece(PlaneScene.planeBox) { PlaneScene.plane($0, dark: dark) }
        plane.setValue(PlaneRule.heading(at: 0, width: W, height: H), forKeyPath: "transform.rotation.z")
        // the last key is the crossing's own end, out of sight, not the next one's start
        let times = (0...96).map { min(Double($0) * P / 96, P - 1e-6) }
        plane.position = point(PlaneRule.plane(at: 0, width: W, height: H))
        plane.add(SceneLayers.keyframes("position", period: P, values: times.map { NSValue(point: point(PlaneRule.plane(at: $0, width: W, height: H))) }), forKey: "path")
        plane.add(SceneLayers.keyframes("transform.rotation.z", period: P, values: times.map { PlaneRule.heading(at: $0, width: W, height: H) }), forKey: "nose")
        scene.addSublayer(plane)

        if !dark {
            let fly = piece(PlaneScene.dragonflyBox) { PlaneScene.dragonfly($0, beat: 0) }
            beats(fly, PlaneScene.dragonflyBox, PlaneRule.dragonflyBeats.drawings) { PlaneScene.dragonfly($0, beat: $1) }
            facing(fly, PlaneRule.dragonflyFaces); move(fly, often, at: { PlaneRule.dragonfly(at: $0, width: W, height: H) })
        }
    }
}
