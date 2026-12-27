import Foundation

/// What Cool Head has put at background priority, process by process, so that when it ends by a crash or a force quit
/// its next launch sets back what nothing else would (Watcher.recoverSlowed). Background priority outlasts Cool Head,
/// and after a crash no line is left in the panel to undo it. The siblings: the CPU limiter keeps what it stopped (CPULimitRecord.recover),
/// and ToolsCooler an app's tools run cooler, each for the same reason.
///
/// Lifetime:
/// - Written by the Watcher, on the main thread, from its lines (`cooled`) each time they or its This once rules change,
///   only when what it would write differs from what it last wrote.
/// - At a plain Quit, rewritten to hold only what stored rules slowed, since the quit sets the rest back to full speed.
///   A quit to open again leaves it as it is; the copy that quit carries (CarriedLimits) decides those processes.
/// - A `lifted` or `child` entry is written when Watcher notes one (`setBackAlone`, `inheritedSlow`) and removed when it
///   is set back, ends, or is dropped, by the same rule (every change of those writes the record).
/// - At launch, read before what a quit to open again carried is put back, then written afresh from the lines that came
///   back, so nothing in it is acted on twice.
///
/// Kept beside the rules (Trust.defaults: the app's own settings, the selftest's throwaway set). A process is known by its
/// number and start time (CarriedLimits.same), so a number macOS has given another program since is never touched; a
/// line with no start time isn't kept, as it couldn't be told from another.
public enum SlowedRecord {
    /// Where its slowing came from, which decides what the launch does with it: one set from a card, or slowed by a rule
    /// switched to This once, is set back to full speed, since its line doesn't come back; one a stored rule slowed comes
    /// back as the rule's line, unless the rule wouldn't keep it slowed now (it has gone, is for the app in front, or the
    /// process is on the protected list now).
    ///
    /// Two kinds are not a program Cool Head slowed itself. `lifted`: a program a rule slowed, at full speed for now (its
    /// app is in front, or it was sped up), whose children, started while it was slowed, are still slow; it is kept so
    /// they are set back when the rule ends, as Watcher's `setBackAlone` does in memory. `child`: a program that started
    /// under a slowed one and inherited the slower speed, kept by its own number and start time (and its root's), so it is
    /// set back even after its parent has ended.
    public enum From: String, Codable { case card, once, rule, lifted, child }

    public struct Entry: Codable, Equatable {
        /// Its line's key (Watcher.key, or Watcher.Ruled.id), kept as it was, so a stored rule's line comes back the same.
        public var key: String
        public var pid: Int32
        public var start: Double
        public var from: From
        /// The rule that slowed it (its key), for one slowed by a rule, This once or stored; nil for a card's.
        public var rule: String?
        /// When its line began, so a stored rule's line comes back from then.
        public var since: Date
        /// For a `child`: the slowed program it started under (number and start time), so it is only kept while that one
        /// is. Nil for every other kind, and in a record written before this existed.
        public var root: Int32? = nil
        public var rootStart: Double? = nil
    }

    static let defaultsKey = "slowedAtBackground"

    /// An empty record removes what was saved.
    static func save(_ entries: [Entry]) {
        guard !entries.isEmpty, let data = try? JSONEncoder().encode(entries) else { Trust.defaults.removeObject(forKey: defaultsKey); return }
        Trust.defaults.set(data, forKey: defaultsKey)
    }

    static let unreadKey = "slowedAtBackground.unread"

    /// Keeps a copy of a record (or part of one) that couldn't be read, once, since the launch writes the record afresh
    /// and would erase it: a newer version's entries after a downgrade, or a damaged file, are then still there to look at.
    static func keepUnread() {
        guard let data = Trust.defaults.data(forKey: defaultsKey), Trust.defaults.data(forKey: unreadKey) == nil else { return }
        Trust.defaults.set(data, forKey: unreadKey)
    }

    /// Every entry that can be read, how many couldn't (an entry of a kind a later version added, say), and whether the
    /// record could be read at all, so the launch can say so. What can't be read is left as it is: nothing is set back by
    /// mistake.
    static func load() -> (entries: [Entry], unread: Int, readable: Bool) {
        guard let data = Trust.defaults.data(forKey: defaultsKey) else { return ([], 0, true) }
        guard let all = try? JSONDecoder().decode([CarriedLimits.Lenient<Entry>].self, from: data) else { return ([], 0, false) }
        return (all.compactMap(\.value), all.filter { $0.value == nil }.count, true)
    }
}
