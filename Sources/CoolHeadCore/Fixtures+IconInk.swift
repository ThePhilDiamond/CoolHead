import AppKit

/// Checks for IconInk: on every light background, each badge's edge, the flame's edge, and the drops reach the 3:1 an
/// icon needs, and each edge is a darker shade of its own badge (so the color still says the level). Drawn, every
/// badge's edge reaches 3:1 at 1x and 2x, where at 1x the edge falls between pixels; and a drawing knows which it's in.
extension Fixture {
    static func iconInkSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconInkChecks(_ now: Date) -> [(String, Bool, String)] {
        let levels: [(Watcher.Level, String)] = [(.good, "green"), (.warning, "yellow"), (.issue, "red")]
        var parts: [(String, UInt32)] = levels.map { ("\($0.1) edge", IconInk.edgeOnLight($0.0)) }
        parts += levels.map { ("\($0.1) edge at 1x", IconInk.edgeOnLightAt1x($0.0)) }
        parts += [("flame edge", IconInk.flameEdgeOnLight), ("flame edge at 1x", IconInk.flameEdgeOnLightAt1x), ("drops", IconInk.iceOnLight)]
        var low: [String] = [], least = Double.infinity
        for (name, ink) in parts {
            for bg in IconInk.lightBackgrounds {
                let r = IconInk.contrast(ink, bg)
                least = min(least, r)
                if r < 3 { low.append("\(name) \(String(format: "%.2f", r)):1 on \(String(bg, radix: 16))") }
            }
        }
        // each edge a darker shade of its own badge: the same hue within 15 degrees, as the badge is drawn in the light look
        func hueAndBrightness(_ c: NSColor) -> (CGFloat, CGFloat) {
            var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            (c.usingColorSpace(.sRGB) ?? c).getHue(&h, saturation: &sat, brightness: &b, alpha: &a); return (h * 360, b)
        }
        var fills: [Watcher.Level: NSColor] = [:]
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            for l in levels { fills[l.0] = IconInk.badgeColor(l.0).usingColorSpace(.sRGB) }
        }
        // and the 1x edge a deeper shade of the same hue than the edge at 2x
        let shades = levels.filter { l in
            guard let f = fills[l.0] else { return false }
            let (eh, eb) = hueAndBrightness(IconInk.color(IconInk.edgeOnLight(l.0))), (fh, fb) = hueAndBrightness(f)
            let (sh, sb) = hueAndBrightness(IconInk.color(IconInk.edgeOnLightAt1x(l.0)))
            func hueDistance(_ a: CGFloat, _ b: CGFloat) -> CGFloat { let d = abs(a - b); return min(d, 360 - d) }
            return hueDistance(eh, fh) <= 15 && eb < fb && hueDistance(sh, fh) <= 15 && sb < eb
        }.count
        // the edge as drawn: a badge-sized circle in each level's color with its edge inside, at 1x and 2x on the light
        // menu bar's gray, off the pixel grid by half a point as the menu bar's badge is; along 72 rays from its middle,
        // the darkest pixel must reach 3:1 against the gray, so the edge holds all the way round
        func measureDrawnEdge(_ level: Watcher.Level, scale: Int) -> (least: Double, sawOnePixel: Bool, cutGap: Bool) {
            let px = 10 * scale, gray: UInt32 = 0xEDEDED
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return (0, false, false) }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
            ctx.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))     // points to pixels, as on a 1x or 2x display
            let onePixel = IconInk.drawingOnePixelPoints, gapHere = IconInk.cutsDropGapHere
            IconInk.color(gray).setFill(); NSRect(x: 0, y: 0, width: 10, height: 10).fill()
            let badge = NSBezierPath(ovalIn: NSRect(x: 1.5, y: 1.5, width: 6.5, height: 6.5))
            IconInk.badgeColor(level).setFill(); badge.fill()
            IconInk.strokeInside(badge, color: IconInk.color(IconInk.edgeOnLightHere(level)))     // as the menu bar icon draws it
            NSGraphicsContext.restoreGraphicsState()
            func hex(_ c: NSColor) -> UInt32 {
                let c = c.usingColorSpace(.sRGB) ?? c
                return UInt32(c.redComponent * 255) << 16 | UInt32(c.greenComponent * 255) << 8 | UInt32(c.blueComponent * 255)
            }
            var least = Double.infinity
            let mid = 4.75 * Double(scale)
            for k in 0..<72 {
                let a = Double(k) * .pi / 36
                var darkest: UInt32 = 0xFFFFFF     // the darkest pixel along the ray: least contrast with black
                var r = 1.0 * Double(scale)
                while r <= 4.25 * Double(scale) {
                    let x = Int(mid + cos(a) * r), y = Int(Double(px) - (mid + sin(a) * r))
                    if x >= 0, y >= 0, x < px, y < px, let c = rep.colorAt(x: x, y: y),
                       IconInk.contrast(hex(c), 0x000000) < IconInk.contrast(darkest, 0x000000) {
                        darkest = hex(c)
                    }
                    r += 0.1
                }
                least = min(least, IconInk.contrast(darkest, gray))
            }
            return (least, onePixel, gapHere)
        }
        var drawnLeast = Double.infinity, sizeRight = true
        for (level, name) in levels {
            for scale in [1, 2] {
                let (r, onePixel, gap) = measureDrawnEdge(level, scale: scale)
                drawnLeast = min(drawnLeast, r)
                if r < 3 { low.append("drawn \(name) edge \(String(format: "%.2f", r)):1 at \(scale)x") }
                if onePixel != (scale == 1) || gap != (scale == 2) { sizeRight = false }     // the gap only above 1x
            }
        }
        if !sizeRight { low.append("a drawing at 1x and 2x not told apart") }
        let ok = low.isEmpty && shades == levels.count
        let detail = ok ? "every edge and the drops 3:1 or more on light (least \(String(format: "%.2f", least)):1); each badge's edge as drawn, at 1x and 2x, \(String(format: "%.2f", drawnLeast)):1 or more all the way round; each edge a darker shade of its badge, deeper at 1x"
            : (low.isEmpty ? "" : "under 3:1: \(low.joined(separator: ", ")); ") + "edges that are their badge's shade: \(shades) of \(levels.count)"
        return [("icon-ink-on-light", ok, detail)]
    }
}
