import Foundation

/// A look, on request, for programs of yours that were probably left running (Stranded.listed): started by something that
/// has since closed, with nothing connected to them. Pro only, and report only: nothing is changed unless you press Stop it on
/// one, and then only that program. It says "looks left running", never that it is certain (the rule's own limits are in
/// Stranded).
///
/// Lifetime: nothing is kept. Each scan reads the programs as they are, and the answer is dropped when the list is.
///
/// Limits: a program is read for about a fifth of a second (all at once, so a check takes several seconds), so a busy program that happens to rest at that moment reads as
/// quiet (it is then judged on its age, in the Settings list, rather than its cost); programs of other users and Cool Head
/// itself are never listed; and how often a quiet program wakes is not read yet, so the list does not say it.
public enum StrandedScan {
    public struct Found: Equatable {
        public let pid: pid_t
        /// When it started, as seconds since 1970, so Stop it only acts on this program and not another given its number.
        public let start: Double
        public let name: String
        /// What its line calls it: the script it runs when it runs one (three `node` programs differ by script), else its name.
        public let label: String
        public let verdict: Stranded.Verdict
        /// Whether it has a file open for writing, which Stop it may leave unfinished.
        public let writing: Bool
    }

    /// Your orphaned programs (started by something that has gone: parent launchd) that the list's rule finds, oldest first.
    /// `gather` reads one program (a test swaps in its own); the programs are read at the same time, since each read waits.
    public static func find(pids: [pid_t] = Proc.allPIDs(), me: pid_t = getpid(), uid: uid_t = getuid(), now: Date = Date(),
                            limits: Stranded.Limits = Stranded.Limits(),
                            owner: (pid_t) -> (uid: uid_t, ppid: pid_t)? = { Proc.bsd($0).map { (uid: $0.uid, ppid: $0.ppid) } },
                            gather: (pid_t, Bool) -> Evidence? = { Evidence.gather(pid: $0, interval: 0.2, readFiles: $1) }) -> [Found] {
        let candidates = pids.filter { p in
            guard p != me, p > 1, let o = owner(p) else { return false }
            return o.uid == uid && o.ppid == 1
        }
        var found: [Found] = []
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: candidates.count) { i in
            // a first look touches no file of the program's; only one that passes it is read again with its open files (so Cool Head
            // does not open files in Documents or Desktop for programs that are not suspects)
            guard let first = gather(candidates[i], false), Stranded.listed(first, limits: limits, now: now) != nil,
                  let e = gather(candidates[i], true), let start = e.start, let v = Stranded.listed(e, limits: limits, now: now) else { return }
            let name = e.name.isEmpty ? "A program" : e.name
            let label = e.script.map { ($0 as NSString).lastPathComponent } ?? name
            let f = Found(pid: candidates[i], start: start.timeIntervalSince1970, name: name, label: label, verdict: v, writing: !e.writing.isEmpty)
            lock.lock(); found.append(f); lock.unlock()
        }
        return found.sorted { ($0.verdict.age, $1.pid) > ($1.verdict.age, $0.pid) }
    }

    /// The headline of one program's line, and the words under it.
    public static func title(_ f: Found) -> String { "\(f.label) looks left running" }
    public static func detail(_ f: Found) -> String {
        var s = "Started by a window or script that is now closed, \(Provenance.span(f.verdict.age)) ago. "
        switch f.verdict.cost {
        case .cpu(let cores): s += "It uses about \(Int((cores * 100).rounded()))% of one core. "
        case .memory(let bytes): s += "It holds \(Fmt.bytes(bytes)). "
        case .quiet: s += "It uses almost no processor. "
        }
        return s + (f.writing ? "Stop it ends it now; a file it is writing may be left unfinished." : "Stop it ends it now.")
    }

    /// The words for the check's result when nothing was found, and under the button before and after it.
    public static let before = "Looks for programs you started that are still running after whatever started them is now closed. Changes nothing until you press Stop it."
    public static let none = "No stranded programs found"
    public static let noneDetail = "A program that has only just started can take a moment to show."

    /// What one line of the report says.
    public static func words(_ f: Found) -> String { title(f) + ". " + detail(f) }
}
