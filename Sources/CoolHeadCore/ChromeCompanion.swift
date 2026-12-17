import AppKit
import Foundation

/// Cool Head for Chrome, the free extension that puts Chrome tabs to sleep (Extension/chrome). It works on its own; here
/// Cool Head offers it, on the welcome, on the Settings page, and among the memory card's options, and opens its page in
/// the Chrome Web Store. Linking it to Cool Head is done by another build's unit (see EditionUnit).
public enum ChromeCompanion {
    public static let name = "Cool Head for Chrome"
    /// What the memory card's option does, and what the extension is.
    public static let offer = "This opens its page in the Chrome Web Store. It puts Chrome tabs you do not use to sleep, and keeps awake the tabs you choose. It is free and works on its own. With Pro, it links to Cool Head, and cards like this one can sleep those tabs in one click."
    /// The line under its name on the Settings page and the welcome.
    public static let line = "Sleeps Chrome tabs you are not using. It is free and works on its own; linking it to Cool Head is part of Pro."
    /// Its page in the Chrome Web Store, where Add to Chrome installs it.
    public static let getPage = "https://chromewebstore.google.com/detail/pobnaljpjmpbpokcdbjpmlkdaljhhcfm"
    public static let chromeApp = "/Applications/Google Chrome.app"

    /// Whether the Chrome it is for is here: Google Chrome, in Applications. Always for screenshots that show it
    /// (COOLHEAD_SNAPSHOT_COMPANION).
    public static var hasChrome: Bool {
        ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_COMPANION"] != nil || FileManager.default.fileExists(atPath: chromeApp)
    }

    /// Opens its Chrome Web Store page in Chrome itself, since only Chrome can add it (another default browser would show
    /// the page without Add to Chrome); in the default browser if Chrome isn't where it usually is.
    public static func openStorePage() {
        guard let url = URL(string: getPage) else { return }
        let chrome = URL(fileURLWithPath: chromeApp)
        if FileManager.default.fileExists(atPath: chrome.path) {
            NSWorkspace.shared.open([url], withApplicationAt: chrome, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}
