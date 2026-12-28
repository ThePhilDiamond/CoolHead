import AppKit

/// The menu bar icon's colors where a light background needs more than the color itself (MenuIcon, in the app). On a
/// light menu bar or panel the badges' green and yellow, the ice-blue drops, and the flame's top fall well under the 3:1
/// that icons need (docs/BRAND.md), so in the light look each badge keeps its color and gets a firm edge in a dark shade
/// of it, the flame gets a dark red edge, and the drops a deeper blue. Each edge is drawn inside its shape, so it never
/// reaches past the shape (the icon's 20 by 18 bounds, and the ring cleared around the badge, stay as they were) and on a
/// 1x display, where a point is one pixel, it takes a deeper shade (edgeOnLightAt1x). The dark look already passes and is unchanged. Colors are sRGB, 0xRRGGBB.
public enum IconInk {
    /// The drops and puddle in the dark look, and in the light look.
    public static let ice: UInt32 = 0x59B8FF
    public static let iceOnLight: UInt32 = 0x1F6FD0
    /// The badges' fills, in both looks: macOS's green and red, and a deeper, more vivid yellow than macOS's systemYellow,
    /// which looks pale on a light menu bar. The menu bar icon and the panel's status marks use these.
    public static func badgeColor(_ level: Watcher.Level) -> NSColor {
        switch level {
        case .good: return .systemGreen
        case .warning: return NSColor(srgbRed: 1.0, green: 0.74, blue: 0.0, alpha: 1)
        case .issue: return .systemRed
        }
    }
    /// The edge each badge gets in the light look: a dark shade of its own color, so the color still says the level.
    public static func edgeOnLight(_ level: Watcher.Level) -> UInt32 {
        switch level { case .good: return 0x1B6E2A; case .warning: return 0x7A5200; case .issue: return 0x8E1B14 }
    }
    public static let flameEdgeOnLight: UInt32 = 0x8E1B14
    /// Where one point is one pixel (a display at 1x, as Cool Head for Chrome's 16-pixel icon is), an edge seldom lines
    /// up with the pixels: it spreads over two, each at part strength, and the lighter shades fell under 3:1 there (the
    /// green badge's edge measured 2.6:1 on a 1x menu bar, the yellow's 2.8:1 at Chrome's 16 pixels). So at 1x each
    /// edge is a much deeper shade of the same color, still the same width, so the badge keeps as much of its color.
    public static func edgeOnLightAt1x(_ level: Watcher.Level) -> UInt32 {
        switch level { case .good: return 0x0B3D18; case .warning: return 0x3D2900; case .issue: return 0x5C0F0A }
    }
    public static let flameEdgeOnLightAt1x: UInt32 = 0x5C0F0A
    /// The badge's edge and the flame's edge for the drawing under way, chosen from its own pixels as it draws: the menu
    /// bar icon draws with these, and the selftest draws with them too, so the choice can't come apart from what it checks.
    public static func edgeOnLightHere(_ level: Watcher.Level) -> UInt32 {
        drawingOnePixelPoints ? edgeOnLightAt1x(level) : edgeOnLight(level)
    }
    public static var flameEdgeOnLightHere: UInt32 { drawingOnePixelPoints ? flameEdgeOnLightAt1x : flameEdgeOnLight }
    /// Whether the drawing under way cuts the gap around the drops (see dropGap).
    public static var cutsDropGapHere: Bool { !drawingOnePixelPoints }
    /// Whether the current drawing puts one pixel or fewer on each point: a 1x display, or a picture drawn at 1x. Checked
    /// as it draws, since an icon is drawn again for each display it's shown on.
    public static var drawingOnePixelPoints: Bool {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let t = ctx.userSpaceToDeviceSpaceTransform
        return hypot(t.a, t.b) < 1.5
    }
    /// Where a point is more than one pixel (Retina displays, Chrome's 32-pixel icon), a clear gap this wide is cut around
    /// the drops and puddle, so the blue stands apart from the snowflake's arms, as the badge has a clear ring. At 1x it
    /// would be under a pixel and only blur the arms' tips, so it isn't cut there.
    public static let dropGap: CGFloat = 0.6
    /// How wide each edge is, inside its shape.
    public static let edgeWidth: CGFloat = 1.25
    /// The light backgrounds the icon is checked against: white, the light menu bar's gray (as in the screenshots), macOS's
    /// light window color under the panel, and a mid-light gray for a translucent light menu bar over a darker wallpaper.
    public static let lightBackgrounds: [UInt32] = [0xFFFFFF, 0xEDEDED, 0xECECEC, 0xD0D0D0]

    public static func color(_ c: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1)
    }

    /// Draws `path`'s edge inside the shape only, `width` wide, with round joins, leaving the path's own settings as they were.
    public static func strokeInside(_ path: NSBezierPath, color: NSColor, width: CGFloat = edgeWidth) {
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let w = path.lineWidth, join = path.lineJoinStyle
        color.setStroke(); path.lineWidth = width * 2; path.lineJoinStyle = .round; path.stroke()
        path.lineWidth = w; path.lineJoinStyle = join
        NSGraphicsContext.restoreGraphicsState()
    }

    /// WCAG 2.2 contrast ratio between two sRGB colors.
    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ c: UInt32) -> Double {
            func linearChannel(_ v: UInt32) -> Double { let s = Double(v) / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
            return 0.2126 * linearChannel(c >> 16 & 255) + 0.7152 * linearChannel(c >> 8 & 255) + 0.0722 * linearChannel(c & 255)
        }
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
