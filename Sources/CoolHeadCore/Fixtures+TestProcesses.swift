import Darwin
import Foundation

/// The processes the selftest starts for its checks (sleepers, busy loops, its restart test app). Each check ends what
/// it starts on every path, whether it passes, fails or gives up; and a process that would otherwise run on by itself
/// (a busy loop, the test app) also ends itself once the selftest has gone, so a selftest stopped part way (Control-C,
/// a time limit) leaves nothing running either (26 November 2026: the restart test app from a run on 17 November was
/// still running).

/// The process groups the selftest's checks started (see `Fixture.start`), so the last check can tell whether any is
/// still running, and end it, and so the selftest stopped part way ends them all. A group `Fixture.end` saw gone is
/// closed and never checked or signalled again, since its number can later be another program's. Locked, since
/// checks may start children from more than one thread, and the stop runs on its own.
public final class StartedGroups: @unchecked Sendable {
    /// Guarded: its groups also end when the selftest is killed outright (see `ParentGuard`).
    public static let shared = StartedGroups(guarded: true)
    private let lock = NSLock()
    /// Told of every group added and closed; nil for a list a check makes for itself, or if the guard would not start.
    let guardian: ParentGuard?
    private var groups: [pid_t] = []
    private var closed: Set<pid_t> = []
    private var stopping = false
    init(guarded: Bool = false) { guardian = guarded ? ParentGuard() : nil }
    /// Records a group; once the selftest is stopping, ends it at once instead (a check on another thread started it
    /// after the stop began).
    func add(_ g: pid_t) {
        lock.lock()
        if stopping { lock.unlock(); kill(-g, SIGKILL); return }
        groups.append(g); closed.remove(g); guardian?.add(g); lock.unlock()
    }
    func close(_ g: pid_t) { lock.lock(); closed.insert(g); guardian?.closed(g); lock.unlock() }
    /// Every group started, closed or not (for the count).
    var all: [pid_t] { lock.lock(); defer { lock.unlock() }; return groups }
    /// Closes every group seen gone, so the guard never signals a number that may be another program's by now (a tree
    /// whose leader ended while a member ran on is otherwise closed only by `Fixture.end`).
    func closeGone() { for g in open where !Fixture.groupAlive(g) { close(g) } }
    /// The groups not yet seen gone.
    var open: [pid_t] { lock.lock(); defer { lock.unlock() }; return groups.filter { !closed.contains($0) } }

    /// For a selftest stopped part way (Control-C, a time limit, its terminal closed): ends every group still open, with
    /// SIGKILL, so nothing a check started runs on, and any started from then on as soon as it's recorded. Goes over the
    /// list again until no open group is left running (at most a second). A selftest killed outright can't do this.
    public func endAllNow() {
        lock.lock(); stopping = true; lock.unlock()
        let deadline = Date().addingTimeInterval(1)
        repeat {
            let left = open.filter(Fixture.groupAlive)
            if left.isEmpty { return }
            for g in left { kill(-g, SIGKILL) }
            usleep(20_000)
        } while Date() < deadline
    }
}

extension Fixture {
    /// Starts a child process for a check, as the leader of a process group of its own (Foundation's Process makes
    /// every child one, and what it starts stays in that group even once its parent has ended and launchd has taken
    /// it), and records that group, so `end` and the last check (`leftRunning`) reach everything it started, however
    /// deep. Its output goes nowhere, unless the check reads it (`keepOutput`): a child left running must never hold the
    /// selftest's own output open, which kept `coolhead selftest | tail -1` waiting, and a build slot held, for hours.
    /// Whether `ps -M` shows the process with threads, every one of them in the background band (priority 4 or lower), and
    /// macOS's own reading of its priority agrees: for a loop on a Mac too busy for it to use the 5% of a core that
    /// `BackgroundWork.runsCool` needs. No threads read, or one above background, is false.
    static func readsAsBackground(_ pid: pid_t) -> Bool {
        let threads = BackgroundWork.threads(pid)
        return !threads.isEmpty && threads.allSatisfy { $0.priority <= 4 } && (Proc.schedulingPriority(pid) ?? 99) <= 4
    }

    static func start(_ p: Process, keepOutput: Bool = false) -> Bool {
        if !keepOutput { p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice }
        _ = StartedGroups.shared                       // its guard runs before the first child does
        guard (try? p.run()) != nil else { return false }
        track(p)
        return true
    }

    /// Records the group of a child a check had something else start (the network check's lookup, started by the code
    /// it checks), so `end`, the last check, and a stop part way reach it as they do one from `start`.
    /// A group whose leader ends with nothing left in it is closed then, so a child that finishes by itself (codesign, a
    /// host that exits) is never checked or signalled again once its number can be another program's. One whose leader
    /// ends while what it started runs on stays open, for `end` or the last check.
    static func track(_ p: Process, in started: StartedGroups = .shared) {
        let g = p.processIdentifier
        guard g > 0 else { return }
        started.add(g)
        let earlier = p.terminationHandler
        p.terminationHandler = { q in
            earlier?(q)
            if !groupAlive(g) { started.close(g) }
        }
    }

    /// Whether anything in the process group `g` is still running. Never the selftest's own group. A group whose only
    /// members are ended but not yet collected answers "not permitted" rather than yes, so it counts as gone.
    static func groupAlive(_ g: pid_t) -> Bool { g > 0 && g != getpgrp() && kill(-g, 0) == 0 }

    /// Ends a child process of the selftest and everything it started (its process group; see `start`): asks with
    /// SIGTERM (macOS ends a paused process on it too), and if any is still there after 3 seconds, ends them with
    /// SIGKILL, which they can't ignore. Waits at most 5 seconds in all (never for good, as `waitUntilExit` could); true
    /// if all have gone. Ending only the child once left what it started running, with the selftest's output open.
    @discardableResult
    static func end(_ p: Process) -> Bool {
        let g = p.processIdentifier
        func alive() -> Bool { p.isRunning || groupAlive(g) }
        func isGone(within seconds: Double) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while alive() && Date() < deadline { usleep(20_000) }
            return !alive()
        }
        func closeGroup() -> Bool { StartedGroups.shared.close(g); return true }
        if groupAlive(g) { kill(-g, SIGTERM) }
        if p.isRunning { p.terminate() }
        if isGone(within: 3) { return closeGroup() }
        if groupAlive(g) { kill(-g, SIGKILL) }
        if p.isRunning { kill(g, SIGKILL) }
        return isGone(within: 2) && closeGroup()
    }

    /// Of these process groups, the ones still running, each with the programs in it.
    static func leftRunning(_ groups: [pid_t]) -> [(group: pid_t, programs: [String])] {
        groups.filter(groupAlive).map { g in
            (g, Proc.allPIDs().filter { getpgid($0) == g }.map { Proc.path($0).map { ($0 as NSString).lastPathComponent } ?? "\($0)" })
        }
    }

    /// The last check: every process group a check started has ended (of those `open`, not yet seen gone). One still
    /// running is named, then ended, and waited for (up to 2 seconds), so even a failing run leaves nothing behind.
    static func noneLeftRunning(_ open: [pid_t] = StartedGroups.shared.open, started: Int = StartedGroups.shared.all.count,
                                in list: StartedGroups = .shared) -> (String, Bool, String) {
        let left = leftRunning(open)
        for l in left { kill(-l.group, SIGKILL) }
        let deadline = Date().addingTimeInterval(2)
        while left.contains(where: { groupAlive($0.group) }) && Date() < deadline { usleep(20_000) }
        list.closeGone()
        return ("test-processes-all-ended", started > 0 && left.isEmpty,
                left.isEmpty ? "\(started) started, all ended"
                             : "still running: " + left.map { "group \($0.group) (\($0.programs.joined(separator: ", ")))" }.joined(separator: "; "))
    }

    /// A shell loop that keeps one core busy until it is ended, or until `owner` (this selftest, unless a check says
    /// otherwise) has gone. With `background`, started at background priority by taskpolicy -b, which runs the loop in
    /// its own place (the same process).
    static func busyLoop(background: Bool = false, owner: pid_t = getpid()) -> Process? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: background ? "/usr/sbin/taskpolicy" : "/bin/sh")
        p.arguments = (background ? ["-b", "/bin/sh"] : []) + ["-c", "exec 2>/dev/null; while kill -0 \(owner); do :; done"]
        return start(p) ? p : nil
    }

    /// The path with every link followed, as the kernel reports a process's program (/private/var for /var).
    static func realPath(_ path: String) -> String {
        guard let r = realpath(path, nil) else { return path }
        defer { free(r) }
        return String(cString: r)
    }

    /// Every process running the program at `program` (a real path), from the kernel's own list: unlike macOS's list of
    /// running apps, it has a process as soon as it runs that program, and until it ends.
    static func processes(running program: String) -> [pid_t] {
        Proc.allPIDs().filter { Proc.path($0) == program }
    }

    /// Ends every process running the program at `program`, and waits up to 5 seconds for them to go; true if none is
    /// left. SIGKILL, which an app can't decline, as it can a request to quit.
    @discardableResult
    static func endAll(running program: String) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while true {
            let left = processes(running: program)
            if left.isEmpty { return true }
            if Date() > deadline { return false }
            left.forEach { kill($0, SIGKILL) }
            usleep(50_000)
        }
    }

    static func testProcessesChecks(_ now: Date) -> [(String, Bool, String)] {
        func sleeper() -> Process? {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sleep")
            p.arguments = ["20"]
            return start(p) ? p : nil
        }
        func waitUntil(_ seconds: Double, _ ok: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !ok() { if Date() > end { return false }; usleep(20_000) }
            return true
        }
        var out: [(String, Bool, String)] = []
        // a child that ignores SIGTERM is ended all the same, and so is what it started, which ignores it too (an
        // ignored signal stays ignored in what a process starts): only SIGKILL to the whole group ends both
        let stubborn = Process()
        stubborn.executableURL = URL(fileURLWithPath: "/bin/sh")
        stubborn.arguments = ["-c", "trap '' TERM; /bin/sleep 30 & wait"]
        if start(stubborn) {
            let pid = stubborn.processIdentifier
            let child = waitUntil(3) { Proc.children(of: pid).contains { Proc.path($0) == "/bin/sleep" } }
            let ended = end(stubborn)
            out.append(("test-process-ended-even-ignoring-sigterm", child && ended && Proc.bsd(pid) == nil && !groupAlive(pid),
                        "its sleep started \(child); both ended \(ended)"))
        } else { out.append(("test-process-ended-even-ignoring-sigterm", false, "could not start /bin/sh")) }
        // a busy loop ends by itself once what it belongs to has gone, as when the selftest is stopped part way: here
        // it belongs to a sleeper, which is ended
        let owner = sleeper(), loop = owner.flatMap { busyLoop(owner: $0.processIdentifier) }
        if let owner, let loop {
            let busy = waitUntil(2) { (Proc.usage(loop.processIdentifier)?.cpuSeconds ?? 0) > 0.1 }
            end(owner)
            let gone = waitUntil(3) { !loop.isRunning }
            out.append(("busy-loop-ends-with-the-selftest", busy && gone, "busy \(busy); ended by itself once its owner had gone \(gone)"))
        } else { out.append(("busy-loop-ends-with-the-selftest", false, "could not start /bin/sleep or the loop")) }
        [owner, loop].compactMap { $0 }.forEach { end($0) }

        // what a child starts is ended with it, even once its parent has gone and launchd has taken it (a grandchild
        // that outlived its selftest kept the selftest's output open for hours): a shell that starts a shell that starts
        // a sleep; the first shell is killed alone, the rest run on, named as left running, until `end` ends the group
        let tree = Process()
        tree.executableURL = URL(fileURLWithPath: "/bin/sh")
        tree.arguments = ["-c", "/bin/sh -c '/bin/sleep 30 & wait' & wait"]
        if start(tree) {
            let g = tree.processIdentifier
            let deep = waitUntil(3) { Proc.allPIDs().contains { getpgid($0) == g && Proc.path($0) == "/bin/sleep" } }
            kill(g, SIGKILL); tree.waitUntilExit()
            let orphaned = !tree.isRunning && groupAlive(g)
            let named = leftRunning([g]).first.map { $0.programs.contains("sleep") } ?? false
            // asked first (SIGTERM to the group), so it goes at once, not after the 3 seconds before SIGKILL
            let began = Date()
            let ended = end(tree), took = Date().timeIntervalSince(began), none = leftRunning([g]).isEmpty && !groupAlive(g)
            out.append(("test-process-group-ended", deep && orphaned && named && ended && none && took < 2,
                        "grandchild started \(deep), still running after its parent was killed \(orphaned), named as left \(named); ended with its group \(ended && none), in \(String(format: "%.1f", took)) s"))
        } else { out.append(("test-process-group-ended", false, "could not start /bin/sh")) }

        // the last check fails when a group is still running, names what's in it, and ends it
        let leak = Process()
        leak.executableURL = URL(fileURLWithPath: "/bin/sleep")
        leak.arguments = ["30"]
        if start(leak) {
            let lg = leak.processIdentifier
            let found = noneLeftRunning([lg], started: 1)
            let endedByIt = !groupAlive(lg)
            end(leak)
            out.append(("test-processes-left-are-named", !found.1 && found.2.contains("sleep") && endedByIt,
                        "failed \(!found.1): \(found.2); ended by it \(endedByIt)"))
        } else { out.append(("test-processes-left-are-named", false, "could not start /bin/sleep")) }

        // a child's output goes nowhere, so one left running can't hold the selftest's own output open: what its
        // output is, against /dev/null (the device's numbers)
        let dir = NSTemporaryDirectory() + "coolhead-test-output-\(getpid())"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let probe = Process()
        probe.executableURL = URL(fileURLWithPath: "/bin/sh")
        // (copied to 3 and 4 first, since writing each answer to a file moves 1 for that command)
        probe.arguments = ["-c", "exec 3>&1 4>&2; /usr/bin/stat -L -f '%Hr,%Lr' /dev/fd/3 > '\(dir)/out'; /usr/bin/stat -L -f '%Hr,%Lr' /dev/fd/4 > '\(dir)/err'; /usr/bin/stat -f '%Hr,%Lr' /dev/null > '\(dir)/null'"]
        // pipes set first, as a check might leave them: `start` replaces them, so the answer doesn't hang on whether the
        // selftest's own output happens to be /dev/null already
        probe.standardOutput = Pipe(); probe.standardError = Pipe()
        if start(probe) {
            _ = waitUntil(3) { !probe.isRunning }
            end(probe)
            func read(_ f: String) -> String { (try? String(contentsOfFile: dir + "/" + f, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
            let o = read("out"), e = read("err"), n = read("null")
            out.append(("test-process-output-goes-nowhere", !n.isEmpty && o == n && e == n, "output \(o), errors \(e), /dev/null \(n)"))
        } else { out.append(("test-process-output-goes-nowhere", false, "could not start /bin/sh")) }
        try? FileManager.default.removeItem(atPath: dir)

        // a child that ends by itself, with nothing left in its group, is closed then, never checked or signalled again;
        // and a stop part way ends what's open, then anything recorded after it began (on a list of its own, so the
        // selftest's real list isn't stopped)
        let quick = Process()
        quick.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        if start(quick) {
            let qg = quick.processIdentifier
            let closedByItself = waitUntil(3) { !StartedGroups.shared.open.contains(qg) }
            let list = StartedGroups()
            func sleeper30() -> Process? {
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sleep"); p.arguments = ["30"]
                guard start(p) else { return nil }
                track(p, in: list)
                return p
            }
            let before = sleeper30()
            list.endAllNow()
            let endedByStop = before.map { !groupAlive($0.processIdentifier) } ?? false
            let after = sleeper30()
            let endedOnArrival = after.map { p in waitUntil(2) { !groupAlive(p.processIdentifier) } } ?? false
            [before, after].compactMap { $0 }.forEach { end($0) }
            out.append(("test-process-groups-closed-and-stopped", closedByItself && endedByStop && endedOnArrival,
                        "closed when it ended by itself \(closedByItself); a stop ended what was open \(endedByStop), and what started after it \(endedOnArrival)"))
        } else { out.append(("test-process-groups-closed-and-stopped", false, "could not start /usr/bin/true")) }

        // The selftest killed outright (SIGKILL: nothing can catch it) leaves nothing running: the guard's pipe closes
        // when the selftest goes, as `simulateParentExit` does here, and the guard ends every group still open. Each check has a
        // guard and a list of its own, so the selftest's real ones are untouched.
        func guardedList() -> (list: StartedGroups, guardian: ParentGuard)? {
            let list = StartedGroups(guarded: true)
            return list.guardian.map { (list, $0) }
        }
        func startRecorded(_ list: StartedGroups, _ launch: String) -> Process? {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", launch]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            track(p, in: list)
            return p
        }
        // a shell that starts a shell that starts a sleep, and a shell with no end of its own, as the leftovers were; the
        // first shell is killed alone, so what it started runs on with launchd as its parent
        if let (list, guardian) = guardedList(), let tree = startRecorded(list, "/bin/sh -c '/bin/sleep 30 & wait' & wait"),
           let waiting = startRecorded(list, "while [ ! -f /nonexistent/coolhead-test-never ]; do /bin/sleep 0.05; done") {
            let g = tree.processIdentifier, w = waiting.processIdentifier
            let deep = waitUntil(3) { Proc.allPIDs().contains { getpgid($0) == g && Proc.path($0) == "/bin/sleep" } }
            kill(g, SIGKILL); tree.waitUntilExit()
            let orphaned = groupAlive(g) && groupAlive(w)
            guardian.simulateParentExit()
            let ended = waitUntil(3) { !groupAlive(g) && !groupAlive(w) }
            let guardEnded = waitUntil(3) { !guardian.isRunning }
            [tree, waiting].forEach { end($0) }
            out.append(("selftest-killed-leaves-nothing-running", deep && orphaned && ended && guardEnded,
                        "grandchild started \(deep), still running after its parent was killed \(orphaned); ended once the selftest had gone \(ended); the guard ended too \(guardEnded)"))
        } else { out.append(("selftest-killed-leaves-nothing-running", false, "could not start the guard or its test shells")) }

        // a group the selftest saw gone is never signalled, since its number can be another program's by then: here a
        // sleeper stands for that other program (the number is its own, as a reused one would be)
        if let (list, guardian) = guardedList(), let other = startRecorded(list, "exec /bin/sleep 20") {
            let o = other.processIdentifier
            list.close(o)
            guardian.simulateParentExit()
            let guardEnded = waitUntil(3) { !guardian.isRunning }
            let spared = groupAlive(o)
            end(other)
            out.append(("selftest-killed-spares-closed-groups", guardEnded && spared, "the guard ended \(guardEnded); a group seen gone was left alone \(spared)"))
        } else { out.append(("selftest-killed-spares-closed-groups", false, "could not start the guard or /bin/sleep")) }

        // a program the selftest starts after the guard does not keep the guard waiting: the pipe's write end is not
        // inherited, or the guard would run for as long as any child did, and what it ends would not be ended
        if let (list, guardian) = guardedList(), let later = startRecorded(list, "exec /bin/sleep 20"), let bystander = sleeper() {
            guardian.simulateParentExit()
            let guardEnded = waitUntil(3) { !guardian.isRunning }
            let laterEnded = waitUntil(3) { !groupAlive(later.processIdentifier) }
            end(bystander); end(later)
            out.append(("selftest-guard-not-held-by-children", guardEnded && laterEnded, "the guard ended with a child still running \(guardEnded); and ended that child \(laterEnded)"))
        } else { out.append(("selftest-guard-not-held-by-children", false, "could not start the guard or /bin/sleep")) }

        // the selftest's own guard is running and has been told of every group (a guard that would not start, or has
        // gone, is a selftest whose SIGKILL leaves children behind, so it fails here rather than silently)
        let shared = StartedGroups.shared.guardian
        out.append(("selftest-guard-running", shared.map { $0.isRunning && $0.covering } ?? false,
                    shared == nil ? "the guard did not start" : "running \(shared!.isRunning), covering every group \(shared!.covering)"))

        // the last check closes every group seen gone, so the guard (which also ends what is open when the selftest
        // exits normally) never signals a number another program may have by then: a shell leaves a sleeper running in
        // its group, the sleeper ends, and the group is open until the last check closes it
        let swept = StartedGroups(guarded: true)
        if let tree = startRecorded(swept, "/bin/sleep 20 & exit 0") {
            let g = tree.processIdentifier
            tree.waitUntilExit()
            let stayed = waitUntil(2) { swept.open.contains(g) && groupAlive(g) }
            kill(-g, SIGKILL)
            _ = waitUntil(3) { !groupAlive(g) }
            let openBefore = swept.open.contains(g)
            _ = noneLeftRunning(swept.open, started: 1, in: swept)
            out.append(("last-check-closes-groups-seen-gone", stayed && openBefore && !swept.open.contains(g),
                        "open while a member ran on \(stayed); still open once it ended \(openBefore); closed by the last check \(!swept.open.contains(g))"))
        } else { out.append(("last-check-closes-groups-seen-gone", false, "could not start /bin/sh")) }
        return out
    }

    /// No sample cards of its own for `coolhead wording`.
    static func testProcessesSamples(_ now: Date) -> [(String, Card)] { [] }
}
