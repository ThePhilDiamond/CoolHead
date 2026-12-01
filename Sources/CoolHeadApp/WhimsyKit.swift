import CoolHeadCore
import SwiftUI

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
/// edge, and a shine running along the edge every 2.4 seconds that widens and brightens the gold where it passes. The ink
/// is dark on light and parchment on dark, so the word reads at every moment of the shine. It runs only while it shows,
/// and stands still with Reduce motion. Its line keeps the on look's height either way, so turning it on never moves
/// the page.
struct WhimsyWord: View {
    let on: Bool
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var focus = PanelFocus.shared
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
                illuminated(0.5).hidden()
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
        let ink = dark ? Color(red: 0.95, green: 0.92, blue: 0.84) : Color(red: 0.13, green: 0.12, blue: 0.20)
        let capital = Text("W").font(Self.capitalFont)
        let rest = Text("himsy").font(Self.regalFont)
        // a band of light around the shine, for the edge's widening
        let band = LinearGradient(stops: [.init(color: .clear, location: max(0, p - 0.18)), .init(color: .white, location: max(0, min(1, p))),
                                          .init(color: .clear, location: min(1, p + 0.18))], startPoint: .leading, endPoint: .trailing)
        return HStack(alignment: .lastTextBaseline, spacing: 1) {
            capital.hidden().overlay { shine(p, bright: true).mask(capital) }
                .padding(.horizontal, 3)
                .background(RoundedRectangle(cornerRadius: 3).fill(Self.blue))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Self.rimGold, lineWidth: 1))
            ZStack {
                // where the shine passes, a wider, brighter gold edge
                ZStack { edge(rest, width: dark ? 1.7 : 1.4, fill: shine(p, bright: true)) }.mask(band)
                // everywhere, a thin gold edge, brightest under the shine
                edge(rest, width: dark ? 0.95 : 0.6, fill: shine(p, bright: false))
                // on dark, a dark line between the gold and the pale ink, so the letters keep their shape in the glow
                if dark { edge(rest, width: 0.45, fill: LinearGradient(colors: [Self.keyline, Self.keyline], startPoint: .leading, endPoint: .trailing)) }
                rest.foregroundStyle(ink)
            }
        }
    }

    /// The word drawn in gold a hair out in every direction, under its ink: a gold edge.
    func edge(_ word: Text, width: Double, fill: LinearGradient) -> some View {
        ForEach(0..<12, id: \.self) { i in
            let a = Double(i) * .pi / 6
            word.hidden().overlay { fill.mask(word) }.offset(x: width * cos(a), y: width * sin(a))
        }
    }

    /// Gold with a band of light at `p`: bright for the capital and the widened edge, a deeper gold for the thin edge.
    func shine(_ p: Double, bright: Bool) -> LinearGradient {
        let deep = bright ? Color(red: 0.85, green: 0.65, blue: 0.22) : Self.rimGold
        let mid = bright ? Color(red: 1.0, green: 0.84, blue: 0.45) : Color(red: 0.95, green: 0.78, blue: 0.32)
        let light = Color(red: 1, green: 0.97, blue: 0.82)
        return LinearGradient(stops: [.init(color: deep, location: 0), .init(color: mid, location: max(0, p - 0.15)),
                                      .init(color: light, location: max(0, min(1, p))),
                                      .init(color: mid, location: min(1, p + 0.15)), .init(color: deep, location: 1)],
                              startPoint: .leading, endPoint: .trailing)
    }
}

/// Four-pointed sparkles round the word, each twinkling in turn, drawn a little outside it.
struct Sparkles: View {
    let t: Double
    let dark: Bool
    static let room: CGFloat = 9
    /// Where each sparkle sits, across and down the word (0 to 1, a little beyond for the edges), and its size.
    static let spots: [(x: Double, y: Double, r: Double)] = [(-0.06, 0.15, 4), (0.22, -0.18, 3), (0.55, 1.05, 3.5), (0.82, -0.2, 4.5), (1.07, 0.6, 3), (0.4, -0.25, 2.5)]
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

/// The confetti when Whimsy is turned on (Whimsy.Confetti): a burst from the switch, then a rain, gone in 2.6 seconds.
struct ConfettiView: View {
    let start: Date
    /// The six colors, the network ring's rainbow.
    static let colors = [Color(red: 1, green: 0.18, blue: 0.33), Color(red: 1, green: 0.58, blue: 0), Color(red: 1, green: 0.84, blue: 0.04),
                         Color(red: 0.19, green: 0.82, blue: 0.35), Color(red: 0.04, green: 0.52, blue: 1), Color(red: 0.75, green: 0.35, blue: 0.95)]
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = WhimsySnapshot.t ?? tl.date.timeIntervalSince(start)
            Canvas { c, size in
                for piece in Whimsy.Confetti.pieces(at: t, width: size.width, height: size.height) {
                    var p = c
                    p.translateBy(x: piece.x, y: piece.y); p.rotate(by: .radians(piece.angle)); p.scaleBy(x: piece.flip, y: 1)
                    p.fill(Path(CGRect(x: -piece.width / 2, y: -piece.height / 2, width: piece.width, height: piece.height)),
                           with: .color(Self.colors[piece.color].opacity(piece.opacity)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

/// The level of a plain gauge (Whimsy off), as the Status badge shows it in the menu bar: a circle when all is well, a
/// triangle for a look, an octagon for a problem, in the level's color with an edge, so the level shows by shape without
/// color and the mark stands out at 3:1 on the light top row. Gray before the first reading.
struct LevelMark: View {
    let level: Int
    var body: some View {
        let fill = level < 0 ? Ink.muted : NetworkView.color(level)
        Group {
            switch level {
            case 1: shape(Triangle(), fill)
            case 2: shape(Octagon(), fill)
            default: shape(Circle(), fill)
            }
        }
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
    }
    func shape<S: Shape>(_ s: S, _ fill: Color) -> some View {
        s.fill(fill).overlay(s.stroke(Color.primary.opacity(0.55), lineWidth: 1))
    }
    struct Triangle: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() }
        }
    }
    struct Octagon: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                for i in 0..<8 {
                    let a = (Double(i) + 0.5) * .pi / 4, pt = CGPoint(x: r.midX + r.width / 2 * cos(a), y: r.midY + r.height / 2 * sin(a))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
            }
        }
    }
}
