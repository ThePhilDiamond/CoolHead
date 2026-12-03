@_spi(CoolHeadEditions) import CoolHeadCore
import SwiftUI

/// How a build starts Cool Head. The app's code is a library (CoolHeadAppKit) so that a build can start it with more
/// added; the free build's launcher (Sources/CoolHeadAppLauncher) starts it with nothing added, as Cool Head always
/// started.
public enum CoolHeadLaunch {
    /// Starts the app as this edition (where its links go and where it looks for updates) and runs until it quits, as
    /// a SwiftUI app's own starting point would. The free build's launcher calls this, with no units.
    @MainActor public static func run(as edition: Edition = .free) {
        run(as: edition, units: [])
    }

    /// Starts the app as this edition with these units joined (see EditionUnit), for another of Cool Head's builds.
    @_spi(CoolHeadEditions) @MainActor public static func run(as edition: Edition, units: [any EditionUnit]) {
        Edition.start(as: edition)
        Units.start(units)
        CoolHeadApp.main()
    }
}
