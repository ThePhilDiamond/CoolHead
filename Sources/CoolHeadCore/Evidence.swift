import Darwin
import Foundation

/// Everything gathered about one process: the facts a person would otherwise be asked to look up.
public struct Evidence {
    public struct Ancestor {
        public let pid: pid_t
        public let name: String
        public let path: String?
        public let args: [String]
    }

    public struct Lock {
        public let path: String
        public let note: String?      // a short lock file's own text, which often names the holder
    }

    public let pid: pid_t
    public let name: String
    public let path: String?
    public let args: [String]
    public let cwd: String?
    public let start: Date?
    public let mine: Bool
    /// Cores in use over the sample, where 1.0 is one whole core.
    public let coresNow: Double
    /// Cores used on average since it started.
    public let coresAverage: Double
    /// Share of its CPU time spent on the performance cores, 0 to 1.
    public let performanceShare: Double?
    public let memoryBytes: UInt64
    public let ancestors: [Ancestor]            // parent first, up to launchd
    public let writing: [String]                // regular files open for writing
    public let locks: [Lock]
    public var progress: Progress?
    /// Bytes it wrote to disk during the sample: a sign it is still producing something.
    public let bytesWrittenDuringSample: UInt64
    /// The latest change to any file it is writing.
    public let lastOutput: Date?
    /// The time since `lastOutput` that is not held against it, as far as the watcher saw (see AsideLog).
    public var outputAside = TimeAside()
    /// The last line of the file it most recently wrote (usually its log).
    public let lastLine: String?
    /// True when a file other than a log changed in the last 10 minutes: it seems to save results as it goes.
    public let savesAsItGoes: Bool
    /// When its real work began: its lock file's own start time when the lock names it, else its start.
    public let workStart: Date?
    /// Share of the graphics chip it is using, 0 to 1 (see `GPU`); nil where the Mac doesn't say.
    public var gpuShare: Double? = nil
    /// Its busy work already runs at background priority, so Run it cooler would do nothing (see RunCooler); nil when
    /// unknown, or when Cool Head itself slowed it.
    public var atBackgroundPriority: Bool? = nil
    /// The app a macOS helper is working for, by its bundle (WebKit's page processes, the video decoder): see Served.
    public var servedBy: String? = nil
    /// The launchd job that started it, from its environment (see Proc.job).
    public var job: Job = .unread
    /// It has an internet socket open (a server, a tunnel, a download); nil when not read (see Proc.hasNetworkSocket).
    public var network: Bool? = nil
    /// How many programs it started are still running; nil when not read (another user's process, or a made-up one).
    public var childCount: Int? = nil

    public enum Job: Equatable {
        /// Not read: another user's process, one whose environment macOS hides, or a made-up one.
        case unread
        /// Read, and no job named: not started by a launchd job (or its environment was cleared).
        case none
        /// The label launchd gave: a job's label, "0", or an app's "application." name.
        case label(String)
    }

    /// Samples the process twice, `interval` seconds apart, to measure CPU and graphics-chip use now.
    /// With `measured`, uses CPU, disk writes and graphics-chip share the caller already measured (the watcher) and
    /// does not wait.
    /// With `readFiles` false, nothing on disk is touched (no file is checked, read or listed as being written): for a
    /// process stuck waiting on a disk or network drive, where touching its files could leave Cool Head stuck too.
    public static func gather(pid: pid_t, interval: TimeInterval = 1.0,
                              measured: (cores: Double, written: UInt64)? = nil, gpu: Double? = nil, readFiles: Bool = true) -> Evidence? {
        let g1 = measured == nil ? GPU.times()[pid] : nil
        guard let b = Proc.bsd(pid) else { return limited(pid: pid, measured: measured, gpu: gpu) }
        let u1 = measured == nil ? Proc.usage(pid) : nil
        let t1 = Date()
        if measured == nil { Thread.sleep(forTimeInterval: interval) }
        let u2 = Proc.usage(pid)
        let dt = max(0.001, Date().timeIntervalSince(t1))
        let g2 = measured == nil ? GPU.times()[pid] : nil
        let gpuShare = gpu ?? g2.map { GPU.share(from: g1 ?? $0, to: $0, seconds: dt) }
        var now = measured?.cores ?? 0, avg = 0.0, pshare: Double?
        if let z = u2 {
            if let a = u1 { now = max(0, z.cpuSeconds - a.cpuSeconds) / dt }
            let life = Date().timeIntervalSince(b.start)
            if life > 0 { avg = z.cpuSeconds / life }
            if z.cpuSeconds > 0 { pshare = min(1, z.pCoreSeconds / z.cpuSeconds) }
        }

        var chain: [Ancestor] = []
        var p = b.ppid
        while p > 1, chain.count < 12, let pb = Proc.bsd(p) {
            chain.append(Ancestor(pid: p, name: pb.name, path: Proc.path(p), args: Proc.args(p)))
            p = pb.ppid
        }
        if p == 1 { chain.append(Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])) }
        else if p > 1 {
            // a parent owned by another user (root's login, sudo): its path is readable even when its details aren't
            let path = Proc.path(p)
            chain.append(Ancestor(pid: p, name: path.map { ($0 as NSString).lastPathComponent } ?? "unknown", path: path, args: []))
        }

        let files = readFiles ? Proc.openFiles(pid) : []
        let regular = files.filter { !$0.path.hasPrefix("/dev/") && !isCode($0.path) && Evidence.readable($0.path) }
        var writing = Array(Set(regular.filter { $0.writable && !$0.path.hasSuffix(".lock") }.map(\.path))).sorted()
        // stdout and stderr redirected to a file count as writing, whatever the open flags say
        for f in regular where (f.fd == 1 || f.fd == 2) && !writing.contains(f.path) { writing.append(f.path) }
        let locks = Array(Set(regular.filter { $0.path.hasSuffix(".lock") }.map(\.path))).sorted().map {
            Lock(path: $0, note: smallText($0))
        }
        let progress = Progress.find(in: writing)
        let written = measured?.written ?? UInt64(max(0, Int64(bitPattern: (u2?.diskWritten ?? 0) &- (u1?.diskWritten ?? 0))))
        let newest = newestOutput(among: writing, since: b.start)
        // the last line is the newest file's with anything in it, however early it was written: a program that said
        // "waiting for a job" in its first seconds and went quiet is waiting (the start filter is for output only)
        let last = newestOutput(among: writing, since: nil).flatMap { lastLineOf($0.1) }
        var workStart: Date? = b.start
        for l in locks {
            guard let n = l.note, n.contains("\(pid)"), let t = isoTime(in: n), t > b.start else { continue }
            workStart = t
        }

        // its working folder is still named, but not on another volume when files aren't to be touched (finding its
        // project looks for a .git folder there)
        let cwd = Proc.workingDirectory(pid).flatMap { readFiles || !$0.hasPrefix("/Volumes/") ? $0 : nil }
        var e = Evidence(pid: pid, name: b.name, path: Proc.path(pid), args: Proc.args(pid), cwd: cwd,
                        start: b.start, mine: b.uid == getuid(), coresNow: now, coresAverage: avg,
                        performanceShare: pshare, memoryBytes: u2?.footprint ?? 0, ancestors: chain,
                        writing: writing, locks: locks, progress: progress,
                        bytesWrittenDuringSample: written, lastOutput: newest?.0, lastLine: last,
                        savesAsItGoes: false, workStart: workStart, gpuShare: gpuShare)
        e.servedBy = Served.app(pid: pid, path: e.path)
        e.job = Proc.job(pid)
        // read only where the stranded rule looks (a program of yours that launchd has taken over): a browser's
        // thousands of descriptors cost a call each
        if b.uid == getuid(), chain.count == 1, chain[0].pid == 1 { e.network = Proc.hasNetworkSocket(pid) }
        e.childCount = Proc.children(of: pid).count
        return e
    }

    /// What can be known about a process owned by another user (root, or a macOS service account): macOS lets
    /// any user read its path, but not its details. CPU comes from the caller (the watcher reads it from ps).
    static func limited(pid: pid_t, measured: (cores: Double, written: UInt64)?, gpu: Double? = nil) -> Evidence? {
        guard let path = Proc.path(pid) else { return nil }
        let cores = measured?.cores ?? (Proc.cpuPercentByProcess()[pid] ?? 0) / 100
        var e = Evidence(pid: pid, name: (path as NSString).lastPathComponent, path: path, args: [], cwd: nil, start: nil,
                         mine: false, coresNow: cores, coresAverage: cores, performanceShare: nil, memoryBytes: 0,
                         ancestors: [], writing: [], locks: [], progress: nil, bytesWrittenDuringSample: 0,
                         lastOutput: nil, lastLine: nil, savesAsItGoes: false, workStart: nil, gpuShare: gpu)
        e.servedBy = Served.app(pid: pid, path: path)
        return e
    }

    /// How long after a program starts a file's change still counts as the start, not output: a file created and opened
    /// as the program began (a shell's redirect, a log's first touch) carries the start time.
    static let outputSlack: TimeInterval = 3

    /// The latest change to any of these files that is output: a file with something in it, changed after the program
    /// started (see `outputSlack`). A file it holds open that is empty, or last changed when it started, is not output,
    /// so an empty log opened at the start never reads as a sign of life.
    static func newestOutput(among files: [String], since start: Date?) -> (Date, String)? {
        var newest: (Date, String)?
        for w in files {
            guard let a = try? FileManager.default.attributesOfItem(atPath: w),
                  let m = a[.modificationDate] as? Date,
                  ((a[.size] as? NSNumber)?.intValue ?? 0) > 0,
                  start.map({ m.timeIntervalSince($0) > outputSlack }) ?? true else { continue }
            if newest == nil || m > newest!.0 { newest = (m, w) }
        }
        return newest
    }

    /// Only regular files on this Mac's own disks: reading a pipe would wait forever, and a file on a network
    /// volume that has gone away can hang.
    static func readable(_ path: String) -> Bool {
        if path.hasPrefix("/Volumes/") || path.hasPrefix("/net/") || path.hasPrefix("/Network/") { return false }
        return ((try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType) == .typeRegular
    }

    static func isCode(_ path: String) -> Bool {
        path.hasSuffix(".dylib") || path.hasSuffix(".so") || path.contains(".framework/") || path.hasSuffix(".car")
            || path.hasPrefix("/System/") || path.hasPrefix("/usr/lib/") || path.hasPrefix("/private/var/db/")
    }

    /// Using enough of the graphics chip to count as busy (a quarter of it or more).
    public var gpuBusy: Bool { (gpuShare ?? 0) >= GPU.quietShare }

    public static func isLog(_ path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        return ["log", "txt", "out", "err", ""].contains(ext) || path.contains("/Logs/")
    }

    static func lastLineOf(_ path: String) -> String? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 2048 ? size - 2048 : 0)
        // a binary file's bytes are never a line (Progress.isText): its last line shows in Nerdy stuff
        guard let d = try? h.readToEnd(), Progress.isText(d) else { return nil }
        let t = String(decoding: d, as: UTF8.self)       // lossy: the tail may start in the middle of a character
        return t.split(whereSeparator: \.isNewline).last.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { Progress.readable($0) ? $0 : nil }
    }

    /// The first local ISO time in a text, such as 2026-11-14T13:44:55.
    static func isoTime(in text: String) -> Date? {
        guard let r = text.range(of: #"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}"#, options: .regularExpression) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(text[r]))
    }

    /// The text of a lock file if it is short and readable: lock files often say who holds them.
    static func smallText(_ path: String) -> String? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: path),
              let size = a[.size] as? NSNumber, size.intValue > 0, size.intValue < 400,
              let s = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

extension Evidence {
    /// The script a language runtime is running, if any: "build.py" for `python build.py index`.
    public var script: String? { Evidence.script(path: path, name: name, args: args) }

    /// Whether it runs someone's code: a script it was given, or a command on its command line (`zsh -c "…"`). The runtime
    /// itself may be macOS's own; what it runs is the person's.
    public var runsCode: Bool { script != nil || inlineCommand != nil }

    /// Whether a program is a language runtime that runs scripts (Python, Node, a shell, and the like): its program's
    /// name is the runtime's, alone or with a version (python3, python3.12, perl5.34). By the whole name, not its start:
    /// by its start, macOS's sharingd and sharedfilelistd read as shells (review of the protected list, 1 December 2026).
    public static func isRuntime(path: String?, name: String) -> Bool {
        let exe = ((path.map { ($0 as NSString).lastPathComponent }) ?? name).lowercased()
        return exe.range(of: #"^(python|node|ruby|perl|bash|sh|zsh|deno|bun|php)[0-9.]*$"#, options: .regularExpression) != nil
    }

    /// Whether an argument tells a runtime that the next one is code to run, not a script: `-c` for a shell (alone or joined
    /// with other flags, as in -lc) and for Python (-c, -Sc), `-e` and `-p` for Node, `-e` for Ruby and Perl (also joined,
    /// as in -ne and -lne), `-r` for PHP.
    static func givesCode(_ a: String, runtime exe: String) -> Bool {
        func match(_ p: String) -> Bool { a.range(of: p, options: .regularExpression) != nil }
        let shell = exe.range(of: #"^(bash|sh|zsh)[0-9.]*$"#, options: .regularExpression) != nil
        if shell { return match(#"^-[a-zA-Z]*c[a-zA-Z]*$"#) }
        if exe.hasPrefix("python") { return match(#"^-[bBdEIOsSuvx]*c$"#) }
        if exe.hasPrefix("node") || exe.hasPrefix("bun") { return match(#"^-(e|p|pe|ep)$"#) || a.hasPrefix("--eval") || a.hasPrefix("--print") }
        if exe.hasPrefix("ruby") || exe.hasPrefix("perl") { return match(#"^-[nplawsc0-9]*[eE]$"#) }
        if exe.hasPrefix("php") { return a == "-r" }
        return false
    }

    /// A flag that takes a value as its next argument, which is no script's name (`zsh --rcfile x.rc run.sh`).
    static func takesValue(_ a: String, runtime exe: String) -> Bool {
        if exe.range(of: #"^(bash|sh|zsh)[0-9.]*$"#, options: .regularExpression) != nil { return ["--rcfile", "--init-file", "-o", "+o"].contains(a) }
        if exe.hasPrefix("python") { return ["-W", "-X", "-Q"].contains(a) }
        if exe.hasPrefix("node") || exe.hasPrefix("bun") { return ["-r", "--require", "--import", "--loader"].contains(a) }
        if exe.hasPrefix("ruby") { return ["-I", "-r"].contains(a) }
        if exe.hasPrefix("perl") { return a == "-I" }
        return false
    }

    /// The code a runtime was given on its command line (`zsh -c "…"`, `python -c "…"`): a command, never a script's name.
    /// Never together with a script: a script named before such a flag is the script's own option (`zsh build.sh -c release`).
    public var inlineCommand: String? { Evidence.inlineCommand(path: path, name: name, args: args) }

    public static func inlineCommand(path: String?, name: String, args: [String]) -> String? {
        guard isRuntime(path: path, name: name), script(path: path, name: name, args: args) == nil else { return nil }
        let exe = ((path.map { ($0 as NSString).lastPathComponent }) ?? name).lowercased()
        var skip = false
        for (i, a) in args.enumerated().dropFirst() {
            if skip { skip = false; continue }
            if let eq = a.firstIndex(of: "="), a.hasPrefix("--eval=") || a.hasPrefix("--print=") { return String(a[a.index(after: eq)...]) }
            if givesCode(a, runtime: exe) { return i + 1 < args.count ? args[i + 1] : nil }
            if takesValue(a, runtime: exe) { skip = true }
        }
        return nil
    }

    public static func script(path: String?, name: String, args: [String]) -> String? {
        guard isRuntime(path: path, name: name) else { return nil }
        let exe = ((path.map { ($0 as NSString).lastPathComponent }) ?? name).lowercased()
        var skip = false
        for a in args.dropFirst() {
            if skip { skip = false; continue }
            // what follows a flag that gives code is that code, however much it looks like a path
            if givesCode(a, runtime: exe) || a.hasPrefix("--eval=") || a.hasPrefix("--print=") { return nil }
            if takesValue(a, runtime: exe) { skip = true; continue }
            if a.hasPrefix("-") { continue }
            let last = (a as NSString).lastPathComponent
            if last.contains(".") || a.contains("/") { return last }
        }
        return nil
    }

    /// The script and its first plain argument: "build.py index".
    public var task: String {
        guard let s = script else { return name }
        let rest = args.dropFirst().drop { ($0 as NSString).lastPathComponent != s }.dropFirst()
        if let verb = rest.first(where: { !$0.hasPrefix("-") && !$0.contains("/") }) { return "\(s) \(verb)" }
        return s
    }

    /// The project folder it runs in: the top of its git repository, or its working folder.
    public var project: String? {
        guard var dir = cwd, dir != "/", dir != NSHomeDirectory() else { return nil }
        let start = dir
        while dir != "/" && dir != NSHomeDirectory() {
            if FileManager.default.fileExists(atPath: dir + "/.git") { return (dir as NSString).lastPathComponent }
            dir = (dir as NSString).deletingLastPathComponent
        }
        return (start as NSString).lastPathComponent
    }

    /// An app it is safe to offer to quit: the main program of an app installed in an Applications folder, not a
    /// helper inside it and not a script runtime (Homebrew's Python is an app bundle too; quitting it stops a job).
    public var quittableApp: String? { quittableBundle.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension } }

    /// The installed app this process belongs to, even when it is a helper deep inside it (a browser's tab process):
    /// the outermost .app in an Applications folder. For offering to quit the whole app.
    public var outerBundle: String? {
        guard !runsCode, let p = path, let r = p.range(of: ".app/") else { return nil }
        let bundle = String(p[..<r.lowerBound]) + ".app"
        return bundle.hasPrefix("/Applications/") || bundle.hasPrefix(NSHomeDirectory() + "/Applications/") ? bundle : nil
    }

    /// The bundle path of that app, used to find it among running apps.
    public var quittableBundle: String? {
        guard !runsCode, let p = path else { return nil }
        let home = NSHomeDirectory()
        for root in ["/Applications/", home + "/Applications/"] where p.hasPrefix(root) {
            let rest = p.dropFirst(root.count).split(separator: "/", omittingEmptySubsequences: false)
            // <Name>.app/Contents/MacOS/<exe>, and nothing nested
            if rest.count == 4, rest[0].hasSuffix(".app"), rest[1] == "Contents", rest[2] == "MacOS" { return root + rest[0] }
        }
        return nil
    }

    /// Which part of a Chromium browser (Chrome, Edge, Brave, Arc) this is, from its launch arguments: Chrome
    /// renames its helper programs between versions ("Google Chrome Helper (Aperitif Renderer)" in version 157),
    /// but the --type argument stays. nil for anything else.
    public enum BrowserPart: Equatable { case tab, extensionPart, graphics }
    public var browserPart: BrowserPart? {
        guard !runsCode, path?.contains(".app/") == true else { return nil }
        if args.contains("--type=renderer") { return args.contains("--extension-process") ? .extensionPart : .tab }
        if args.contains("--type=gpu-process") { return .graphics }
        return nil
    }

    /// The outermost app bundle this process belongs to, wherever it is installed.
    public var appBundle: String? { Evidence.bundle(path) }

    /// The outermost app bundle in a program's path. Not one inside a framework: macOS keeps some of its own
    /// programs as .app bundles there (Messages' imagent), which aren't apps anyone opens.
    public static func bundle(_ path: String?) -> String? {
        guard let p = path, let r = p.range(of: ".app/") else { return nil }
        let bundle = String(p[..<r.lowerBound])
        return bundle.contains(".framework/") ? nil : bundle + ".app"
    }

    /// The game this process belongs to, by its app bundle, wherever it is installed (Steam keeps games in its own
    /// folder): an app whose details say it is a game (any of macOS's game categories), or anything Steam installed.
    public var gameBundle: String? {
        guard !runsCode, let p = path, let r = p.range(of: ".app/") else { return nil }
        let bundle = String(p[..<r.lowerBound]) + ".app"
        if p.contains("/steamapps/common/") { return bundle }
        let category = Bundle(path: bundle)?.infoDictionary?["LSApplicationCategoryType"] as? String ?? ""
        return category.hasPrefix("public.app-category.") && category.hasSuffix("games") ? bundle : nil
    }

    /// The app bundle the process belongs to, from its own path or its parents': "Claude", "Terminal".
    public var app: String? { Evidence.appName(path) }

    public static func appName(_ path: String?) -> String? {
        guard let path, let r = path.range(of: ".app/") else { return nil }
        let bundle = String(path[..<r.lowerBound])
        return (bundle as NSString).lastPathComponent
    }

    /// Who started it, in plain words.
    public var startedBy: String {
        for a in ancestors {
            if let app = Evidence.appName(a.path) { return app }
            let n = a.name.lowercased()
            if ["sh", "bash", "zsh", "fish"].contains(n), let i = a.args.firstIndex(of: "-c"), i + 1 < a.args.count {
                let detached = ancestors.last?.pid == 1 && ancestors.count <= ancestors.firstIndex(where: { $0.pid == a.pid })! + 2
                return detached ? "a background command, from a window or script that is now closed" : "a shell command"
            }
            if a.path == "/usr/bin/login" { return "Terminal (a login shell)" }
            if a.pid == 1 { return mine && runsCode ? "a command from a window or script that is now closed" : "macOS (launchd)" }
            // the chain stopped at a parent we can't read (the last one, and not launchd)
            if a.pid > 1 && a.pid == ancestors.last?.pid { return "a program Cool Head cannot see (\(a.name))" }
        }
        return ancestors.isEmpty ? "something Cool Head cannot see" : "macOS (launchd)"
    }

    /// The shell command line that launched it, when one did.
    public var launchCommand: String? {
        for a in ancestors {
            if let i = a.args.firstIndex(of: "-c"), i + 1 < a.args.count { return a.args[i + 1] }
        }
        return nil
    }
}

extension Evidence {
    /// A made-up program for another edition's checks, which cannot reach the memberwise init: one of yours, started by
    /// something that has gone (its only ancestor is launchd), with what the stranded-program rule reads and the rest empty.
    @_spi(CoolHeadEditions) public static func forChecks(pid: pid_t, name: String, path: String?, args: [String], cwd: String?, start: Date?,
                                                    coresNow: Double = 0, coresAverage: Double = 0, memoryBytes: UInt64 = 1_000_000,
                                                    writing: [String] = [], lastOutput: Date? = nil, network: Bool? = false) -> Evidence {
        var e = Evidence(pid: pid, name: name, path: path, args: args, cwd: cwd, start: start, mine: true, coresNow: coresNow,
                         coresAverage: coresAverage, performanceShare: nil, memoryBytes: memoryBytes,
                         ancestors: [Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])], writing: writing, locks: [],
                         progress: nil, bytesWrittenDuringSample: 0, lastOutput: lastOutput, lastLine: nil, savesAsItGoes: false, workStart: start)
        e.network = network
        return e
    }
}
