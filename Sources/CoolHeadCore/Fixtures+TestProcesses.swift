import Darwin
import Foundation

/// The processes the selftest starts for its checks (sleepers, busy loops, its restart test app). Each check ends what
/// it starts on every path, whether it passes, fails or gives up; and a process that would otherwise run on by itself
/// (a busy loop, the test app) also ends itself once the selftest has gone, so a selftest stopped part way (Control-C,
/// a time limit) leaves nothing running either (26 November 2026: the restart test app from a run on 17 November was
/// still running).
/// The process groups the selftest's checks started (see `Fixture.start`), so the last check can tell whether any is
/// still running, and end it. Locked, since checks may start children from more than one thread.
final class StartedGroups: @unchecked Sendable {
    static let shared = StartedGroups()
    private let lock = NSLock()
    private var groups: [pid_t] = []
    func add(_ g: pid_t) { lock.lock(); groups.append(g); lock.unlock() }
    var all: [pid_t] { lock.lock(); defer { lock.unlock() }; return groups }
}

extension Fixture {
    /// Starts a child process for a check, as the leader of a process group of its own (Foundation's Process makes
    /// every child one, and what it starts stays in that group even once its parent has ended and launchd has taken
    /// it), and records that group, so `end` and the last check (`leftRunning`) reach everything it started, however
    /// deep. Its output goes nowhere, unless the check reads it (`keepOutput`): a child left running must never hold the
    /// selftest's own output open, which kept `coolhead selftest | tail -1` waiting, and a build slot held, for hours.
    static func start(_ p: Process, keepOutput: Bool = false) -> Bool {
        if !keepOutput { p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice }
        guard (try? p.run()) != nil else { return false }
        StartedGroups.shared.add(p.processIdentifier)
        return true
    }

    /// Whether anything in the process group `g` is still running. Never the selftest's own group.
    static func groupAlive(_ g: pid_t) -> Bool { g > 0 && g != getpgrp() && kill(-g, 0) == 0 }

    /// Ends a child process of the selftest and everything it started (its process group; see `start`): asks with
    /// SIGTERM (macOS ends a paused process on it too), and if any is still there after 3 seconds, ends them with
    /// SIGKILL, which they can't ignore. Waits at most 5 seconds in all (never for good, as `waitUntilExit` could); true
    /// if all have gone. Ending only the child once left what it started running, with the selftest's output open.
    @discardableResult
    static func end(_ p: Process) -> Bool {
        let g = p.processIdentifier
        func alive() -> Bool { p.isRunning || groupAlive(g) }
        func gone(within seconds: Double) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while alive() && Date() < deadline { usleep(20_000) }
            return !alive()
        }
        if groupAlive(g) { kill(-g, SIGTERM) }
        if p.isRunning { p.terminate() }
        if gone(within: 3) { return true }
        if groupAlive(g) { kill(-g, SIGKILL) }
        if p.isRunning { kill(g, SIGKILL) }
        return gone(within: 2)
    }

    /// Of these process groups, the ones still running, each with the programs in it.
    static func leftRunning(_ groups: [pid_t]) -> [(group: pid_t, programs: [String])] {
        groups.filter(groupAlive).map { g in
            (g, Proc.allPIDs().filter { getpgid($0) == g }.map { Proc.path($0).map { ($0 as NSString).lastPathComponent } ?? "\($0)" })
        }
    }

    /// The last check: every process group a check started has ended. One still running is named, then ended, so
    /// even a failing run leaves nothing behind.
    static func noneLeftRunning() -> (String, Bool, String) {
        let started = StartedGroups.shared.all, left = leftRunning(started)
        for l in left { kill(-l.group, SIGKILL) }
        return ("test-processes-all-ended", !started.isEmpty && left.isEmpty,
                left.isEmpty ? "\(started.count) started, all ended"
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
        func until(_ seconds: Double, _ ok: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !ok() { if Date() > end { return false }; usleep(20_000) }
            return true
        }
        var out: [(String, Bool, String)] = []
        // a child that ignores SIGTERM is ended all the same
        let stubborn = Process()
        stubborn.executableURL = URL(fileURLWithPath: "/bin/sh")
        stubborn.arguments = ["-c", "trap '' TERM; while :; do sleep 1; done"]
        if start(stubborn) {
            let pid = stubborn.processIdentifier
            usleep(300_000)
            let ended = end(stubborn)
            out.append(("test-process-ended-even-ignoring-sigterm", ended && Proc.bsd(pid) == nil, "ended \(ended)"))
        } else { out.append(("test-process-ended-even-ignoring-sigterm", false, "could not start /bin/sh")) }
        // a busy loop ends by itself once what it belongs to has gone, as when the selftest is stopped part way: here
        // it belongs to a sleeper, which is ended
        let owner = sleeper(), loop = owner.flatMap { busyLoop(owner: $0.processIdentifier) }
        if let owner, let loop {
            let busy = until(2) { (Proc.usage(loop.processIdentifier)?.cpuSeconds ?? 0) > 0.1 }
            end(owner)
            let gone = until(3) { !loop.isRunning }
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
            let deep = until(3) { Proc.allPIDs().contains { getpgid($0) == g && Proc.path($0) == "/bin/sleep" } }
            kill(g, SIGKILL); tree.waitUntilExit()
            let orphaned = !tree.isRunning && groupAlive(g)
            let named = leftRunning([g]).first.map { $0.programs.contains("sleep") } ?? false
            let ended = end(tree), none = leftRunning([g]).isEmpty && !groupAlive(g)
            out.append(("test-process-group-ended", deep && orphaned && named && ended && none,
                        "grandchild started \(deep), still running after its parent was killed \(orphaned), named as left \(named); ended with its group \(ended && none)"))
        } else { out.append(("test-process-group-ended", false, "could not start /bin/sh")) }

        // a child's output goes nowhere, so one left running can't hold the selftest's own output open: what its
        // output is, against /dev/null (the device's numbers)
        let dir = NSTemporaryDirectory() + "coolhead-test-output-\(getpid())"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let probe = Process()
        probe.executableURL = URL(fileURLWithPath: "/bin/sh")
        // (copied to 3 and 4 first, since writing each answer to a file moves 1 for that command)
        probe.arguments = ["-c", "exec 3>&1 4>&2; /usr/bin/stat -L -f '%Hr,%Lr' /dev/fd/3 > '\(dir)/out'; /usr/bin/stat -L -f '%Hr,%Lr' /dev/fd/4 > '\(dir)/err'; /usr/bin/stat -f '%Hr,%Lr' /dev/null > '\(dir)/null'"]
        if start(probe) {
            _ = until(3) { !probe.isRunning }
            end(probe)
            func read(_ f: String) -> String { (try? String(contentsOfFile: dir + "/" + f, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
            let o = read("out"), e = read("err"), n = read("null")
            out.append(("test-process-output-goes-nowhere", !n.isEmpty && o == n && e == n, "output \(o), errors \(e), /dev/null \(n)"))
        } else { out.append(("test-process-output-goes-nowhere", false, "could not start /bin/sh")) }
        try? FileManager.default.removeItem(atPath: dir)
        return out
    }

    /// No sample cards of its own for `coolhead wording`.
    static func testProcessesSamples(_ now: Date) -> [(String, Card)] { [] }
}
