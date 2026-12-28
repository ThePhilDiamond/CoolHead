import SwiftUI
import CoolHeadCore

/// The one clock every scene runs on (docs/ANIMATION.md): seconds the scene has been seen, 20 frames a second by
/// default; paused while the panel is closed; held at the scene's still moment with Reduce motion on; and in a screenshot,
/// held at COOLHEAD_SNAPSHOT_SCENE_T, or at the still moment without it. A scene that draws once gives `ends`: after that
/// many seconds its clock stops at the end, so a finished drawing costs nothing.
struct SceneClock<Content: View>: View {
    let still: Double
    var interval: Double = 1.0 / 20
    var ends: Double? = nil
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var focus = PanelFocus.shared
    /// Seconds the scene has been seen before the panel last opened, and when it opened (nil while it's closed): the
    /// scene's time runs only while the panel shows it, so a drawing made while the panel was closed starts when it's seen.
    @State private var seen: TimeInterval = 0
    @State private var since: Date?
    @State private var done = false

    var body: some View {
        Group {
            if let t = SceneTime.heldMoment(still: still, reduceMotion: reduceMotion) {
                content(t)
            } else if done, let ends {
                content(ends)
            } else {
                TimelineView(.animation(minimumInterval: interval, paused: !focus.visible)) { tl in
                    content(min(ends ?? .infinity, seen + (since.map { max(0, tl.date.timeIntervalSince($0)) } ?? 0)))
                }
                // a drawing that ends stops its clock once it has been seen for that long, and not before
                .task(id: since) {
                    guard let ends, since != nil else { return }
                    try? await Task.sleep(for: .seconds(max(0, ends - seen)))
                    if !Task.isCancelled { done = true }
                }
            }
        }
        .onAppear { if focus.visible { since = Date() } }
        .onChange(of: focus.visible) { _, open in
            if open { since = Date() } else if let s = since { seen += Date().timeIntervalSince(s); since = nil }
        }
    }
}

enum SceneTime {
    /// COOLHEAD_SNAPSHOT_SCENE_T: the moment every scene shows in a screenshot.
    static let snapshotT = moment("COOLHEAD_SNAPSHOT_SCENE_T")
    /// A screenshot's named moment, read strictly (SnapshotMoment): a mistyped one is said on standard error and ignored.
    static func moment(_ name: String, upTo: Double? = nil) -> Double? {
        let r = SnapshotMoment.parse(ProcessInfo.processInfo.environment[name], name: name, upTo: upTo)
        if let problem = r.problem { FileHandle.standardError.write(Data("Cool Head: \(problem).\n".utf8)) }
        return r.seconds
    }
    static let screenshot = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] != nil
    /// The moment to hold, or nil to run: a screenshot's moment, or the still one for a screenshot or Reduce motion.
    static func heldMoment(still: Double, reduceMotion: Bool) -> Double? {
        if screenshot { return snapshotT ?? still }
        return reduceMotion ? still : nil
    }
}

/// A charming view and its plain twin (docs/ANIMATION.md): the scene with Whimsy on, the plain twin with it off. The plain
/// twin is always laid out, hidden under the scene while Whimsy is on, so the scene takes exactly its room and switching
/// Whimsy never moves the page. While the scene shows, the plain twin is hidden from VoiceOver too, so the scene must carry
/// the words VoiceOver reads and hide its own drawing (each scene's view is `accessibilityHidden`).
@_spi(CoolHeadEditions) public struct Whimsical<Plain: View, Scene: View>: View {
    @AppStorage(Whimsy.key) private var on = false
    let plain: Plain
    let scene: Scene
    @_spi(CoolHeadEditions) public init(@ViewBuilder plain: () -> Plain, @ViewBuilder scene: () -> Scene) { self.plain = plain(); self.scene = scene() }

    @_spi(CoolHeadEditions) public var body: some View {
        if on { plain.hidden().accessibilityHidden(true).overlay { scene } } else { plain }
    }
}
