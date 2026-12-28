import Darwin
import Foundation

/// Ends the selftest's children when the selftest itself has gone, however it went. `StartedGroups.endAllNow` does it
/// for a selftest stopped by Control-C, a session or time limit (SIGINT, SIGTERM, SIGHUP), but nothing can catch
/// SIGKILL (a build slot's timeout, a crash, `kill -9`), and a child with no end of its own (`tail -f /dev/null`, a
/// shell waiting for a flag file) then ran on with launchd as its parent: two such shells were found 1 day 16 hours
/// old on 10 December 2026.
///
/// The guard is one small shell the selftest starts before its first child, with a pipe as its input. The selftest
/// writes `add <group>` and `close <group>` lines to it as it records and ends process groups; when the selftest has
/// gone for any reason the kernel closes the pipe, the shell's `read` fails at once (nothing polls, nothing is
/// timed), and it kills every group still open. The pipe's write end must not be held by any child, which would keep
/// the guard waiting for as long as that child lived; Foundation's `Process` doesn't pass it on (a check, and the
/// removal of close-on-exec from the pipe not failing it, showed this), and `selftest-guard-not-held-by-children` fails if that changes.
final class ParentGuard: @unchecked Sendable {
    /// What the guard shell runs. A group written as closed is dropped first, since once the selftest has seen a group
    /// gone its number can later be another program's. (`$0` is the name `ps` shows.)
    static let script = """
    open=' '
    while read -r word group; do
      case "$word" in
        add) open="$open$group " ;;
        close) kept=' '; for g in $open; do [ "$g" = "$group" ] || kept="$kept$g "; done; open=$kept ;;
      esac
    done
    for g in $open; do kill -s KILL -- "-$g" 2>/dev/null; done
    """

    private let lock = NSLock()
    private var writer: Int32 = -1
    private let process = Process()
    private var broken = false

    /// The guard's own process number.
    var pid: pid_t { process.processIdentifier }
    /// Whether the guard shell is running (it ends by itself once its pipe closes).
    var isRunning: Bool { process.isRunning }

    init?() {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { return nil }
        _ = fcntl(ends[1], F_SETNOSIGPIPE, 1)               // a guard that has gone makes a write fail, not end the selftest
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Self.script, "coolhead-test-guard"]
        process.standardInput = FileHandle(fileDescriptor: ends[0], closeOnDealloc: false)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let started = (try? process.run()) != nil
        close(ends[0])
        guard started else { close(ends[1]); return nil }
        writer = ends[1]
    }

    deinit { simulateParentExit() }

    /// Tells the guard a group is now the selftest's to end.
    func add(_ group: pid_t) { send("add \(group)\n") }
    /// Tells the guard a group has been seen gone, so it is never signalled.
    func closed(_ group: pid_t) { send("close \(group)\n") }

    /// What the kernel does when the selftest ends: closes the pipe. Here so a check can stand in for it.
    func simulateParentExit() {
        lock.lock(); defer { lock.unlock() }
        if writer >= 0 { close(writer); writer = -1 }
    }

    /// False once a write has failed (the guard has gone): a group recorded since is not covered.
    var covering: Bool { lock.lock(); defer { lock.unlock() }; return writer >= 0 && !broken }

    private func send(_ line: String) {
        lock.lock(); defer { lock.unlock() }
        guard writer >= 0 else { return }
        let bytes = Array(line.utf8)                         // far under PIPE_BUF, so one write is never split
        if write(writer, bytes, bytes.count) != bytes.count { broken = true }
    }
}
