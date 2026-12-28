import SwiftUI
import AppKit
import QuartzCore
import CoolHeadCore

/// A scene moved by Core Animation (docs/ANIMATION.md): its layers built once for a size, a scale, and light or dark,
/// with the animations that move them, in the scene's own seconds. macOS's own drawing then moves them; the app does no
/// work per frame, where a Canvas redrawn each frame cost 2 to 5% of a core (drawing study, 1 to 2 December 2026).
@MainActor protocol LayerScene {
    /// Builds the scene into `root`, which is `size` and flipped (y grows down, as in Canvas); every animation's times are
    /// the scene's seconds, so one built late, after a resize or a change of light or dark, takes up where the last left off.
    func build(_ root: CALayer, size: CGSize, scale: CGFloat, dark: Bool)
}

/// A scene that moves by Core Animation while it can and is otherwise drawn still: in a screenshot it holds at
/// COOLHEAD_SNAPSHOT_SCENE_T, or its still moment, and with Reduce motion at its still moment, drawn once by `held`, which
/// draws from the same functions the layers move by; or at its own screenshot moment (`moment`) when one is set. While it moves, its seconds count only while the panel shows it
/// (`followsPanel`), as SceneClock's do; `from` is where its seconds start (the confetti, made a moment after the switch).
struct MovingScene<Scene: LayerScene, Held: View>: View {
    let still: Double
    let scene: Scene
    var followsPanel = true
    var from: Double = 0
    /// A screenshot moment named for this scene alone (the lake's COOLHEAD_SNAPSHOT_LAKE_T): held at it, ahead of
    /// COOLHEAD_SNAPSHOT_SCENE_T and Reduce motion, whenever it is set.
    var moment: Double? = nil
    @ViewBuilder let held: (Double) -> Held
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var focus = PanelFocus.shared

    var body: some View {
        if let t = moment ?? SceneTime.heldMoment(still: still, reduceMotion: reduceMotion) {
            held(t)
        } else {
            LayerSceneView(scene: scene, running: !followsPanel || focus.visible, from: from)
        }
    }
}

/// A scene's layers in a SwiftUI page, running or stopped, its seconds starting at `from`.
struct LayerSceneView<Scene: LayerScene>: NSViewRepresentable {
    let scene: Scene
    let running: Bool
    let from: Double
    func makeNSView(context: Context) -> SceneLayerView { SceneLayerView(scene: scene, from: from) }
    func updateNSView(_ v: SceneLayerView, context: Context) { v.run(running) }
}

/// The view that holds a scene's layers under one clock layer, whose own time is the scene's seconds. The clock's state,
/// its lifetime: it starts stopped at `from`; `run(true)` (the panel shows it) starts it from where it stopped, and
/// `run(false)` stops it there, so time the panel is closed is never counted; a rebuild (a new size, scale, or light or
/// dark) keeps the clock and replaces only what's under it. Nothing else reads or sets it.
final class SceneLayerView: NSView {
    private let scene: LayerScene
    private let clock = CALayer()
    /// What the layers were last built for, so they're built again only when one of these changes.
    private var builtFor: (size: CGSize, scale: CGFloat, dark: Bool)?
    /// How many times in a row a build came out with an empty still piece; back to 0 once one comes out whole.
    private var retries = 0

    init(scene: LayerScene, from: Double) {
        self.scene = scene
        super.init(frame: .zero)
        wantsLayer = true
        // a blur on a layer (the confetti's soft washes) needs Core Image filters on
        layerUsesCoreImageFilters = true
        // nothing drawn past the view's edges, as a Canvas draws nothing past its own (the confetti's pieces fly beyond)
        layer?.masksToBounds = true
        withoutFades { clock.speed = 0; clock.timeOffset = from; layer?.addSublayer(clock) }
    }
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    /// A scene is only a picture: clicks go through it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Starts or stops the scene's seconds where they are.
    func run(_ on: Bool) {
        withoutFades {
            if on, clock.speed == 0 {
                let seen = clock.timeOffset
                clock.speed = 1; clock.timeOffset = 0; clock.beginTime = 0
                clock.beginTime = clock.convertTime(CACurrentMediaTime(), from: nil) - seen
            } else if !on, clock.speed != 0 {
                let seen = clock.convertTime(CACurrentMediaTime(), from: nil)
                clock.speed = 0; clock.timeOffset = seen
            }
        }
    }

    override func layout() { super.layout(); rebuild() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); rebuild() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); rebuild() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); rebuild() }

    private func rebuild() {
        // built once it's in a window, at that window's scale (viewDidMoveToWindow brings it here)
        guard let window else { return }
        let size = bounds.size, scale = window.backingScaleFactor
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        guard size.width > 0, size.height > 0 else { return }
        if let b = builtFor, b.size == size, b.scale == scale, b.dark == dark { return }
        builtFor = (size, scale, dark)
        withoutFades {
            clock.frame = bounds
            clock.sublayers?.forEach { $0.removeFromSuperlayer() }
            clock.mask = nil
            scene.build(clock, size: size, scale: scale, dark: dark)
            // every layer drawn at the screen's scale, masks too, so lines and edges stay sharp on a Retina screen
            func sharpen(_ l: CALayer) { l.contentsScale = scale; l.mask.map(sharpen); l.sublayers?.forEach(sharpen) }
            clock.sublayers?.forEach(sharpen)
        }
        // a still piece macOS couldn't draw (its image empty) is drawn again at the next turn, not left blank
        // (up to three times, so a piece that never draws can't keep the app busy)
        let unfinished = Self.unfinished(clock)
        if unfinished, retries < 3 { retries += 1; builtFor = nil; DispatchQueue.main.async { [weak self] in self?.rebuild() } }
        else {
            if unfinished { FileHandle.standardError.write(Data("Cool Head: part of an animation could not be drawn at \(Int(size.width)) by \(Int(size.height)) points after \(retries + 1) tries; it is left out.\n".utf8)) }
            retries = 0
        }
    }

    /// Whether any still piece in the scene came out without its picture.
    private static func unfinished(_ l: CALayer) -> Bool {
        (l.name == SceneLayers.stillName && l.contents == nil) || (l.sublayers ?? []).contains(where: unfinished)
    }

    /// Changes layers without macOS's own implicit fades.
    private func withoutFades(_ change: () -> Void) {
        CATransaction.begin(); CATransaction.setDisableActions(true); change(); CATransaction.commit()
    }
}

/// Helpers for building scenes' layers.
@MainActor enum SceneLayers {
    /// A layer showing a still drawing, drawn once at the screen's scale.
    static func image(size: CGSize, scale: CGFloat, _ draw: @escaping (inout GraphicsContext, CGSize) -> Void) -> CALayer {
        let l = CALayer()
        l.frame = CGRect(origin: .zero, size: size); l.contentsScale = scale; l.contents = picture(size: size, scale: scale, draw); l.name = stillName
        return l
    }
    /// A drawing as a picture at the screen's scale, or nil if macOS couldn't draw it.
    static func picture(size: CGSize, scale: CGFloat, _ draw: @escaping (inout GraphicsContext, CGSize) -> Void) -> CGImage? {
        let r = ImageRenderer(content: Canvas { c, s in draw(&c, s) }.frame(width: size.width, height: size.height))
        r.scale = scale
        return r.cgImage
    }
    /// The name every still piece's layer carries, so a view can tell one that came out empty.
    static let stillName = "still"

    /// A shape layer for a path from a drawing kit, filled and stroked as the kit's Canvas would.
    static func shape(_ path: Path, fill: Color? = nil, stroke: Color? = nil, width: Double = 1, roundJoin: Bool = true) -> CAShapeLayer {
        let l = CAShapeLayer()
        l.path = path.cgPath
        l.fillColor = fill.map { NSColor($0).cgColor }
        l.strokeColor = stroke.map { NSColor($0).cgColor }
        l.lineWidth = width
        l.lineCap = .round
        l.lineJoin = roundJoin ? .round : .miter
        return l
    }

    /// The soft edges the scenes share: fading in from the top over `top` of the height, at both sides over `sides` of the
    /// width, and out at the bottom over `bottom` of the height (none unless asked), as the drawn scenes' masks do. Returns
    /// the layer to build the scene in.
    static func fades(_ root: CALayer, top: Double, sides: Double, bottom: Double = 0) -> CALayer {
        let across = CAGradientLayer()
        across.frame = root.bounds; across.startPoint = CGPoint(x: 0, y: 0.5); across.endPoint = CGPoint(x: 1, y: 0.5)
        across.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        across.locations = [0, NSNumber(value: sides), NSNumber(value: 1 - sides), 1]
        root.mask = across
        let inner = CALayer(); inner.frame = root.bounds; root.addSublayer(inner)
        let down = CAGradientLayer()
        down.frame = inner.bounds; down.startPoint = CGPoint(x: 0.5, y: 0); down.endPoint = CGPoint(x: 0.5, y: 1)
        down.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, (bottom > 0 ? NSColor.clear : NSColor.black).cgColor]
        down.locations = [0, NSNumber(value: top), NSNumber(value: 1 - bottom), 1]
        inner.mask = down
        return inner
    }

    /// A begin time in the scene's seconds: never exactly 0, which Core Animation takes to mean "now".
    static func beginTime(_ t: Double) -> CFTimeInterval { max(t, 1e-6) }

    /// `keyPath` through `values`, evenly spaced over `period` seconds from the scene's start, straight between them, and
    /// then over again (with `repeats`) or held at the last.
    static func keyframes(_ keyPath: String, period: Double, values: [Any], repeats: Bool = true) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: keyPath)
        a.values = values; a.duration = period; a.calculationMode = .linear; a.beginTime = beginTime(0)
        if repeats { a.repeatCount = .infinity } else { a.fillMode = .both }
        return keepWhenDone(a)
    }

    /// A flipbook: `pages` shown in turn, evenly over `period` seconds from the scene's start, each held until the next
    /// (never blended), then over again.
    static func pages(_ pages: [CGImage], period: Double) -> CAKeyframeAnimation {
        let a = keyframes("contents", period: period, values: pages)
        // held, not blended: with no times given, Core Animation holds page k from k/n of the period until (k + 1)/n
        a.calculationMode = .discrete
        return a
    }

    /// `keyPath` sliding steadily from `from` to `to` every `period` seconds, then starting over, `phase` seconds into its
    /// period at the scene's start.
    static func slide(_ keyPath: String, from: Double, to: Double, period: Double, phase: Double) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: keyPath)
        a.fromValue = from; a.toValue = to; a.duration = period; a.repeatCount = .infinity
        a.timeOffset = phase; a.beginTime = beginTime(0)
        return keepWhenDone(a)
    }

    /// A layer's opacity gathering over the first quarter of `period`, holding, and melting away over the last
    /// (WindRule.fadeInOut), then over again, `phase` seconds into its period at the scene's start. Keys at every eighth
    /// give the straight-lined fade exactly.
    static func fades(period: Double, phase: Double) -> CAKeyframeAnimation {
        let a = keyframes("opacity", period: period, values: (0...8).map { WindRule.fadeInOut(Double($0) / 8) })
        a.timeOffset = phase
        return a
    }

    /// An animation Core Animation keeps on its layer. Left to itself it removes an animation it takes to be over, and
    /// a scene built while its clock is stopped (speed 0: the panel closed) looks over to it, endless ones included, so
    /// the scene would never move. Every scene animation goes through here.
    static func keepWhenDone<A: CAAnimation>(_ a: A) -> A { a.isRemovedOnCompletion = false; return a }
}
