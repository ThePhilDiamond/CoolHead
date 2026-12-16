import Darwin
import Foundation

/// Checks for the Pro list of stranded programs (StrandedScan): which programs the scan lists and in what order, the words of
/// each line, the gate for free copies, and Stop it on a real program (a script named coolhead-test-stranded-scan-*, which a
/// check ends): it stops that program alone, and not another that has its number, and not a protected one.
extension Fixture {
    static func strandedScanSamples(_ now: Date) -> [(String, Card)] { [] }

    static func strandedScanChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        func add(_ name: String, _ ok: Bool, _ detail: String) { out.append(("stranded-scan-" + name, ok, detail)) }
        let launchd = [Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])]
        let scratch = "/private/tmp/claude-501/s/1/scratchpad"
        func program(_ name: String, age: TimeInterval, cores: Double = 0, avg: Double = 0, memory: UInt64 = 1_000_000, writing: [String] = []) -> Evidence {
            var e = Evidence(pid: 99999, name: name, path: "/opt/homebrew/bin/\(name)", args: [name, "x.js"], cwd: scratch,
                             start: now.addingTimeInterval(-age), mine: true, coresNow: cores, coresAverage: avg, performanceShare: nil,
                             memoryBytes: memory, ancestors: launchd, writing: writing, locks: [], progress: nil, bytesWrittenDuringSample: 0,
                             lastOutput: nil, lastLine: nil, savesAsItGoes: false, workStart: now.addingTimeInterval(-age))
            e.network = false
            return e
        }
        let table: [pid_t: Evidence] = [
            101: program("busy", age: 3.8 * 86400, cores: 0.85, avg: 0.85),
            102: program("quiet", age: 1.5 * 86400),
            103: program("fresh", age: 3600),                                  // an hour old and idle: not listed
            104: program("heavy", age: 2 * 86400, memory: 1_200_000_000, writing: ["/tmp/out.bin"]),
            105: program("node", age: 2.5 * 86400),
        ]
        let found = StrandedScan.find(pids: Array(table.keys), me: -1, uid: getuid(), now: now, owner: { _ in (uid: getuid(), ppid: 1) }, gather: { p, _ in table[p] })
        add("lists-oldest-first", found.map(\.name) == ["busy", "node", "heavy", "quiet"], "\(found.map(\.name))")
        add("skips-another-users", StrandedScan.find(pids: [101], me: -1, uid: getuid(), now: now, owner: { _ in (uid: getuid() &+ 1, ppid: 1) }, gather: { p, _ in table[p] }).isEmpty, "uid differs")
        add("skips-a-program-with-a-parent", StrandedScan.find(pids: [101], me: -1, uid: getuid(), now: now, owner: { _ in (uid: getuid(), ppid: 5) }, gather: { p, _ in table[p] }).isEmpty, "not an orphan")
        add("skips-itself", StrandedScan.find(pids: [101], me: 101, uid: getuid(), now: now, owner: { _ in (uid: getuid(), ppid: 1) }, gather: { p, _ in table[p] }).isEmpty, "me")

        // three programs named node differ by their script, so the line says the script
        let nodeLine = found.first { $0.name == "node" }
        add("label-is-the-script", nodeLine?.label == "x.js" && nodeLine.map(StrandedScan.title) == "x.js looks left running" && found.first { $0.name == "quiet" }?.label == "quiet", "\(nodeLine?.label ?? "none")")
        // files are opened only for a program that passed a first look without them
        let lock = NSLock(); var reads: [pid_t] = [], looks: [pid_t] = []
        _ = StrandedScan.find(pids: Array(table.keys), me: -1, uid: getuid(), now: now, owner: { _ in (uid: getuid(), ppid: 1) },
                              gather: { p, files in lock.lock(); if files { reads.append(p) } else { looks.append(p) }; lock.unlock(); return table[p] })
        add("opens-files-only-for-suspects", Set(looks) == Set(table.keys) && Set(reads) == [101, 102, 104, 105] && reads.count == 4, "looked \(looks.sorted()), read \(reads.sorted())")
        // each line's words, by what it costs
        func line(_ n: String) -> String { found.first { $0.name == n }.map(StrandedScan.words) ?? "" }
        add("words-cpu", line("busy") == "busy looks left running. Started by a window or script that is now closed, about 4 days ago. It uses about 85% of one core. Stop it ends it now.", line("busy"))
        add("words-quiet", line("quiet").contains("It uses almost no processor. Stop it ends it now.") && line("quiet").contains("36 hours ago"), line("quiet"))
        add("words-memory-and-writing", line("heavy").contains("It holds 1.1 GB.") && line("heavy").hasSuffix("a file it is writing may be left unfinished."), line("heavy"))
        let banned = found.flatMap { CardTemplate.clarity(StrandedScan.words($0)) }
        add("words-follow-the-rules", banned.isEmpty && StrandedScan.before.contains("Changes nothing until you press Stop it"), "\(banned)")

        // the gate: a free copy never gets the list; Pro does
        add("gate", !Stranded.available(.settingsList, pro: false) && Stranded.available(.settingsList, pro: true) && Stranded.available(.cardLine, pro: false), "free hidden, Pro shown")

        // Stop it on a real program
        let dir = NSTemporaryDirectory(), id = UUID().uuidString.prefix(8)
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasPrefix("coolhead-test-stranded-scan-") {
            try? FileManager.default.removeItem(atPath: dir + f)
        }
        let script = dir + "coolhead-test-stranded-scan-\(id).sh"
        defer { try? FileManager.default.removeItem(atPath: script) }
        let wrote = (try? "exec sleep 120\n".write(toFile: script, atomically: true, encoding: .utf8)) != nil
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = [script]
        let started = wrote && Fixture.start(p)
        defer { if started { _ = Fixture.end(p) } }
        let pid: pid_t = started ? p.processIdentifier : 0
        let start = started ? (Proc.bsd(pid)?.start.timeIntervalSince1970 ?? 0) : 0
        func target(_ s: Double) -> StrandedScan.Found { StrandedScan.Found(pid: pid, start: s, name: "coolhead-test-stranded-scan", label: "coolhead-test-stranded-scan", verdict: Stranded.Verdict(cost: .quiet, inScratch: true, age: 90_000), writing: false) }
        func alive() -> Bool { p.isRunning }
        func kind(_ o: Watcher.Outcome) -> String { switch o { case .done: return "done"; case .gone: return "gone"; case .failed: return "failed" } }
        let w = Watcher()
        // another program holding its number: refused, and the program is untouched
        let other = w.stopStranded(target(start + 5000))
        add("stop-needs-the-same-program", started && kind(other) == "gone" && alive(), "other \(kind(other)), alive \(alive())")
        // a protected one: refused
        w.protects = { _ in .macOS }
        let refused = w.stopStranded(target(start))
        add("stop-refuses-a-protected-program", started && kind(refused) == "failed" && alive(), "\(kind(refused))")
        w.protects = { _ in nil }
        // a program that ignores the request is not reported as stopped
        let stubborn = dir + "coolhead-test-stranded-scan-ignore-\(id).sh"
        defer { try? FileManager.default.removeItem(atPath: stubborn) }
        let wroteStubborn = (try? "trap '' TERM\nwhile :; do sleep 1; done\n".write(toFile: stubborn, atomically: true, encoding: .utf8)) != nil
        let q = Process(); q.executableURL = URL(fileURLWithPath: "/bin/sh"); q.arguments = [stubborn]
        let qStarted = wroteStubborn && Fixture.start(q)
        defer { if qStarted { kill(q.processIdentifier, SIGKILL); _ = Fixture.end(q) } }
        if qStarted {
            usleep(300_000)
            let qStart = Proc.bsd(q.processIdentifier)?.start.timeIntervalSince1970 ?? 0
            let qf = StrandedScan.Found(pid: q.processIdentifier, start: qStart, name: "coolhead-test-stranded-scan-ignore", label: "coolhead-test-stranded-scan-ignore",
                                        verdict: Stranded.Verdict(cost: .quiet, inScratch: true, age: 90_000), writing: false)
            let r = w.stopStranded(qf)
            add("stop-does-not-claim-what-did-not-happen", kind(r) == "failed" && q.isRunning, "\(kind(r)), running \(q.isRunning)")
        } else {
            add("stop-does-not-claim-what-did-not-happen", false, "could not start the test program")
        }
        let stopped = w.stopStranded(target(start))
        var gone = false
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline && !gone { gone = !alive(); if !gone { usleep(50_000) } }
        add("stop-ends-it", started && kind(stopped) == "done" && gone, "\(kind(stopped)), gone \(gone)")
        return out
    }
}
