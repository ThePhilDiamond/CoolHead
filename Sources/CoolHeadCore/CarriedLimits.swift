import Foundation

/// What Cool Head holds for now but keeps no rule for, carried across its own restart: an update it installs, which
/// quits and opens it again. Each lasts only until what it holds quits, and Cool Head lifts every limit when it quits
/// (CPULimiting.removeAll), so it is saved then and put back at the next launch, only on the same process. A plain Quit
/// carries nothing (Watcher.beforeQuit):
///
/// - Run it cooler, and a CPU limit, set once from a card: the line at the top of the panel, with no rule.
/// - A rule switched to This once (Watcher's `onceRules`): it applies again, at its level, until the processes running
///   when it was switched have all quit, as before the restart.
/// - A rule at full speed for now (Speed up for now): it stays at full speed until those processes quit.
/// - What a rule had slowed (its lines): back as the rule's own line, at the rule's level now, while the rule still
///   applies, so the samples after the restart manage it as before; set back to full speed when the rule has ended (This
///   once, its first processes quit while Cool Head was off), or is for the app in front, as the next sample would.
///
/// A process is known by its number and its start time, so a number macOS has given to another program since is never
/// taken for it. One whose start time wasn't known isn't carried, as it couldn't be told from another.
///
/// Kept beside the rules (Trust.defaults: the app's own settings, the selftest's throwaway set), read once at launch and
/// removed as it is read, so a later crash can never put back what was carried before.
public struct CarriedLimits: Codable, Equatable {
    /// Run it cooler, or a limit, set once from a card.
    public struct Item: Codable, Equatable {
        /// The key its line and its limit have (Watcher.key), kept as it was so the two still match.
        public var key: String
        public var pid: Int32
        public var start: Double
        public var name: String
        public var reportSubject: String
        public var since: Date
        public var before: Int?
        public var after: Int?
        public var trustKey: String?
        /// Its CPU limit (CPUCap.Level's stored name), or nil when it only runs cooler.
        public var level: String?
    }
    /// A rule switched to This once: its name, level, the processes running then (Watcher.Ruled.id, number and start
    /// time), and its dates (RuleDates), put back if it is set to Every time again.
    public struct Once: Codable, Equatable {
        public var rule: String
        public var name: String
        public var level: String?
        public var running: [String]
        public var dates: RuleDates.Entry?
    }
    /// A rule at full speed for now: the processes running then, and when.
    public struct SpedUp: Codable, Equatable {
        public var rule: String
        public var running: [String]
        public var at: Date
    }
    /// A process a rule had slowed: its line's key (Watcher.Ruled.id), number, start time, rule, name, and since. Its
    /// level is the rule's, read again at launch, so it isn't kept here.
    public struct RuleLine: Codable, Equatable {
        public var key: String
        public var pid: Int32
        public var start: Double
        public var rule: String
        public var name: String
        public var since: Date
    }
    public var items: [Item] = []
    public var once: [Once] = []
    public var spedUp: [SpedUp] = []
    public var ruled: [RuleLine] = []
    /// How many saved entries couldn't be read (one entry, or the whole copy as 1), so the launch can say so; never saved.
    public var unread = 0

    enum CodingKeys: String, CodingKey { case items, once, spedUp, ruled }

    public init() {}
    /// Read leniently, as an update reads what the version before it saved: a list missing from the saved copy is
    /// empty, and an entry that can't be read is left out and counted (`unread`), rather than the whole copy dropped. A
    /// field added later must be optional, so an older copy still reads (the selftest decodes a copy in today's format,
    /// written out by hand, to hold this format to it).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func list<T: Decodable>(_ key: CodingKeys) throws -> [T] {
            let all = try c.decodeIfPresent([Lenient<T>].self, forKey: key) ?? []
            unread += all.filter { $0.value == nil }.count
            return all.compactMap(\.value)
        }
        items = try list(.items)
        once = try list(.once)
        spedUp = try list(.spedUp)
        ruled = try list(.ruled)
    }
    /// One entry of a list, or nil when it can't be read.
    struct Lenient<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
    public var isEmpty: Bool { items.isEmpty && once.isEmpty && spedUp.isEmpty && ruled.isEmpty }

    static let defaultsKey = "carriedAcrossRestart"

    /// Saved at a quit to open again; nothing to carry, or a plain Quit, removes what an earlier quit saved.
    public static func save(_ c: CarriedLimits) {
        guard !c.isEmpty, let data = try? JSONEncoder().encode(c) else { Trust.defaults.removeObject(forKey: defaultsKey); return }
        Trust.defaults.set(data, forKey: defaultsKey)
    }

    /// Read at launch, and removed: carried once. What can't be read is dropped, so nothing is put back by mistake, and
    /// counted (`unread`), so the launch says so.
    public static func take() -> CarriedLimits {
        defer { Trust.defaults.removeObject(forKey: defaultsKey) }
        guard let data = Trust.defaults.data(forKey: defaultsKey) else { return CarriedLimits() }
        if let c = try? JSONDecoder().decode(CarriedLimits.self, from: data) { return c }
        var none = CarriedLimits(); none.unread = 1
        return none
    }

    /// Whether the process with this number is the one that started then: within a second, as Watcher.sameProcess
    /// allows, since a card's start time and the kernel's may be read with different precision.
    static func same(_ pid: Int32, start: Double) -> Bool {
        guard pid > 0, let b = Proc.bsd(pid) else { return false }
        return abs(b.start.timeIntervalSince1970 - start) < 1
    }

    /// Whether the process a Watcher.Ruled id ("number-start time") names is still running: the id that process has now,
    /// written as Watcher.Ruled writes it, is this one exactly, as the samples after the restart compare it (applyRules).
    /// An id that doesn't read as one, or one with no start time ("number-0"), is never taken for a running process.
    static func running(_ id: String) -> Bool { ruled(id, key: "") != nil }
    /// The running process an id names, as a sample would find it for this rule (`key`); nil when it isn't running.
    static func ruled(_ id: String, key: String) -> Watcher.Ruled? {
        guard let dash = id.firstIndex(of: "-"), let pid = Int32(id[..<dash]), pid > 0, let b = Proc.bsd(pid) else { return nil }
        let r = Watcher.Ruled(pid: pid, start: b.start, key: key)
        return r.id == id ? r : nil
    }
}
