import SwiftUI
import AppKit

/// The hand-drawn kit the Cleaner's scenes are drawn with (docs/ANIMATION.md, Style): nothing is a clean shape. A pencil
/// line wavers along its length, swells and thins, overshoots a little at its ends, and now and then lifts off the paper;
/// a wash is laid loose of its line, one hue bleeding into another, pooled darker at its edge, with grains where the
/// pigment settled; and the paper has a faint tooth. Every wavering comes from a seed, so the same drawing comes out the
/// same on every Mac and in every frame: lines never boil (it reads as flicker); only what moves, moves.
struct HandDrawn {
    let c: GraphicsContext
    let k: Palette
    var seed = 1

    /// The colors: each thing's own, and its pencil a deeper tone of it (lighter in dark mode, where the card is dark).
    struct Palette {
        let dark: Bool
        var card: Color { dark ? Color(red: 0.17, green: 0.17, blue: 0.18) : Color(red: 0.965, green: 0.965, blue: 0.97) }
        var blue: Color { dark ? Color(red: 0.29, green: 0.62, blue: 1.0) : Color(red: 0.09, green: 0.41, blue: 0.82) }
        var glass: Color { dark ? Color(red: 0.35, green: 0.55, blue: 0.80) : Color(red: 0.62, green: 0.80, blue: 0.95) }
        var wood: Color { dark ? Color(red: 0.62, green: 0.46, blue: 0.30) : Color(red: 0.55, green: 0.36, blue: 0.20) }
        var green: Color { dark ? Color(red: 0.42, green: 0.64, blue: 0.48) : Color(red: 0.30, green: 0.56, blue: 0.34) }
        var sky: Color { dark ? Color(red: 0.30, green: 0.40, blue: 0.60) : Color(red: 0.55, green: 0.78, blue: 0.92) }
        var far: Color { dark ? Color(red: 0.42, green: 0.50, blue: 0.66) : Color(red: 0.52, green: 0.66, blue: 0.84) }
        var warm: Color { dark ? Color(red: 0.95, green: 0.78, blue: 0.45) : Color(red: 0.96, green: 0.62, blue: 0.20) }
        var rose: Color { dark ? Color(red: 0.90, green: 0.55, blue: 0.62) : Color(red: 0.90, green: 0.45, blue: 0.52) }
        var steel: Color { dark ? Color(red: 0.62, green: 0.66, blue: 0.72) : Color(red: 0.55, green: 0.60, blue: 0.66) }
        var brass: Color { dark ? Color(red: 0.88, green: 0.72, blue: 0.40) : Color(red: 0.78, green: 0.58, blue: 0.22) }
        /// A thing's pencil: a deeper tone of its own color.
        func deeperTone(_ c: Color) -> Color {
            let n = NSColor(c).usingColorSpace(.sRGB) ?? .gray
            let f = dark ? 1.25 : 0.62
            return Color(red: min(1, n.redComponent * f), green: min(1, n.greenComponent * f), blue: min(1, n.blueComponent * f))
        }
    }

    /// A small seeded noise, 0 to 1, the same for the same seed on every Mac.
    static func noise(_ i: Int, _ seed: Int) -> Double {
        var x = UInt64(bitPattern: Int64(i &* 73856093 ^ seed &* 19349663))
        x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; x = x &* 0xc4ceb9fe1a85ec53; x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }

    /// The path's outline as evenly spaced points, every `step` points along it, one run for each piece of it.
    static func samples(_ path: Path, _ step: Double = 2.5) -> [[CGPoint]] {
        var runs: [[CGPoint]] = [], cur: [CGPoint] = []
        path.cgPath.flattened(threshold: 0.3).applyWithBlock { e in
            let el = e.pointee
            switch el.type {
            case .moveToPoint: if cur.count > 1 { runs.append(cur) }; cur = [el.points[0]]
            case .addLineToPoint: cur.append(el.points[0])
            case .closeSubpath: if let f = cur.first { cur.append(f) }
            default: break
            }
        }
        if cur.count > 1 { runs.append(cur) }
        return runs.map { run in
            var out = [run[0]], carry = 0.0
            for i in 1..<run.count {
                let a = run[i - 1], b = run[i], d = hypot(b.x - a.x, b.y - a.y)
                guard d > 0 else { continue }
                var t = step - carry
                while t <= d { out.append(CGPoint(x: a.x + (b.x - a.x) * t / d, y: a.y + (b.y - a.y) * t / d)); t += step }
                carry = d - (t - step)
            }
            if let l = run.last { out.append(l) }
            return out
        }
    }

    /// Points moved off their place by a wavering that changes slowly along the line, so it bends and never jitters.
    func waver(_ pts: [CGPoint], amp: Double, s: Int) -> [CGPoint] {
        pts.enumerated().map { i, p in
            let u = Double(i) / 6, i0 = Int(u), f = u - Double(i0), sm = f * f * (3 - 2 * f)
            let nx = Self.noise(i0, s) * (1 - sm) + Self.noise(i0 + 1, s) * sm - 0.5
            let ny = Self.noise(i0 + 500, s) * (1 - sm) + Self.noise(i0 + 501, s) * sm - 0.5
            return CGPoint(x: p.x + nx * amp * 2, y: p.y + ny * amp * 2)
        }
    }
    /// A smooth line through points, by their midpoints.
    func smooth(_ pts: [CGPoint]) -> Path {
        var p = Path(); guard pts.count > 1 else { return p }
        p.move(to: pts[0])
        for i in 1..<pts.count { p.addQuadCurve(to: CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2), control: pts[i - 1]) }
        p.addLine(to: pts[pts.count - 1]); return p
    }
    func curve(_ pts: [(Double, Double)]) -> Path { smooth(pts.map { CGPoint(x: $0.0, y: $0.1) }) }

    /// A pencil line along `path` in the deeper tone of `col`: wavering, swelling and thinning, overshooting a little at
    /// its ends, lifting off now and then (`gaps` of the length), and gone over once more, lightly, off to one side.
    func ink(_ path: Path, _ col: Color, _ w: Double = 1.3, _ a: Double = 0.92, amp: Double = 0.45, gaps: Double = 0.05, id: Int = 0) {
        let pencil = k.deeperTone(col)
        for (r, run) in Self.samples(path).enumerated() where run.count > 2 {
            let s = seed &* 31 &+ id &* 7 &+ r &* 13
            var pts = waver(waver(run, amp: amp, s: s), amp: 0.32, s: s &+ 1009)
            // overshoot: carry each end on a little past where it should stop
            let o = 1.6, a0 = pts[0], a1 = pts[1], z0 = pts[pts.count - 1], z1 = pts[pts.count - 2]
            pts.insert(CGPoint(x: a0.x + (a0.x - a1.x) * o * Self.noise(1, s), y: a0.y + (a0.y - a1.y) * o * Self.noise(1, s)), at: 0)
            pts.append(CGPoint(x: z0.x + (z0.x - z1.x) * o * Self.noise(2, s), y: z0.y + (z0.y - z1.y) * o * Self.noise(2, s)))
            // in short strokes, so the weight can change along it and the pencil can lift
            var i = 0
            while i < pts.count - 1 {
                let len = 5 + Int(Self.noise(i + 40, s) * 8), seg = Array(pts[i...min(pts.count - 1, i + len)])
                if Self.noise(i + 90, s) >= gaps {
                    let ww = w * (0.65 + 0.6 * Self.noise(i + 70, s)), aa = a * (0.7 + 0.3 * Self.noise(i + 80, s))
                    c.stroke(smooth(seg), with: .color(pencil.opacity(aa)), style: StrokeStyle(lineWidth: ww, lineCap: .round, lineJoin: .round))
                }
                i += len
            }
            var o2 = c; o2.translateBy(x: 0.6, y: -0.4)
            o2.stroke(smooth(waver(run, amp: amp * 1.4, s: s &+ 77)), with: .color(pencil.opacity(a * 0.22)), style: StrokeStyle(lineWidth: w * 0.6, lineCap: .round))
        }
    }

    /// A loose outline of a closed shape, its points wavered as a brush would lay it, for washes.
    func loose(_ path: Path, amp: Double, s: Int) -> Path {
        var out = Path()
        for run in Self.samples(path, 3) where run.count > 2 { out.addPath(smooth(waver(run, amp: amp, s: s))); out.closeSubpath() }
        return out
    }
    /// A watercolor wash over `path`: laid a little loose of the line and off to one side, `col` bleeding into `into`
    /// across it, the pigment pooled at its edge, grains where it settled, and soft where it dried.
    func wash(_ path: Path, _ col: Color, _ a: Double, into: Color? = nil, id: Int = 0, spread: Double = 1.6) {
        let s = seed &* 17 &+ id &* 101
        let shape = loose(path, amp: spread, s: s).offsetBy(dx: (Self.noise(3, s) - 0.3) * 2, dy: (Self.noise(4, s) - 0.3) * 1.6)
        let r = shape.boundingRect
        guard r.width > 0, r.height > 0 else { return }
        var l = c; l.addFilter(.blur(radius: 0.9))
        let a0 = CGPoint(x: r.minX + r.width * Self.noise(5, s) * 0.5, y: r.minY), a1 = CGPoint(x: r.maxX - r.width * Self.noise(6, s) * 0.4, y: r.maxY)
        l.fill(shape, with: .linearGradient(Gradient(colors: [col.opacity(a), (into ?? col).opacity(a * 0.55)]), startPoint: a0, endPoint: a1))
        // a second, smaller layer where the brush went over it again
        let inner = loose(path, amp: spread * 1.5, s: s &+ 5).applying(CGAffineTransform(translationX: r.midX, y: r.midY).scaledBy(x: 0.82, y: 0.78).translatedBy(x: -r.midX, y: -r.midY))
        l.fill(inner, with: .color((into ?? col).opacity(a * 0.22)))
        // the edge where it dried darker
        var e = c; e.addFilter(.blur(radius: 0.6))
        e.stroke(shape, with: .color(k.deeperTone(col).opacity(a * 0.35)), style: StrokeStyle(lineWidth: 0.9))
        // a few specks of pigment settled in the paper
        var g = c; g.clip(to: shape)
        for i in 0..<Int(r.width * r.height / 60) {
            let x = r.minX + r.width * Self.noise(i * 2, s &+ 9), y = r.minY + r.height * Self.noise(i * 2 + 1, s &+ 9), d = 0.5 + Self.noise(i, s &+ 3) * 0.7
            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(k.deeperTone(col).opacity(a * 0.35)))
        }
    }
    /// A soft glow of light or shade, with no edge at all.
    func glow(_ p: Path, _ col: Color, _ a: Double, _ blur: Double) { var l = c; l.addFilter(.blur(radius: blur)); l.fill(p, with: .color(col.opacity(a))) }
    /// The paper's tooth: faint specks, the same in every frame.
    func paper(_ W: Double, _ H: Double) {
        let speck = k.dark ? Color.white : Color(red: 0.45, green: 0.35, blue: 0.25)
        for i in 0..<Int(W * H / 25) {
            let x = W * Self.noise(i * 2, 4242), y = H * Self.noise(i * 2 + 1, 4242)
            c.fill(Path(CGRect(x: x, y: y, width: 0.6, height: 0.6)), with: .color(speck.opacity((k.dark ? 0.5 : 1) * (0.05 + 0.05 * Self.noise(i, 99)))))
        }
    }
    /// A shape filled with the card's color first, so nothing behind it shows through its washes.
    func solid(_ p: Path) { c.fill(p, with: .color(k.card)) }
}
