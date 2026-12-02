import Foundation

/// The menu bar icon's colors where a light background needs more than the color itself (MenuIcon, in the app). On a
/// light menu bar or panel the badges' green and yellow, the ice-blue drops, and the flame's top fall well under the 3:1
/// that icons need (docs/BRAND.md), so in the light look each badge keeps its color and gets a firm edge in a dark shade
/// of it, the flame gets a dark red edge, and the drops a deeper blue. The dark look already passes and is unchanged.
/// Colors are sRGB, 0xRRGGBB.
public enum IconInk {
    /// The drops and puddle in the dark look, and in the light look.
    public static let ice: UInt32 = 0x59B8FF
    public static let iceOnLight: UInt32 = 0x2E7FE0
    /// The badges' fills, the same in both looks (green is macOS's systemGreen in light).
    public static func fill(_ level: Watcher.Level) -> UInt32 {
        switch level { case .good: return 0x34C759; case .warning: return 0xFFBD00; case .issue: return 0xFF3B30 }
    }
    /// The edge each badge gets in the light look: a dark shade of its own color, so the color still says the level.
    public static func edgeOnLight(_ level: Watcher.Level) -> UInt32 {
        switch level { case .good: return 0x1B6E2A; case .warning: return 0x7A5200; case .issue: return 0x8E1B14 }
    }
    public static let flameEdgeOnLight: UInt32 = 0x8E1B14
    /// The light backgrounds the icon is checked against: white, the light menu bar's gray (as in the screenshots), and
    /// macOS's light window color under the panel.
    public static let lightBackgrounds: [UInt32] = [0xFFFFFF, 0xEDEDED, 0xECECEC]

    /// WCAG 2.2 contrast ratio between two sRGB colors.
    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func lum(_ c: UInt32) -> Double {
            func ch(_ v: UInt32) -> Double { let s = Double(v) / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
            return 0.2126 * ch(c >> 16 & 255) + 0.7152 * ch(c >> 8 & 255) + 0.0722 * ch(c & 255)
        }
        let x = lum(a), y = lum(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
