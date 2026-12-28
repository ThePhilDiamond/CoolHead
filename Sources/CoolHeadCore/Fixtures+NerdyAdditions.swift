import Foundation

/// Checks for Nerdy stuff's additions (docs/CARD-TEMPLATE.md, Nerdy stuff): Version, Developer, and Launch item under
/// What it is (Origins), the card record behind "Cards like this, last 7 days" (CardRecord, Watcher.addHistory), and
/// the installs in the copied Your Mac header (Installs). The readers run on real files: this Mac's own Apple programs,
/// and programs, plists, and preferences the test makes and removes. Nothing the test makes is ever run or opened.
extension Fixture {
    static func nerdyAdditionsSamples(_ now: Date) -> [(String, Card)] { [] }

    static func nerdyAdditionsChecks(_ now: Date) -> [(String, Bool, String)] {
        [originWordsCheck(now), originReadCheck(now), launchItemCheck(now), cardRecordCheck(now), installsCheck(now)]
    }

    static let historyName = "Cards like this, last 7 days"

    /// A process with these arguments, as Cool Head would see it.
    static func process(_ name: String, _ path: String, args: [String], start: Date) -> Evidence {
        Evidence(pid: 99999, name: name, path: path, args: args, cwd: nil, start: start, mine: true, coresNow: 1,
                 coresAverage: 1, performanceShare: nil, memoryBytes: 500_000_000, ancestors: [], writing: [], locks: [],
                 progress: nil, bytesWrittenDuringSample: 0, lastOutput: nil, lastLine: nil, savesAsItGoes: false, workStart: start)
    }

    static func originWordsCheck(_ now: Date) -> (String, Bool, String) {
        typealias O = NerdyStuff.Origin
        var bad: [String] = []
        let tag = " (\(NerdyStuff.Source.codeSignature.rawValue))"
        let cases: [(O.Signature, String)] = [
            (.apple, "Developer: Apple"),
            (.appStore(teamID: "ABCDE12345"), "Developer: from the Mac App Store, Team ID ABCDE12345"),
            (.developer(name: "Example Software Inc.", teamID: "ABCDE12345"), "Developer: Example Software Inc., Team ID ABCDE12345"),
            (.otherCertificate(kind: "Apple Development"), "Developer: not named (Apple Development certificate)"),
            (.otherCertificate(kind: nil), "Developer: not named (its own certificate)"),
            (.adHoc, "Developer: none, signed ad hoc"),
            (.unsigned, "Developer: not signed"),
            (.broken, "Developer: unknown, the signature is broken"),
        ]
        for (s, want) in cases where O(signature: s).lines != [want + tag] { bad.append("\(s): \(O(signature: s).lines)") }
        let plist = NSHomeDirectory() + "/Library/LaunchAgents/com.example.helper.plist"
        let made = now.addingTimeInterval(-600)
        let full = O(version: "4.2.1", signature: .apple, launchItem: (plist, "com.example.helper"), changedAt: made)
        let want = ["Version: 4.2.1 (\(NerdyStuff.Source.infoPlist.rawValue))", "Developer: Apple" + tag,
                    "Program file: changed at \(Fmt.time(made)), after the process started (an update, or a change to its details), so the version and developer may be the new file's (\(NerdyStuff.Source.fileChanged.rawValue))",
                    "Launch item: ~/Library/LaunchAgents/com.example.helper.plist, label com.example.helper (\(NerdyStuff.Source.launchd.rawValue))"]
        if full.lines != want { bad.append("all of them: \(full.lines)") }
        if !O().lines.isEmpty { bad.append("nothing read still writes lines") }
        // the developer from a certificate's name: Developer ID by name and team; Apple's for iPhone and iPad apps is
        // the App Store's; any other kind by its kind alone, without the person or their team
        let t = "ABCDE12345"
        let certs: [(String, O.Signature)] = [
            ("Developer ID Application: Google LLC (EQHXZ8M8AV)", .developer(name: "Google LLC", teamID: t)),
            ("Developer ID Application: Example (Mac) Ltd (ABCDE12345)", .developer(name: "Example (Mac) Ltd", teamID: t)),
            ("Apple Development: Jane Doe (ABCDE12345)", .otherCertificate(kind: "Apple Development")),
            ("Jane Doe Code Signing", .otherCertificate(kind: nil)),
            ("Apple iPhone OS Application Signing", .appStore(teamID: t)),
        ]
        for (summary, s) in certs where Origins.signature(certificate: summary, teamID: t) != s {
            bad.append("\(summary) is \(Origins.signature(certificate: summary, teamID: t))")
        }
        // on a busy card: under What it is, after the path and before the command, with the process first (verbose mode's row)
        let e = catalogueProcess("Example", "/Applications/Example.app/Contents/MacOS/Example", start: now.addingTimeInterval(-600), cores: 1.2)
        let n = NerdyStuff.busy(e, card: Card.make(e, now: now), busySince: now.addingTimeInterval(-600), now: now, origin: full)
        let at = { (p: String) in n.identity.firstIndex { $0.hasPrefix(p) } ?? -1 }
        if !(at("Process:") == 0 && at("Path:") < at("Version:") && at("Version:") < at("Developer:") && at("Developer:") < at("Program file:")
             && at("Program file:") < at("Launch item:") && at("Launch item:") < at("Command:")) {
            bad.append("What it is is out of order: \(n.identity)")
        }
        for p in CardTemplate.clarity(full.lines.joined(separator: "\n")) { bad.append(p) }
        return ("nerdy-origin-words", bad.isEmpty,
                bad.isEmpty ? "\(cases.count) signatures, \(certs.count) certificate names, the version, a replaced file, the launch item, and their place" : bad.prefix(4).joined(separator: "; "))
    }

    static func originReadCheck(_ now: Date) -> (String, Bool, String) {
        let fm = FileManager.default
        var bad: [String] = [], notes: [String] = []
        if fm.fileExists(atPath: "/usr/bin/true") {
            let s = Origins.signature("/usr/bin/true")
            if s != .apple { bad.append("/usr/bin/true is \(String(describing: s))") }
        } else { notes.append("no /usr/bin/true") }
        let calc = "/System/Applications/Calculator.app"
        let dir = NSTemporaryDirectory() + "coolhead-selftest-origin-\(getpid())"
        defer { try? fm.removeItem(atPath: dir) }
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: calc) {
            let o = Origins.read(catalogueProcess("Calculator", calc + "/Contents/MacOS/Calculator", start: now, cores: 1))
            let want = NSDictionary(contentsOfFile: calc + "/Contents/Info.plist")?["CFBundleShortVersionString"] as? String
            if o?.signature != .apple || o?.version == nil || o?.version != want || o?.launchItem != nil {
                bad.append("Calculator: \(String(describing: o?.signature)), version \(o?.version ?? "none") against \(want ?? "none")")
            }
            // a broken signature: a copy of Calculator with its Info.plist changed after signing
            let copy = dir + "/Calculator.app"
            if (try? fm.copyItem(atPath: calc, toPath: copy)) != nil,
               let d = NSMutableDictionary(contentsOfFile: copy + "/Contents/Info.plist") {
                d["CFBundleShortVersionString"] = "99.9"
                d.write(toFile: copy + "/Contents/Info.plist", atomically: true)
                let s = Origins.signature(copy + "/Contents/MacOS/Calculator")
                if s != .broken { bad.append("Calculator with a changed Info.plist is \(String(describing: s))") }
            } else { notes.append("Calculator not copied") }
        } else { notes.append("no Calculator") }
        // the Mac App Store, where an app from it is installed (a test Mac in the cloud has none)
        let apps = ((try? fm.contentsOfDirectory(atPath: "/Applications")) ?? []).sorted()
        if let store = apps.first(where: { fm.fileExists(atPath: "/Applications/\($0)/Contents/_MASReceipt") }),
           let exe = Bundle(path: "/Applications/" + store)?.executablePath {
            if case .appStore? = Origins.signature(exe) {} else { bad.append("an app from the Mac App Store is \(String(describing: Origins.signature(exe)))") }
        } else { notes.append("no app from the Mac App Store here") }

        // an app of the test's own: unsigned; its version from its Info.plist, read again when its program or its
        // Info.plist changes, by date or by being replaced with a new file of the same date
        let app = dir + "/Example.app", exe = app + "/Contents/MacOS/Example", infoPath = app + "/Contents/Info.plist"
        try? fm.createDirectory(atPath: app + "/Contents/MacOS", withIntermediateDirectories: true)
        let d1 = Date(timeIntervalSince1970: 1_700_000_000), d2 = Date(timeIntervalSince1970: 1_700_000_100)
        func writeInfo(_ v: String, at date: Date) {
            (["CFBundleShortVersionString": v, "CFBundleIdentifier": "io.example.selftest"] as NSDictionary).write(toFile: infoPath, atomically: true)
            try? fm.setAttributes([.modificationDate: date], ofItemAtPath: infoPath)
        }
        func program(_ body: String, at date: Date, replace: Bool) {
            if replace { try? fm.removeItem(atPath: exe); fm.createFile(atPath: exe, contents: Data(body.utf8)) }
            else if let h = FileHandle(forWritingAtPath: exe) { h.truncateFile(atOffset: 0); h.write(Data(body.utf8)); h.closeFile() }
            try? fm.setAttributes([.modificationDate: date], ofItemAtPath: exe)
        }
        writeInfo("1.0", at: d1)
        program("#!/bin/sh\nexit 0\n", at: d1, replace: true)
        // started after its files were made, as a program is
        let e = catalogueProcess("Example", exe, start: Date().addingTimeInterval(3600), cores: 1)
        let first = Origins.read(e)
        if first?.version != "1.0" || first?.signature != .unsigned || first?.changedAt != nil {
            bad.append("an unsigned app of its own: \(String(describing: first?.signature)), version \(first?.version ?? "none")")
        }
        writeInfo("2.0", at: d2)
        if Origins.read(e)?.version != "2.0" { bad.append("not read again after its Info.plist changed") }
        writeInfo("3.0", at: d2)
        program("#!/bin/sh\nexit 1\n", at: d1, replace: true)
        if Origins.read(e)?.version != "3.0" { bad.append("not read again after its program was replaced by a file of the same date") }
        writeInfo("4.0", at: d2)
        program("#!/bin/sh\nexit 2\n", at: d2, replace: false)
        if Origins.read(e)?.version != "4.0" { bad.append("not read again after its program changed in place") }
        // changed after the process started, even with its old dates kept, as an updater may: said
        let replaced = Origins.read(catalogueProcess("Example", exe, start: now.addingTimeInterval(-3600), cores: 1))
        if replaced?.changedAt == nil { bad.append("a program file changed after the process started is not said") }
        if Origins.read(catalogueProcess("Gone", dir + "/gone", start: now, cores: 1)) != nil { bad.append("a missing program has an origin") }
        // a script's program is its interpreter: no version or developer, which would be the interpreter's
        let script = Origins.read(process("python3", "/usr/bin/python3", args: ["/usr/bin/python3", dir + "/job.py"], start: now))
        if script?.signature != nil || script?.version != nil { bad.append("a script has its interpreter's developer") }
        // a copy of an app in a "code_sign_clone" folder, its folder ending ".app.bundle", as Chrome runs: read as itself,
        // its own Info.plist and signature, and kept by its bundle ID; what its first argument says is never taken or
        // opened (a pipe there would hold the reader)
        let cloneDir = dir + "/code_sign_clone/code_sign_clone.AbCd12"
        try? fm.createDirectory(atPath: cloneDir, withIntermediateDirectories: true)
        let calcVersion = Origins.version(app: calc)
        if (try? fm.copyItem(atPath: calc, toPath: cloneDir + "/Calculator.app.bundle")) != nil {
            let real = process("Calculator", cloneDir + "/Calculator.app.bundle/Contents/MacOS/Calculator", args: ["/elsewhere/Other"], start: now)
            let r = Origins.read(real)
            if r?.version == nil || r?.version != calcVersion || r?.signature != .apple { bad.append("Chrome's kind of copy: version \(r?.version ?? "none"), \(String(describing: r?.signature))") }
            if CardRecord.program(real) != "app:com.apple.calculator" { bad.append("Chrome's kind of copy is kept as \(CardRecord.program(real))") }
            if Origins.bundle(of: cloneDir + "/Calculator.app.bundle/Contents/Frameworks/X.framework/X") != nil { bad.append("a framework in a copy is taken for the app") }
        } else { notes.append("no copy of Calculator for the clone check") }
        // the quick check: an app of the test's own, signed ad hoc with its resources sealed, then one resource changed,
        // still reads as signed ad hoc, since only the signature and the Info.plist it seals are checked (a full check,
        // of every file, finds the changed resource and gives no answer). macOS's own apps can't show this: their
        // resources are sealed by the system volume, not their signature.
        let touched = dir + "/Touched.app"
        try? fm.createDirectory(atPath: touched + "/Contents/MacOS", withIntermediateDirectories: true)
        try? fm.createDirectory(atPath: touched + "/Contents/Resources", withIntermediateDirectories: true)
        try? fm.copyItem(atPath: "/usr/bin/true", toPath: touched + "/Contents/MacOS/Touched")
        (["CFBundleIdentifier": "io.example.touched", "CFBundleExecutable": "Touched"] as NSDictionary).write(toFile: touched + "/Contents/Info.plist", atomically: true)
        fm.createFile(atPath: touched + "/Contents/Resources/sealed.txt", contents: Data("sealed\n".utf8))
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["-s", "-", "-f", touched]
        sign.standardError = FileHandle.nullDevice; sign.standardOutput = FileHandle.nullDevice
        if Fixture.start(sign), ({ sign.waitUntilExit(); return sign.terminationStatus == 0 })(),
           let h = FileHandle(forWritingAtPath: touched + "/Contents/Resources/sealed.txt") {
            h.seekToEndOfFile(); h.write(Data("changed\n".utf8)); h.closeFile()
            let sig = Origins.signature(touched + "/Contents/MacOS/Touched")
            if sig != .adHoc { bad.append("a changed resource is checked: \(String(describing: sig))") }
        } else { notes.append("no app could be signed for the quick check") }
        let fakeApp = cloneDir + "/Fake.app.bundle"
        try? fm.createDirectory(atPath: fakeApp + "/Contents/MacOS", withIntermediateDirectories: true)
        (["CFBundleShortVersionString": "99.0", "CFBundleIdentifier": "io.example.fake"] as NSDictionary).write(toFile: fakeApp + "/Contents/Info.plist", atomically: true)
        fm.createFile(atPath: fakeApp + "/Contents/MacOS/Fake", contents: Data("not a program".utf8))
        let pipeArg = dir + "/first-pipe"
        mkfifo(pipeArg, 0o600)
        let fake = process("Fake", fakeApp + "/Contents/MacOS/Fake", args: [calc + "/Contents/MacOS/Calculator"], start: now)
        let fakeRead = Origins.read(fake)
        if fakeRead?.signature != .unsigned || fakeRead?.version != "99.0" { bad.append("an unsigned copy naming Calculator: \(String(describing: fakeRead?.signature)), \(fakeRead?.version ?? "none")") }
        let piped = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            _ = Origins.read(process("Fake", fakeApp + "/Contents/MacOS/Fake", args: [pipeArg], start: now))
            _ = CardRecord.program(process("Fake", fakeApp + "/Contents/MacOS/Fake", args: [pipeArg], start: now))
            piped.signal()
        }
        if piped.wait(timeout: .now() + 1) == .timedOut {
            bad.append("a pipe as a copy's first argument holds the reader")
            repeat { let w = Darwin.open(pipeArg, O_WRONLY | O_NONBLOCK); if w >= 0 { Darwin.close(w) } } while piped.wait(timeout: .now() + 0.2) == .timedOut
        }
        // the file changed after the process started: said 2 seconds after, not half a second after; never for a script
        if let ct = Origins.changeTime(exe) {
            let soon = Origins.read(catalogueProcess("Example", exe, start: ct.addingTimeInterval(-0.5), cores: 1))
            let later = Origins.read(catalogueProcess("Example", exe, start: ct.addingTimeInterval(-2), cores: 1))
            if soon?.changedAt != nil || later?.changedAt == nil { bad.append("the change time's second of grace is not kept") }
        }
        let oldScript = Origins.read(process("python3", "/usr/bin/python3", args: ["/usr/bin/python3", dir + "/job.py"], start: Date(timeIntervalSince1970: 0)))
        if oldScript?.changedAt != nil { bad.append("a script gets the file-change line, which would be its interpreter's") }
        // a change to the file's details (its permissions) is said too, in words that allow for it
        if let ct0 = Origins.changeTime(exe) {
            let start = ct0.addingTimeInterval(0.1)
            usleep(1_200_000)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exe)
            let after = Origins.read(catalogueProcess("Example", exe, start: start, cores: 1))
            if after?.changedAt == nil || !(after?.lines.contains { $0.contains("a change to its details") } ?? false) { bad.append("a permissions change is not said as one") }
        }
        // a process waiting on a drive: no origin, and its record ID from its path alone, reading no file
        let drive = dir + "/Drive.app"
        try? fm.createDirectory(atPath: drive + "/Contents/MacOS", withIntermediateDirectories: true)
        (["CFBundleIdentifier": "io.example.on-the-drive"] as NSDictionary).write(toFile: drive + "/Contents/Info.plist", atomically: true)
        fm.createFile(atPath: drive + "/Contents/MacOS/Drive", contents: Data("#!/bin/sh\n".utf8))
        let stuck = catalogueProcess("Drive", drive + "/Contents/MacOS/Drive", start: now, cores: 0)
        if Watcher.hangOrigin(stuck, kind: .diskWait) != nil || Watcher.hangOrigin(stuck, kind: .paused) == nil { bad.append("a process waiting on a drive has its origin read") }
        if CardRecord.program(stuck, readFiles: false).contains("io.example") || !CardRecord.program(stuck).contains("io.example") {
            bad.append("the record ID of a process waiting on a drive reads its Info.plist")
        }
        if let suite = UserDefaults(suiteName: "coolhead-selftest-card-record") {
            let r = CardRecord(suite)
            if Watcher.hangRecordID(stuck, kind: .diskWait, record: r) != r.id(stuck, kind: "hang-diskWait", readFiles: false) { bad.append("the stuck card's ID reads files") }
            suite.removePersistentDomain(forName: "coolhead-selftest-card-record")
        }
        // ad hoc: this selftest's own program, when swift build made it (a released copy is signed by its developer)
        if let me = Bundle.main.executablePath, me.contains("/.build/") {
            let s = Origins.signature(me)
            if s != .adHoc { bad.append("this build is \(String(describing: s))") }
        } else { notes.append("ad hoc not checked outside a build folder") }
        // the watcher's way: this process's own evidence, its origin read, and the busy card made from both
        if let me = Evidence.gather(pid: getpid(), measured: (1, 0), readFiles: false) {
            let lc = Watcher.busyCard(me, pid: getpid(), card: Card.make(me, now: now), helper: nil, buildFolder: nil, busySince: now.addingTimeInterval(-120), now: now,
                                      alsoBusy: [], log: [], origin: Origins.read(me))
            if !lc.details.contains(where: { $0.hasPrefix("Developer: ") }) { bad.append("the busy card of this process has no developer") }
        } else { notes.append("this process could not be gathered") }
        return ("nerdy-origin-read", bad.isEmpty,
                bad.isEmpty ? (["Apple, an app's version, unsigned, broken, and ad hoc read from files; read again when the program or Info.plist changes"] + notes).joined(separator: "; ")
                    : bad.prefix(4).joined(separator: "; "))
    }

    static func launchItemCheck(_ now: Date) -> (String, Bool, String) {
        let fm = FileManager.default
        var bad: [String] = []
        let dir = NSTemporaryDirectory() + "coolhead-selftest-launch-\(getpid())"
        defer { try? fm.removeItem(atPath: dir) }
        let a = dir + "/agents", b = dir + "/daemons", bin = dir + "/bin"
        for d in [a, b, bin] { try? fm.createDirectory(atPath: d, withIntermediateDirectories: true) }
        let helper = bin + "/helper", link = bin + "/link", job = bin + "/job.sh", py = bin + "/job.py"
        fm.createFile(atPath: helper, contents: Data([0xCF, 0xFA, 0xED, 0xFE]))
        fm.createFile(atPath: job, contents: Data("#!/bin/sh\nsleep 1\n".utf8))
        fm.createFile(atPath: py, contents: Data("print(1)\n".utf8))
        try? fm.createSymbolicLink(atPath: link, withDestinationPath: helper)
        let envJob = bin + "/env-job.py"
        fm.createFile(atPath: envJob, contents: Data("#!/usr/bin/env python3\nprint(1)\n".utf8))
        let jobLink = bin + "/job-link.sh"
        try? fm.createSymbolicLink(atPath: jobLink, withDestinationPath: job)
        let fifo = bin + "/pipe"
        mkfifo(fifo, 0o600)
        // first lines that hand the script on, run long, use a tab, or give env options
        let pipTool = bin + "/pip-tool", longJob = bin + "/long-job", tabJob = bin + "/tab-job", envsJob = bin + "/envs-job"
        fm.createFile(atPath: pipTool, contents: Data("#!/bin/sh\n'''exec' \"/usr/bin/python3\" \"$0\" \"$@\"\n' '''\nprint(1)\n".utf8))
        let longTool = "/opt/" + String(repeating: "a", count: 150) + "/mytool"
        fm.createFile(atPath: longJob, contents: Data("#!\(longTool)\nrun\n".utf8))
        fm.createFile(atPath: tabJob, contents: Data("#!/usr/bin/env\tmytool\nrun\n".utf8))
        fm.createFile(atPath: envsJob, contents: Data("#!/usr/bin/env -S mytool -x\nrun\n".utf8))
        func put(_ path: String, _ d: [String: Any], atomically: Bool = true) { (d as NSDictionary).write(toFile: path, atomically: atomically) }
        put(a + "/com.example.one.plist", ["Label": "com.example.one", "ProgramArguments": [link, "--quiet"]])
        put(a + "/com.example.relative.plist", ["Label": "com.example.relative", "Program": "helper"])
        put(b + "/com.example.onpath.plist", ["Label": "com.example.onpath", "ProgramArguments": ["helper-on-path", "x"]])
        put(a + "/nolabel.plist", ["Program": helper])
        put(a + "/com.example.script.plist", ["Label": "com.example.script", "Program": job])
        put(b + "/com.example.two.plist", ["Label": "com.example.two", "Program": helper])
        put(b + "/com.example.shell.plist", ["Label": "com.example.shell", "ProgramArguments": ["/bin/sh", "-c", "echo example"]])
        put(b + "/com.example.python.plist", ["Label": "com.example.python", "ProgramArguments": ["/usr/bin/python3", py]])
        put(b + "/com.example.linked.plist", ["Label": "com.example.linked", "ProgramArguments": [jobLink, "--linked"]])
        put(b + "/com.example.envjob.plist", ["Label": "com.example.envjob", "Program": envJob])
        put(b + "/com.example.tool.plist", ["Label": "com.example.tool", "ProgramArguments": [helper, py]])
        put(b + "/com.example.pipe.plist", ["Label": "com.example.pipe", "Program": fifo])
        put(b + "/com.example.piptool.plist", ["Label": "com.example.piptool", "Program": pipTool])
        put(b + "/com.example.long.plist", ["Label": "com.example.long", "Program": longJob])
        put(b + "/com.example.tab.plist", ["Label": "com.example.tab", "Program": tabJob])
        put(b + "/com.example.envs.plist", ["Label": "com.example.envs", "Program": envsJob])
        // a pipe given as a launch item's program is never opened and waited on
        let quick = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { _ = Origins.launchItems(in: [a, b]); quick.signal() }
        if quick.wait(timeout: .now() + 1) == .timedOut {
            // free the waiting reader, then stop: every later read of these folders would open the pipe and wait again,
            // so the check would hang instead of failing
            repeat {
                let w = Darwin.open(fifo, O_WRONLY | O_NONBLOCK); if w >= 0 { Darwin.close(w) }
            } while quick.wait(timeout: .now() + 0.2) == .timedOut
            return ("nerdy-launch-item", false, "a pipe in a launch item holds the reader")
        }
        let dirs = [a, b]
        let items = Origins.launchItems(in: dirs)
        if items.map(\.label) != ["com.example.one", "com.example.relative", "com.example.script", "com.example.envjob", "com.example.envs", "com.example.linked", "com.example.long", "com.example.onpath", "com.example.pipe", "com.example.piptool", "com.example.python", "com.example.shell", "com.example.tab", "com.example.tool", "com.example.two"] {
            bad.append("items read: \(items.map(\.label))")
        }
        var t = now
        func itemLabel(_ path: String, _ args: [String]) -> String? { Origins.launchItem(for: path, args: args, in: dirs, now: t)?.label }
        // each as the process shows it: through a link, with its arguments; the same program given none; a shell's item
        // runs as bash with "/bin/sh" first; a script runs as its interpreter; Python's shim starts another Python
        let python = "/Library/Developer/CommandLineTools/Library/Frameworks/Python3.framework/Versions/3.9/Resources/Python.app/Contents/MacOS/Python"
        let seen: [(String, String, [String], String?)] = [
            ("its program, through a link", helper, [link, "--quiet"], "com.example.one"),
            ("the program given no arguments", helper, [helper], "com.example.two"),
            ("another program", bin + "/other", [], nil),
            ("the shell item", "/bin/bash", ["/bin/sh", "-c", "echo example"], "com.example.shell"),
            ("another shell", "/bin/bash", ["/bin/sh", "-c", "make"], nil),
            ("the script", "/bin/bash", ["/bin/sh", job], "com.example.script"),
            ("the script with other arguments", "/bin/bash", ["/bin/sh", job, "--again"], nil),
            ("the Python item", python, [python, py], "com.example.python"),
            ("another Python", python, [python, bin + "/other.py"], nil),
            ("its program, under another first argument", helper, ["helper-renamed", "--quiet"], "com.example.one"),
            ("the script through a link", "/bin/bash", ["/bin/sh", jobLink, "--linked"], "com.example.linked"),
            ("vim editing the script", "/usr/bin/vim", ["vim", job], nil),
            ("tail on the script", "/usr/bin/tail", ["tail", "-f", job], nil),
            ("less reading the Python script", "/usr/bin/less", ["less", py], nil),
            ("a script whose first line runs env", python, [python, envJob], "com.example.envjob"),
            ("another program of the tool's name given its arguments", "/usr/local/bin/helper", ["helper", py], nil),
            ("pip's launcher, run as the Python it starts", python, [python, pipTool], "com.example.piptool"),
            ("a first line over 128 bytes", bin + "/mytool", [longTool, longJob], "com.example.long"),
            ("env and a tab", bin + "/mytool", ["mytool", tabJob], "com.example.tab"),
            ("env given -S", bin + "/mytool", ["mytool", envsJob], "com.example.envs"),
            ("another tool given the long script", bin + "/othertool", ["othertool", longJob], nil),
        ]
        for (what, path, args, want) in seen where itemLabel(path, args) != want { bad.append("\(what): \(itemLabel(path, args) ?? "none")") }
        // when launchd's label can be read, it decides: the item with that label, whatever the arguments; none for a
        // label no item has (a shell's "0") or no label, even with an item's exact program and arguments, so a linter
        // or a hand-run command is not taken for the item
        func jobItemLabel(_ path: String, _ args: [String], _ j: Evidence.Job) -> String? { Origins.launchItem(for: path, args: args, job: j, in: dirs, now: t)?.label }
        if jobItemLabel(bin + "/other", ["other", "--anything"], .label("com.example.two")) != "com.example.two" { bad.append("launchd's label is not taken") }
        if jobItemLabel(helper, [link, "--quiet"], .label("0")) != nil { bad.append("a label no item has is matched by arguments") }
        if jobItemLabel(python, [python, py], .none) != nil { bad.append("a process with no label is matched by arguments") }
        if jobItemLabel(helper, [link, "--quiet"], .unread) != "com.example.one" { bad.append("an unread label does not fall back to matching") }
        // an item whose program launchd finds on PATH: found by its label, never by a program's name
        if jobItemLabel(bin + "/x", ["x"], .label("com.example.onpath")) != "com.example.onpath" { bad.append("an item given by name is not found by its label") }
        if jobItemLabel("/usr/local/bin/helper-on-path", ["helper-on-path", "x"], .unread) != nil || jobItemLabel(helper, ["helper"], .unread) == "com.example.relative" {
            bad.append("an item given by name is matched by a program's name")
        }
        // and through Origins.read, as the watcher asks: the label of a process that matches no item by its arguments
        var labeledProcess = catalogueProcess("helper", helper, start: now, cores: 1)
        labeledProcess.job = .label("com.example.envs")
        if Origins.read(labeledProcess, launchFolders: dirs, now: t)?.launchItem?.label != "com.example.envs" { bad.append("Origins.read does not take launchd's label") }
        // the label read from a real process's environment, only XPC_SERVICE_NAME: a copy of sleep, signed ad hoc, shows
        // its environment on this Mac's macOS; macOS's own sleep hides it, so it is unread and matched by its arguments
        var jobNote = ""
        let sleepCopy = bin + "/sleep-copy"
        try? fm.copyItem(atPath: "/bin/sleep", toPath: sleepCopy)
        func signed() -> Bool {
            let c = Process(); c.executableURL = URL(fileURLWithPath: "/usr/bin/codesign"); c.arguments = ["-s", "-", "-f", sleepCopy]
            c.standardError = FileHandle.nullDevice; c.standardOutput = FileHandle.nullDevice
            guard Fixture.start(c) else { return false }
            c.waitUntilExit(); return c.terminationStatus == 0
        }
        // what the watcher reads, and whether macOS shows the environment at all: told apart from Proc.job by a plain
        // search of the buffer for the strings macOS puts after a shown environment (macOS 15 on CI shows none)
        func jobOf(_ program: String, _ env: [String: String]) -> (job: Evidence.Job, shown: Bool) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: program)
            p.arguments = ["5"]
            p.environment = env
            guard Fixture.start(p) else { return (.unread, false) }
            defer { Fixture.end(p) }
            let pid = p.processIdentifier
            for _ in 0..<200 where Proc.args(pid) != [program, "5"] { usleep(10_000) }
            var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
            var size = 0
            var raw = [UInt8]()
            if sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 {
                raw = [UInt8](repeating: 0, count: size)
                if sysctl(&mib, 3, &raw, &size, nil, 0) != 0 { raw = [] } else { raw = Array(raw.prefix(size)) }
            }
            let text = String(decoding: raw.map { $0 == 0 ? 10 : $0 }, as: UTF8.self)
            let shown = ["ptr_munge=", "main_stack=", "executable_"].contains { text.contains($0) }
            return (Evidence.gather(pid: pid, measured: (0, 0))?.job ?? .unread, shown)
        }
        if signed() {
            let cases: [(String, [String: String], Evidence.Job)] = [
                ("the job label", ["XPC_SERVICE_NAME": "com.example.job", "PATH": "/usr/bin:/bin"], .label("com.example.job")),
                ("an empty environment", [:], .none),
                ("another variable like it", ["PATH": "/usr/bin:/bin", "OTHER": "XPC_SERVICE_NAME=fake", "XPC_SERVICE_NAMES": "no"], .none),
            ]
            var hidden = 0
            for (what, env, want) in cases {
                let r = jobOf(sleepCopy, env)
                if !r.shown { hidden += 1; if r.job != .unread { bad.append("\(what), its environment hidden: \(r.job)") }; continue }
                if r.job != want { bad.append("\(what): \(r.job)") }
            }
            if hidden == cases.count { jobNote = "; this macOS shows no other program's environment, so launch items are matched by their arguments" }
        } else { jobNote = "; no copy of sleep could be signed, so the job label was not read from a process" }
        // macOS's own sleep: its environment hidden (unread) on this Mac's macOS; where macOS shows it, read like any other
        let platform = jobOf("/bin/sleep", ["XPC_SERVICE_NAME": "com.example.job"])
        if platform.job != (platform.shown ? .label("com.example.job") : .unread) { bad.append("macOS's own program: \(platform.job)") }
        if Proc.job(1) != .unread { bad.append("launchd's own environment, another user's, is read") }
        // read once, then again only after 30 seconds and a change: a plist saved in place, as Apple's plist tools do,
        // without its folder's date changing (the dates set to whole seconds, so nothing but the plist's own differs)
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        for d in [a, b] { try? fm.setAttributes([.modificationDate: fixed], ofItemAtPath: d) }
        try? fm.setAttributes([.modificationDate: fixed], ofItemAtPath: b + "/com.example.two.plist")
        t = now.addingTimeInterval(31)
        _ = itemLabel(helper, [helper])
        let reads = Origins.launchCache.reads, checks = Origins.launchCache.checks
        t = now.addingTimeInterval(41)
        _ = itemLabel(helper, [helper])
        if Origins.launchCache.checks != checks { bad.append("the plists' dates are looked at again within 30 seconds") }
        t = now.addingTimeInterval(31)
        _ = itemLabel(helper, [helper])
        t = now.addingTimeInterval(62)
        _ = itemLabel(helper, [helper])
        if Origins.launchCache.reads != reads { bad.append("the plists are read again with nothing changed") }
        put(b + "/com.example.two.plist", ["Label": "com.example.renamed", "Program": helper], atomically: false)
        try? fm.setAttributes([.modificationDate: fixed.addingTimeInterval(60)], ofItemAtPath: b + "/com.example.two.plist")
        for d in [a, b] { try? fm.setAttributes([.modificationDate: fixed], ofItemAtPath: d) }
        t = now.addingTimeInterval(93)
        if itemLabel(helper, [helper]) != "com.example.renamed" { bad.append("a plist saved in place is not read again") }
        // a link moved to another program, with no plist or folder changed: followed again within 30 seconds
        let helper2 = bin + "/helper2"
        fm.createFile(atPath: helper2, contents: Data([0xCF, 0xFA, 0xED, 0xFE]))
        try? fm.removeItem(atPath: link)
        try? fm.createSymbolicLink(atPath: link, withDestinationPath: helper2)
        t = now.addingTimeInterval(124)
        if itemLabel(helper2, ["renamed-helper", "--quiet"]) != "com.example.one" { bad.append("a link moved to another program is not followed again") }
        // a script on another volume is never opened
        if Origins.interpreter(job) != "sh" || Origins.interpreter(job, otherVolume: { _ in true }) != nil { bad.append("a script on another volume is opened") }
        if !Origins.onOtherVolume("/Volumes/Backup/job.sh") || !Origins.onOtherVolume("/Network/Servers/a/job.sh")
            || !Origins.onOtherVolume("/System/Volumes/Data/Volumes/Backup/job.sh") || !Origins.onOtherVolume("/private/var/automount/Network/a/job.sh")
            || Origins.onOtherVolume("/Users/a/job.sh") || Origins.onOtherVolume("/VolumesX/job.sh") { bad.append("other volumes are not told apart") }
        // a plist removed
        try? fm.removeItem(atPath: a + "/com.example.one.plist")
        t = now.addingTimeInterval(155)
        if itemLabel(helper, [link, "--quiet"]) != nil { bad.append("a removed plist is still read") }
        // and through Origins.read, as the watcher asks
        let o = Origins.read(catalogueProcess("helper", helper, start: now, cores: 1), launchFolders: dirs, now: t)
        if o?.launchItem?.label != "com.example.renamed" { bad.append("Origins.read finds \(String(describing: o?.launchItem))") }
        return ("nerdy-launch-item", bad.isEmpty,
                bad.isEmpty ? "\(seen.count) processes as they show themselves, a shell, a script, and Python; launchd's label where macOS shows it; read again only after a change" + jobNote : bad.prefix(4).joined(separator: "; "))
    }

    static func cardRecordCheck(_ now: Date) -> (String, Bool, String) {
        var bad: [String] = []
        let suite = "coolhead-selftest-card-record"
        guard let d = UserDefaults(suiteName: suite) else { return ("nerdy-card-record", false, "no test preferences") }
        d.removePersistentDomain(forName: suite)
        defer { d.removePersistentDomain(forName: suite) }
        var r = CardRecord(d)
        let e = catalogueProcess("Example", "/Applications/Example.app/Contents/MacOS/Example", start: now, cores: 1)
        let busy = r.id(e, kind: CardRecord.busyKind(e)), hang = r.id(e, kind: "hang-paused")
        if busy == hang { bad.append("a busy and a stuck card share an ID") }
        if busy.range(of: #"^[0-9a-f]{24}$"#, options: .regularExpression) == nil { bad.append("ID \(busy)") }
        // the watcher's own step, tick by tick
        func tick(_ ids: [String?], _ at: Date) -> [String] {
            var live = ids.enumerated().map { i, id in
                var c = LiveCard(id: "c\(i)", pid: nil, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
                c.recordID = id
                c.nerdy = NerdyStuff()
                return c
            }
            Watcher.addHistory(&live, record: r, now: at)
            return live.map { $0.nerdy?.saw.first { $0.name == historyName }?.value ?? "none" }
        }
        let t0 = now.addingTimeInterval(-6 * 86400)
        let first = "this is the first", two = "2, the first at \(Fmt.time(t0))"
        let steps: [(String, [String?], TimeInterval, [String])] = [
            ("new", [busy], 0, [first]),
            ("still showing", [busy], 5, [first]),
            ("gone", [], 10, []),
            ("back within the hour", [busy], 1800, [first]),
            ("gone again", [], 1810, []),
            ("back after an hour away", [busy], 1810 + 3601, [two]),
        ]
        for (what, ids, at, want) in steps where tick(ids, t0.addingTimeInterval(at)) != want { bad.append(what) }
        // shown for 3 hours, a tick a minute; then gone for one tick and back
        var at = t0.addingTimeInterval(1810 + 3601)
        for _ in 0..<180 { at += 60; if tick([busy], at) != [two] { bad.append("counted again while showing"); break } }
        _ = tick([], at + 5)
        if tick([busy], at + 10) != [two] { bad.append("a long showing that drops off for a tick is counted again") }
        // Cool Head restarted while the card shows, unchanged for 70 minutes: still the same showing, since when it was
        // last shown is saved every few minutes
        for _ in 0..<70 { at += 60; _ = tick([busy], at) }
        r = CardRecord(d)
        if r.id(e, kind: CardRecord.busyKind(e)) != busy { bad.append("a restart changes the ID") }
        at += 60
        if tick([busy], at) != [two] { bad.append("a restart counts a card still showing") }
        // two stuck cards of one program, and a Mac card with no ID
        at += 60
        if tick([hang, hang, nil], at) != [first, first, "none"] { bad.append("two cards of one program, or a Mac card") }
        // the clock set back to before the last count while the card shows: not counted again, and a count dated later
        // than now is not among the cards this week
        let countsBefore = r.counts.filter { $0.id == busy }.count
        let back = t0.addingTimeInterval(1810 + 3601 - 3600)
        let seen = r.note([busy], now: back)[busy] ?? []
        if seen.contains(where: { $0 > back.addingTimeInterval(60) }) { bad.append("a count dated later than now is shown") }
        if r.counts.filter({ $0.id == busy }).count != countsBefore { bad.append("setting the clock back counts a card still showing") }
        // saved every 5 minutes while a card shows
        var cadence = CardRecord(d), cat = at.addingTimeInterval(86400)
        _ = cadence.note(["cadence"], now: cat)
        for _ in 0..<6 { cat += 60; _ = cadence.note(["cadence"], now: cat) }
        if let sv = cadence.saved, cat.timeIntervalSince(sv) > 120 { bad.append("not saved within 5 minutes while showing") }
        // a card that leaves is saved then, so a restart knows when it was last shown
        var leave = CardRecord(d), lat = at.addingTimeInterval(2 * 86400)
        _ = leave.note(["leaves"], now: lat)
        _ = leave.note(["leaves"], now: lat + 60); _ = leave.note(["leaves"], now: lat + 120)
        _ = leave.note([], now: lat + 180)
        leave = CardRecord(d)
        _ = leave.note(["leaves"], now: lat + 3700)
        if leave.counts.filter({ $0.id == "leaves" }).count != 1 { bad.append("a card that left is not saved, so a restart counts it again") }
        // a card that comes and goes with every 10-second reading for 10 minutes: saved about once a minute, not 60
        // times; and it is saved within a minute of leaving for good
        let flap = CardRecord(d)
        var fat = at.addingTimeInterval(3 * 86400)
        _ = flap.note(["flaps"], now: fat)
        let flapStart = flap.saves
        for k in 1...60 { fat += 10; _ = flap.note(k % 2 == 0 ? ["flaps"] : [], now: fat) }
        if flap.saves - flapStart > 12 { bad.append("a card coming and going saves \(flap.saves - flapStart) times in 10 minutes") }
        if let sv = flap.saved, fat.timeIntervalSince(sv) > 60 { bad.append("the last change in the cards shown is not saved within a minute") }
        // then gone: saved once for that, and not again while nothing shows
        for _ in 0..<8 { fat += 10; _ = flap.note([], now: fat) }
        let afterLeave = flap.saves
        for _ in 0..<30 { fat += 10; _ = flap.note([], now: fat) }
        if flap.saves != afterLeave { bad.append("saved \(flap.saves - afterLeave) times while nothing shows") }
        // a change not yet saved is saved at quit
        _ = flap.note(["flaps"], now: fat + 10)
        _ = flap.note([], now: fat + 20)
        let beforeQuit = flap.saves
        flap.flush(now: fat + 25)
        if flap.saves != beforeQuit + 1 { bad.append("a change in the cards shown is not saved at quit") }
        // with the clock set back past the last save, a change, and a card still showing, are saved at once
        let clockBack = CardRecord(d)
        let bat = at.addingTimeInterval(4 * 86400)
        _ = clockBack.note(["back"], now: bat)
        let b0 = clockBack.saves
        _ = clockBack.note([], now: bat - 100)
        if clockBack.saves != b0 + 1 { bad.append("a change with the clock set back is not saved") }
        _ = clockBack.note(["back2"], now: bat)
        let b1 = clockBack.saves
        _ = clockBack.note(["back2"], now: bat - 200)
        if clockBack.saves != b1 + 1 { bad.append("a card still showing with the clock set back is not saved") }
        cadence = CardRecord(d)
        // only the cards the panel shows are counted: not one dismissed or waited on
        let shownOnes = Watcher.cardsWithHistory(
            [{ var c = LiveCard(id: "seen", pid: nil, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: []); c.recordID = "shown-card"; c.nerdy = NerdyStuff(); return c }(),
             { var c = LiveCard(id: "hidden", pid: nil, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: []); c.recordID = "hidden-card"; c.nerdy = NerdyStuff(); return c }()],
            hidden: { $0.id == "hidden" }, record: cadence, now: lat + 4000)
        if shownOnes.map(\.id) != ["seen"] || cadence.counts.contains(where: { $0.id == "hidden-card" }) || !cadence.counts.contains(where: { $0.id == "shown-card" }) {
            bad.append("a hidden card is counted")
        }
        // scrambled: no name kept, and another Mac's random value gives another ID
        let json = d.data(forKey: CardRecord.key).map { String(decoding: $0, as: UTF8.self) } ?? ""
        if json.contains("Example") || json.contains("app:") || json.contains("Applications") || !json.contains(busy) { bad.append("stored: \(json.prefix(80))") }
        if CardRecord.id(program: CardRecord.program(e), kind: "busy", salt: Data(repeating: 7, count: 32)) == busy { bad.append("the ID does not depend on the random value") }
        // at most 500 kept
        _ = r.note((0..<600).map { "x\($0)" }, now: at.addingTimeInterval(120))
        if r.counts.count > CardRecord.maxEntries || r.seen.count > CardRecord.maxEntries { bad.append("more than \(CardRecord.maxEntries) kept") }
        // a week after the last, everything is forgotten, and the key removed
        _ = r.note([], now: at.addingTimeInterval(120 + 7 * 86400 - 60))
        if d.data(forKey: CardRecord.key) == nil { bad.append("forgotten before 7 days") }
        _ = r.note([], now: at.addingTimeInterval(120 + 7 * 86400 + 1))
        if d.data(forKey: CardRecord.key) != nil { bad.append("kept after 7 days") }
        var n = NerdyStuff()
        NerdyStuff.add(.init(cards: []), to: &n)
        if !n.saw.isEmpty { bad.append("an empty history adds a reading") }
        return ("nerdy-card-record", bad.isEmpty,
                bad.isEmpty ? "\(steps.count) ticks, 3 hours of showing with a drop, a restart, the clock set back, no names stored, 500 at most, forgotten after 7 days"
                    : bad.prefix(4).joined(separator: "; "))
    }

    static func installsCheck(_ now: Date) -> (String, Bool, String) {
        var bad: [String] = []
        let h: [[String: Any]] = [
            ["date": now.addingTimeInterval(-3600), "displayName": "Example App", "displayVersion": "4.2.1", "processName": "installer"],
            ["date": now.addingTimeInterval(-2 * 86400), "displayName": "macOS Tahoe 26.1", "displayVersion": "26.1", "processName": "softwareupdated"],
            ["date": now.addingTimeInterval(-7200), "displayName": "XProtectPlistConfigData", "displayVersion": "5300", "processName": "softwareupdated", "contentType": "config-data"],
            ["date": now.addingTimeInterval(-7300), "displayName": "XProtectPayloads", "displayVersion": "150", "processName": "XProtectUpdateService"],
            ["date": now.addingTimeInterval(-8 * 86400), "displayName": "Old App", "displayVersion": "1.0", "processName": "installer"],
            ["date": now.addingTimeInterval(86400), "displayName": "Future App", "displayVersion": "1.0", "processName": "installer"],
            ["displayName": "No Date", "displayVersion": "1.0"],
            ["date": now.addingTimeInterval(-100), "displayName": "  ", "displayVersion": "1.0"],
            ["date": now.addingTimeInterval(-1800), "displayName": "Example Helper", "displayVersion": "2.0", "processName": "installer"],
            ["date": now.addingTimeInterval(-90000), "displayName": "Example Helper", "displayVersion": "2.0", "processName": "installer"],
            ["date": now.addingTimeInterval(-180000), "displayName": "Example Helper", "displayVersion": "2.0", "processName": "installer"],
        ]
        let items = Installs.recent(h, now: now)
        if items.map(\.name) != ["Example Helper", "Example App", "macOS Tahoe 26.1"] || items.first?.times != 3 { bad.append("kept \(items.map { "\($0.name) x\($0.times)" })") }
        let head = "Installed or updated, last 7 days (\(NerdyStuff.Source.installHistory.rawValue)): "
        let line = Installs.line(items)
        let want = head + "Example Helper 2.0, 3 times, the last at \(Fmt.time(now.addingTimeInterval(-1800))); Example App 4.2.1 at \(Fmt.time(now.addingTimeInterval(-3600)))"
            + "; macOS Tahoe 26.1 at \(Fmt.time(now.addingTimeInterval(-2 * 86400)))"
        if line != want { bad.append(line) }
        let seven = (1...7).map { Installs.Item(name: "App \($0)", version: "1.\($0)", date: now.addingTimeInterval(Double(-$0) * 3600)) }
        let long = Installs.line(seven)
        if !long.hasSuffix("; and 2 more") || long.components(separatedBy: "; ").count != 6 { bad.append(long) }
        if Installs.line([]) != head + "nothing" { bad.append(Installs.line([])) }
        let mac = NerdyStuff.yourMac(MacState(), now: now, installs: items)
        if mac.last != line { bad.append("Your Mac ends \(mac.last ?? "")") }
        for p in CardTemplate.clarity(line) { bad.append(p) }
        // this Mac's own record, read once an hour at most (only the count is shown)
        let reads = Installs.cache.value.reads
        let here = Installs.recent(now: now).count
        _ = Installs.recent(now: now.addingTimeInterval(60))
        if Installs.cache.value.reads > reads + 1 { bad.append("the install record is read at every look") }
        return ("nerdy-installs", bad.isEmpty, bad.isEmpty ? "made-up history filtered, repeats merged, cut at five, in Your Mac; \(here) on this Mac this week" : bad.prefix(4).joined(separator: "; "))
    }
}
