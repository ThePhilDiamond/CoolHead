import Foundation

/// A job a unit of another build froze (see EditionUnit, `Watcher.hold`), or that an earlier Cool Head did. The app itself
/// pauses nothing, but always lets a job on this list carry on: when Cool Head quits and when it next starts, whichever
/// build that is, so nothing is ever left frozen.
public struct PausedJob: Codable, Identifiable {
    public var id: String { key }
    public let key: String
    public let pid: Int32
    public let start: Double?            // the process's start time, to be sure it's still the same process
    public let name: String
    public let reportSubject: String
    public let since: Date
}

/// A reminder to resume a sync app the person paused, written to a file, since pausing sync should be temporary. Cool
/// Head can't pause or resume the app itself; it opens it and reminds.
public struct SyncPause: Codable, Identifiable {
    public var id: String { name }
    public let name: String
    public let bundle: String
    public let until: Date
    public var reminded = false
    /// The sync app as a problem report may name it (see `CaseReport.publicName`).
    public var reportName: String { SyncPause.reportName(bundle) }
    public static func reportName(_ bundle: String?) -> String { CaseReport.publicName(bundle) ?? "a sync app" }
    /// The reminder as a report's line and as the start of its title.
    public func reportLine(due: Bool) -> String { (due ? "Time to resume syncing for " : "Syncing is paused for ") + reportName }
    public var reportDoing: String { "Pausing syncing for \(reportName)" }
}

/// The paused jobs and sync reminders, saved on this Mac with Cool Head's settings so a restart or an update doesn't
/// lose them. Nothing else is kept.
enum PauseStore {
    static func load<T: Decodable>(_ key: String) -> [T] {
        guard let d = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([T].self, from: d)) ?? []
    }
    static func save<T: Encodable>(_ items: [T], _ key: String) {
        if items.isEmpty { UserDefaults.standard.removeObject(forKey: key); return }
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: key)
    }
}

/// Cards that show only because a job uses a lot of battery power. They show until the person turns them off, on such a card;
/// after that, Settings offers to turn them back on. A card with another reason to show (heat, a game, a stuck job) still
/// shows, without the battery words.
public enum BatteryCards {
    public static let key = "batteryCardsOff"
    /// The selftest uses settings of its own.
    nonisolated(unsafe) static var defaults = UserDefaults.standard
    public static var off: Bool {
        get { defaults.bool(forKey: key) }
        set { if newValue { defaults.set(true, forKey: key) } else { defaults.removeObject(forKey: key) } }
    }
}
