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

    /// The look to draw a picture in for a view that is dark or light, with Increase contrast on or off: a picture drawn
    /// in text color (the menu bar icon's previews on the Settings page) takes the view's own look this way, never
    /// whichever look happens to be current while it draws, which is the window's look before a switch.
    public static func drawing(dark: Bool, highContrast: Bool) -> NSAppearance.Name {
        switch (dark, highContrast) {
        case (false, false): return .aqua
        case (true, false): return .darkAqua
        case (false, true): return .accessibilityHighContrastAqua
        case (true, true): return .accessibilityHighContrastDarkAqua
        }
    }
}
