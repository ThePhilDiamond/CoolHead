import AppKit

/// Appearance on the Settings page: System (the Mac's own light or dark), Light, or Dark, for the panel only (see Look
/// in the app). The right-click menu, About, and the folder choosers follow the Mac, and so does the menu bar icon: it's
/// drawn in the menu bar's text color, and the menu bar follows the Mac and its wallpaper.
public enum AppearanceChoice: String, CaseIterable {
    case system, light, dark

    /// Where it's kept in Cool Head's settings.
    public static let key = "appearance"

    /// Anything else stored (nothing yet, or a value another version left) is System.
    public init(stored: String?) { self = stored.flatMap(AppearanceChoice.init(rawValue:)) ?? .system }

    /// The look to give a window; nil, for System, lets it follow the Mac, and change when the Mac does.
    public var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    /// The look to draw a picture in for a view that is dark or light, with Increase contrast on or off (which changes
    /// the badges' green and red), so a picture in text color (the menu bar icon's previews, the Hardware page's
    /// snowflake) takes the view's own look rather than the look it happened to be drawn in first.
    /// A picture drawn by `draw` in `look`, whichever look is current when it draws; nil draws in the current one (the
    /// menu bar's, for the menu bar icon). NSImage keeps one drawing per look it was drawn in, so a picture drawn in no
    /// look of its own shows whichever look its view had first until something draws it again.
    public static func picture(size: NSSize, look: NSAppearance?, draw: @escaping () -> Void) -> NSImage {
        let img = NSImage(size: size, flipped: false) { _ in
            if let look { look.performAsCurrentDrawingAppearance(draw) } else { draw() }
            return true
        }
        img.isTemplate = false
        return img
    }

    public static func drawing(dark: Bool, highContrast: Bool) -> NSAppearance.Name {
        switch (dark, highContrast) {
        case (false, false): return .aqua
        case (true, false): return .darkAqua
        case (false, true): return .accessibilityHighContrastAqua
        case (true, true): return .accessibilityHighContrastDarkAqua
        }
    }
}
