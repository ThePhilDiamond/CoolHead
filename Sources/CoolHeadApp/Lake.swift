import SwiftUI
import CoolHeadCore

/// The lake at the top of the panel, while nothing needs a look (LakeRule): a stone skipping across a lake from the near
/// bank, wooded hills on the far shore, reeds on the right, and, in light mode, a low sun setting behind the hills, or in
/// dark mode, a crescent moon with a few stars. The water reflects only what shows of the sun or moon. Drawn with
/// SwiftUI's Canvas, so it adds nothing to the app; it runs only while the panel is open, 30 frames a second for the first
/// look and 20 after, and stands still with Reduce motion on. Under it, what Cool Head is doing.
struct LakeView: View {
    var firstLook: Bool
    /// During the first look: what it is reading, or the busy programs it is checking.
    var detail: String? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var focus = PanelFocus.shared

    var body: some View {
        VStack(spacing: 4) {
            let colors = Lake.Colors(dark: scheme == .dark)
            Group {
                if reduceMotion || Lake.snapshotT != nil {
                    Canvas { c, size in Lake.draw(&c, size: size, t: Lake.snapshotT ?? Lake.still, colors: colors) }
                } else {
                    TimelineView(.animation(minimumInterval: LakeRule.frameInterval(firstLook: firstLook), paused: !focus.visible)) { tl in
                        Canvas { c, size in Lake.draw(&c, size: size, t: tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Lake.period), colors: colors) }
                    }
                }
            }
            .frame(height: Lake.height)
            // no hard edges: the scene fades in from the top and at both sides
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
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
    /// One throw, and its ripples settling, in seconds.
    static let period = 3.4
    /// The moment shown with Reduce motion on: the stone between its second and third touches, ripples behind it.
    static let still = 0.95
    /// For screenshots: one moment of the throw (COOLHEAD_SNAPSHOT_LAKE_T), so a render shows the stone where it is wanted.
    static let snapshotT: Double? = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_LAKE_T"].flatMap(Double.init)

    /// Cool Head blue for the water, light #1769D1 or dark #4A9EFF, given as fixed colors: Canvas drew the dynamic one in its
    /// light blue on a dark panel. `warm` is the sun's orange, or at night the moon's silver; `card` is the panel behind,
    /// which the hills are filled with so the sun sets behind them.
    struct Colors {
        let water, stone, green, bank, warm, card: Color
        let night: Bool
        init(dark: Bool) {
            night = dark
            water = dark ? Color(red: 0.290, green: 0.620, blue: 1.0) : Color(red: 0.090, green: 0.412, blue: 0.820)
            stone = dark ? Color(white: 0.85) : Color(white: 0.25)
            green = dark ? Color(red: 0.42, green: 0.64, blue: 0.48) : Color(red: 0.24, green: 0.45, blue: 0.33)
            bank = dark ? Color(red: 0.26, green: 0.29, blue: 0.27) : Color(red: 0.80, green: 0.83, blue: 0.80)
            warm = dark ? Color(red: 0.86, green: 0.90, blue: 0.98) : Color(red: 0.96, green: 0.62, blue: 0.20)
            card = dark ? Color(red: 0.13, green: 0.13, blue: 0.14) : Color(red: 0.985, green: 0.985, blue: 0.99)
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
    struct Tree { let x: Double, h: Double }
    /// Pines along the far shore, at fractions of the width, with their heights; the same every time.
    static let trees: [Tree] = {
        var r = UInt64(5)
        func n() -> Double { r = r &* 6364136223846793005 &+ 1442695040888963407; return Double(r >> 11) / Double(1 << 53) }
        var x = -0.02, out: [Tree] = []
        while x < 1.03 { out.append(Tree(x: x, h: 7 + n() * 8)); x += (5 + n() * 7) / 420 }
        return out
    }()

    static func draw(_ c: inout GraphicsContext, size: CGSize, t: Double, colors k: Colors) {
        let sky = LakeRule.Sky(width: size.width, height: size.height, night: k.night)
        let W = size.width, H = size.height, shore = sky.shore
        let phase = t * 2 * .pi / period
        // the sky's warmth, fading out from the sun
        // the sun or moon, set where the hills dip (LakeRule.Sky)
        func hillTop(_ x: Double) -> Double { LakeRule.horizon(x, shore: shore) }
        let sx = sky.x, sy = sky.y, r = sky.radius
        c.fill(Path(CGRect(x: 0, y: 0, width: W, height: shore)),
               with: .radialGradient(Gradient(colors: [k.warm.opacity(k.night ? 0.07 : 0.16), k.warm.opacity(0)]), center: CGPoint(x: sx, y: sy), startRadius: 4, endRadius: W * 0.32))
        // at night, a few stars, twinkling slowly
        if k.night {
            for (i, star) in [(0.08, 0.30), (0.21, 0.16), (0.33, 0.38), (0.45, 0.20), (0.53, 0.42), (0.74, 0.18), (0.83, 0.34), (0.94, 0.24)].enumerated() {
                let tw = 0.55 + 0.45 * sin(phase + Double(i) * 2.1), x = star.0 * W, y = star.1 * shore
                c.fill(Path(ellipseIn: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)), with: .color(k.warm.opacity(0.8 * tw)))
            }
        }
        // the sun and its glow, fading with distance
        var skyLayer = c
        skyLayer.clip(to: Path(CGRect(x: 0, y: 0, width: W, height: shore)))
        let glow = r * (k.night ? 3.4 : 4.2)
        skyLayer.fill(Path(ellipseIn: CGRect(x: sx - glow, y: sy - glow, width: glow * 2, height: glow * 2)),
               with: .radialGradient(Gradient(stops: [.init(color: k.warm.opacity(k.night ? 0.22 : 0.38), location: 0), .init(color: k.warm.opacity(k.night ? 0.08 : 0.16), location: 0.35), .init(color: k.warm.opacity(0), location: 1)]),
                                     center: CGPoint(x: sx, y: sy), startRadius: r * 0.8, endRadius: glow))
        let disc = Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
        if k.night {
            // a crescent: the disc less a second one set off to the upper right
            var moon = skyLayer
            moon.clip(to: Path(ellipseIn: CGRect(x: sx - r + LakeRule.crescent.dx, y: sy - r + LakeRule.crescent.dy, width: r * 2, height: r * 2)), options: .inverse)
            moon.fill(disc, with: .color(k.warm.opacity(0.95)))
        } else {
            skyLayer.fill(disc, with: .color(k.warm.opacity(0.9)))
        }
        // the hills hide what is behind them, so the sun sets behind them
        var hills = Path(); hills.move(to: CGPoint(x: 0, y: shore))
        for x in stride(from: 0.0, through: W, by: 2) { hills.addLine(to: CGPoint(x: x, y: hillTop(x))) }
        hills.addLine(to: CGPoint(x: W, y: shore)); hills.closeSubpath()
        c.fill(hills, with: .color(k.card)); c.fill(hills, with: .color(k.green.opacity(0.28)))
        for tr in trees {
            let x = tr.x * W, h = tr.h * H / 64, w = h * 0.55
            var p = Path(); p.move(to: CGPoint(x: x, y: shore - h)); p.addLine(to: CGPoint(x: x + w / 2, y: shore)); p.addLine(to: CGPoint(x: x - w / 2, y: shore)); p.closeSubpath()
            c.fill(p, with: .color(k.green.opacity(0.85)))
        }
        // the water: a narrow band of surface, faintly tinted, its far edge moving gently
        c.fill(Path(CGRect(x: 0, y: shore, width: W, height: H - shore)),
               with: .linearGradient(Gradient(colors: [k.water.opacity(0.10), k.water.opacity(0.04)]), startPoint: CGPoint(x: 0, y: shore), endPoint: CGPoint(x: 0, y: H)))
        var far = Path()
        for x in stride(from: 0.0, through: W, by: 2) { let y = shore + 0.4 * sin(x / 7 + phase); if x == 0 { far.move(to: CGPoint(x: x, y: y)) } else { far.addLine(to: CGPoint(x: x, y: y)) } }
        c.stroke(far, with: .color(k.water.opacity(0.7)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        // the reflection: only what shows of the sun or moon, flipped about the waterline (LakeRule.reflection), each
        // line moved a little by the ripples
        let depth = shore - (sy - r)
        var widest = 0.0
        var rows: [Double] = []
        for sp in LakeRule.reflection(sky) {
            if rows.last != sp.y { rows.append(sp.y) }
            let ripple = 1.3 * sin(phase + Double(rows.count - 1) * 0.9), fade = 1 - (sp.y - shore) / (depth + 2)
            widest = max(widest, sp.x1 - sp.x0)
            c.stroke(Path { p in p.move(to: CGPoint(x: sp.x0 + ripple, y: sp.y)); p.addLine(to: CGPoint(x: sp.x1 + ripple, y: sp.y)) },
                     with: .color(k.warm.opacity((k.night ? 0.55 : 0.7) * fade)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
        }
        // the glints beyond the mirror image, toward the near edge, no wider than what shows of the sun or moon
        if widest > 0 {
            let start = shore + depth + 2
            for (i, y) in stride(from: start, through: H - 3, by: 2.6).enumerated() {
                let flick = 0.5 + 0.5 * sin(phase + Double(i) * 1.7)
                let len = widest * (0.5 + 0.35 * flick), off = 1.5 * sin(phase + Double(i))
                c.stroke(Path { p in p.move(to: CGPoint(x: sx - len / 2 + off, y: y)); p.addLine(to: CGPoint(x: sx + len / 2 + off, y: y)) },
                         with: .color(k.warm.opacity((k.night ? 0.3 : 0.4) * flick)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            }
        }
        // a few wavelets
        for row in 0..<3 {
            let d = Double(row) / 2, y = H - 3 - (H - 3 - shore - 4) * d
            for j in 0..<Int(W / 34) {
                let x = (Double(j) * 37 + Double(row) * 17 + 5 * sin(phase + Double(row))).truncatingRemainder(dividingBy: W)
                c.stroke(Path { p in p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + 6 - 3 * d, y: y)) }, with: .color(k.water.opacity(0.22 - 0.1 * d)), lineWidth: 0.8)
            }
        }
        // the throw, from the near bank, going a little away
        func ground(_ p: Double) -> (x: Double, y: Double, s: Double) { (W * (0.16 + 0.72 * p), (H - 7) + (shore + 6 - (H - 7)) * p, 1 - 0.3 * p) }
        for touch in touches {
            let g = ground(touch.p)
            for lag in [0.0, 0.22, 0.44] {
                let age = t - touch.at - lag
                guard age > 0 else { continue }
                let fade = max(0, 1 - age / 1.3)
                guard fade > 0 else { continue }
                let rx = (2.5 + 15 * age) * g.s, ry = rx * 0.36
                c.stroke(Path(ellipseIn: CGRect(x: g.x - rx, y: g.y - ry, width: rx * 2, height: ry * 2)), with: .color(k.water.opacity(0.85 * fade)), lineWidth: 1.1 * g.s + 0.2)
            }
        }
        var start = 0.0, drawn = false
        for hop in hops where !drawn {
            if t < start + hop.seconds {
                let u = (t - start) / hop.seconds, p = hop.from + (hop.to - hop.from) * u, g = ground(p)
                let lift = (hop.half ? hop.height * (1 - u * u) : hop.height * 4 * u * (1 - u)) * g.s
                let sh = 1.8 * g.s * 0.86
                c.fill(Path(ellipseIn: CGRect(x: g.x - 3.2 * g.s, y: g.y - sh / 2, width: 6.4 * g.s, height: sh)), with: .color(k.water.opacity(0.35 * max(0.2, 1 - lift / 24))))
                stone(&c, x: g.x, y: g.y - 2.5 * g.s - lift, s: g.s, color: k.stone, opacity: 1)
                drawn = true
            }
            start += hop.seconds
        }
        if !drawn {
            let sinking = (t - start) / 0.2, g = ground(hops.last!.to)
            if sinking < 1 { stone(&c, x: g.x, y: g.y - 2.5 * g.s + 2.5 * g.s * sinking, s: g.s, color: k.stone, opacity: 1 - sinking) }
        }
        // the near bank where the throw starts, with grass
        var bank = Path(); bank.move(to: CGPoint(x: 0, y: H - 15))
        bank.addQuadCurve(to: CGPoint(x: 34, y: H), control: CGPoint(x: 26, y: H - 13)); bank.addLine(to: CGPoint(x: 0, y: H)); bank.closeSubpath()
        c.fill(bank, with: .color(k.bank))
        for (x, y) in [(4.0, H - 14.0), (9, H - 12), (15, H - 10), (21, H - 7)] {
            c.stroke(Path { q in q.move(to: CGPoint(x: x, y: y)); q.addLine(to: CGPoint(x: x - 1.5, y: y - 4)) }, with: .color(k.green.opacity(0.85)), lineWidth: 0.9)
            c.stroke(Path { q in q.move(to: CGPoint(x: x + 1, y: y)); q.addLine(to: CGPoint(x: x + 2.5, y: y - 3.5)) }, with: .color(k.green.opacity(0.85)), lineWidth: 0.9)
        }
        // reeds on the right, swaying, always below the far shore
        for (i, dx) in [22.0, 17, 13, 8, 4].enumerated() {
            let x = W - dx, sway = 1.2 * sin(phase + Double(i)), top = max(shore + 5, H - 15 - Double(i % 3) * 2.5)
            c.stroke(Path { p in p.move(to: CGPoint(x: x, y: H)); p.addQuadCurve(to: CGPoint(x: x + sway, y: top), control: CGPoint(x: x, y: (H + top) / 2)) }, with: .color(k.green.opacity(0.85)), lineWidth: 1)
            c.fill(Path(ellipseIn: CGRect(x: x + sway - 1, y: top - 3, width: 2, height: 4)), with: .color(k.green.opacity(0.85)))
        }
    }

    static func stone(_ c: inout GraphicsContext, x: Double, y: Double, s: Double, color: Color, opacity: Double) {
        var st = c; st.translateBy(x: x, y: y); st.rotate(by: .degrees(-10)); st.scaleBy(x: s, y: s)
        st.fill(Path(ellipseIn: CGRect(x: -3.6, y: -2.0, width: 7.2, height: 4.0)), with: .color(color.opacity(opacity)))
    }
}
