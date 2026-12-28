import CoolHeadCore
import SwiftUI
import QuartzCore
import CoreImage

/// For screenshots: COOLHEAD_SNAPSHOT_WHIMSY_T holds the word's shine and the confetti at that many seconds after Whimsy
/// was turned on (the confetti shows from 0 to 2.6); COOLHEAD_SNAPSHOT_WHIMSY_HOVER=1 draws the word as the pointer rests
/// on it.
enum WhimsySnapshot {
    static let t: Double? = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_WHIMSY_T"].flatMap(Double.init)
    static let hover = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_WHIMSY_HOVER"] != nil
}

/// "Whimsy" itself (docs/ANIMATION.md): plain type while off; with the pointer on it, its letters wiggle and sparkles
/// twinkle round it, an invitation. On, an illuminated capital, as in a medieval manuscript: a gold W in Luminari (a
/// medieval hand that comes with every Mac) on a deep blue square with a gold rim, then "himsy" in ink with a thin gold
/// edge, and a shine running across the word every 2.4 seconds that brings out a wider, brighter gold edge where it passes. The ink
/// is dark on light and parchment on dark, so the word reads at every moment of the shine. It runs only while it shows,
/// and stands still with Reduce motion. Its line keeps the on look's height either way, so turning it on never moves
/// the page.
struct WhimsyWord: View {
    let on: Bool
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var focus = PanelFocus.shared
    @Environment(\.displayScale) private var displayScale
    static let regalFont = Font.custom("Luminari-Regular", size: 17)
    static let capitalFont = Font.custom("Luminari-Regular", size: 19)
    static let blue = Color(red: 0.10, green: 0.20, blue: 0.50)
    static let rimGold = Color(red: 0.80, green: 0.60, blue: 0.16)
    static let keyline = Color(red: 0.12, green: 0.11, blue: 0.10)

    var body: some View {
        let pointed = hovering || WhimsySnapshot.hover
        let lively = on || pointed
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !lively || still || !focus.visible)) { tl in
            let t = WhimsySnapshot.t ?? tl.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .leading) {
                // the on look's room, always, so turning it on never moves the page
                room
                Group {
                    if on { illuminated(shineAt(t)) } else { plain(t, wiggle: pointed && !still) }
                }
                .overlay { if lively { Sparkles(t: still ? 1.2 : t, dark: scheme == .dark).padding(-Sparkles.room) } }
            }
        }
        .onHover { hovering = $0 }
        // one word for VoiceOver, never its letters one by one
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Whimsy")
    }

    /// Where the shine is, across the word: from just off the left to just off the right; in the middle with Reduce motion.
    func shineAt(_ t: Double) -> Double { still ? 0.5 : (t.truncatingRemainder(dividingBy: 2.4) / 2.4) * 1.6 - 0.3 }

    /// Off: plain type, its letters wiggling while the pointer is on it.
    func plain(_ t: Double, wiggle: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Array("Whimsy".enumerated()), id: \.offset) { i, ch in
                Text(String(ch)).font(.callout)
                    .rotationEffect(.degrees(wiggle ? 7 * sin(t * 9 + Double(i) * 1.1) : 0))
                    .offset(y: wiggle ? -1.6 * sin(t * 9 + Double(i) * 0.8) : 0)
            }
        }
        .foregroundStyle(Ink.text)
    }

    /// On: the illuminated capital and the gold-edged ink, the shine at `p` (0 the left edge, 1 the right).
    func illuminated(_ p: Double) -> some View {
        let dark = scheme == .dark
        let capital = Text("W").font(Self.capitalFont)
        let rest = Text("himsy").font(Self.regalFont)
        // one sweep across the whole word: the capital takes about its first fifth, the rest the remainder
        let split = 0.2, pCapital = p / split, pRest = (p - split) / (1 - split)
        // a band of light around the shine, for the edge's widening
        let band = Band(stops: [.init(color: .clear, location: Self.clamp(pRest - 0.18)), .init(color: .white, location: Self.clamp(pRest)),
                                .init(color: .clear, location: Self.clamp(pRest + 0.18))])
        return HStack(alignment: .lastTextBaseline, spacing: 1) {
            capital.hidden().overlay { shine(pCapital, bright: true).mask(capital) }
                .padding(.horizontal, 3)
                .background(RoundedRectangle(cornerRadius: 3).fill(Self.blue))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Self.rimGold, lineWidth: 1))
            // the letters, their thin gold edge, and the wider edge the shine brings are drawn once as pictures (EdgeImages);
            // each frame only slides the band of light across, so the word costs about what the lake does
            rest.hidden().overlay {
                let pictures = EdgeImages.pictures(dark: dark, scale: displayScale)
                // the band spans the letters, not the room around them, so the shine lines up with the word
                let w = max(Double(pictures.glow.width) / displayScale, 1), inset = Double(EdgeImages.room) / w
                ZStack {
                    Image(decorative: pictures.glow, scale: displayScale)
                        .mask(band.startPoint(inset).endPoint(1 - inset).gradient)
                    Image(decorative: pictures.letters, scale: displayScale)
                }
                .padding(-EdgeImages.room)
            }
        }
    }

    /// The illuminated look's room, without drawing it: the same letters and padding, unseen.
    var room: some View {
        HStack(alignment: .lastTextBaseline, spacing: 1) {
            Text("W").font(Self.capitalFont).padding(.horizontal, 3)
            Text("himsy").font(Self.regalFont)
        }
        .hidden()
    }

    /// The ink of "himsy": dark on light, parchment on dark.
    static func ink(dark: Bool) -> Color { dark ? Color(red: 0.95, green: 0.92, blue: 0.84) : Color(red: 0.13, green: 0.12, blue: 0.20) }

    /// A horizontal band of light whose ends can be moved in from the view's edges.
    struct Band {
        let stops: [Gradient.Stop]
        var from = 0.0, to = 1.0
        func startPoint(_ x: Double) -> Band { var b = self; b.from = x; return b }
        func endPoint(_ x: Double) -> Band { var b = self; b.to = x; return b }
        var gradient: LinearGradient { LinearGradient(stops: stops, startPoint: UnitPoint(x: from, y: 0.5), endPoint: UnitPoint(x: to, y: 0.5)) }
    }

    /// A stop's place in a gradient, kept between 0 and 1 so the stops stay in order while the shine is off either end.
    static func clamp(_ x: Double) -> Double { max(0, min(1, x)) }

    /// Gold with a band of light at `p`: bright for the capital and the widened edge, a deeper gold for the thin edge.
    func shine(_ p: Double, bright: Bool) -> LinearGradient {
        let deep = bright ? Color(red: 0.85, green: 0.65, blue: 0.22) : Self.rimGold
        let mid = bright ? Color(red: 1.0, green: 0.84, blue: 0.45) : Color(red: 0.95, green: 0.78, blue: 0.32)
        let light = Color(red: 1, green: 0.97, blue: 0.82)
        return LinearGradient(stops: [.init(color: deep, location: 0), .init(color: mid, location: Self.clamp(p - 0.15)),
                                      .init(color: light, location: Self.clamp(p)),
                                      .init(color: mid, location: Self.clamp(p + 0.15)), .init(color: deep, location: 1)],
                              startPoint: .leading, endPoint: .trailing)
    }
}

/// Four-pointed sparkles round the word, each twinkling in turn, drawn a little outside it.
struct Sparkles: View {
    let t: Double
    let dark: Bool
    static let room: CGFloat = 9
    /// Where each sparkle sits, across and down the word (0 to 1, a little beyond for the edges), and its size; none below
    /// the word, where it would sit on the line under it.
    static let spots: [(x: Double, y: Double, r: Double)] = [(-0.06, 0.15, 4), (0.22, -0.18, 3), (1.12, 0.15, 3.5), (0.82, -0.2, 4.5), (1.07, 0.6, 3), (0.4, -0.25, 2.5)]
    var body: some View {
        Canvas { c, size in
            let tint = dark ? Color(red: 1, green: 0.88, blue: 0.5) : Color(red: 0.85, green: 0.62, blue: 0.1)
            for (i, s) in Self.spots.enumerated() {
                let k = max(0, sin(t * 3 + Double(i) * 1.9))
                guard k > 0.05 else { continue }
                let m = Self.room, x = m + s.x * (size.width - 2 * m), y = m + s.y * (size.height - 2 * m), r = s.r * k * 1.3
                var p = Path()
                p.move(to: CGPoint(x: x, y: y - r)); p.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x, y: y))
                p.addQuadCurve(to: CGPoint(x: x, y: y + r), control: CGPoint(x: x, y: y)); p.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x, y: y))
                p.addQuadCurve(to: CGPoint(x: x, y: y - r), control: CGPoint(x: x, y: y)); p.closeSubpath()
                c.fill(p, with: .color(tint.opacity(0.9 * k)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The confetti when Whimsy is turned on (Whimsy.Confetti): a burst from the switch, then a rain, gone in 2.6 seconds;
/// each piece a dab of watercolor, soft-edged, uneven, and see-through, with a faint rim where the paint pooled. Moved by
/// Core Animation (ConfettiLayers), so the app does no work per frame; drawn still, at its moment, in a screenshot.
struct ConfettiView: View {
    let start: Date
    /// The six colors, the network ring's rainbow.
    static let colors = [Color(red: 1, green: 0.18, blue: 0.33), Color(red: 1, green: 0.58, blue: 0), Color(red: 1, green: 0.84, blue: 0.04),
                         Color(red: 0.19, green: 0.82, blue: 0.35), Color(red: 0.04, green: 0.52, blue: 1), Color(red: 0.75, green: 0.35, blue: 0.95)]
    var body: some View {
        Group {
            if let t = WhimsySnapshot.t {
                Canvas { c, size in Self.draw(&c, size: size, t: t) }
            } else {
                // in Settings, not the panel: it plays whether or not the panel is open
                LayerSceneView(scene: ConfettiLayers(), running: true, from: Date().timeIntervalSince(start))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The confetti at `t` seconds, still: what a screenshot shows, and what ConfettiLayers' frames match.
    static func draw(_ c: inout GraphicsContext, size: CGSize, t: Double) {
        let pieces = Whimsy.Confetti.pieces(at: t, width: size.width, height: size.height)
        let dabs = pieces.map { dab($0) }
        // the washes all in one softened layer, so the softening is one pass, not one a piece; then the rims
        c.drawLayer { soft in
            soft.addFilter(.blur(radius: blur))
            for (piece, dab) in zip(pieces, dabs) { soft.fill(dab, with: .color(colors[piece.color].opacity(wash * piece.opacity))) }
        }
        for (piece, dab) in zip(pieces, dabs) { c.stroke(dab, with: .color(colors[piece.color].opacity(rim * piece.opacity)), lineWidth: 0.6) }
    }
    /// The washes' softening, in points, and the wash's and the rim's strength.
    static let blur = 0.9, wash = 0.45, rim = 0.35

    /// Piece `i`'s dab of paint, around its own center, before it turns: an uneven oval, its own shape for its whole flight.
    static func blob(width: Double, height: Double, _ i: Int) -> Path {
        let w = width * 1.6, h = height * 1.1, n = 7
        var blob = Path()
        for k in 0...n {
            let a = Double(k) / Double(n) * 2 * .pi, wobble = 1 + 0.18 * sin(a * 3 + Double(i))
            let pt = CGPoint(x: cos(a) * w / 2 * wobble, y: sin(a) * h / 2 * wobble)
            if k == 0 { blob.move(to: pt) } else { blob.addLine(to: pt) }
        }
        blob.closeSubpath()
        return blob
    }
    /// How narrow a piece shows as it flips: 1 face on, 0.6 edge on.
    static func narrow(_ flip: Double) -> Double { 0.6 + 0.4 * abs(flip) }
    /// One dab of paint where the piece is: its blob, narrowing as it flips, turned as it turns.
    static func dab(_ piece: Whimsy.Confetti.Piece) -> Path {
        blob(width: piece.width, height: piece.height, piece.index).applying(CGAffineTransform(scaleX: narrow(piece.flip), y: 1)
            .concatenating(CGAffineTransform(rotationAngle: piece.angle))
            .concatenating(CGAffineTransform(translationX: piece.x, y: piece.y)))
    }
}

/// The confetti moved by Core Animation (ConfettiView): each piece's flight from Whimsy.Confetti, sampled 30 times a second
/// as ConfettiView's frames were, played straight between samples: where it is, how it's turned, how narrow, and how
/// strong; the washes under one softening, the rims over them, as ConfettiView.draw.
struct ConfettiLayers: LayerScene {
    func build(_ root: CALayer, size: CGSize, scale: CGFloat, dark: Bool) {
        let C = Whimsy.Confetti.self, flights = C.flights(width: size.width, height: size.height)
        let frames = Int((C.length * 30).rounded()), times = (0...frames).map { Double($0) / 30 }
        let soft = CALayer(); soft.frame = root.bounds
        soft.filters = [CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: ConfettiView.blur])].compactMap { $0 }
        let rims = CALayer(); rims.frame = root.bounds
        root.addSublayer(soft); root.addSublayer(rims)
        for (i, f) in flights.enumerated() {
            let seen = times.map { C.piece(i, f, at: $0) }
            // before it sets off and once it's gone it shows nothing, held where it starts or ends
            guard let first = seen.compactMap({ $0 }).first, let last = seen.compactMap({ $0 }).last else { continue }
            let at = seen.enumerated().map { n, p in p ?? (n == 0 || seen[..<n].allSatisfy { $0 == nil } ? first : last) }
            let move = SceneLayers.keyframes("position", period: C.length, values: at.map { NSValue(point: CGPoint(x: $0.x, y: $0.y)) }, repeats: false)
            let turn = SceneLayers.keyframes("transform.rotation.z", period: C.length, values: at.map { $0.angle }, repeats: false)
            let strength = SceneLayers.keyframes("opacity", period: C.length, values: seen.map { $0?.opacity ?? 0 }, repeats: false)
            let blob = ConfettiView.blob(width: f.width, height: f.height, i), color = ConfettiView.colors[i % 6]
            for isRim in [false, true] {
                let place = CALayer(); place.bounds = .zero; place.opacity = 0
                place.add(move, forKey: "move"); place.add(turn, forKey: "turn"); place.add(strength, forKey: "strength")
                let paint: CAShapeLayer
                if isRim {
                    // the rim's line keeps its width as the dab narrows, so the narrowing is in the path
                    paint = SceneLayers.shape(blob, stroke: color.opacity(ConfettiView.rim), width: 0.6, roundJoin: false)
                    paint.lineCap = .butt
                    paint.add(SceneLayers.keyframes("path", period: C.length, values: at.map { blob.applying(CGAffineTransform(scaleX: ConfettiView.narrow($0.flip), y: 1)).cgPath }, repeats: false), forKey: "narrow")
                } else {
                    paint = SceneLayers.shape(blob, fill: color.opacity(ConfettiView.wash))
                    paint.add(SceneLayers.keyframes("transform.scale.x", period: C.length, values: at.map { ConfettiView.narrow($0.flip) }, repeats: false), forKey: "narrow")
                }
                place.addSublayer(paint)
                (isRim ? rims : soft).addSublayer(place)
            }
        }
    }
}

/// The Whimsy setting, in the welcome and under Settings, Look: the word, its line, and the switch; confetti when it is
/// turned on, none with Reduce motion.
struct WhimsyRow: View {
    @AppStorage(Whimsy.key) private var on = false
    /// When it was last turned on here; the confetti shows for 2.6 seconds from then.
    @State private var burst: Date?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: { turned in
            on = turned
            let now = Date()
            burst = turned && !still ? now : nil
            // the confetti's clock stops once it is gone, so nothing keeps drawing while Settings stays open
            if burst != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + Whimsy.Confetti.length) { if burst == now { burst = nil } }
            }
        })) {
            VStack(alignment: .leading, spacing: 1) {
                WhimsyWord(on: on)
                Text(Whimsy.line).font(.caption).foregroundStyle(Ink.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(PanelSwitch())
        // the line is coy on purpose; VoiceOver also hears plainly what kind of setting it is
        .accessibilityHint("Purely cosmetic: it changes how Cool Head looks, never what it does.")
        .overlay {
            // over the rows around it, never taking room: drawn in a tall space centered on the row
            if on, let start = burst ?? (WhimsySnapshot.t != nil ? Date() : nil) {
                ConfettiView(start: start).frame(height: 700)
            }
        }
        .zIndex(2)
    }
}

/// For someone updating from before Whimsy (Whimsy.asks), once: that it is new, purely cosmetic, and theirs to try, coy
/// like the switch's own line, and the same switch as in the welcome.
struct WhimsyCard: View {
    let done: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").font(.title3).foregroundStyle(Ink.accent).accessibilityHidden(true)
                Text("Something new: Whimsy").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
            }
            Text("A purely cosmetic extra: it changes how Cool Head looks, never what it does. Best discovered for yourself.")
                .font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            WhimsyRow()
            Text("Change it any time in Settings, under Look.")
                .font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: done).panelButton(prominent: true).controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }
}

/// The level of a plain gauge (Whimsy off), as the Status badge shows it in the menu bar: a circle with a check when all
/// is well, a triangle with an exclamation mark for a look, an octagon with a cross for a problem, in the level's color
/// with the glyph in black, so the level shows by its glyph and shape without color, and the glyph stands out on every
/// fill (5:1 or more). A dashed gray circle before the first reading.
struct LevelMark: View {
    let level: Int
    static let symbols = ["checkmark.circle.fill", "exclamationmark.triangle.fill", "xmark.octagon.fill"]
    var body: some View {
        Group {
            if level < 0 {
                Image(systemName: "circle.dashed").foregroundStyle(Ink.muted)
            } else {
                Image(systemName: Self.symbols[min(level, 2)])
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.black, NetworkView.color(level))
            }
        }
        .font(.system(size: 12, weight: .semibold))
        // an edge in the text color, so the shape shows against a light card even where the yellow fill does not
        .shadow(color: Color.primary.opacity(0.6), radius: 0.6)
        // the same room at every level, so the word beside it never shifts when the level changes
        .frame(width: 16, height: 15)
        .accessibilityHidden(true)
    }
}

/// The illuminated word's "himsy", drawn once for each look and screen scale: `letters`, the ink with its thin gold edge
/// (and on dark, a dark line between the gold and the pale ink, so the letters keep their shape in the glow); and `glow`,
/// the wider, brighter gold edge that the shine reveals as it passes. Each has `room` points around the letters, so no
/// edge is cut off.
@MainActor
enum EdgeImages {
    static let room: CGFloat = 3
    private struct Key: Hashable { let dark: Bool; let scale: CGFloat }
    private static var made: [Key: (letters: CGImage, glow: CGImage)] = [:]

    static func pictures(dark: Bool, scale: CGFloat) -> (letters: CGImage, glow: CGImage) {
        let key = Key(dark: dark, scale: scale)
        if let done = made[key] { return done }
        let ink = WhimsyWord.ink(dark: dark)
        let rest = Text("himsy").font(WhimsyWord.regalFont)
        let letters = ZStack {
            copies(rest, width: dark ? 1.3 : 0.6, color: WhimsyWord.rimGold)
            if dark { copies(rest, width: 0.8, color: WhimsyWord.keyline) }
            rest.foregroundStyle(ink)
        }
        // a rich gold on light, where a pale one barely shows on the pale card; a light gold on dark
        let glow = copies(rest, width: dark ? 2.0 : 1.7, color: dark ? Color(red: 1, green: 0.88, blue: 0.52) : Color(red: 0.95, green: 0.70, blue: 0.18))
        let pair = (letters: picture(letters, scale), glow: picture(glow, scale))
        // kept only when both were drawn; a failed drawing is tried again next frame rather than kept blank
        if pair.letters.width > 1 && pair.glow.width > 1 { made[key] = pair }
        return pair
    }

    private static func copies(_ word: Text, width: Double, color: Color) -> some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                let a = Double(i) * .pi / 6
                word.foregroundStyle(color).offset(x: width * cos(a), y: width * sin(a))
            }
        }
    }

    private static func picture<V: View>(_ view: V, _ scale: CGFloat) -> CGImage {
        let r = ImageRenderer(content: view.padding(room))
        r.scale = scale
        return r.cgImage ?? CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                    provider: CGDataProvider(data: Data(count: 4) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}
