import Foundation

/// Checks for a busy script's or command-line tool's story in plain words (see Provenance): where it came from, what it is
/// doing, whether it is safe, and whether anything needs it, each from a signal Cool Head read and saying so where it
/// could not read one; what that does to the card's headline, its options, and its report.
extension Fixture {
    static func programStorySamples(_ now: Date) -> [(String, Card)] { [] }

    static let pythonTools = "/Library/Developer/CommandLineTools/Library/Frameworks/Python3.framework/Versions/3.9/Resources/Python.app/Contents/MacOS/Python"
    static let scratch = "/private/tmp/claude-501/s/0123456789ab/scratchpad/job"
    static let scratchOutput = "/private/tmp/claude-501/-Users-someone-project/0123/tasks/abc.output"

    /// A script as Cool Head sees it, with these parents.
    static func storyProcess(path: String = pythonTools, script: String? = "gen32.py", inline: String? = nil, cwd: String? = scratch, writing: [String] = [scratchOutput],
                             parents: [Evidence.Ancestor] = [Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])],
                             job: Evidence.Job = .none, children: Int? = 0, mine: Bool = true, lastOutput: Date? = nil, start: Date) -> Evidence {
        var e = Evidence(pid: 99999, name: (path as NSString).lastPathComponent, path: path, args: inline.map { [path, "-c", $0] } ?? script.map { [path, $0] } ?? [path], cwd: cwd,
                         start: start, mine: mine, coresNow: 1, coresAverage: 1, performanceShare: nil, memoryBytes: 500_000_000,
                         ancestors: parents, writing: writing, locks: [], progress: nil, bytesWrittenDuringSample: 0, lastOutput: lastOutput,
                         lastLine: nil, savesAsItGoes: false, workStart: start)
        e.job = job
        e.childCount = children
        return e
    }

    static func programStoryChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        let start = now.addingTimeInterval(-91 * 3600)
        let busy = now.addingTimeInterval(-22 * 60)
        func paragraphs(_ e: Evidence, _ signing: Provenance.Signing = .notRead) -> [String] { Provenance.make(e, signing: signing, now: now)?.paragraphs ?? [] }
        let leftover = storyProcess(start: start)

        // the case that started this: a leftover script in Claude Code's scratch folder, its starter gone: two short paragraphs
        let want = [
            "It runs a Python script and writes a file in a temporary folder (Cool Head cannot read what the script does). Nothing started it again, nothing it started is running, and what started it is gone, so it is probably not needed.",
            "Its folder is Claude Code's scratch folder, so Claude Code most likely started it about 4 days ago. That session is over, so this is a leftover.",
        ]
        out.append(("story-leftover-scratch-script", paragraphs(leftover) == want, "\(paragraphs(leftover))"))

        // with its connections read and none open, the same program is "probably forgotten", with the limit said
        var quietLeft = leftover; quietLeft.network = false
        var wired = leftover; wired.network = true
        let forgotten = "That session is over, and nothing is connected to the program (no network connection), so it is probably forgotten, though Cool Head cannot be sure."
        let qp = paragraphs(quietLeft)
        out.append(("story-leftover-probably-forgotten", qp.count == 2 && qp[1] == "Its folder is Claude Code's scratch folder, so Claude Code most likely started it about 4 days ago. " + forgotten
                    && paragraphs(wired) == want && paragraphs(leftover) == want, "\(qp)"))
        // a program started by a shell snapshot gets the same words; one whose starter (a shell) is still there gets none
        let shellLeft = storyProcess(path: "/bin/zsh", script: nil, inline: "source /Users/x/.claude/shell-snapshots/snapshot-zsh-1.sh && sleep 999", cwd: nil, writing: [], start: start)
        var shellQuiet = shellLeft; shellQuiet.network = false
        let alive = storyProcess(parents: [Evidence.Ancestor(pid: 5, name: "zsh", path: "/bin/zsh", args: []), Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])], start: start)
        var aliveQuiet = alive; aliveQuiet.network = false
        let sq = paragraphs(shellQuiet), aq = paragraphs(aliveQuiet)
        out.append(("story-forgotten-words-need-an-ended-starter", sq.count == 2 && sq[1].hasSuffix(forgotten) && aq.count == 2 && !aq.joined().contains("probably forgotten"),
                    "\(sq) | \(aq)"))
        // the same words never sit beside a paragraph that says it may be needed or cannot see a connection
        out.append(("story-forgotten-agrees-with-needed", sq[0].contains("it has no network connection") && !sq[0].contains("is connected to it") && !sq.joined().contains("no window"), "\(sq)"))
        // and only when nothing speaks for it: children, an app, a server left on purpose, a recent write
        func saysForgotten(path: String = pythonTools, children: Int? = 0, wrote: Date? = nil) -> Bool {
            var e = storyProcess(path: path, children: children, lastOutput: wrote, start: start); e.network = false
            return paragraphs(e).joined().contains("probably forgotten")
        }
        let speaks = saysForgotten(children: 2) || saysForgotten(path: "/Applications/Tool.app/Contents/MacOS/python3") || saysForgotten(path: "/opt/homebrew/bin/postgres")
            || saysForgotten(wrote: now.addingTimeInterval(-60))
        out.append(("story-forgotten-needs-nothing-to-speak-for-it", !speaks && saysForgotten() && saysForgotten(wrote: now.addingTimeInterval(-3 * 3600)), "children, app, server, recent write"))

        // the card: the script names it (a scratch folder's name says nothing), and its options say what depends on it, one sentence each
        let card = Card.make(leftover, now: now, busySince: busy)
        let stop = card.fixes.first { $0.kind == .stop }, cooler = card.fixes.first { $0.kind == .cooler }
        let r2 = card.headline == "The Python script gen32.py is still busy after 22 minutes. This is more than usual."
            && card.provenance?.lines.count == 2
            && cooler?.consequence == "This lets it finish later, and nothing is lost. You can undo this."
            && stop?.consequence == "This ends it now, and no program Cool Head can see depends on it; a file it is writing may be left unfinished."
            && card.recommended?.id != "stop"
        out.append(("story-card-headline-and-options", r2, "\(card.headline) | \(cooler?.consequence ?? "none") | \(stop?.consequence ?? "none") | \(card.recommended?.id ?? "none")"))

        // the report: a plain section first, each paragraph with how Cool Head knows, and the five parts after it unchanged
        func liveCard(_ c: Card) -> LiveCard { Watcher.busyCard(leftover, pid: 99999, card: c, helper: nil, buildFolder: nil, busySince: busy, now: now, alsoBusy: [], log: []) }
        let lines = liveCard(card).nerdy?.lines() ?? []
        let five = NerdyStuff.withoutPlain(lines)
        let plain = Array(lines.prefix { $0 != "What Cool Head saw" })
        var bare = card; bare.provenance = nil
        let r3 = lines.first == "In plain words" && plain.count == 3 && five.first == "What Cool Head saw"
            && plain.dropFirst().allSatisfy { $0.hasSuffix(".)") && $0.contains(" (") }
            && plain.contains { $0.hasPrefix("Where it came from:") && $0.contains("is inside /private/tmp/claude-<user number>") && $0.contains("its parent is launchd (process 1)") }
            && five == (liveCard(bare).nerdy?.lines() ?? [])
        out.append(("story-report-plain-first", r3, "\(plain)"))

        // where Claude Code's folder is, and is not: the number is a user's, the folder is directly inside the temporary folder
        let folders: [(String, Bool)] = [("/private/tmp/claude-501/s/x", true), ("/tmp/claude-502", true), ("/private/tmp/claude-501", true),
                                         ("/private/tmp/claude-x/s", false), ("/private/tmp/notclaude-501/s", false),
                                         ("/Users/someone/tmp/claude-501/s", false), ("/private/tmp/project/claude-501", false)]
        let wrong = folders.filter { Provenance.isClaudeCodeFolder($0.0) != $0.1 }
        out.append(("story-claude-folder-exact", wrong.isEmpty, "\(wrong)"))

        // a script in a project's folder in /tmp is named by the project, not the script; one in a home folder by its folder
        let inRepo = NSTemporaryDirectory() + "story-repo-\(UUID().uuidString.prefix(6))"
        let fm = FileManager.default
        try? fm.createDirectory(atPath: inRepo + "/.git", withIntermediateDirectories: true)
        try? fm.createDirectory(atPath: inRepo + "/sub", withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: inRepo) }
        let named = Card.subject(storyProcess(cwd: inRepo + "/sub", start: start))
        let home = Card.subject(storyProcess(cwd: NSHomeDirectory() + "/Documents/Photo Export", start: start))
        let r5 = named == (inRepo as NSString).lastPathComponent && home == "Photo Export" && Card.subject(leftover) == "The Python script gen32.py"
        out.append(("story-subject-by-folder", r5, "in a repo: \(named); in a home folder: \(home)"))

        // each origin: an app that started it and is open, a window's command still running, a launch item, nothing readable
        let terminal = [Evidence.Ancestor(pid: 400, name: "zsh", path: "/bin/zsh", args: ["zsh"]),
                        Evidence.Ancestor(pid: 300, name: "Terminal", path: "/System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal", args: []),
                        Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])]
        let recent = now.addingTimeInterval(-600)
        let opened = paragraphs(storyProcess(cwd: "/Users/someone/work", writing: [], parents: terminal, start: now.addingTimeInterval(-3 * 3600)))
        let closed = storyProcess(cwd: "/Users/someone/work", writing: [], parents: [
            Evidence.Ancestor(pid: 5000, name: "sh", path: "/bin/sh", args: ["sh", "-c", "python gen32.py"]),
            Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])], start: now.addingTimeInterval(-2 * 3600))
        let item = paragraphs(storyProcess(cwd: "/Users/someone/work", writing: [], job: .label("com.example.helper"), start: recent))
        let blind = paragraphs(storyProcess(cwd: nil, writing: [], parents: [], job: .unread, children: nil, mine: false, start: now.addingTimeInterval(-6 * 3600)))
        let r6 = opened.count == 2 && opened[1] == "Terminal started it 3 hours ago."
            && opened[0].hasSuffix("Terminal, which started it, is still open and may be waiting for it, so it may be needed.")
            && paragraphs(closed)[1] == "A command from a window or script started it 2 hours ago, and it is still running."
            && item[1] == "A background item started it." && item[0].hasSuffix("A launch item starts it, so it comes back after you stop it.")
            && blind[1] == "Cool Head cannot tell what started it. It started 6 hours ago."
            && blind[0].hasSuffix("Cool Head could not check whether anything needs it.")
        out.append(("story-origin-each-signal", r6, "\(opened) | \(paragraphs(closed)) | \(item) | \(blind)"))

        // not needed only when every signal says so: a program it started that is still running, or one not read, is not "probably not"
        let kids = paragraphs(storyProcess(children: 2, start: start))[0]
        let unreadKids = paragraphs(storyProcess(children: nil, start: start))[0]
        let r7 = kids.hasSuffix("It started 2 programs that are still running, so it may be needed.") && unreadKids.hasSuffix("Cool Head could not check whether anything needs it.")
            && Provenance.make(storyProcess(children: 2, start: start), now: now)?.notNeeded == false
            && Provenance.make(leftover, now: now)?.notNeeded == true
        out.append(("story-not-needed-needs-every-signal", r7, "\(kids) | \(unreadKids)"))
        // and then Stop it says what depends on it, never "nothing else loses anything"
        let kidsStop = Card.make(storyProcess(children: 2, start: start), now: now, busySince: busy).fixes.first { $0.kind == .stop }?.consequence ?? ""
        out.append(("story-stop-names-what-depends-on-it", kidsStop == "This ends it now, and the 2 programs it started may stop working; a file it is writing may be left unfinished.", kidsStop))

        // macOS's own program is "part of macOS"; a script run by macOS's interpreter is still the person's own
        let zip = paragraphs(storyProcess(path: "/usr/bin/zip", script: nil, cwd: "/Users/someone/work", writing: [], start: start))
        let sysPython = paragraphs(storyProcess(path: "/usr/bin/python3", cwd: "/Users/someone/work", writing: [], start: start))
        let r8 = zip[0].hasSuffix("It is part of macOS, so stopping it can break things.") && sysPython[0].hasPrefix("It runs a Python script") && !sysPython[0].contains("part of macOS")
        out.append(("story-macos-versus-script-in-macos", r8, "\(zip[0]) | \(sysPython[0])"))

        // an app tells its own story: no block for a program inside an app
        let app = Evidence.sample(name: "Photo Export", path: "/Applications/Photo Export.app/Contents/MacOS/Photo Export", start: start, cores: 2)
        let appCard = Card.make(app, now: now, busySince: now.addingTimeInterval(-3600))
        out.append(("story-not-for-apps", Provenance.make(app, now: now) == nil && appCard.provenance == nil, "\(appCard.provenance == nil)"))

        // safety, only when there is something to flag
        let tmpTool = storyProcess(path: "/private/tmp/updater", script: nil, cwd: nil, writing: ["/private/tmp/out.dat"], parents: [], job: .none, children: 0, start: start)
        let homeTool = storyProcess(path: NSHomeDirectory() + "/bin/render", script: nil, cwd: nil, writing: [], parents: [], job: .none, children: 0, start: start)
        func flag(_ e: Evidence, _ s: Provenance.Signing) -> Provenance.Flag { Provenance.make(e, signing: s, now: now)?.flag ?? .none }
        let signed: [(String, Provenance.Signing, Evidence, Provenance.Flag)] = [
            ("unsigned in a temporary folder", .read(.unsigned), tmpTool, .suspicious),
            ("broken in a temporary folder", .read(.broken), tmpTool, .suspicious),
            ("unsigned elsewhere", .read(.unsigned), homeTool, .notSure),
            ("signature unreadable", .unreadable, homeTool, .notSure),
            ("ad hoc, as a program built here", .read(.adHoc), tmpTool, .none),
            ("a developer's own certificate", .read(.otherCertificate(kind: "Apple Development")), homeTool, .none),
            ("a developer", .read(.developer(name: "Example Inc.", teamID: nil)), homeTool, .none),
            ("Apple", .read(.apple), tmpTool, .none),
            ("not read", .notRead, tmpTool, .none),
            ("a script, whose program is its interpreter", .read(.unsigned), storyProcess(cwd: "/private/tmp/work", start: start), .none),
            ("macOS's own, unreadable", .unreadable, storyProcess(path: "/usr/bin/zip", script: nil, start: start), .none),
        ]
        let flagBad = signed.filter { flag($0.2, $0.1) != $0.3 }.map(\.0)
        out.append(("story-flag-by-signal", flagBad.isEmpty, "wrong: \(flagBad)"))
        let sus = paragraphs(tmpTool, .read(.unsigned)), notSure = paragraphs(homeTool, .read(.unsigned)), unreadable = paragraphs(homeTool, .unreadable)
        let r10 = sus.count == 3 && sus[2] == "This looks suspicious because the program itself is not signed and runs from a temporary folder, where programs of its kind do not normally live. Stop it unless you know what it is."
            && notSure.count == 3 && notSure[2] == "Possible risk: the program is not signed, so Cool Head cannot tell who made it."
            && unreadable.count == 3 && unreadable[2] == "Possible risk: Cool Head could not read the program's signature, so it cannot tell who made it."
            && paragraphs(homeTool, .read(.adHoc)).count == 2
        out.append(("story-safety-paragraph-words", r10, "\(sus.last ?? "") | \(notSure.last ?? "") | \(unreadable.last ?? "")"))

        // a risk makes Stop it the recommendation, and it keeps its Caution; Run it cooler is no longer; not sure changes nothing; the closed card says why
        func risk(_ e: Evidence, _ s: Provenance.Signing) -> Card { Card.make(e, now: now, busySince: busy, warm: true, signing: s) }
        let hot = risk(tmpTool, .read(.unsigned)), calm = risk(homeTool, .read(.unsigned)), plainTool = risk(homeTool, .read(.adHoc))
        let r11 = hot.recommended?.id == "stop" && hot.fixes.filter(\.recommended).count == 1 && hot.recommended?.caution == true
            && hot.fixes.first(where: { $0.kind == .cooler })?.recommended == false
            && hot.fixes.first(where: { $0.id == "stop" })?.consequence == "This ends it now; a file it is writing may be left unfinished."
            && hot.provenance?.flagLine == "This looks suspicious because the program is not signed and runs from a temporary folder. Stop it unless you know what it is."
            && calm.recommended?.id == plainTool.recommended?.id && calm.recommended?.id != "stop" && calm.provenance?.flagLine == nil
        out.append(("story-risk-recommends-stop", r11, "risk: \(hot.recommended?.id ?? "none"); not sure: \(calm.recommended?.id ?? "none"); plain: \(plainTool.recommended?.id ?? "none")"))

        // a command given on the command line is never a script's name, and a folder's name is never a program's: a shell running
        // a loop for Claude Code in a project folder is "A shell command", not the project (a project that is also an app's name
        // sent someone to look for that app in Activity Monitor)
        let snapshot = "source /Users/someone/.claude/shell-snapshots/snapshot-zsh-1.sh 2>/dev/null || true && until grep -q done /tmp/x.log; do read -t 3 </dev/zero; done"
        let loop = storyProcess(path: "/bin/zsh", script: nil, inline: snapshot, cwd: "/Users/someone/Coding/Mac.apk", writing: [], start: start)
        let plainLoop = storyProcess(path: "/bin/zsh", script: nil, inline: "sleep 100 && echo done.txt", cwd: "/Users/someone/Coding/Mac.apk", writing: [], start: start)
        let loopCard = Card.make(loop, now: now, busySince: busy), plainCard = Card.make(plainLoop, now: now, busySince: busy)
        let loopText = paragraphs(loop)
        let r12 = loop.script == nil && loop.inlineCommand == snapshot
            && Card.subject(loop) == "A shell command started by Claude Code" && Card.subject(plainLoop) == "A shell command"
            && !loopCard.headline.contains("Mac.apk") && !plainCard.headline.contains("Mac.apk")
            && loopCard.headline.hasPrefix("A shell command started by Claude Code is still busy")
            && loopText.count == 2 && loopText[0].hasPrefix("It runs a shell command and writes no file Cool Head can see (Cool Head cannot read what the command does).")
            && !loopText[0].contains("part of macOS")
            && loopText[1].hasPrefix("Its command loads one of Claude Code's shell snapshots, so Claude Code most likely started it")
            && !paragraphs(plainLoop)[1].contains("Claude Code")
        out.append(("story-inline-command-is-no-script", r12, "\(loopCard.headline) | \(loopText) | \(plainCard.headline)"))
        // and only what follows a flag that gives code: a script named before it keeps its own options, and joined or long
        // forms of the flag count, so a pattern in perl -ne or a path in python -Sc is never a script's name
        let table: [(String, [String], String?, String?)] = [
            ("/bin/zsh", ["zsh", "build.sh", "-c", "release"], "build.sh", nil), ("/bin/zsh", ["zsh", "-lc", "a/b.sh"], nil, "a/b.sh"),
            ("/usr/bin/python3", ["python3", "manage.py", "-c", "conf.ini"], "manage.py", nil), ("/usr/bin/python3", ["python3", "-c", "print('a.b')"], nil, "print('a.b')"),
            ("/usr/bin/python3", ["python3", "-Sc", "import a.b"], nil, "import a.b"),
            ("/opt/homebrew/bin/node", ["node", "-e", "require('./x.js')"], nil, "require('./x.js')"), ("/opt/homebrew/bin/node", ["node", "server.js"], "server.js", nil),
            ("/opt/homebrew/bin/node", ["node", "-pe", "require('fs').readFileSync('a.txt')"], nil, "require('fs').readFileSync('a.txt')"),
            ("/opt/homebrew/bin/node", ["node", "--eval=console.log('a/b')"], nil, "console.log('a/b')"),
            ("/usr/bin/perl", ["perl", "-ne", "print if /x/", "file.txt"], nil, "print if /x/"), ("/usr/bin/perl", ["perl", "-lne", "print $1 if m{a/b}"], nil, "print $1 if m{a/b}"),
            ("/usr/bin/ruby", ["ruby", "-ne", "puts $_ if /a/"], nil, "puts $_ if /a/"),
            ("/bin/zsh", ["zsh", "--rcfile", "x.rc", "run.sh"], "run.sh", nil), ("/bin/zsh", ["zsh", "-x", "/tmp/run.sh"], "run.sh", nil),
            ("/usr/bin/python3", ["python3", "gen.py", "-c", "cfg"], "gen.py", nil), ("/usr/bin/python3", ["python3", "-W", "ignore", "gen.py"], "gen.py", nil),
        ]
        let misread = table.filter {
            let n = ($0.0 as NSString).lastPathComponent
            return Evidence.script(path: $0.0, name: n, args: $0.1) != $0.2 || Evidence.inlineCommand(path: $0.0, name: n, args: $0.1) != $0.3
        }.map { $0.1.joined(separator: " ") }
        out.append(("story-inline-flag-only", misread.isEmpty, "\(misread)"))
        // a command is no program-wide trust, and a report names it a command
        let pyInline = storyProcess(path: "/opt/homebrew/bin/python3", script: nil, inline: "import time", cwd: "/Users/someone/work", writing: [], start: start)
        out.append(("story-inline-has-no-trust-key", Trust.key(pyInline) == nil && CaseReport.identity(pyInline) != "a Python script (its name is withheld)" && !(Provenance.make(pyInline, signing: .read(.unsigned), now: now)?.flag == .suspicious),
                    "\(Trust.key(pyInline) ?? "nil") | \(CaseReport.identity(pyInline))"))

        // a launch item is a real one: the label "0" and "application.…" belong to the Terminal and every command run from it, so
        // they say nothing about what started it, and no card tells a script that it will come back
        let viaTerminal = ["0", "application.com.apple.Terminal.12345.6789"].map { paragraphs(storyProcess(cwd: "/Users/someone/work", writing: [], job: .label($0), start: start)) }
        let viaItem = paragraphs(storyProcess(cwd: "/Users/someone/work", writing: [], job: .label("com.example.helper"), start: start))
        let r13 = viaTerminal.allSatisfy { $0.count == 2 && !$0[0].contains("launch item starts it") && $0[1].hasPrefix("Cool Head cannot tell what started it.") }
            && viaItem[0].hasSuffix("A launch item starts it, so it comes back after you stop it.")
            && Provenance.starterEnded(storyProcess(cwd: nil, writing: [], job: .label("0"), start: start))
            && !Provenance.starterEnded(storyProcess(cwd: nil, writing: [], job: .label("com.example.helper"), start: start))
        out.append(("story-launch-item-is-a-real-one", r13, "\(viaTerminal) | \(viaItem)"))

        // a daemon looks like a leftover (parent 1, no launch item, no children); only the scratch folder adds a second signal
        let daemon = storyProcess(path: "/usr/local/bin/redis-server", script: nil, cwd: nil, writing: [], start: start)
        let daemonCard = Card.make(daemon, now: now, busySince: busy)
        let dp = paragraphs(daemon)
        let r14 = Provenance.make(daemon, now: now)?.notNeeded == false && Provenance.make(leftover, now: now)?.notNeeded == true
            && dp[0].hasSuffix("but Cool Head cannot see whether a program is connected to it.") && !dp[0].contains("probably not needed")
            && !(daemonCard.fixes.first { $0.kind == .stop }?.consequence.contains("nothing else loses") ?? false)
        out.append(("story-leftover-needs-a-second-signal", r14, "\(dp) | \(daemonCard.fixes.first { $0.kind == .stop }?.consequence ?? "none")"))

        // the safety rules reach a program that is gone, a temporary folder of any kind, and not a program Go builds; and not a command
        let goBuild = storyProcess(path: "/private/var/folders/ab/cdef/T/go-build123/b001/exe/main", script: nil, cwd: nil, writing: [], start: start)
        let varTmp = storyProcess(path: "/var/tmp/updater", script: nil, cwd: nil, writing: [], start: start)
        let inTmp = storyProcess(path: "/private/var/folders/ab/cdef/T/python3", script: nil, inline: "import time", cwd: nil, writing: [], start: start)
        let goneCard = Card.make(tmpTool, now: now, busySince: busy, signing: .gone)
        let r15 = flag(tmpTool, .gone) == .suspicious && flag(homeTool, .gone) == .notSure && flag(goBuild, .read(.unsigned)) == .notSure
            && flag(varTmp, .read(.unsigned)) == .suspicious && flag(inTmp, .read(.unsigned)) == .none
            && goneCard.provenance?.flagLine == "This looks suspicious because the program's file is gone and it runs from a temporary folder. Stop it unless you know what it is."
            && paragraphs(homeTool, .gone).last == "Possible risk: the program's file is gone, so Cool Head cannot tell who made it."
            && Watcher.signing(storyProcess(path: "/private/tmp/coolhead-test-no-such-program", script: nil, cwd: nil, writing: [], start: start)) == .gone
            && Watcher.signing(inTmp) == .notRead
        out.append(("story-flag-reaches-gone-and-var-tmp", r15, "gone: \(flag(tmpTool, .gone)); home: \(flag(homeTool, .gone)); go: \(flag(goBuild, .read(.unsigned))); var/tmp: \(flag(varTmp, .read(.unsigned))); inline: \(flag(inTmp, .read(.unsigned)))"))

        // never an all-clear: no card says "safe", and paragraph 1 always says what Cool Head cannot read
        let every = [leftover, storyProcess(children: 2, start: start), tmpTool, homeTool, loop, plainLoop]
        let texts = every.flatMap { e in [Provenance.Signing.notRead, .unreadable, .read(.unsigned), .read(.adHoc)].flatMap { paragraphs(e, $0) } }
        let allClear = texts.filter { $0.range(of: #"\bsafe\b|\bharmless\b|\bno risk\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
        let unread = every.filter { e in !paragraphs(e)[0].contains("Cool Head cannot read what") }.count
        out.append(("story-never-an-all-clear", allClear.isEmpty && unread == 0, "\(allClear) | without the limit: \(unread)"))

        // the words keep to the product's rules: simple words, Oxford comma, no exclamation marks
        let problems = texts.flatMap { l in CardTemplate.clarity(l).map { "\($0) in \(l.prefix(40))" } } + texts.filter { $0.contains("!") }
        out.append(("story-words-clear", problems.isEmpty, "\(problems)"))
        return out
    }
}
