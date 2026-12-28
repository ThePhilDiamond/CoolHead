import SwiftUI
import QuartzCore
import CoolHeadCore

/// The drive in the Cleaner page's waiting box while it looks (DriveRule; docs/ANIMATION.md), in the hand-drawn kit: a
/// hard drive open on a lined notepad on a wooden desk, seen at a slight angle with its sides shaded in pencil; its platter
/// turning under the reading arm, a brass magnifying glass drifting over it with the tracks larger in the lens; a label of
/// masking tape with the startup volume's name and the size it was sold as, and a small display with its free space in
/// green; a mug steaming on a coaster at the back and a pencil on the pad, every shadow cast by one light from the upper left. Moved by Core Animation (DriveLayers), so the app does no
/// work per frame; it runs only while the panel is open, and stands still, drawn once, with Reduce motion on and in a
/// screenshot.
@_spi(CoolHeadEditions) public struct DriveScene: View {
    /// What the label says, read once as the scene first shows, each time the Cleaner looks, so the display has the free
    /// space of now. Held in a box so the read runs at the first drawing, not each time the page makes this view again.
    @State private var read = LabelRead()
    @Environment(\.colorScheme) private var scheme
    @_spi(CoolHeadEditions) public init() {}

    @_spi(CoolHeadEditions) public var body: some View {
        let k = HandDrawn.Palette(dark: scheme == .dark), volume = read.label
        MovingScene(still: DriveRule.still, scene: DriveLayers(volume: volume)) { t in DriveScene.picture(at: t, k: k, volume: volume) }
            .aspectRatio(DriveRule.size.width / DriveRule.size.height, contentMode: .fit)
            .accessibilityHidden(true)
    }

    /// The startup volume's label, read the first time it's asked for (about 6 ms here, most of it macOS working out the
    /// free space it could clear), and kept.
    final class LabelRead {
        lazy var label: DriveLabel = DriveScene.readLabel()
    }

    /// The startup volume's name, size, and free space; the made-up sample in a screenshot, so none shows this Mac's own.
    /// What macOS doesn't say is left off the label (DriveRule.label), and a read that fails leaves it blank, said on
    /// standard error, never the sample in its place.
    static func readLabel() -> DriveLabel {
        if SceneTime.screenshot { return .sample }
        do {
            let v = try URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey, .volumeTotalCapacityKey,
                                                                            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
            let free = v.volumeAvailableCapacityForImportantUsage ?? v.volumeAvailableCapacity.map(Int64.init)
            return DriveRule.label(name: v.volumeName, totalBytes: v.volumeTotalCapacity.map(Int64.init), freeBytes: free)
        } catch {
            FileHandle.standardError.write(Data("Cool Head: the drive's label could not read the startup volume (\(error.localizedDescription)).\n".utf8))
            return .unread
        }
    }

    /// The whole scene still at `t` seconds, scaled from the drawing's own size to the view's width, with its soft edges:
    /// no hard edges, it fades out on every side into the page (DriveLayers the same).
    static func picture(at t: Double, k: HandDrawn.Palette, volume: DriveLabel) -> some View {
        Canvas { c, size in
            let s = size.width / DriveRule.size.width
            c.scaleBy(x: s, y: s)
            draw(&c, at: t, k: k, volume: volume)
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade.top), .init(color: .black, location: 1 - fade.bottom), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade.sides), .init(color: .black, location: 1 - fade.sides), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
    }

    /// How much of the height the scene fades over at its top and bottom, and of the width at each side.
    static let fade = (top: 0.18, sides: 0.12, bottom: 0.2)

    /// What stands still or moves only as a whole, each drawn once: behind the steam (paper, wall, desk, notepad, mug);
    /// the drive with its platter (all but the coloured file runs); the arm, as at 0 seconds; its pivot; the lens's
    /// shadow and the lens itself, each about its own middle; the platter as the lens shows it, larger; and the pencil, in
    /// front of everything.
    enum Piece { case back, drive, arm, pivot, shadow, lens, zoomed, pencil }

    /// The whole scene at `t` seconds: what a screenshot or Reduce motion shows; DriveLayers moves the same pieces, by
    /// the same rule, as layers.
    static func draw(_ c: inout GraphicsContext, at t: Double, k: HandDrawn.Palette, volume: DriveLabel) {
        draw(&c, piece: .back, k: k, volume: volume)
        for j in 0..<DriveRule.strands { steam(c, j, at: t, k: k) }
        draw(&c, piece: .drive, k: k, volume: volume)
        drawFileRuns(c, spin: DriveRule.spin(t), k: k, zoom: false)
        let pivot = facePoint(DriveRule.armPivot.x, DriveRule.armPivot.y)
        let sway = DriveRule.armTurn(t)
        var arm = c; arm.translateBy(x: pivot.x, y: pivot.y); arm.rotate(by: .radians(sway.angle)); arm.scaleBy(x: sway.stretch, y: sway.stretch); arm.translateBy(x: -pivot.x, y: -pivot.y)
        draw(&arm, piece: .arm, k: k, volume: volume)
        draw(&c, piece: .pivot, k: k, volume: volume)
        let g = DriveRule.lensGround(t), ground = facePoint(g.x, g.y), l = DriveRule.lens(t), r = DriveRule.lensRadius
        let cast = DriveRule.lensShadow(t)
        var shadow = c; shadow.translateBy(x: cast.x, y: cast.y)
        draw(&shadow, piece: .shadow, k: k, volume: volume)
        var inside = c; inside.clip(to: Path(ellipseIn: CGRect(x: l.x - r, y: l.y - r, width: 2 * r, height: 2 * r)))
        inside.translateBy(x: l.x, y: l.y); inside.scaleBy(x: DriveRule.zoom, y: DriveRule.zoom); inside.translateBy(x: -ground.x, y: -ground.y)
        draw(&inside, piece: .zoomed, k: k, volume: volume)
        drawFileRuns(inside, spin: DriveRule.spin(t), k: k, zoom: true)
        var lens = c; lens.translateBy(x: l.x, y: l.y)
        draw(&lens, piece: .lens, k: k, volume: volume)
        draw(&c, piece: .pencil, k: k, volume: volume)
    }

    /// A point on the drive's face as drawn.
    static func facePoint(_ x: Double, _ y: Double) -> CGPoint { let p = DriveRule.drivePoint(x, y); return CGPoint(x: p.x, y: p.y) }
    /// A point on the desk's plane (the desk, the pad, the pencil) as drawn.
    static func deskPoint(_ x: Double, _ y: Double) -> CGPoint { let p = DriveRule.deskPoint(x, y); return CGPoint(x: p.x, y: p.y) }
    /// A path on the drive's face (or, with `desk`, on the desk's plane) as drawn, through points a point and a half apart.
    static func projected(_ p: Path, desk: Bool = false) -> Path {
        var out = Path()
        let at: (Double, Double) -> CGPoint = desk ? deskPoint : facePoint
        for run in HandDrawn.samples(p, 1.5) where run.count > 1 {
            out.move(to: at(run[0].x, run[0].y)); for q in run.dropFirst() { out.addLine(to: at(q.x, q.y)) }
            if let a = run.first, let b = run.last, hypot(a.x - b.x, a.y - b.y) < 0.5 { out.closeSubpath() }
        }
        return out
    }
    /// The drive's top face as drawn.
    static let body = CGRect(x: -96, y: -66, width: 192, height: 132)
    static var top: Path { projected(Path(roundedRect: body, cornerRadius: 12)) }

    /// The coloured runs of files on the platter, turned `spin` from where they start: drawn flat on the drive's face and
    /// laid into perspective, as the layers lay a flat picture of them into it (`drawFlatRuns`).
    static func drawFileRuns(_ c: GraphicsContext, spin: Double, k: HandDrawn.Palette, zoom: Bool) {
        let pl = DriveRule.platter
        for run in runArcs(k: k, zoom: zoom) {
            var arc = Path()
            arc.addArc(center: CGPoint(x: pl.x, y: pl.y), radius: run.radius, startAngle: .radians(run.from + spin), endAngle: .radians(run.from + run.length + spin), clockwise: false)
            c.fill(projected(arc.strokedPath(StrokeStyle(lineWidth: run.width, lineCap: .round))), with: .color(run.color))
        }
    }
    /// The same runs flat, about the platter's middle, at 0 seconds, for the layers to turn and lay into perspective.
    static func drawFlatRuns(_ c: GraphicsContext, k: HandDrawn.Palette, zoom: Bool, middle: CGPoint) {
        for run in runArcs(k: k, zoom: zoom) {
            var arc = Path()
            arc.addArc(center: middle, radius: run.radius, startAngle: .radians(run.from), endAngle: .radians(run.from + run.length), clockwise: false)
            c.stroke(arc, with: .color(run.color), style: StrokeStyle(lineWidth: run.width, lineCap: .round))
        }
    }
    /// Three runs on each of nine tracks, each its own length and colour; wider than a pencil line, since the drive's
    /// tilt narrows them (a line on the face shows about 0.85 of its width).
    static func runArcs(k: HandDrawn.Palette, zoom: Bool) -> [(radius: Double, from: Double, length: Double, width: Double, color: Color)] {
        var out: [(radius: Double, from: Double, length: Double, width: Double, color: Color)] = []
        for i in 0..<9 { for j in 0..<3 {
            let r = 16 + Double(i) * 5
            out.append((r + 2.5, HandDrawn.noise(i * 3 + j, 31) * 2 * .pi, 0.25 + 0.4 * HandDrawn.noise(i * 3 + j, 32), (zoom ? 1.6 : 1.4) / 0.85,
                        [k.rose, k.warm, k.green, k.blue][(i + j) % 4].opacity(zoom ? 0.85 : 0.55)))
        } }
        return out
    }
    /// How far out the runs reach from the platter's middle, with their width.
    static let runsReach = 16 + 8 * 5 + 2.5 + 3.0

    /// Strand `j` of the steam at `t` seconds (DriveRule.steam): full at its foot, fading out toward its tip, softened.
    static func steam(_ c: GraphicsContext, _ j: Int, at t: Double, k: HandDrawn.Palette) {
        let s = DriveRule.steam(j, at: t)
        guard s.shows > 0 else { return }
        let paint = steamPaint(k), x0 = s.points[0].x
        let fade = GraphicsContext.Shading.linearGradient(steamGradient(paint.color, strength: paint.strength * s.shows),
                                                          startPoint: CGPoint(x: x0, y: DriveRule.steamFoot), endPoint: CGPoint(x: x0, y: DriveRule.steamFadeTop))
        var sc = c; sc.addFilter(.blur(radius: steamBlur))
        sc.stroke(steamPath(s.points), with: fade, style: StrokeStyle(lineWidth: paint.width, lineCap: .round))
    }
    /// The steam's colour, strength, and width: a light grey in light mode, full, so it shows over the desk and the pale
    /// wall; white and fainter in dark mode.
    static func steamPaint(_ k: HandDrawn.Palette) -> (color: Color, strength: Double, width: Double) {
        k.dark ? (.white, 0.6, 2.2) : (Color(red: 0.60, green: 0.62, blue: 0.66), 1.0, 2.6)
    }
    static func steamGradient(_ col: Color, strength a: Double) -> Gradient {
        Gradient(stops: [.init(color: col.opacity(a), location: 0), .init(color: col.opacity(a), location: 0.6), .init(color: col.opacity(0), location: 1)])
    }
    static let steamBlur = 1.0
    static func steamPath(_ pts: [(x: Double, y: Double)]) -> Path {
        var p = Path(); guard pts.count > 1 else { return p }
        p.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
        for i in 1..<pts.count { p.addQuadCurve(to: CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2), control: CGPoint(x: pts[i - 1].x, y: pts[i - 1].y)) }
        p.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: pts[pts.count - 1].y)); return p
    }

    /// One piece, in the drawing's own points.
    static func draw(_ c: inout GraphicsContext, piece: Piece, k: HandDrawn.Palette, volume: DriveLabel) {
        let W = DriveRule.size.width, H = DriveRule.size.height, depth = DriveRule.depth
        let h = HandDrawn(c: c, k: k, seed: 13)
        switch piece {
        case .back:
            h.paper(W, H)
            // the desk: a wood top in the same perspective, its back edge against a pale wall, grain running along it
            let deskBack = DriveRule.deskBack, desk = projected(Path(CGRect(x: -420, y: deskBack, width: 840, height: 420)), desk: true)
            h.glow(Path(CGRect(x: 0, y: 0, width: W, height: H)), k.dark ? Color(red: 0.36, green: 0.38, blue: 0.44) : Color(red: 0.80, green: 0.82, blue: 0.86), 0.28, 8)
            h.solid(desk)
            h.wash(desk, k.wood, k.dark ? 0.42 : 0.34, into: k.warm, id: 30, spread: 0.6)
            var dc = c; dc.clip(to: desk)
            for i in 0..<16 {
                let y0 = deskBack + 6 + Double(i) * 13 + 4 * HandDrawn.noise(i, 33)
                let grain = h.curve(stride(from: -420.0, through: 420, by: 40).map { x in (x, y0 + 2.2 * sin(x / 37 + Double(i)) + 1.4 * sin(x / 13 + Double(i) * 2)) })
                HandDrawn(c: dc, k: k, seed: 300 + i).ink(projected(grain, desk: true), k.wood, 0.55, 0.28, amp: 0.1, gaps: 0.35, id: i)
            }
            // a knot in the grain, off to the right
            HandDrawn(c: dc, k: k, seed: 320).ink(projected(Path(ellipseIn: CGRect(x: 128, y: 6, width: 22, height: 7)), desk: true), k.wood, 0.6, 0.3, amp: 0.1, gaps: 0.2, id: 1)
            var edge = Path(); edge.move(to: deskPoint(-420, deskBack)); edge.addLine(to: deskPoint(420, deskBack))
            h.ink(edge, k.wood, 1.2, 0.8, amp: 0.15, gaps: 0.02, id: 31)
            notepad(h, k: k)
            coaster(h, k: k)
            mug(h, k: k)
        case .drive:
            drawDriveCase(h, k: k, depth: depth, W: W, H: H)
            label(c, k: k, volume: volume)
            platter(c, h, k: k, zoom: false)
        case .arm:
            let pivot = DriveRule.armPivot, tip = DriveRule.armTip(0)
            var arm = Path(); arm.move(to: facePoint(pivot.x, pivot.y)); arm.addLine(to: facePoint(tip.x, tip.y))
            c.stroke(arm, with: .color(k.steel.opacity(0.75)), style: StrokeStyle(lineWidth: 5, lineCap: .round)); h.ink(arm, k.steel, 1.0, 0.85, id: 220)
        case .pivot:
            let pivot = DriveRule.armPivot, pv = projected(Path(ellipseIn: CGRect(x: pivot.x - 9, y: pivot.y - 9, width: 18, height: 18)))
            h.wash(pv, k.brass, 0.7, id: 4, spread: 0.3); h.ink(pv, k.brass, 1.1, id: 221)
        case .shadow:
            let lr = DriveRule.lensRadius
            // the lens's shadow, cast from high above: its rim's ring dark, the glass's lighter, and a bright spot where the
            // glass gathers the light
            var sc = c; sc.addFilter(.blur(radius: 1.2))
            let ring = Path(ellipseIn: CGRect(x: -lr * 0.95, y: -lr * 0.55, width: 1.9 * lr, height: 1.1 * lr))
            sc.fill(ring, with: .color(shadowTone(k).opacity(k.dark ? 0.16 : 0.1)))
            sc.stroke(ring, with: .color(shadowTone(k).opacity(k.dark ? 0.42 : 0.28)), lineWidth: 3.5)
            var spot = c; spot.addFilter(.blur(radius: 1.5)); spot.fill(Path(ellipseIn: CGRect(x: -3, y: -2, width: 6, height: 4)), with: .color(.white.opacity(k.dark ? 0.35 : 0.6)))
        case .zoomed:
            c.fill(Path(CGRect(x: -W, y: -H, width: 3 * W, height: 3 * H)), with: .color(k.card))
            platter(c, h, k: k, zoom: true)
        case .lens:
            // the glass, its glare, the handle, and the brass rim, about the lens's middle
            let lr = DriveRule.lensRadius, lp = Path(ellipseIn: CGRect(x: -lr, y: -lr, width: 2 * lr, height: 2 * lr))
            var gl = c; gl.clip(to: lp); gl.addFilter(.blur(radius: 3))
            gl.fill(Path(ellipseIn: CGRect(x: -lr * 0.7, y: -lr * 0.8, width: lr * 0.7, height: lr * 0.45)), with: .color(.white.opacity(0.55)))
            let ha = 0.75, hs = CGPoint(x: lr * cos(ha), y: lr * sin(ha)), he = CGPoint(x: (lr + 34) * cos(ha), y: (lr + 34) * sin(ha))
            var hp = Path(); hp.move(to: hs); hp.addLine(to: he)
            c.stroke(hp, with: .color(k.wood.opacity(0.85)), style: StrokeStyle(lineWidth: 7, lineCap: .round)); h.ink(hp, k.wood, 1.0, id: 230)
            var rim = c; rim.addFilter(.blur(radius: 0.4)); rim.stroke(lp, with: .color(k.brass.opacity(0.85)), lineWidth: 4.5)
            h.ink(Path(ellipseIn: CGRect(x: -lr - 2.2, y: -lr - 2.2, width: 2 * lr + 4.4, height: 2 * lr + 4.4)), k.brass, 1.1, id: 231)
            h.ink(lp, k.brass, 0.8, 0.7, gaps: 0.2, id: 232)
        case .pencil:
            pencil(c, h, k: k)
        }
    }

    /// A shadow cast by the one light (DriveRule.light): `foot`, where a thing meets what it stands on, swept along the
    /// light for its `height`, so it starts at the foot and falls to the right and toward the front, none on the side the
    /// light comes from; a flat, dark tone with crisp edges, as a cast shadow has, and a little darker near the foot.
    static func drawShadow(_ c: GraphicsContext, _ foot: Path, height: Double, k: HandDrawn.Palette) {
        let s = DriveRule.shadow(height: height)
        func sweep(_ to: Double) -> Path { var p = Path(); for i in 0...12 { let f = to * Double(i) / 12; p.addPath(foot.offsetBy(dx: s.x * f, dy: s.y * f)) }; return p }
        shade(c, sweep(1), k: k)
        // where it meets the surface, the same thin, darker edge for everything, however tall
        var sc = c; sc.addFilter(.blur(radius: 0.7))
        sc.fill(sweep(min(1, contact / max(hypot(s.x, s.y), 1e-9))), with: .color(shadowTone(k).opacity(k.dark ? 0.2 : 0.14)))
    }
    /// A shadow's own region, as the light casts it: a flat, dark tone with crisp edges.
    static func shade(_ c: GraphicsContext, _ region: Path, k: HandDrawn.Palette) {
        var sc = c; sc.addFilter(.blur(radius: 0.7))
        sc.fill(region, with: .color(shadowTone(k).opacity(k.dark ? 0.5 : 0.36)))
    }
    /// How far, in points, the darker edge where a thing meets its surface reaches into its shadow.
    static let contact = 2.5
    /// The outline round `pts` (their convex hull), for a shadow cast by a rounded thing.
    static func outlineAround(_ pts: [CGPoint]) -> Path {
        let ps = pts.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for p in ps { while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }; lower.append(p) }
        for p in ps.reversed() { while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }; upper.append(p) }
        var path = Path(); path.addLines(Array(lower.dropLast() + upper.dropLast())); path.closeSubpath(); return path
    }
    /// The shadows' tone: a warm dark in light mode, as shade on paper and wood is; black in dark mode.
    static func shadowTone(_ k: HandDrawn.Palette) -> Color { k.dark ? .black : Color(red: 0.24, green: 0.17, blue: 0.10) }

    /// The notepad the drive sits on, US letter (DriveRule.pad): lined sheets glued at the far end, blue lines and a red
    /// margin, a few sheets' edge showing under it, running on past the front of the picture.
    static func notepad(_ h: HandDrawn, k: HandDrawn.Palette) {
        let c = h.c, pad = CGRect(x: DriveRule.pad.x, y: DriveRule.pad.y, width: DriveRule.pad.width, height: DriveRule.pad.depth), sheet = projected(Path(roundedRect: pad, cornerRadius: 3), desk: true)
        // its shadow: a thin edge, the sheets being 3 points thick
        drawShadow(c, sheet.offsetBy(dx: 0, dy: 3), height: 3, k: k)
        for d in stride(from: 3.0, to: 0, by: -1) { c.fill(sheet.offsetBy(dx: 0, dy: d), with: .color(k.dark ? Color(white: 0.50) : Color(white: 0.86))) }
        c.fill(sheet, with: .color(k.dark ? Color(red: 0.62, green: 0.62, blue: 0.58) : Color(red: 0.995, green: 0.99, blue: 0.95)))
        var pc = c; pc.clip(to: sheet)
        for y in stride(from: pad.minY + 22, to: pad.maxY, by: 9.5) {
            var l = Path(); l.move(to: deskPoint(pad.minX, y)); l.addLine(to: deskPoint(pad.maxX, y))
            pc.stroke(l, with: .color(k.blue.opacity(k.dark ? 0.45 : 0.32)), lineWidth: 0.6)
        }
        for x in [pad.minX + 26, pad.minX + 28.5] { var l = Path(); l.move(to: deskPoint(x, pad.minY + 12)); l.addLine(to: deskPoint(x, pad.maxY)); pc.stroke(l, with: .color(k.rose.opacity(k.dark ? 0.6 : 0.5)), lineWidth: 0.6) }
        c.fill(projected(Path(CGRect(x: pad.minX, y: pad.minY, width: pad.width, height: 7)), desk: true), with: .color(k.dark ? Color(red: 0.50, green: 0.24, blue: 0.20) : Color(red: 0.66, green: 0.24, blue: 0.20)))
        h.ink(sheet, k.dark ? Color(white: 0.7) : Color(white: 0.55), 0.8, 0.6, amp: 0.08, gaps: 0.05, id: 36)
    }

    /// The cork coaster the mug stands on, on the desk beside the pad: its edge, its top with a pressed ring, and the thin
    /// shadow it casts.
    static func coaster(_ h: HandDrawn, k: HandDrawn.Palette) {
        let c = h.c, co = DriveRule.coaster, cork = k.dark ? Color(red: 0.62, green: 0.48, blue: 0.34) : Color(red: 0.82, green: 0.66, blue: 0.46)
        let disc = Path(ellipseIn: CGRect(x: co.x - co.rx, y: co.y - co.ry, width: 2 * co.rx, height: 2 * co.ry))
        drawShadow(c, disc.offsetBy(dx: 0, dy: co.thick), height: co.thick, k: k)
        for d in stride(from: co.thick, to: 0, by: -1) { c.fill(disc.offsetBy(dx: 0, dy: d), with: .color(k.deeperTone(cork))) }
        h.solid(disc); h.wash(disc, cork, 0.85, into: k.warm, id: 37, spread: 0.3)
        h.ink(disc, cork, 0.9, 0.8, amp: 0.08, gaps: 0.03, id: 37)
        h.ink(Path(ellipseIn: CGRect(x: co.x - co.rx * 0.8, y: co.y - co.ry * 0.8, width: 1.6 * co.rx, height: 1.6 * co.ry)), cork, 0.6, 0.45, amp: 0.08, gaps: 0.25, id: 38)
    }

    /// A mug of something warm at the back left on its coaster, about the size a real one would be beside a drive (its
    /// steam is `steam`, drawn over it).
    static func mug(_ h: HandDrawn, k: HandDrawn.Palette) {
        let c = h.c, m = DriveRule.mug, mx = m.x, base = m.base, rx = m.rx, ry = m.ry, mh = m.height, top = base - mh
        // its shadow: its foot swept along the light for its height, so it falls from where it stands, the longest in the
        // scene
        let foot = CGRect(x: mx - rx + 1.5, y: base - 13, width: 2 * rx - 3, height: 22)
        drawShadow(c, Path(ellipseIn: foot), height: mh, k: k)
        var handle = Path(); handle.move(to: CGPoint(x: mx + rx - 1, y: top + 14)); handle.addCurve(to: CGPoint(x: mx + rx - 1, y: top + 40), control1: CGPoint(x: mx + rx + 20, y: top + 10), control2: CGPoint(x: mx + rx + 20, y: top + 44))
        c.stroke(handle, with: .color(k.card), style: StrokeStyle(lineWidth: 8.5, lineCap: .round))
        c.stroke(handle, with: .color(k.blue.opacity(0.7)), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
        h.ink(handle.strokedPath(StrokeStyle(lineWidth: 6.5, lineCap: .round)), k.blue, 0.8, 0.8, amp: 0.05, gaps: 0, id: 32)
        var cup = Path(); cup.move(to: CGPoint(x: mx - rx, y: top)); cup.addLine(to: CGPoint(x: mx - rx + 1.5, y: base - 2))
        cup.addQuadCurve(to: CGPoint(x: mx + rx - 1.5, y: base - 2), control: CGPoint(x: mx, y: base + ry * 1.05)); cup.addLine(to: CGPoint(x: mx + rx, y: top))
        cup.addQuadCurve(to: CGPoint(x: mx - rx, y: top), control: CGPoint(x: mx, y: top + ry * 1.0)); cup.closeSubpath()
        h.solid(cup); h.wash(cup, k.blue, 0.62, into: k.sky, id: 33, spread: 0.3)
        var shade = c; shade.clip(to: cup); shade.addFilter(.blur(radius: 6)); shade.fill(Path(CGRect(x: mx + rx * 0.35, y: top, width: rx, height: mh + ry)), with: .color(k.deeperTone(k.blue).opacity(0.35)))
        h.ink(cup, k.blue, 1.1, 0.9, amp: 0.1, gaps: 0.02, id: 34)
        let rim = Path(ellipseIn: CGRect(x: mx - rx, y: top - ry, width: 2 * rx, height: 2 * ry))
        h.solid(rim); c.fill(rim, with: .color(k.blue.opacity(0.35)))
        let tea = Path(ellipseIn: CGRect(x: mx - rx + 3.4, y: top - ry + 3.4, width: 2 * rx - 6.8, height: 2 * ry - 5.4))
        c.fill(tea, with: .color(k.dark ? Color(red: 0.42, green: 0.27, blue: 0.16) : Color(red: 0.50, green: 0.32, blue: 0.18)))
        var gl = c; gl.clip(to: tea); gl.addFilter(.blur(radius: 2.5)); gl.fill(Path(ellipseIn: CGRect(x: mx - rx * 0.5, y: top - ry * 0.6, width: rx * 0.7, height: ry * 0.5)), with: .color(.white.opacity(0.3)))
        h.ink(rim, k.blue, 1.0, 0.9, amp: 0.05, gaps: 0, id: 35)
    }

    /// The case: its sides first, deep enough to read as a drive, hatched in pencil for their shade with the seam where
    /// its halves meet, then its top over them (a touch lighter in dark mode, so it reads as the lit face) and its screws.
    static func drawDriveCase(_ h: HandDrawn, k: HandDrawn.Palette, depth: Double, W: Double, H: Double) {
        let c = h.c, top = top
        // its shadow, from its foot (its top `depth` lower) swept along the light for its depth, so it starts at the foot
        // and reaches right and to the front, as the light casts it
        let foot = top.offsetBy(dx: 0, dy: depth)
        drawShadow(c, foot, height: depth, k: k)
        let sideCol = k.deeperTone(k.steel)
        var sides = Path(); for d in stride(from: depth, to: 0, by: -1) { sides.addPath(top.offsetBy(dx: 0, dy: d)) }
        for d in stride(from: depth, to: 0, by: -1) { c.fill(top.offsetBy(dx: 0, dy: d), with: .color(k.card)); c.fill(top.offsetBy(dx: 0, dy: d), with: .color(sideCol.opacity(0.42))) }
        do {
            var hc = c; hc.clip(to: sides); hc.clip(to: top, options: .inverse)
            let hh = HandDrawn(c: hc, k: k, seed: 400)
            var x = -40.0, i = 0
            while x < W + 40 { hh.ink(h.curve([(x, H), (x + 16, H - 170)]), k.steel, 0.55, 0.45, amp: 0.1, gaps: 0.1, id: i); x += 4.2; i += 1 }
            hh.ink(top.offsetBy(dx: 0, dy: depth * 0.55), k.steel, 0.7, 0.55, amp: 0.1, gaps: 0.2, id: 90)
            var dark = hc; dark.addFilter(.blur(radius: 2)); dark.fill(top.offsetBy(dx: 0, dy: depth), with: .color(sideCol.opacity(0.3)))
            // shaded by the one light, as the mug's body is: the light comes from the upper left, so the sides are lighter
            // toward the left and fall into shade toward the right
            let r = top.boundingRect
            hc.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .linearGradient(Gradient(colors: [.white.opacity(k.dark ? 0.08 : 0.25), shadowTone(k).opacity(k.dark ? 0.3 : 0.22)]),
                                                                                       startPoint: CGPoint(x: r.minX, y: r.midY), endPoint: CGPoint(x: r.maxX, y: r.midY)))
        }
        h.ink(top.offsetBy(dx: 0, dy: depth), k.steel, 1.2, 0.85, gaps: 0.05, id: 2)
        var lx = (CGFloat.infinity, CGPoint.zero), rx = (-CGFloat.infinity, CGPoint.zero)
        for run in HandDrawn.samples(top, 2) { for q in run { if q.x < lx.0 { lx = (q.x, q) }; if q.x > rx.0 { rx = (q.x, q) } } }
        for e in [lx.1, rx.1] { h.ink(h.curve([(Double(e.x), Double(e.y)), (Double(e.x), Double(e.y) + depth)]), k.steel, 1.1, 0.85, amp: 0.1, gaps: 0, id: Int(e.x)) }
        h.solid(top); h.wash(top, k.steel, 0.5, into: k.sky, id: 1, spread: 0.8)
        if k.dark { c.fill(top, with: .color(.white.opacity(0.11))) }
        h.ink(top, k.steel, 1.4, id: 1)
        for (x, y) in [(-87.0, -57.0), (87, -57), (-87, 57), (87, 57)] { h.ink(projected(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6))), k.steel, 0.9, 0.8, amp: 0.1, gaps: 0, id: Int(x + y)) }
    }

    /// The label: masking tape across the corner with the volume's name and the size it was sold as, in pen; below it a
    /// small black display with the free space in green segments; what the label doesn't know is left off the tape, and the display shows dashes without a reading.
    static func label(_ c: GraphicsContext, k: HandDrawn.Palette, volume: DriveLabel) {
        // set where it is stuck on the drive, at the size it reads at (not scaled down with the drive)
        let o = facePoint(70, -40), ex = facePoint(71, -40), ey = facePoint(70, -39), d = DriveRule.driveScale
        var g = c; g.concatenate(CGAffineTransform(a: (ex.x - o.x) / d, b: (ex.y - o.y) / d, c: (ey.x - o.x) / d, d: (ey.y - o.y) / d, tx: o.x, ty: o.y))
        var tg = g; tg.rotate(by: .degrees(-3))
        let tape = Path { p in
            let w = 22.0, hh = 9.5
            p.move(to: CGPoint(x: -w, y: -hh)); p.addLine(to: CGPoint(x: w, y: -hh))
            for (i, y) in stride(from: -hh, through: hh, by: 2.4).enumerated() { p.addLine(to: CGPoint(x: w + (i % 2 == 0 ? 0.0 : -0.9) + HandDrawn.noise(i, 61) * 0.6, y: y)) }
            p.addLine(to: CGPoint(x: w, y: hh)); p.addLine(to: CGPoint(x: -w, y: hh))
            for (i, y) in stride(from: hh, through: -hh, by: -2.4).enumerated() { p.addLine(to: CGPoint(x: -w + (i % 2 == 0 ? 0.0 : 0.9) - HandDrawn.noise(i, 62) * 0.6, y: y)) }
            p.closeSubpath()
        }
        let tapeCol = k.dark ? Color(red: 0.80, green: 0.76, blue: 0.62) : Color(red: 0.95, green: 0.91, blue: 0.76)
        tg.fill(tape, with: .color(tapeCol.opacity(0.96)))
        var sh = tg; sh.clip(to: tape); sh.addFilter(.blur(radius: 2)); sh.stroke(tape, with: .color(Color(red: 0.75, green: 0.68, blue: 0.48).opacity(0.5)), lineWidth: 2.4)
        let pen = Color(red: 0.16, green: 0.17, blue: 0.22)
        // smaller to fit the tape, down to 6 points, where it still reads; a name still too long is cut short with an ellipsis
        func fit(_ s: String, _ size: Double, _ maxW: Double) -> GraphicsContext.ResolvedText {
            func resolvedText(_ t: String, _ sz: Double) -> GraphicsContext.ResolvedText { tg.resolve(Text(t).font(.custom("Noteworthy-Bold", size: sz)).foregroundColor(pen)) }
            func wide(_ r: GraphicsContext.ResolvedText) -> Bool { r.measure(in: CGSize(width: 999, height: 99)).width > maxW }
            var sz = size, r = resolvedText(s, sz)
            while wide(r) && sz > 6 { sz -= 0.25; r = resolvedText(s, sz) }
            var cut = s
            while wide(r) && cut.count > 1 { cut.removeLast(); r = resolvedText(cut.trimmingCharacters(in: .whitespaces) + "…", sz) }
            return r
        }
        if let name = volume.name { tg.draw(fit(name, 7.6, 40), at: CGPoint(x: 0, y: -3.6), anchor: .center) }
        if let size = volume.size { tg.draw(fit(size, 8.4, 40), at: CGPoint(x: 0, y: 4.4), anchor: .center) }
        let screen = Path(roundedRect: CGRect(x: -21, y: 15, width: 42, height: 12.5), cornerRadius: 1.8)
        g.fill(screen.offsetBy(dx: 0.6, dy: 0.8), with: .color(.black.opacity(0.18)))
        g.fill(screen, with: .color(Color(red: 0.04, green: 0.05, blue: 0.045)))
        g.stroke(screen, with: .color(k.steel.opacity(0.9)), lineWidth: 1.1)
        segments(g, volume.display, at: CGPoint(x: -18.4, y: 18), h: 6.6, adv: 3.42, fits: 11)
    }

    /// `s` in seven-segment characters, green on the black display, the unlit segments faintly showing; a full stop is a
    /// dot in a narrow place of its own. Characters past `fits` are left off.
    static func segments(_ c: GraphicsContext, _ s: String, at p: CGPoint, h: Double, adv: Double, fits: Int) {
        let map: [Character: String] = ["0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg", "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg",
                                        "G": "acdef", "B": "cdefg", "F": "aefg", "R": "eg", "E": "adefg", "T": "defg", "-": "g", " ": ""]
        let w = adv * 0.66, m = h / 2
        let ends: [(Character, CGPoint, CGPoint)] = [("a", .init(x: 0, y: 0), .init(x: w, y: 0)), ("b", .init(x: w, y: 0), .init(x: w, y: m)), ("c", .init(x: w, y: m), .init(x: w, y: h)),
                                                     ("d", .init(x: 0, y: h), .init(x: w, y: h)), ("e", .init(x: 0, y: m), .init(x: 0, y: h)), ("f", .init(x: 0, y: 0), .init(x: 0, y: m)), ("g", .init(x: 0, y: m), .init(x: w, y: m))]
        let lit = Color(red: 0.36, green: 1.0, blue: 0.48), sk = 0.12 * h   // a slight italic lean, as on a real display
        var x = p.x, shown = 0
        for ch in s.uppercased() {
            if ch == "." {
                // a narrow place of its own, so it doesn't run into the digit before it ("0.4", not "04")
                let dot = Path(ellipseIn: CGRect(x: x + 0.05, y: p.y + h - 0.6, width: 1.2, height: 1.2))
                var gl = c; gl.addFilter(.blur(radius: 0.9)); gl.fill(Path(ellipseIn: dot.boundingRect.insetBy(dx: -0.3, dy: -0.3)), with: .color(lit.opacity(0.55)))
                c.fill(dot, with: .color(lit)); x += adv * 0.42; continue
            }
            guard shown < fits else { break }
            let on = map[ch] ?? ""
            for (name, a, b) in ends {
                var seg = Path(); seg.move(to: CGPoint(x: x + a.x + sk * (1 - a.y / h) + 0.35, y: p.y + a.y)); seg.addLine(to: CGPoint(x: x + b.x + sk * (1 - b.y / h), y: p.y + b.y))
                if on.contains(name) {
                    var gl = c; gl.addFilter(.blur(radius: 0.9)); gl.stroke(seg, with: .color(lit.opacity(0.55)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    c.stroke(seg, with: .color(lit), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
                } else if ch != " " {
                    c.stroke(seg, with: .color(lit.opacity(0.07)), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
                }
            }
            x += adv; shown += 1
        }
    }

    /// The platter, all but its runs of files: a disc of glass-blue with a sheen, its tracks in pencil, and the hub;
    /// fuller and finer as the lens shows it (`zoom`).
    static func platter(_ c: GraphicsContext, _ h: HandDrawn, k: HandDrawn.Palette, zoom: Bool) {
        let pl = DriveRule.platter, centre = CGPoint(x: pl.x, y: pl.y), R = pl.r
        let disc = projected(Path(ellipseIn: CGRect(x: centre.x - R, y: centre.y - R, width: 2 * R, height: 2 * R)))
        h.wash(disc, k.glass, 0.55, into: k.far, id: 2, spread: zoom ? 0.2 : 0.6)
        var sheen = c; sheen.clip(to: disc); sheen.addFilter(.blur(radius: 6))
        var sp = Path(); sp.move(to: centre); sp.addArc(center: centre, radius: R, startAngle: .degrees(200), endAngle: .degrees(235), clockwise: false); sp.closeSubpath()
        sheen.fill(projected(sp), with: .color(.white.opacity(0.5)))
        for i in 0..<9 {
            let r = 16 + Double(i) * 5
            h.ink(projected(Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r))), k.far, 0.5, zoom ? 0.6 : 0.35, amp: 0.2, gaps: zoom ? 0.05 : 0.3, id: 200 + i)
        }
        h.ink(disc, k.steel, 1.3, id: 210)
        let hub = projected(Path(ellipseIn: CGRect(x: centre.x - 10, y: centre.y - 10, width: 20, height: 20)))
        h.wash(hub, k.steel, 0.75, id: 3, spread: 0.2); h.ink(hub, k.steel, 1.1, id: 211)
    }

    /// A pencil lying on the pad at the front right, about the size of a real one beside the drive: long and slim, its
    /// six sides showing as light and shade, the sharpened wood and lead at one end and the eraser at the other.
    static func pencil(_ c: GraphicsContext, _ h: HandDrawn, k: HandDrawn.Palette) {
        let a = (x: 206.0, y: 62.0), b = (x: 44.0, y: 112.0), len = hypot(b.x - a.x, b.y - a.y), ux = (b.x - a.x) / len, uy = (b.y - a.y) / len, nx = -uy, ny = ux, hw = 4.0
        func pencilPoint(_ u: Double, _ v: Double) -> CGPoint { deskPoint(a.x + ux * len * u + nx * hw * v, a.y + uy * len * u + ny * hw * v) }
        func band(_ u0: Double, _ u1: Double, _ v0: Double, _ v1: Double) -> Path { var p = Path(); p.addLines([pencilPoint(u0, v0), pencilPoint(u1, v0), pencilPoint(u1, v1), pencilPoint(u0, v1)]); p.closeSubpath(); return p }
        let tipAt = 0.90
        // its shadow, as the light casts the pencil itself: it lies on the pad, its middle as high as half its width; the
        // body, round, casts a band as wide as each of its rings casts; the sharpened end narrows to the lead's point, held
        // off the pad at the middle's height, so its shadow narrows to a point just past the tip
        let L = DriveRule.light, up = DriveRule.upright
        func shadowPoint(_ g: CGPoint, height: Double) -> CGPoint { CGPoint(x: g.x + L.x * height * up, y: g.y + L.y * height * up) }
        func ring(_ u: Double) -> [CGPoint] { (0..<24).map { i in let th = Double(i) * .pi / 12; return shadowPoint(pencilPoint(u, sin(th)), height: hw + hw * cos(th)) } }
        shade(c, outlineAround(ring(0) + ring(tipAt) + [shadowPoint(pencilPoint(1, 0), height: hw)]), k: k)
        var cone = Path(); cone.addLines([pencilPoint(tipAt, -1), pencilPoint(1, 0), pencilPoint(tipAt, 1)]); cone.closeSubpath()
        c.fill(cone, with: .color(k.dark ? Color(red: 0.78, green: 0.66, blue: 0.50) : Color(red: 0.93, green: 0.80, blue: 0.62)))
        var lead = Path(); lead.addLines([pencilPoint(0.972, -0.3), pencilPoint(1, 0), pencilPoint(0.972, 0.3)]); lead.closeSubpath(); c.fill(lead, with: .color(Color(white: 0.22)))
        c.fill(band(0.07, tipAt, -1, 1), with: .color(k.warm.opacity(0.95)))
        c.fill(band(0.07, tipAt, -0.33, 0.33), with: .color(k.deeperTone(k.warm).opacity(0.35)))
        c.fill(band(0.07, tipAt, 0.33, 1), with: .color(.white.opacity(0.22)))
        c.fill(band(0, 0.05, -1, 1), with: .color(k.rose.opacity(0.85)))
        c.fill(band(0.045, 0.075, -1.05, 1.05), with: .color(k.steel.opacity(0.95)))
        h.ink(band(0, tipAt, -1, 1), k.warm, 0.8, 0.85, amp: 0.04, gaps: 0, id: 240); h.ink(cone, k.wood, 0.7, 0.8, amp: 0.04, gaps: 0, id: 241)
    }
}

/// The drive's layers (DriveScene's pieces, each drawn once), moved by Core Animation on DriveRule's motions: the steam's
/// strands rising and fading, the platter's runs turning in the drive's perspective, the arm swaying, and the lens with
/// its shadow and its larger view of the platter drifting over it.
struct DriveLayers: LayerScene {
    let volume: DriveLabel

    func build(_ root: CALayer, size: CGSize, scale: CGFloat, dark: Bool) {
        let k = HandDrawn.Palette(dark: dark), W = DriveRule.size.width, H = DriveRule.size.height, fit = size.width / W
        // no hard edges: the scene fades out on every side, as DriveScene.picture's
        let scene = SceneLayers.fades(root, top: DriveScene.fade.top, sides: DriveScene.fade.sides, bottom: DriveScene.fade.bottom)
        // what moves is laid out in the drawing's own points, each part in a layer scaled to the view's width (`scaledLayer`);
        // the pictures that span the whole drawing are drawn at the view's own size and set in it unscaled (`still`), so
        // their pixels are the screen's own, exactly as the still picture's are, at any width
        func scaledLayer(_ l: CALayer) -> CALayer {
            let s = CALayer()
            s.anchorPoint = .zero; s.bounds = CGRect(x: 0, y: 0, width: W, height: H); s.position = .zero
            s.transform = CATransform3DMakeScale(fit, fit, 1)
            s.addSublayer(l); return s
        }
        let px = scale * fit
        func still(_ piece: DriveScene.Piece) -> CALayer {
            let l = SceneLayers.image(size: size, scale: scale) { c, _ in c.scaleBy(x: fit, y: fit); DriveScene.draw(&c, piece: piece, k: k, volume: volume) }
            l.contentsGravity = .topLeft
            return l
        }
        // the platter as the lens shows it: drawn larger, at the pixels it shows at there
        func zoomed(_ z: Double) -> CALayer {
            let l = SceneLayers.image(size: CGSize(width: W * fit * z, height: H * fit * z), scale: scale) { c, _ in
                c.scaleBy(x: fit * z, y: fit * z); DriveScene.draw(&c, piece: .zoomed, k: k, volume: volume)
            }
            l.bounds = CGRect(x: 0, y: 0, width: W, height: H); l.position = CGPoint(x: W / 2, y: H / 2)
            return l
        }
        // a piece drawn about its own middle, in a square `side` points across
        func centeredLayer(_ piece: DriveScene.Piece, side: Double) -> CALayer {
            let l = SceneLayers.image(size: CGSize(width: side * fit, height: side * fit), scale: scale) { c, _ in
                c.scaleBy(x: fit, y: fit); c.translateBy(x: side / 2, y: side / 2); DriveScene.draw(&c, piece: piece, k: k, volume: volume)
            }
            l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            return l
        }
        let times = stride(from: 0.0, through: DriveRule.loop, by: 0.05).map { $0 }
        func addDrift(_ l: CALayer, _ at: (Double) -> CGPoint) {
            l.position = at(0)
            l.add(SceneLayers.keyframes("position", period: DriveRule.loop, values: times.map { NSValue(point: at($0)) }), forKey: "drift")
        }

        scene.addSublayer(still(.back))
        for j in 0..<DriveRule.strands { scene.addSublayer(scaledLayer(steam(j, k: k, pixels: px))) }
        scene.addSublayer(still(.drive))
        scene.addSublayer(scaledLayer(runs(k: k, zoom: false, pixels: px)))

        // the arm, drawn as at 0 seconds and turned and stretched about its pivot as drawn
        let arm = still(.arm), drawnPivot = DriveScene.facePoint(DriveRule.armPivot.x, DriveRule.armPivot.y)
        let pivot = CGPoint(x: drawnPivot.x * fit, y: drawnPivot.y * fit)
        arm.anchorPoint = CGPoint(x: pivot.x / size.width, y: pivot.y / size.height); arm.position = pivot
        func sway(_ t: Double) -> NSValue { let m = DriveRule.armTurn(t); return NSValue(caTransform3D: CATransform3DScale(CATransform3DMakeRotation(m.angle, 0, 0, 1), m.stretch, m.stretch, 1)) }
        arm.transform = sway(0).caTransform3DValue
        arm.add(SceneLayers.keyframes("transform", period: DriveRule.loop, values: times.map(sway)), forKey: "sway")
        scene.addSublayer(arm)
        scene.addSublayer(still(.pivot))

        // the lens's shadow on the platter, cast by the light from the lens above the point it looks at
        let shadow = centeredLayer(.shadow, side: 80)
        addDrift(shadow) { t in let p = DriveRule.lensShadow(t); return CGPoint(x: p.x, y: p.y) }
        scene.addSublayer(scaledLayer(shadow))

        // what the lens shows: the platter larger, the point it looks at in its middle
        let r = DriveRule.lensRadius, z = DriveRule.zoom
        let window = CALayer()
        window.bounds = CGRect(x: 0, y: 0, width: 2 * r, height: 2 * r); window.cornerRadius = r; window.masksToBounds = true
        addDrift(window) { t in let l = DriveRule.lens(t); return CGPoint(x: l.x, y: l.y) }
        let larger = CALayer()
        larger.anchorPoint = .zero; larger.bounds = CGRect(x: 0, y: 0, width: W, height: H); larger.transform = CATransform3DMakeScale(z, z, 1)
        addDrift(larger) { t in let g = DriveRule.lensGround(t), p = DriveScene.facePoint(g.x, g.y); return CGPoint(x: r - z * p.x, y: r - z * p.y) }
        larger.addSublayer(zoomed(z))
        larger.addSublayer(runs(k: k, zoom: true, pixels: px * z))
        window.addSublayer(larger)
        scene.addSublayer(scaledLayer(window))

        // the glass's glare, the handle, and the rim, over it
        let lens = centeredLayer(.lens, side: 140)
        addDrift(lens) { t in let l = DriveRule.lens(t); return CGPoint(x: l.x, y: l.y) }
        scene.addSublayer(scaledLayer(lens))

        scene.addSublayer(still(.pencil))
    }

    /// The runs of files: a flat picture of them, turning once every DriveRule.turn seconds about the platter's middle,
    /// laid onto the drive's face in its perspective (DriveRule.homography).
    func runs(k: HandDrawn.Palette, zoom: Bool, pixels: CGFloat) -> CALayer {
        let m = DriveRule.homography
        let face = CALayer()
        face.bounds = .zero; face.position = .zero
        var t = CATransform3DIdentity
        t.m11 = m.m11; t.m12 = m.m12; t.m14 = m.m14
        t.m21 = m.m21; t.m22 = m.m22; t.m24 = m.m24
        t.m41 = m.m41; t.m42 = m.m42; t.m44 = m.m44
        face.transform = t
        let side = 2 * DriveScene.runsReach
        let flat = SceneLayers.image(size: CGSize(width: side, height: side), scale: pixels) { c, _ in
            DriveScene.drawFlatRuns(c, k: k, zoom: zoom, middle: CGPoint(x: side / 2, y: side / 2))
        }
        flat.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        flat.position = CGPoint(x: DriveRule.platter.x, y: DriveRule.platter.y)
        flat.add(SceneLayers.slide("transform.rotation.z", from: 0, to: 2 * .pi, period: DriveRule.turn, phase: 0), forKey: "turn")
        face.addSublayer(flat)
        return face
    }

    /// A strand of steam: its colour fading up its height, seen through the strand's line as it rises and sways, and the
    /// whole softened and faded in and out as it comes and goes (DriveRule.steam).
    func steam(_ j: Int, k: HandDrawn.Palette, pixels: CGFloat) -> CALayer {
        let paint = DriveScene.steamPaint(k), m = DriveRule.mug
        let holder = CALayer()
        holder.frame = CGRect(x: 0, y: 0, width: DriveRule.size.width, height: DriveRule.size.height)
        holder.filters = [CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: DriveScene.steamBlur * Double(pixels)])].compactMap { $0 }
        let times = stride(from: 0.0, through: DriveRule.steamPeriod, by: 0.05).map { $0 }
        holder.opacity = Float(DriveRule.steam(j, at: 0).shows)
        holder.add(SceneLayers.keyframes("opacity", period: DriveRule.steamPeriod, values: times.map { DriveRule.steam(j, at: $0).shows }), forKey: "comes")
        // room below the foot for the line's round end, the colour full there as in the still picture
        let below = 3.0, rise = DriveRule.steamFoot - DriveRule.steamFadeTop
        let area = CGRect(x: m.x - m.rx, y: DriveRule.steamFadeTop, width: 2 * m.rx, height: rise + below)
        let colour = CAGradientLayer()
        colour.frame = area
        let col = NSColor(paint.color).usingColorSpace(.sRGB) ?? .white
        colour.colors = [col.withAlphaComponent(paint.strength).cgColor, col.withAlphaComponent(paint.strength).cgColor, col.withAlphaComponent(0).cgColor]
        colour.locations = [0, NSNumber(value: (below + 0.6 * rise) / (rise + below)), 1]
        colour.startPoint = CGPoint(x: 0.5, y: 1); colour.endPoint = CGPoint(x: 0.5, y: 0)
        let line = CAShapeLayer()
        line.frame = CGRect(origin: .zero, size: area.size)
        line.fillColor = nil; line.strokeColor = NSColor.black.cgColor; line.lineWidth = paint.width; line.lineCap = .round; line.lineJoin = .round
        let shift = CGAffineTransform(translationX: -area.minX, y: -area.minY)
        func path(_ t: Double) -> CGPath { DriveScene.steamPath(DriveRule.steam(j, at: t).points).applying(shift).cgPath }
        line.path = path(0)
        line.add(SceneLayers.keyframes("path", period: DriveRule.steamPeriod, values: times.map { path($0) }), forKey: "rise")
        colour.mask = line
        holder.addSublayer(colour)
        return holder
    }
}
