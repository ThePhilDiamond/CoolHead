import SwiftUI

/// How a build starts Cool Head. The app's code is a library (CoolHeadAppKit) so that a build can start it with more
/// added; the free build's launcher (Sources/CoolHeadAppLauncher) starts it with nothing added, as Cool Head always
/// started.
public enum CoolHeadLaunch {
    /// Starts the app and runs until it quits, as a SwiftUI app's own starting point would.
    @MainActor public static func run() {
        CoolHeadApp.main()
    }
}
