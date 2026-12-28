import Foundation

/// What a busy script or command-line tool is, in plain words for someone who does not know it: three short paragraphs.
/// 1. What it does, and whether anything needs it. It always says what Cool Head cannot read (what a script or program
///    does), so no card reads as an all-clear.
/// 2. Where it came from, and how long ago.
/// 3. Safety, only when there is something to flag (see `Flag`): never a sentence that says "safe".
///
/// Each sentence is written from a signal Cool Head read (see Evidence); where a signal is missing, the sentence says
/// Cool Head could not tell, and never guesses. Only for a script or a command-line tool: an app has its own name and
/// icon, and says what it is.
///
/// The signals, and what each gives:
/// - The program that started it (`ancestors`): an app in the chain names the app; a shell with -c means a command from a
///   window or script; parent 1 (launchd) with no launch item (`job`) means whatever started it has ended.
/// - Its folder and the files it writes: a folder named claude-<user number> directly inside /private/tmp is where
///   Claude Code keeps a session's scratch work, so a program working there was most likely started by Claude Code.
/// - Its program's path: macOS's folders, a temporary folder, and its code signature (`Signing`).
/// - What it started that is still running (`childCount`), and when it started.
public struct Provenance: Equatable {
    public struct Line: Equatable {
        /// The report's name for the paragraph.
        public let label: String
        public let text: String
        /// How Cool Head knows, for the report: the signals the sentence came from.
        public let because: String
    }

    /// What Cool Head read of the program's code signature. A script's program is its interpreter, so a script is not
    /// judged by it.
    public enum Signing: Equatable {
        /// Not read (the caller did not ask): nothing is said about it.
        case notRead
        /// Asked for, and macOS gave no answer.
        case unreadable
        /// Its program's file is no longer there.
        case gone
        case read(NerdyStuff.Origin.Signature)
    }

    /// What the safety paragraph says, if anything.
    public enum Flag: Equatable {
        /// Nothing to flag: no paragraph.
        case none
        /// A signal could not be read, or says only "not signed": one short line, the recommendation unchanged.
        case notSure
        /// The program itself is unsigned (or its signature no longer matches) and runs from a temporary folder, where
        /// programs of its kind do not normally live (miners have run from /private/tmp: see Disguise): Stop it is
        /// recommended, still with its Caution.
        case suspicious
    }

    public let lines: [Line]
    public let flag: Flag
    /// Nothing needs it, from every signal.
    public let notNeeded: Bool
    /// Stop it's one sentence.
    public let stopWords: String?

    /// For the card's block: the paragraphs, in order.
    public var paragraphs: [String] { lines.map(\.text) }

    /// The closed card's reason for recommending Stop it: only for `suspicious`.
    /// The one line the closed card shows when the program looks suspicious.
    public let flagLine: String?

    // MARK: Which programs

    /// Whether the card tells this program's story: a script, or a command-line tool that is not an app.
    public static func applies(_ e: Evidence) -> Bool { e.runsCode || e.appBundle == nil }

    // MARK: Reading the signals

    /// A folder Claude Code makes for a session's scratch work: /private/tmp/claude-<user number>/…, or /tmp/claude-….
    /// The number is a user's own, so another user's folder counts too.
    public static func isClaudeCodeFolder(_ path: String) -> Bool {
        path.range(of: #"^(/private)?/tmp/claude-[0-9]+(/|$)"#, options: .regularExpression) != nil
    }

    /// A folder macOS clears by itself: the shared temporary folders.
    public static func isTemporaryFolder(_ path: String) -> Bool {
        path.range(of: #"^(/private)?/(tmp|var/tmp)(/|$)|^(/private)?/var/folders/[^/]+/[^/]+/T(/|$)"#, options: .regularExpression) != nil
    }

    /// Whether a folder is inside a project kept in git (a .git folder in it or above it, up to your home folder): its name
    /// is then a project's, which says what the work is.
    public static func inProject(_ folder: String) -> Bool {
        var dir = folder
        while dir != "/" && dir != NSHomeDirectory() && !dir.isEmpty {
            if FileManager.default.fileExists(atPath: dir + "/.git") { return true }
            dir = (dir as NSString).deletingLastPathComponent
        }
        return false
    }

    /// The language a script runtime runs, by its program's name, or nil for a program that is not one.
    public static func language(_ e: Evidence) -> String? {
        guard e.script != nil || e.inlineCommand != nil else { return nil }
        let exe = ((e.path ?? e.name) as NSString).lastPathComponent.lowercased()
        let names = ["python": "Python", "node": "Node.js", "ruby": "Ruby", "perl": "Perl", "deno": "Deno", "bun": "Bun", "php": "PHP",
                     "bash": "shell", "sh": "shell", "zsh": "shell"]
        return names.first { exe.hasPrefix($0.key) }?.value
    }

    /// Whatever started it has ended: its parent is launchd, and macOS read no launch item for it (a launch item's
    /// parent is launchd too, but then it was started on purpose and is started again).
    static func starterEnded(_ e: Evidence) -> Bool { e.ancestors.first?.pid == 1 && e.job != .unread && !wasStartedByLaunchItem(e) }

    /// A launch item that started it on purpose. The label "0" and one that starts with "application." are the Terminal's or
    /// another app's, inherited by every command run from it: no launch item.
    static func wasStartedByLaunchItem(_ e: Evidence) -> Bool {
        if case .label(let l) = e.job { return l != "0" && !l.hasPrefix("application.") }
        return false
    }

    /// The app that started it, by the first app in its chain of parents.
    static func starterApp(_ e: Evidence) -> String? { e.ancestors.lazy.compactMap { Evidence.appName($0.path) }.first }

    /// Whether the command it runs loads one of Claude Code's shell snapshots (~/.claude/shell-snapshots/…), which Claude Code
    /// makes for the shells it starts.
    public static func isClaudeCodeShell(_ e: Evidence) -> Bool {
        e.inlineCommand?.contains("/.claude/shell-snapshots/") == true
    }

    /// How long, in words that reach days (Fmt.duration stops at hours): "3 hours", "about 4 days".
    @_spi(CoolHeadEditions) public static func span(_ s: TimeInterval) -> String {
        s >= 48 * 3600 ? "about \(Int((s / 86_400).rounded())) days" : Fmt.duration(s)
    }

    /// What the safety paragraph says for this program: a program that is itself the thing running (not an interpreter
    /// running a script), and not macOS's own.
    static func flag(_ e: Evidence, _ signing: Signing) -> Flag {
        guard !e.runsCode, let path = e.path, !CaseReport.isMacOS(path) else { return .none }
        // an unsigned program Go builds and runs (go run, go test) lives in a temporary folder too
        let temporary = isTemporaryFolder(path) && !path.contains("/go-build")
        switch signing {
        case .notRead: return .none
        case .unreadable: return .notSure
        case .gone: return temporary ? .suspicious : .notSure
        case .read(let s):
            switch s {
            case .unsigned, .broken: return temporary ? .suspicious : .notSure
            default: return .none      // signed, ad hoc, or a developer's own certificate (what a program built on this Mac carries)
            }
        }
    }

    private static func capitalizedFirst(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    // MARK: Making it

    public static func make(_ e: Evidence, signing: Signing = .notRead, now: Date = Date()) -> Provenance? {
        guard applies(e) else { return nil }
        let home = NSHomeDirectory()
        let shown = { (p: String) in NerdyStuff.redactedText(p) }
        // a script run by macOS's own interpreter is still the person's job, not macOS's (see Protected.offersActions)
        let macOS = e.script == nil && e.inlineCommand == nil && (e.path.map(CaseReport.isMacOS) ?? false)
        let language = language(e)
        let ended = starterEnded(e)
        let app = starterApp(e)
        let folders = ([e.cwd].compactMap { $0 } + e.writing).filter(isClaudeCodeFolder)
        let age = e.start.map { now.timeIntervalSince($0) }
        let ago = age.flatMap { $0 >= 3600 ? span($0) : nil }

        // 1. What it does, and whether anything needs it
        var does: String, doesBecause: [String] = []
        let joiner = e.script != nil || e.inlineCommand != nil ? "and" : "that"
        if let s = e.script {
            does = language == "shell" ? "It runs a shell script" : "It runs a \(language.map { "\($0) " } ?? "")script"
            doesBecause.append("its program is \((e.path.map { ($0 as NSString).lastPathComponent }) ?? e.name), running \(s)")
        } else if e.inlineCommand != nil {
            does = "It runs a \(language ?? "shell") command"
            doesBecause.append("its program is \((e.path.map { ($0 as NSString).lastPathComponent }) ?? e.name), given code to run with -c, not a script")
        } else {
            does = "It is a command-line program"
            doesBecause.append("its program is \(e.name), and not inside an app")
        }
        if let first = e.writing.first {
            let place = isTemporaryFolder(first) ? "in a temporary folder" : first.hasPrefix(home + "/") ? "in your folders" : "to disk"
            let files = e.writing.filter { !Evidence.isLog($0) }.count > 1 ? "files" : "a file"
            does += " \(joiner) writes \(files) \(place)"
            doesBecause.append("it has \(e.writing.count) \(e.writing.count == 1 ? "file" : "files") open for writing, such as \(shown(first))")
        } else {
            does += " \(joiner) writes no file Cool Head can see"
            doesBecause.append("no file open for writing, proc_pidfdinfo")
        }
        does += e.script != nil ? " (Cool Head cannot read what the script does)." : e.inlineCommand != nil ? " (Cool Head cannot read what the command does)." : " (Cool Head cannot read what a program does)."

        var needed: String, neededBecause: [String] = []
        var depends: [String] = [], stopHead: [String] = []
        var notNeeded = false
        if macOS {
            needed = "It is part of macOS, so stopping it can break things."
            neededBecause.append("its program is in a macOS folder")
        } else {
            let kids = e.childCount
            if let app {
                depends.append("\(app), which started it, is still open and may be waiting for it")
                stopHead.append("\(app) may be waiting for it and may show an error")
            } else if e.launchCommand != nil, !ended {
                depends.append("the command that started it is still running and may be waiting for it")
                stopHead.append("the command that started it may show an error")
            }
            if let k = kids, k > 0 {
                depends.append("it started \(k) \(k == 1 ? "program that is" : "programs that are") still running")
                stopHead.append("the \(k == 1 ? "program" : "\(k) programs") it started may stop working")
            }
            let launched = wasStartedByLaunchItem(e)
            if launched { depends.append("a launch item starts it, so it comes back after you stop it") }
            if !depends.isEmpty {
                let all = capitalizedFirst(depends.joined(separator: ", and "))
                needed = launched ? all + "." : all + ", so it may be needed."
                neededBecause.append("a program still running depends on it, by its parents, children, and launch item")
            } else if e.job == .unread || kids == nil {
                needed = "Cool Head could not check whether anything needs it."
                neededBecause.append(e.job == .unread ? "macOS hides its launch item from Cool Head" : "the programs it started could not be read")
            } else if ended && !folders.isEmpty {
                // only with a second signal: a program that was started in Claude Code's scratch folder and whose starter is gone
                notNeeded = true
                needed = "Nothing started it again, nothing it started is running, and what started it is gone, so it is probably not needed."
                neededBecause.append("no launch item; its parent is launchd (process 1), so what started it is gone; 0 programs it started are running; its folder is Claude Code's scratch folder")
                stopHead.append("no program Cool Head can see depends on it")
            } else if ended {
                // a daemon looks the same (parent 1, no launch item, no children), and Cool Head does not read connections
                if e.network == false {
                    needed = "Nothing started it again, nothing it started is running, and it has no network connection, but Cool Head cannot see whether a program uses it in another way."
                    neededBecause.append("no launch item; its parent is launchd (process 1); 0 programs it started are running; no open network connection when Cool Head looked; other connections to programs are not read")
                } else {
                    needed = "Nothing started it again and nothing it started is running, but Cool Head cannot see whether a program is connected to it."
                    neededBecause.append("no launch item; its parent is launchd (process 1); 0 programs it started are running; connections to other programs are not read")
                }
            } else {
                needed = "Nothing it started is running, but Cool Head cannot tell whether anything else needs it."
                neededBecause.append("0 programs it started are running; its parent could not be read")
            }
        }
        var lines = [Line(label: "What it does and whether it is needed", text: does + " " + needed,
                          because: doesBecause.joined(separator: "; ") + "; " + neededBecause.joined(separator: "; "))]

        // 2. Where it came from
        let when = ago.map { " \($0) ago" } ?? ""
        var from: String, fromBecause: [String] = []
        // its starter is gone; where nothing is connected to it either, and nothing speaks for it (it started nothing, is not an app
        // or a server or tool left on purpose, and wrote nothing lately), it is probably forgotten (Cool Head reads sockets once)
        let forgotten = e.network == false && e.childCount == 0 && e.appBundle == nil && !Stranded.names(e).contains(where: Stranded.onPurpose)
            && !(e.lastOutput.map { now.timeIntervalSince($0) < Stranded.Limits().recentWrite } ?? false)
        func addLeftoverSentence() {
            if forgotten {
                from += " That session is over, and nothing is connected to the program (no network connection), so it is probably forgotten, though Cool Head cannot be sure."
                fromBecause.append("its parent is launchd (process 1) and no launch item started it; it had no open network connection when Cool Head looked; it started no program, is not inside an app, and wrote nothing in the last 2 hours")
            } else {
                from += " That session is over, so this is a leftover."
                fromBecause.append("its parent is launchd (process 1) and no launch item started it")
            }
        }
        if let app {
            from = "\(app) started it\(when)."
            fromBecause.append("\(app) is its parent or one of its parents")
            if !folders.isEmpty { from += " Its folder is Claude Code's scratch folder."; fromBecause.append("its folder, \(shown(folders[0])), is inside /private/tmp/claude-<user number>") }
        } else if !folders.isEmpty {
            from = "Its folder is Claude Code's scratch folder, so Claude Code most likely started it\(when)."
            fromBecause.append("its folder, \(shown(folders[0])), is inside /private/tmp/claude-<user number>, which Claude Code makes for its sessions")
            if ended { addLeftoverSentence() }
        } else if isClaudeCodeShell(e) {
            from = "Its command loads one of Claude Code's shell snapshots, so Claude Code most likely started it\(when)."
            fromBecause.append("its command line sources a file in .claude/shell-snapshots, which Claude Code makes for its shells")
            if ended { addLeftoverSentence() }
        } else if e.launchCommand != nil {
            from = "A command from a window or script started it\(when), and it is still running."
            fromBecause.append("a shell with -c is among its parents, and still running")
        } else if wasStartedByLaunchItem(e), case .label(let l) = e.job {
            from = "A background item started it\(when)."
            fromBecause.append("macOS's launch system names the item \(l)")
        } else {
            from = "Cool Head cannot tell what started it." + (ago.map { " It started \($0) ago." } ?? "")
            fromBecause.append("no app or shell among its parents, and no launch item read")
        }
        if ago != nil { fromBecause.append("its start time, proc_pidinfo") }
        lines.append(Line(label: "Where it came from", text: from, because: fromBecause.joined(separator: "; ")))

        // 3. Safety, only when there is something to flag
        let flag = flag(e, signing)
        var flagLine: String? = nil
        switch flag {
        case .none: break
        case .suspicious:
            let gone: Bool = { if case .gone = signing { return true }; return false }()
            lines.append(Line(label: "Safety",
                              text: gone ? "This looks suspicious because the program's file is gone and it runs from a temporary folder, where programs of its kind do not normally live. Stop it unless you know what it is."
                                         : "This looks suspicious because the program itself is not signed and runs from a temporary folder, where programs of its kind do not normally live. Stop it unless you know what it is.",
                              because: (gone ? "its program's file no longer exists" : "its code signature is missing or no longer matches") + ", and its program was at \(e.path.map(shown) ?? "an unknown path"), in a temporary folder"))
            flagLine = gone ? "This looks suspicious because the program's file is gone and it runs from a temporary folder. Stop it unless you know what it is."
                            : "This looks suspicious because the program is not signed and runs from a temporary folder. Stop it unless you know what it is."
        case .notSure:
            if case .read = signing {
                lines.append(Line(label: "Safety", text: "Possible risk: the program is not signed, so Cool Head cannot tell who made it.",
                                  because: "its code signature is missing or no longer matches"))
            } else if case .gone = signing {
                lines.append(Line(label: "Safety", text: "Possible risk: the program's file is gone, so Cool Head cannot tell who made it.",
                                  because: "its program's file no longer exists"))
            } else {
                lines.append(Line(label: "Safety", text: "Possible risk: Cool Head could not read the program's signature, so it cannot tell who made it.",
                                  because: "macOS gave no answer for its code signature, or its file is gone"))
            }
        }

        // Stop it's one sentence: what depends on it, then what is left unfinished; nil when nothing concrete is known
        let tail = e.writing.isEmpty ? "anything unsaved is lost" : "a file it is writing may be left unfinished"
        let head = flag == .suspicious ? [] : stopHead
        let stop: String? = flag != .suspicious && head.isEmpty ? nil
            : "This ends it now" + (head.isEmpty ? "" : ", and " + head.joined(separator: " and ")) + "; " + tail + "."
        return Provenance(lines: lines, flag: flag, notNeeded: notNeeded, stopWords: stop, flagLine: flagLine)
    }

    // MARK: On the options

    /// Run it cooler, for a program with a story: one sentence, then the undo.
    public static let coolerWords = CardTemplate.says("This lets it finish later, and nothing is lost.", undo: true)

    /// The report's first section: each paragraph with how Cool Head knows.
    public var reportLines: [String] {
        lines.map { "\($0.label): \($0.text) (\($0.because).)" }
    }
}
