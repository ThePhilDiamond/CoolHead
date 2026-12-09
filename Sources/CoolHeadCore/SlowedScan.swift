import Foundation

/// A look, on request, for programs of yours at background priority that Cool Head has no record of slowing. It only
/// reports: nothing is changed unless you press Undo on one. A scan can't tell who slowed a program: another app, macOS
/// itself, a Terminal command (`taskpolicy -b -p`), and Cool Head after its record was lost look the same, and some
/// programs are meant to run this way (macOS runs its own housekeeping at background priority). So each is described as
/// slowed by something, never as slowed by Cool Head.
///
/// Lifetime: nothing is kept. Each scan reads the processes as they are, against what Cool Head holds now (its lines, an
/// app's tools, what started under them, and the record on disk), and the answer is dropped when the list is.
///
/// Limits: a program that has only just started reads as normal priority however slow it will be, and so isn't found
/// until a scan after it has settled; programs of other users, and Cool Head itself, are never listed.
public enum SlowedScan {
    public struct Found: Equatable {
        public let pid: pid_t
        /// When it started, as seconds since 1970, so Undo only acts on this program and not another given its number.
        public let start: Double
        public let name: String
    }

    /// Your programs at background priority (`slow`, by default the scheduling priority at or below the background band)
    /// that are not in `known` (number and start time), other than `me`. Oldest number first.
    public static func find(known: [(pid: pid_t, start: Double)], me: pid_t = getpid(), uid: uid_t = getuid(),
                            pids: [pid_t] = Proc.allPIDs(), isSlow: (pid_t) -> Bool = { (Proc.schedulingPriority($0) ?? 99) <= 4 }) -> [Found] {
        pids.sorted().compactMap { p -> Found? in
            guard p != me, p > 1, let b = Proc.bsd(p), b.uid == uid, isSlow(p) else { return nil }
            let st = b.start.timeIntervalSince1970
            guard !known.contains(where: { $0.pid == p && abs($0.start - st) < 1 }) else { return nil }
            return Found(pid: p, start: st, name: b.name.isEmpty ? "A program" : b.name)
        }
    }

    /// The headline of one program's line in the panel, and the words under it.
    public static func title(_ f: Found) -> String { "\(f.name) is running slowed by something" }
    public static let detail = "Cool Head has no record of slowing it. Another app, macOS, or a command could have. Some programs are meant to run this way. Undo sets just this one back to full speed."
    /// The words for the check's result when no program was found, and under the button before and after it.
    public static let before = "Looks for programs running slowly that Cool Head did not slow. Changes nothing until you press Undo."
    public static let none = "No programs are running slowed that Cool Head does not know about"
    public static let noneDetail = "A program that has only just started can take a moment to show."

    /// What one line of the report says.
    public static func words(_ f: Found) -> String {
        "\(f.name) is running slowed by something (Cool Head has no record of slowing it). Some programs are meant to run this way; Undo sets just this one back to full speed."
    }
}
