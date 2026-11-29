import AppKit

/// Appearance on the Settings page: System (the Mac's own light or dark), Light, or Dark, for Cool Head's own windows
/// only (the panel, About, the right-click menu, and the folder choosers; see Look in the app). The menu bar icon
/// isn't one of them: it's drawn in the menu bar's text color, and the menu bar follows the Mac and its wallpaper.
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
}
