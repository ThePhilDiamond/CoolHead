import AppKit

/// Checks for IconInk: on every light background, each badge's edge, the flame's edge, and the drops reach the 3:1 an
/// icon needs, and each edge is a darker shade of its own badge (so the color still says the level).
extension Fixture {
    static func iconInkSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconInkChecks(_ now: Date) -> [(String, Bool, String)] {
        let levels: [(Watcher.Level, String)] = [(.good, "green"), (.warning, "yellow"), (.issue, "red")]
        var parts: [(String, UInt32)] = levels.map { ("\($0.1) edge", IconInk.edgeOnLight($0.0)) }
        parts += [("flame edge", IconInk.flameEdgeOnLight), ("drops", IconInk.iceOnLight)]
        var low: [String] = [], least = Double.infinity
        for (name, ink) in parts {
            for bg in IconInk.lightBackgrounds {
                let r = IconInk.contrast(ink, bg)
                least = min(least, r)
                if r < 3 { low.append("\(name) \(String(format: "%.2f", r)):1 on \(String(bg, radix: 16))") }
            }
        }
        // each edge a darker shade of its own badge: the same hue within 15 degrees, as the badge is drawn in the light look
        func hsb(_ c: NSColor) -> (CGFloat, CGFloat) {
            var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            (c.usingColorSpace(.sRGB) ?? c).getHue(&h, saturation: &sat, brightness: &b, alpha: &a); return (h * 360, b)
        }
        var fills: [Watcher.Level: NSColor] = [:]
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            for l in levels { fills[l.0] = IconInk.badgeColor(l.0).usingColorSpace(.sRGB) }
        }
        let shades = levels.filter { l in
            guard let f = fills[l.0] else { return false }
            let (eh, eb) = hsb(IconInk.color(IconInk.edgeOnLight(l.0))), (fh, fb) = hsb(f)
            let d = abs(eh - fh), apart = min(d, 360 - d)
            return apart <= 15 && eb < fb
        }.count
        // the edge as drawn: a badge-sized circle filled yellow (the weakest) with its edge inside, at 1x and 2x on the
        // light menu bar's gray; the pixel just inside the shape's rim must reach 3:1 against the gray
        func drawnEdge(scale: Int) -> Double {
            let px = 10 * scale
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return 0 }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
            ctx.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))     // points to pixels, as on a 1x or 2x display
            IconInk.color(0xEDEDED).setFill(); NSRect(x: 0, y: 0, width: 10, height: 10).fill()
            let badge = NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 7.5, height: 7.5))
            IconInk.badgeColor(.warning).setFill(); badge.fill()
            IconInk.strokeInside(badge, color: IconInk.color(IconInk.edgeOnLight(.warning)))
            NSGraphicsContext.restoreGraphicsState()
            // along the middle row, the first pixel from the left that is inside the circle
            let y = px / 2, x = Int((1.0 * Double(scale)).rounded(.up))
            guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return 0 }
            let v = UInt32(c.redComponent * 255) << 16 | UInt32(c.greenComponent * 255) << 8 | UInt32(c.blueComponent * 255)
            return IconInk.contrast(v, 0xEDEDED)
        }
        let at1 = drawnEdge(scale: 1), at2 = drawnEdge(scale: 2)
        if at1 < 3 { low.append("drawn edge \(String(format: "%.2f", at1)):1 at 1x") }
        if at2 < 3 { low.append("drawn edge \(String(format: "%.2f", at2)):1 at 2x") }
        let ok = low.isEmpty && shades == levels.count
        let detail = ok ? "every edge and the drops 3:1 or more on light (least \(String(format: "%.2f", least)):1); drawn yellow edge \(String(format: "%.2f", at1)):1 at 1x, \(String(format: "%.2f", at2)):1 at 2x; each edge a darker shade of its badge"
            : "under 3:1: \(low.joined(separator: ", ")); edges that are their badge's shade: \(shades) of \(levels.count)"
        return [("icon-ink-on-light", ok, detail)]
    }
}
