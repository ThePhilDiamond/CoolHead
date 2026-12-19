import SwiftUI

/// A slow fade in and out while something waits (Test my network's advice, the Power page's week while the power log is
/// read), light and with no images; still, half faded, with Reduce motion on or when not waiting.
@_spi(CoolHeadEditions) public struct Pulse: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @_spi(CoolHeadEditions) public init(on: Bool) { self.on = on }
    @_spi(CoolHeadEditions) public func body(content: Content) -> some View {
        // 20 frames a second is smooth enough for a fade this slow, and light on a Mac Cool Head is meant to keep cool
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !on || still)) { t in
            let wave = on && !still ? sin(t.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.4) : 0
            content.opacity(0.55 + 0.2 * wave)
        }
    }
}
