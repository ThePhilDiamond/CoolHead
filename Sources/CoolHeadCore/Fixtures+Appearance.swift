import AppKit

/// Checks for Appearance on the Settings page (see AppearanceChoice).
extension Fixture {
    static func appearanceSamples(_ now: Date) -> [(String, Card)] { [] }

    static func appearanceChecks(_ now: Date) -> [(String, Bool, String)] {
        // nothing stored, or anything but the three values, is System; Light and Dark name macOS's own two looks
        let stored: [String?] = [nil, "", "Dark", "auto", "system", "light", "dark"]
        let read = stored.map { AppearanceChoice(stored: $0).rawValue }
        let readOK = read == ["system", "system", "system", "system", "system", "light", "dark"]
        let names = AppearanceChoice.allCases.map { $0.appearance?.name.rawValue ?? "follows the Mac" }
        let namesOK = AppearanceChoice.system.appearance == nil && AppearanceChoice.light.appearance?.name == .aqua
            && AppearanceChoice.dark.appearance?.name == .darkAqua
        return [("appearance-choice", readOK && namesOK && AppearanceChoice.key == "appearance",
                 "read \(read.joined(separator: " ")); looks \(names.joined(separator: ", "))")]
    }
}
