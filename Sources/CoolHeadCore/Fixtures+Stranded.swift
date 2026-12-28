import Darwin
import Foundation

/// Checks for stranded programs (see Stranded.swift): each signal of the rule is turned off in turn and the answer must
/// change, each case of a program left running on purpose is one that must not be flagged, and a real orphaned process
/// (named coolhead-test-stranded) is found while one with its parent still running is not.
extension Fixture {
    static func strandedSamples(_ now: Date) -> [(String, Card)] { [] }

    static func strandedChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        let launchd = [Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])]
        let scratch = "/private/tmp/claude-501/s/1/scratchpad"

        /// The real case of 10 December 2026: an image generator in a tool's scratch folder, parent launchd, 3.8 days
        /// old, at 85% of a core.
        func base(name: String = "Python", path: String = "/opt/homebrew/Cellar/python@3.13/3.13.18/bin/python3.13",
                  args: [String] = ["python3", "gen32.py"], cwd: String? = scratch, age: TimeInterval = 3.8 * 86400,
                  avg: Double = 0.85, cores: Double = 0.85, memory: UInt64 = 200_000_000, mine: Bool = true,
                  ancestors: [Evidence.Ancestor]? = nil, job: Evidence.Job = .none, network: Bool? = false,
                  lastOutput: Date? = nil) -> Evidence {
            var e = Evidence(pid: 99999, name: name, path: path, args: args, cwd: cwd, start: now.addingTimeInterval(-age), mine: mine,
                             coresNow: cores, coresAverage: avg, performanceShare: nil, memoryBytes: memory,
                             ancestors: ancestors ?? launchd, writing: [], locks: [], progress: nil, bytesWrittenDuringSample: 0,
                             lastOutput: lastOutput, lastLine: nil, savesAsItGoes: false, workStart: now.addingTimeInterval(-age))
            e.job = job
            e.network = network
            return e
        }
        func flagged(_ e: Evidence, _ l: Stranded.Limits = Stranded.Limits()) -> Bool { Stranded.verdict(e, limits: l, now: now) != nil }
        func add(_ id: String, _ ok: Bool, _ what: String) { out.append(("stranded-" + id, ok, what)) }

        let v = Stranded.verdict(base(), now: now)
        add("the-image-generator", v?.cost == .cpu(cores: 0.85) && v?.inScratch == true, "\(String(describing: v))")

        // each signal turned off in turn: the program is no longer stranded
        add("needs-yours", !flagged(base(mine: false)), "another user's program")
        add("needs-not-macos", !flagged(base(name: "mdworker", path: "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/Metadata.framework/Versions/A/Support/mdworker_shared", args: [], cwd: nil)), "macOS's own")
        add("needs-parent-gone", !flagged(base(ancestors: [.init(pid: 500, name: "zsh", path: "/bin/zsh", args: ["zsh"]), launchd[0]])), "its shell is still there")
        add("needs-no-job", !flagged(base(job: .label("com.example.agent"))), "a launch agent started it")
        add("job-unread-needs-scratch", !flagged(base(cwd: "/Users/x/work", job: .unread)) && flagged(base(job: .unread)), "not read: only scratch counts")
        add("needs-not-an-app", !flagged(base(name: "Helper", path: "/Applications/Tool.app/Contents/MacOS/Helper", args: [], cwd: nil)), "an app")
        add("needs-no-network", !flagged(base(network: true)) && !flagged(base(network: nil)), "an open socket, or unread")
        add("needs-cost-cpu-held", !flagged(base(age: 1800)), "busy for 30 minutes only")
        add("needs-cost-cpu-average", !flagged(base(avg: 0.1)), "busy now, quiet most of its life")
        add("needs-cost-cpu-now", !flagged(base(cores: 0.02)), "busy once, idle now")
        add("idle-loop-never", !flagged(base(name: "sh", path: "/bin/sh", args: ["sh", "-c", "while [ ! -f x ]; do sleep 0.05; done"], age: 1.7 * 86400, avg: 0, cores: 0, memory: 1_000_000)), "the idle shell loops: 0% CPU, waking")
        let big = base(age: 2 * 86400, avg: 0, cores: 0, memory: 600_000_000)
        add("memory-held", Stranded.verdict(big, now: now)?.cost == .memory(bytes: 600_000_000), "600 MB for two days")
        add("memory-needs-a-day", !flagged(base(age: 3600, avg: 0, cores: 0, memory: 600_000_000)), "600 MB for an hour")
        add("memory-needs-size", !flagged(base(age: 2 * 86400, avg: 0, cores: 0, memory: 100_000_000)), "100 MB for two days")

        // left running on purpose
        let tmux = [Evidence.Ancestor(pid: 700, name: "tmux", path: "/opt/homebrew/bin/tmux", args: ["tmux"]), launchd[0]]
        add("fp-tmux-session", !flagged(base(ancestors: tmux)), "a tmux job has tmux as its parent")
        add("fp-screen-session", !flagged(base(ancestors: [.init(pid: 701, name: "screen", path: "/opt/homebrew/bin/screen", args: []), launchd[0]])), "screen")
        add("fp-dev-server", !flagged(base(args: ["python3", "-m", "http.server"], network: true)), "listens on a port")
        add("fp-ssh-tunnel", !flagged(base(name: "ssh", path: "/opt/homebrew/bin/ssh", args: ["ssh", "-N", "-L", "5432:db:5432", "host"], cwd: nil, network: false)), "ssh, by name")
        add("fp-port-forward-socket", !flagged(base(name: "kubectl", path: "/opt/homebrew/bin/kubectl", args: ["kubectl", "port-forward", "svc/x", "8080"], network: true)), "connected socket")
        add("fp-database", !flagged(base(name: "postgres", path: "/opt/homebrew/Cellar/postgresql@18/18.7/bin/postgres", args: ["postgres", "-D", "/Users/x/pg"], cwd: "/Users/x/pg", network: false)), "my own Postgres")
        add("fp-sync-backup", !flagged(base(name: "rsync", path: "/opt/homebrew/bin/rsync", args: ["rsync", "-a", "/a", "/b"], cwd: nil)) && !flagged(base(name: "restic", path: "/opt/homebrew/bin/restic", args: ["restic", "backup"], cwd: nil)), "backups and syncs")
        add("fp-jupyter", !flagged(base(args: ["python3", "/opt/homebrew/bin/jupyter-lab"], cwd: "/Users/x/notebooks")), "a notebook, by its script")
        let recent = now.addingTimeInterval(-60)
        add("fp-long-render-writing", !flagged(base(name: "ffmpeg", path: "/opt/homebrew/bin/ffmpeg", args: ["ffmpeg", "-i", "a.mov", "b.mp4"], cwd: "/Users/x/Movies", lastOutput: recent)), "a render writing its file now")
        add("fp-render-into-scratch", !flagged(base(name: "ffmpeg", path: "/opt/homebrew/bin/ffmpeg", args: ["ffmpeg", "-i", "a.mov", "/tmp/out.mp4"], cwd: "/Users/x/Movies", lastOutput: recent)), "its output is in /tmp, it is not")
        add("app-label-is-not-a-job", flagged(base(job: .label("application.com.anthropic.claudefordesktop.1.2"))), "a tool session's orphan keeps the app's label")
        add("scratch-names", Stranded.isScratch("/tmp") && Stranded.isScratch("/private/var/folders/ab/x") && !Stranded.isScratch("/tmp/../Users/x") && !Stranded.isScratch("/tmpfoo"), "bare folder names, and no tricks")
        add("fp-vm-with-memory", !flagged(base(name: "qemu-system-aarch64", path: "/opt/homebrew/bin/qemu-system-aarch64", args: ["qemu-system-aarch64"], cwd: "/Users/x/vm", age: 2 * 86400, avg: 0.03, cores: 0.03, memory: 4_000_000_000)), "a VM holds memory on purpose")
        add("scratch-writing-still-found", flagged(base(lastOutput: recent)), "a program that lives in scratch is throwaway")
        add("old-write-not-a-veto", flagged(base(name: "ffmpeg", path: "/opt/homebrew/bin/ffmpeg", args: ["ffmpeg", "-i", "a.mov", "b.mp4"], cwd: "/Users/x/Movies", lastOutput: now.addingTimeInterval(-3 * 3600))), "last wrote three hours ago")
        var low = Stranded.Limits(); low.cpuAge = 0; low.memoryAge = 0
        add("limits-lower", flagged(base(age: 60), low) && !flagged(base(age: 60)), "a test can lower the bars")

        // a real listening socket is seen; reading this program's own descriptors, which the check opens itself
        let sock = socket(AF_INET, SOCK_STREAM, 0)
        var addr = sockaddr_in(); addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = UInt32(0x7f000001).bigEndian
        let bound = sock >= 0 && withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } == 0 && listen(sock, 1) == 0
        add("real-listening-socket-seen", bound && Proc.hasNetworkSocket(getpid()) == true, "bound \(bound)")
        if sock >= 0 { close(sock) }

        // the list's form: the same signals with no cost, and only in scratch, and a day old
        func quiet(_ e: Evidence, _ l: Stranded.Limits = Stranded.Limits()) -> Bool { Stranded.listVerdict(e, limits: l, now: now)?.cost == .quiet }
        let loop = base(name: "sh", path: "/bin/sh", args: ["sh", "-c", "while [ ! -f /private/tmp/claude-501/x/coolhead-test-set-back-1 ]; do sleep 0.05; done"], cwd: "/", age: 1.7 * 86400, avg: 0, cores: 0, memory: 1_000_000, job: .unread)
        add("list-the-shell-loop", quiet(loop) && Stranded.verdict(loop, now: now) == nil, "0% CPU, 1.7 days: listed, no card")
        let q = { (_ a: [String]) in Stranded.commandMentionsScratch(a) }
        add("scratch-in-a-command", q(["sh", "-c", "while [ ! -f /private/tmp/x/y ]; do sleep 1; done"]) && q(["/bin/bash", "-c", "cd /tmp && make"])
            && !q(["sh", "-c", "echo /Users/x/tmp/file"]) && !q(["sh", "-c", "ls /tmpfoo"]) && !q(["python3", "-c", "print('/tmp/x')"]), "a path inside a shell's command")
        // a log written to scratch from a project folder is not a sign it lives there; and the card form never reads commands
        let build = base(name: "sh", path: "/bin/sh", args: ["sh", "-c", "cd /Users/x/proj && make > /tmp/log 2>&1"], cwd: "/Users/x/proj", age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, job: .unread)
        add("list-skips-a-log-in-scratch", !quiet(build) && !quiet(base(name: "sh", path: "/bin/sh", args: ["sh", "-c", "make >/tmp/log"], cwd: "/Users/x/proj", age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, job: .unread)), "make > /tmp/log")
        let busyLoop = base(name: "sh", path: "/bin/sh", args: loop.args, cwd: "/", age: 1.7 * 86400, avg: 0.9, cores: 0.9, memory: 1_000_000, job: .unread)
        add("card-never-reads-commands", Stranded.verdict(busyLoop, now: now) == nil, "an unread job with scratch only in its command gets no card")
        add("list-has-the-card-cases", Stranded.listVerdict(base(), now: now)?.cost == .cpu(cores: 0.85), "what earns a card is listed as it is")
        add("list-needs-a-day", !quiet(base(age: 3600, avg: 0, cores: 0, memory: 1_000_000)), "an hour old")
        add("list-needs-scratch", !quiet(base(args: ["python3", "job.py"], cwd: "/Users/x/work", age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000)), "a project folder's idle job is not listed")
        let idle = { (_ n: Evidence) in quiet(n) }
        add("list-keeps-tmux-out", !idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, ancestors: tmux)) && idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000)), "under tmux")
        add("list-keeps-a-socket-out", !idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, network: true)) && !idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, network: nil)), "a socket, or one that cannot be read")
        add("list-keeps-a-database-out", !idle(base(name: "postgres", path: "/opt/homebrew/bin/postgres", args: ["postgres"], age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000)), "a database")
        add("list-keeps-a-job-out", !idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, job: .label("com.example.agent"))) && idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, job: .label("application.com.apple.Terminal.1"))), "a launch agent's job; an app's own label is not one")
        add("list-keeps-unread-out-of-projects", !idle(base(args: ["sh", "x.sh"], cwd: "/Users/x/work", age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, job: .unread)), "an unread job outside scratch")
        add("list-keeps-another-user-out", !idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, mine: false)), "not mine")
        add("list-keeps-recent-writers-out", !idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, lastOutput: now.addingTimeInterval(-60))) && idle(base(age: 3 * 86400, avg: 0, cores: 0, memory: 1_000_000, lastOutput: now.addingTimeInterval(-3 * 3600))), "wrote a minute ago, in scratch")
        var lowQuiet = Stranded.Limits(); lowQuiet.quietAge = 0
        add("list-limit-lowers", quiet(base(age: 60, avg: 0, cores: 0, memory: 1_000_000), lowQuiet), "a test can lower the day")

        // the made-up program other editions build (Evidence.forChecks) is read by the rule as this file's own is
        let made = Evidence.forChecks(pid: 99999, name: "Python", path: "/opt/homebrew/Cellar/python@3.13/3.13.18/bin/python3.13", args: ["python3", "gen32.py"],
                                 cwd: scratch, start: now.addingTimeInterval(-3.8 * 86400), coresNow: 0.85, coresAverage: 0.85, memoryBytes: 200_000_000)
        let madeQuiet = Evidence.forChecks(pid: 99999, name: "sh", path: "/bin/sh", args: ["sh", "x.sh"], cwd: scratch, start: now.addingTimeInterval(-3 * 86400))
        add("made-reads-as-base", Stranded.listVerdict(made, now: now) == Stranded.listVerdict(base(), now: now) && Stranded.listVerdict(made, now: now) != nil
            && Stranded.listVerdict(madeQuiet, now: now)?.cost == .quiet && made.ancestors.map(\.pid) == [1] && made.mine,
            "\(String(describing: Stranded.listVerdict(made, now: now)))")

        // the free and Pro line is one set, and each screen asks it
        add("tier-free-card-line", Stranded.available(.cardLine, pro: false) && Stranded.available(.cardLine, pro: true), "the card line is free")
        add("tier-pro-list", !Stranded.available(.settingsList, pro: false) && Stranded.available(.settingsList, pro: true), "the list is Pro's")
        add("tier-one-place", Stranded.available(.settingsList, pro: false, proOnly: []) && !Stranded.available(.cardLine, pro: false, proOnly: [.cardLine]), "moving a part moves it")

        // real processes: an orphaned busy loop, and the same loop with its parent running
        let dir = NSTemporaryDirectory(), id = UUID().uuidString
        let script = dir + "coolhead-test-stranded-\(id).sh", pidFile = dir + "coolhead-test-stranded-\(id).pid"
        // files an earlier run left behind (one stopped part way never reached its cleanup)
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasPrefix("coolhead-test-stranded-") {
            try? FileManager.default.removeItem(atPath: dir + f)
        }
        defer { try? FileManager.default.removeItem(atPath: script); try? FileManager.default.removeItem(atPath: pidFile) }
        let wrote = (try? "echo $$ > '\(pidFile)'\nwhile kill -0 \(getpid()); do :; done\n".write(toFile: script, atomically: true, encoding: .utf8)) != nil
        let outer = Process()
        outer.executableURL = URL(fileURLWithPath: "/bin/sh")
        outer.arguments = ["-c", "/bin/sh '\(script)' >/dev/null 2>&1 & exit 0"]
        outer.environment = ["XPC_SERVICE_NAME": "0"]       // as a Terminal window gives its programs
        var realOK = false, why = wrote ? "did not start" : "could not write the test script"
        if wrote, Fixture.start(outer) {
            defer { Fixture.end(outer) }
            let deadline = Date().addingTimeInterval(30)
            var pid: pid_t = 0
            while pid == 0 && Date() < deadline {
                usleep(50_000)
                pid = (try? String(contentsOfFile: pidFile, encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
            }
            // waited for, never read after a fixed pause: launchd takes it over once the outer shell has gone
            while pid > 0, (Proc.bsd(pid)?.ppid ?? 1) != 1, Date() < deadline { usleep(50_000) }
            if pid > 0, let e = Evidence.gather(pid: pid, interval: 1.0) {
                var l = Stranded.Limits(); l.cpuAge = 0
                let hit = Stranded.verdict(e, limits: l)
                if case .cpu = hit?.cost { realOK = e.network == false }
                why = "parent \(e.ancestors.first?.pid ?? -1), job \(e.job), network \(String(describing: e.network)), cores \(e.coresNow), verdict \(String(describing: hit))"
                // the same program with its parent still running (the selftest is its parent): not stranded
                var control = (false, "the control loop did not start")
                if let own = Fixture.busyLoop() {
                    defer { Fixture.end(own) }
                    usleep(300_000)
                    if let o = Evidence.gather(pid: own.processIdentifier, interval: 1.0) {
                        control = (Stranded.verdict(o, limits: l) == nil && o.ancestors.first?.pid == getpid(), "parent \(o.ancestors.first?.pid ?? -1)")
                    } else { control = (false, "no evidence for the control loop") }
                }
                add("real-parent-running-not-found", control.0, control.1)
                kill(pid, SIGKILL)
            }
        }
        add("real-orphan-found", realOK, why)

        // a real orphaned idle loop, like the shell loops of 10 December 2026: listed, and no card
        let idleScript = dir + "coolhead-test-stranded-idle-\(id).sh", idlePid = dir + "coolhead-test-stranded-idle-\(id).pid"
        defer { try? FileManager.default.removeItem(atPath: idleScript); try? FileManager.default.removeItem(atPath: idlePid) }
        let wroteIdle = (try? "echo $$ > '\(idlePid)'\nwhile kill -0 \(getpid()); do sleep 0.05; done\n".write(toFile: idleScript, atomically: true, encoding: .utf8)) != nil
        let idleOuter = Process()
        idleOuter.executableURL = URL(fileURLWithPath: "/bin/sh")
        idleOuter.arguments = ["-c", "/bin/sh '\(idleScript)' >/dev/null 2>&1 & exit 0"]
        var idleOK = false, idleWhy = wroteIdle ? "did not start" : "could not write the test script"
        if wroteIdle, Fixture.start(idleOuter) {
            defer { Fixture.end(idleOuter) }
            let deadline = Date().addingTimeInterval(30)
            var pid: pid_t = 0
            while pid == 0 && Date() < deadline {
                usleep(50_000)
                pid = (try? String(contentsOfFile: idlePid, encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
            }
            while pid > 0, (Proc.bsd(pid)?.ppid ?? 1) != 1, Date() < deadline { usleep(50_000) }
            if pid > 0, let e = Evidence.gather(pid: pid, interval: 1.0) {
                var l = Stranded.Limits(); l.cpuAge = 0; l.quietAge = 0
                idleOK = Stranded.listVerdict(e, limits: l)?.cost == .quiet && Stranded.verdict(e, limits: l) == nil
                idleWhy = "parent \(e.ancestors.first?.pid ?? -1), cores \(e.coresNow), listed \(String(describing: Stranded.listVerdict(e, limits: l)?.cost))"
                kill(pid, SIGKILL)
            }
        }
        add("real-idle-orphan-listed", idleOK, idleWhy)
        return out
    }
}
