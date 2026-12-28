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
        // a picture drawn for a view takes the view's look, contrast included, each of the four its own
        let combos = [(false, false), (true, false), (false, true), (true, true)]
        let drawn = combos.map { AppearanceChoice.drawing(dark: $0.0, highContrast: $0.1) }
        let drawnOK = drawn == [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]
        // and drawing in it gives text color for that look, whichever look is current around it
        func ink(_ name: NSAppearance.Name, around: NSAppearance.Name) -> CGFloat {
            var white: CGFloat = -1
            NSAppearance(named: around)?.performAsCurrentDrawingAppearance {
                NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
                    white = NSColor.labelColor.usingColorSpace(.deviceGray)?.whiteComponent ?? -1
                }
            }
            return white
        }
        let darkInk = ink(.darkAqua, around: .aqua), lightInk = ink(.aqua, around: .darkAqua)
        // a picture drawn in text color, shown inside the other look: its pixels are the picture's own look's text color
        func pictureWhiteness(_ name: NSAppearance.Name, around: NSAppearance.Name) -> CGFloat {
            let pic = AppearanceChoice.picture(size: NSSize(width: 4, height: 4), look: NSAppearance(named: name)) {
                NSColor.labelColor.setFill(); NSRect(x: 0, y: 0, width: 4, height: 4).fill()
            }
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4,
                                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return -1 }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
            NSAppearance(named: around)?.performAsCurrentDrawingAppearance { pic.draw(in: NSRect(x: 0, y: 0, width: 4, height: 4)) }
            NSGraphicsContext.restoreGraphicsState()
            return rep.colorAt(x: 2, y: 2)?.usingColorSpace(.deviceGray)?.whiteComponent ?? -1
        }
        let darkShown = pictureWhiteness(.darkAqua, around: .aqua), lightShown = pictureWhiteness(.aqua, around: .darkAqua)
        let inkOK = darkInk > 0.8 && lightInk >= 0 && lightInk < 0.2 && darkShown > 0.8 && lightShown >= 0 && lightShown < 0.2
        return [("appearance-choice", readOK && namesOK && AppearanceChoice.key == "appearance",
                 "read \(read.joined(separator: " ")); looks \(names.joined(separator: ", "))"),
                ("appearance-drawing-look", drawnOK && inkOK,
                 "drawn in \(drawn.map(\.rawValue).joined(separator: ", ")); text color dark \(String(format: "%.2f", darkInk)) inside light, light \(String(format: "%.2f", lightInk)) inside dark; pictures dark \(String(format: "%.2f", darkShown)) inside light, light \(String(format: "%.2f", lightShown)) inside dark (-1: not drawn)")]
    }
}
