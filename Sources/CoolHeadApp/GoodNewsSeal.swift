import SwiftUI
import CoolHeadCore

/// The good news's seal drawn in, with Whimsy on (GoodNewsRule; docs/ANIMATION.md): its ring drawn round, the check drawn
/// in, and a small sparkle that comes and goes; then it stays still until the page closes or a new test starts. In the
/// seal's own place beside the words, so the box doesn't change size; VoiceOver reads the words, as without it. In the
/// plain seal's own green (Ink.goodText), deep enough to see on the green box in light mode, where macOS's green is
/// about 2:1.
struct GoodNewsSeal: View {
    var tint = Ink.goodText
    var body: some View {
        SceneClock(still: GoodNewsRule.duration, interval: 1.0 / 30, ends: GoodNewsRule.duration) { t in
            let s = GoodNewsRule.strokes(at: t)
            ZStack {
                Circle().fill(tint.opacity(0.18 * s.ring)).frame(width: 14, height: 14)
                Circle().trim(from: 0, to: s.ring).stroke(tint, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .rotationEffect(.degrees(-90)).frame(width: 14, height: 14)
                Path { q in q.move(to: CGPoint(x: 4.5, y: 8)); q.addLine(to: CGPoint(x: 7.5, y: 11)); q.addLine(to: CGPoint(x: 13, y: 5)) }
                    .trim(from: 0, to: s.check).stroke(tint, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 18, height: 16)
                Image(systemName: "sparkle").font(.system(size: 7)).foregroundStyle(Ink.accent)
                    .opacity(s.sparkle).scaleEffect(0.6 + 0.6 * s.sparkle).offset(x: 9, y: -6)
            }
            .frame(width: 18, height: 16)
        }
        .accessibilityHidden(true)
    }
}
