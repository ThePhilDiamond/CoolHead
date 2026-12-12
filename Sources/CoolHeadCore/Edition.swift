import Foundation
import os

/// Which build of Cool Head this is: where its links go and where it looks for updates. A build passes its edition to
/// the app when it starts (CoolHeadLaunch.run); the build this repository makes starts as `free`, which holds the
/// addresses and the update key Cool Head has always used. Only the launcher (before the app starts) and the selftest set it.
public struct Edition: Sendable, Equatable {
    /// The repository's page, linked from About.
    public let repository: URL
    /// The page of GitHub's new-issue form, which Report a problem and Send this case fill in.
    public let newIssue: URL
    /// The terms of use, linked from About.
    public let terms: URL
    /// Every version's notes, linked from What's new.
    public let notes: URL
    /// Where the updater looks for the latest release, and the key its downloads must be signed with.
    public let updates: Updates
    /// Whether this build is Cool Head Pro. The build this repository makes is not: it starts as `free`, so `pro` is false,
    /// and only the Pro build's launcher sets it. What is Pro's asks it (`EarlierToday.section`), so nothing else decides it.
    public let pro: Bool

    public struct Updates: Sendable, Equatable {
        /// The latest release, as GitHub's API describes it.
        public let latest: URL
        /// The public half of the update-signing key (docs/UPDATES.md). Changing it means older copies can't verify
        /// newer updates, so it changes only if the private key is lost or exposed.
        public let publicKey: String

        public init(latest: URL, publicKey: String) {
            self.latest = latest
            self.publicKey = publicKey
        }
    }

    public init(repository: URL, newIssue: URL, terms: URL, notes: URL, updates: Updates, pro: Bool = false) {
        self.repository = repository
        self.newIssue = newIssue
        self.terms = terms
        self.notes = notes
        self.updates = updates
        self.pro = pro
    }

    /// The build this repository makes.
    public static let free = Edition(
        repository: URL(string: "https://github.com/ThePhilDiamond/SnowSquirrel")!,
        newIssue: URL(string: "https://github.com/ThePhilDiamond/SnowSquirrel/issues/new")!,
        terms: URL(string: "https://github.com/ThePhilDiamond/SnowSquirrel/blob/main/TERMS.md")!,
        notes: URL(string: "https://github.com/ThePhilDiamond/SnowSquirrel/blob/main/CHANGELOG.md")!,
        updates: Updates(latest: URL(string: "https://api.github.com/repos/ThePhilDiamond/SnowSquirrel/releases/latest")!,
                         publicKey: "SGry6+624YcbH/CXiGNnZZv/iGwlkWfqjqCxg3JbNI8="))

    /// Held behind a lock, because the edition is read from the main thread and from the updater's tasks.
    private static let started = OSAllocatedUnfairLock(initialState: Edition.free)

    /// The edition this copy started as: `free` unless the launcher passed another before the app started.
    public static var current: Edition { started.withLock { $0 } }

    /// Sets the edition. Called by CoolHeadLaunch.run before the app starts, and by the selftest, which puts `free` back
    /// within the same check.
    public static func start(as edition: Edition) { started.withLock { $0 = edition } }

    /// The repository's address as About shows it: host and path, without the scheme.
    public var repositoryName: String { (repository.host ?? "") + repository.path }
}
