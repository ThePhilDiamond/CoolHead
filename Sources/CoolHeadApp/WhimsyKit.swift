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
/// twinkle round it, an invitation; on, gold letters in Luminari, a medieval hand that comes with every Mac, with a band
/// of light passing across every 2.4 seconds and sparkles. It runs only while it shows, and stands still with Reduce
/// motion. Its line keeps the on look's height either way, so turning it on never moves the page.
struct WhimsyWord: View {
    let on: Bool
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    static let regalFont = Font.custom("Luminari-Regular", size: 17)

    var body: some View {
        let pointed = hovering || WhimsySnapshot.hover
        let lively = on || pointed
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !lively || still)) { tl in
            let t = WhimsySnapshot.t ?? tl.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .leading) {
                // the on look's room, always: Luminari's line is taller than the plain one
                Text("Whimsy").font(Self.regalFont).hidden()
                let wiggle = pointed && !still
                let letters = HStack(spacing: on ? 0.6 : 0) {
                    ForEach(Array("Whimsy".enumerated()), id: \.offset) { i, ch in
                        Text(String(ch))
                            .font(on ? Self.regalFont : .callout)
                            .rotationEffect(.degrees(wiggle ? 7 * sin(t * 9 + Double(i) * 1.1) : 0))
                            .offset(y: wiggle ? -1.6 * sin(t * 9 + Double(i) * 0.8) : 0)
                    }
                }
                Group {
                    if on { letters.hidden().overlay { gold(t).mask(letters) } }
                    else { letters.foregroundStyle(Ink.text) }
                }
                .overlay { if lively { Sparkles(t: still ? 1.2 : t, dark: scheme == .dark).padding(-Sparkles.room) } }
            }
        }
        .onHover { hovering = $0 }
        .accessibilityLabel("Whimsy")
    }

    /// The letters' gold, with a band of light passing across: near white in dark mode; a paler gold in light mode, so
    /// the letters never wash out into the page.
    func gold(_ t: Double) -> some View {
        let dark = scheme == .dark
        let deep = dark ? Color(red: 0.85, green: 0.65, blue: 0.22) : Color(red: 0.55, green: 0.38, blue: 0.05)
        let mid = dark ? Color(red: 1.0, green: 0.84, blue: 0.45) : Color(red: 0.78, green: 0.58, blue: 0.12)
        let shine = dark ? Color(red: 1, green: 0.97, blue: 0.85) : Color(red: 0.90, green: 0.72, blue: 0.30)
        // where the band is, from just off the left to just off the right; held in the middle with Reduce motion
        let p = still ? 0.5 : (t.truncatingRemainder(dividingBy: 2.4) / 2.4) * 1.6 - 0.3
        return LinearGradient(stops: [.init(color: deep, location: 0), .init(color: mid, location: max(0, p - 0.15)),
                                      .init(color: shine, location: max(0, min(1, p))),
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
                Image(systemName: "sparkles").font(.title3).foregroundStyle(Ink.accent)
                Text("Something new: Whimsy").font(.body.weight(.semibold))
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
