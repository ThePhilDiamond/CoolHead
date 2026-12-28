import Foundation

/// A program of yours that has probably been left running by mistake: whatever started it has gone, and it still costs
/// the Mac something. Evaluated 10 December 2026 (stranded-programs.md in the side-session notes).
///
/// This only decides; nothing here shows a card or stops anything. A program is stranded when all of these hold:
/// - It is yours and not on Protected's list (macOS, security software, Cool Head).
/// - Its parent is launchd, so whatever started it (a Terminal window, a script, a tool session) has ended; and no
///   launchd job or app started it (`Evidence.job` read "none"). Where macOS hides the environment (its own /bin/sh and
///   Python), that can't be read, and only a program in a temp or scratch folder counts.
/// - It is not an app or part of one (apps have windows and helpers that macOS and the app manage).
/// - For a card, it costs something now, held for long: a quarter of a core on average since it started and still a tenth now, for
///   an hour or more; or 500 MB or more, for a day or more (so a big program doing nothing counts; a small idle one,
///   or one that only wakes often, never does).
///   The Settings list (Pro) drops this and instead asks for a day's age and a home in a temp or scratch folder.
/// - Nothing speaks for it: no internet socket (a server, tunnel, download, or sync), no database or sync program by
///   name, and, unless it lives under a temp or scratch folder, no write to its own files in the last 2 hours
///   (a long job saves a checkpoint or log now and then).
///
/// Known limits, said in the card's words and the pull request: a `nohup` job whose Terminal was closed looks the same
/// as a forgotten one (only its cost and its quiet output tell them apart); a program playing audio is only known by
/// its being an app, which is already left alone; wakeups aren't read, so a loop that does nothing but wake is never
/// flagged.
public enum Stranded {
    /// The bars, as properties so a test can lower them and start a real process that has not run for an hour.
    public struct Limits: Equatable {
        public var cpuAverage = 0.25
        public var cpuNow = 0.1
        public var cpuAge: TimeInterval = 3600
        public var memory: UInt64 = 500_000_000
        public var memoryAge: TimeInterval = 24 * 3600
        public var recentWrite: TimeInterval = 2 * 3600
        /// How old a leftover with no cost must be to be listed (the list's form of the rule, `listVerdict`).
        public var quietAge: TimeInterval = 24 * 3600
        public init() {}
    }

    /// The two places a stranded program can show, and which of them are Pro's (Phil, 10 December 2026): the line on the
    /// busy-program card, which free copies have; and the Settings list, which also reaches quiet programs. Where the
    /// free and Pro line sits is this one set, the record of which part is whose. The Settings list is not in this repository:
    /// another edition adds it (see SettingsUnit), so nothing here asks for it; the card line is in every copy.
    public enum Part: Equatable { case cardLine, settingsList }
    public static let proOnly: Set<Part> = [.settingsList]
    public static func available(_ part: Part, pro: Bool, proOnly: Set<Part> = Stranded.proOnly) -> Bool {
        pro || !proOnly.contains(part)
    }

    public enum Cost: Equatable {
        case cpu(cores: Double)
        case memory(bytes: UInt64)
        /// Costs nothing worth a card (the list's form of the rule): it is listed for being left, not for what it uses.
        case quiet
    }

    public struct Verdict: Equatable {
        public let cost: Cost
        /// Under a temp or scratch folder: where tools leave their throwaway work.
        public let inScratch: Bool
        /// How long it has run.
        public let age: TimeInterval
        @_spi(CoolHeadEditions) public init(cost: Cost, inScratch: Bool, age: TimeInterval) {
            self.cost = cost; self.inScratch = inScratch; self.age = age
        }
    }

    /// Programs a person starts on purpose and leaves running: databases, syncs, tunnels, and notebooks.
    public static let leftOnPurpose: Set<String> = [
        "postgres", "postmaster", "mysqld", "mariadbd", "mongod", "redis-server", "valkey-server", "sqlite3",
        "rsync", "rclone", "syncthing", "restic", "borg", "ssh", "autossh", "sshd", "mosh-server",
        "jupyter", "jupyter-lab", "jupyter-notebook", "ollama", "caddy", "nginx", "minio", "mysqld_safe",
        "qemu-system-aarch64", "qemu-system-x86_64", "limactl", "colima", "docker", "dockerd", "emacs", "tmux", "screen",
    ]

    public static func isScratch(_ path: String?) -> Bool {
        guard let given = path else { return false }
        let p = (given as NSString).standardizingPath          // "/tmp/../Users/x" is not scratch; "/tmp" itself is
        return ["/private/tmp", "/tmp", "/private/var/folders", "/var/folders"].contains { p == $0 || p.hasPrefix($0 + "/") }
    }

    /// Whether a shell's `-c` command (`sh -c 'while [ ! -f /tmp/x ]; do sleep 1; done'`) names a path in scratch, other than
    /// one it only writes to (`> /tmp/log`). Only the argument after `-c` of a shell is read.
    static func commandMentionsScratch(_ args: [String]) -> Bool {
        guard let shell = args.first.map({ ($0 as NSString).lastPathComponent }), ["sh", "bash", "zsh", "dash"].contains(shell),
              let c = args.firstIndex(of: "-c"), c + 1 < args.count else { return false }
        let tokens = args[c + 1].split(whereSeparator: { " \t\n;&|()[]{}\"'=".contains($0) }).map(String.init)
        for (i, t) in tokens.enumerated() where isScratch(t) {
            if i > 0, tokens[i - 1].hasSuffix(">") { continue }
            return true
        }
        return false
    }

    /// Whether a name is one of those, alone or with a suffix (postgres-18, jupyter-lab).
    static func onPurpose(_ name: String) -> Bool {
        leftOnPurpose.contains { name == $0 || name.hasPrefix($0 + "-") }
    }

    /// The program's own name, and the script's when a runtime runs one, as `leftOnPurpose` is matched against.
    static func names(_ e: Evidence) -> [String] {
        let exe = ((e.path.map { ($0 as NSString).lastPathComponent }) ?? e.name).lowercased()
        var out = [exe]
        if e.script != nil { for a in e.args.dropFirst().prefix(3) { out.append((a as NSString).lastPathComponent.lowercased()) } }
        return out
    }

    /// The signals every form of the rule shares: yours, parent gone, no job, not an app, nothing speaks for it. Its
    /// scratch flag and age; nil when any signal is missing.
    static func signals(_ e: Evidence, limits: Limits, now: Date, readCommands: Bool = false) -> (scratch: Bool, age: TimeInterval)? {
        guard Protected.reason(e) == nil else { return nil }
        guard e.ancestors.count == 1, e.ancestors[0].pid == 1 else { return nil }          // started by something that has gone
        let home = isScratch(e.cwd) || isScratch(e.path)            // where it lives
        // or works on something there; the list form also reads a shell's `-c` command, which the card form never does
        let scratch = home || e.args.contains(where: isScratch) || (readCommands && commandMentionsScratch(e.args))
        switch e.job {
        case .none: break
        case .label(let l) where l == "0": break
        // a launch agent started it; but a label that begins "application." is an app's own, which its terminal and its
        // tool sessions pass on to what they start, and it stays after the app has gone
        case .label(let l): if !l.hasPrefix("application.") { return nil }
        // macOS hides the environment of its own programs (/bin/sh, /usr/bin/python3), so a job can't be ruled out: only a
        // program in a temp or scratch folder, which no launch agent runs from, is taken as started by hand
        case .unread: if !scratch { return nil }
        }
        guard e.appBundle == nil, let start = e.start else { return nil }
        guard e.network == false else { return nil }          // an open socket, or one that can't be read, speaks for it
        guard !names(e).contains(where: onPurpose) else { return nil }
        let age = now.timeIntervalSince(start)
        // its output may be anywhere (ffmpeg writing /tmp/out.mp4 from a project folder), so only a program that lives in
        // scratch is excused from the write veto
        if !home, let w = e.lastOutput, now.timeIntervalSince(w) < limits.recentWrite { return nil }
        return (scratch, age)
    }

    /// The card's form of the rule: stranded, and it costs something worth a card, held for long.
    public static func verdict(_ e: Evidence, limits: Limits = Limits(), now: Date = Date()) -> Verdict? {
        guard let (scratch, age) = signals(e, limits: limits, now: now) else { return nil }
        if age >= limits.cpuAge, e.coresAverage >= limits.cpuAverage, e.coresNow >= limits.cpuNow {
            return Verdict(cost: .cpu(cores: e.coresNow), inScratch: scratch, age: age)
        }
        if age >= limits.memoryAge, e.memoryBytes >= limits.memory {
            return Verdict(cost: .memory(bytes: e.memoryBytes), inScratch: scratch, age: age)
        }
        return nil
    }

    /// The Settings list's form of the rule (Pro): everything the card finds, and also the quiet leftovers, which use
    /// almost no processor and so never earn a warning card. With no cost to go by, the rule asks for more of the rest:
    /// the program lives in or works on something in a temp or scratch folder (where tools leave their work; a project
    /// folder's `nohup` job is not listed), and it is a day old.
    public static func listVerdict(_ e: Evidence, limits: Limits = Limits(), now: Date = Date()) -> Verdict? {
        if let v = verdict(e, limits: limits, now: now) { return v }
        guard let (scratch, age) = signals(e, limits: limits, now: now, readCommands: true), scratch, age >= limits.quietAge else { return nil }
        // with no cost to go by, any recent write is a sign of work, even in scratch
        if let w = e.lastOutput, now.timeIntervalSince(w) < limits.recentWrite { return nil }
        return Verdict(cost: .quiet, inScratch: true, age: age)
    }
}
