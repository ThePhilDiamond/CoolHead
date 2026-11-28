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
                    "Program file: changed at \(Fmt.time(made)), after the process started, so the version and developer are the new file's (\(NerdyStuff.Source.fileChanged.rawValue))",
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
        func info(_ v: String, at date: Date) {
            (["CFBundleShortVersionString": v, "CFBundleIdentifier": "io.example.selftest"] as NSDictionary).write(toFile: infoPath, atomically: true)
            try? fm.setAttributes([.modificationDate: date], ofItemAtPath: infoPath)
        }
        func program(_ body: String, at date: Date, replace: Bool) {
            if replace { try? fm.removeItem(atPath: exe); fm.createFile(atPath: exe, contents: Data(body.utf8)) }
            else if let h = FileHandle(forWritingAtPath: exe) { h.truncateFile(atOffset: 0); h.write(Data(body.utf8)); h.closeFile() }
            try? fm.setAttributes([.modificationDate: date], ofItemAtPath: exe)
        }
        info("1.0", at: d1)
        program("#!/bin/sh\nexit 0\n", at: d1, replace: true)
        // started after its files were made, as a program is
        let e = catalogueProcess("Example", exe, start: Date().addingTimeInterval(3600), cores: 1)
        let first = Origins.read(e)
        if first?.version != "1.0" || first?.signature != .unsigned || first?.changedAt != nil {
            bad.append("an unsigned app of its own: \(String(describing: first?.signature)), version \(first?.version ?? "none")")
        }
        info("2.0", at: d2)
        if Origins.read(e)?.version != "2.0" { bad.append("not read again after its Info.plist changed") }
        info("3.0", at: d2)
        program("#!/bin/sh\nexit 1\n", at: d1, replace: true)
        if Origins.read(e)?.version != "3.0" { bad.append("not read again after its program was replaced by a file of the same date") }
        info("4.0", at: d2)
        program("#!/bin/sh\nexit 2\n", at: d2, replace: false)
        if Origins.read(e)?.version != "4.0" { bad.append("not read again after its program changed in place") }
        // changed after the process started, even with its old dates kept, as an updater may: said
        let replaced = Origins.read(catalogueProcess("Example", exe, start: now.addingTimeInterval(-3600), cores: 1))
        if replaced?.changedAt == nil { bad.append("a program file changed after the process started is not said") }
        if Origins.read(catalogueProcess("Gone", dir + "/gone", start: now, cores: 1)) != nil { bad.append("a missing program has an origin") }
        // a script's program is its interpreter: no version or developer, which would be the interpreter's
        let script = Origins.read(process("python3", "/usr/bin/python3", args: ["/usr/bin/python3", dir + "/job.py"], start: now))
        if script?.signature != nil || script?.version != nil { bad.append("a script has its interpreter's developer") }
        // Chrome runs from a copy of itself in a temporary folder, with its real path first among its arguments
        let clone = { (f: String) in self.process("Google Chrome", "/private/var/folders/x/T/com.google.Chrome.code_sign_clone/code_sign_clone.\(f)/Google Chrome.app.bundle/Contents/MacOS/Google Chrome",
                                                   args: ["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--flag"], start: now) }
        if Origins.programPath(clone("AbCd12")) != "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
            || CardRecord.program(clone("AbCd12")) != CardRecord.program(clone("XyZw34")) || CardRecord.program(clone("AbCd12")).contains("code_sign_clone") {
            bad.append("Chrome's copy of itself: \(CardRecord.program(clone("AbCd12")))")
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
            let lc = Watcher.busyCard(me, pid: getpid(), card: Card.make(me, now: now), busySince: now.addingTimeInterval(-120), now: now,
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
        func put(_ path: String, _ d: [String: Any], atomically: Bool = true) { (d as NSDictionary).write(toFile: path, atomically: atomically) }
        put(a + "/com.example.one.plist", ["Label": "com.example.one", "ProgramArguments": [link, "--quiet"]])
        put(a + "/com.example.relative.plist", ["Label": "com.example.relative", "Program": "helper"])
        put(a + "/nolabel.plist", ["Program": helper])
        put(a + "/com.example.script.plist", ["Label": "com.example.script", "Program": job])
        put(b + "/com.example.two.plist", ["Label": "com.example.two", "Program": helper])
        put(b + "/com.example.shell.plist", ["Label": "com.example.shell", "ProgramArguments": ["/bin/sh", "-c", "echo example"]])
        put(b + "/com.example.python.plist", ["Label": "com.example.python", "ProgramArguments": ["/usr/bin/python3", py]])
        let dirs = [a, b]
        let items = Origins.launchItems(in: dirs)
        if items.map(\.label) != ["com.example.one", "com.example.script", "com.example.python", "com.example.shell", "com.example.two"] {
            bad.append("items read: \(items.map(\.label))")
        }
        var t = now
        func found(_ path: String, _ args: [String]) -> String? { Origins.launchItem(for: path, args: args, in: dirs, now: t)?.label }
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
        ]
        for (what, path, args, want) in seen where found(path, args) != want { bad.append("\(what): \(found(path, args) ?? "none")") }
        // read once, then again only after 30 seconds and a change: a plist saved in place, as Apple's plist tools do,
        // without its folder's date changing (the dates set to whole seconds, so nothing but the plist's own differs)
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        for d in [a, b] { try? fm.setAttributes([.modificationDate: fixed], ofItemAtPath: d) }
        try? fm.setAttributes([.modificationDate: fixed], ofItemAtPath: b + "/com.example.two.plist")
        t = now.addingTimeInterval(31)
        _ = found(helper, [helper])
        let reads = Origins.launchCache.reads
        _ = found(helper, [helper])
        t = now.addingTimeInterval(62)
        _ = found(helper, [helper])
        if Origins.launchCache.reads != reads { bad.append("the plists are read again with nothing changed") }
        put(b + "/com.example.two.plist", ["Label": "com.example.renamed", "Program": helper], atomically: false)
        try? fm.setAttributes([.modificationDate: fixed.addingTimeInterval(60)], ofItemAtPath: b + "/com.example.two.plist")
        for d in [a, b] { try? fm.setAttributes([.modificationDate: fixed], ofItemAtPath: d) }
        t = now.addingTimeInterval(93)
        if found(helper, [helper]) != "com.example.renamed" { bad.append("a plist saved in place is not read again") }
        // a plist removed
        try? fm.removeItem(atPath: a + "/com.example.one.plist")
        t = now.addingTimeInterval(124)
        if found(helper, [link, "--quiet"]) != nil { bad.append("a removed plist is still read") }
        // and through Origins.read, as the watcher asks
        let o = Origins.read(catalogueProcess("helper", helper, start: now, cores: 1), launchFolders: dirs, now: t)
        if o?.launchItem?.label != "com.example.renamed" { bad.append("Origins.read finds \(String(describing: o?.launchItem))") }
        return ("nerdy-launch-item", bad.isEmpty,
                bad.isEmpty ? "\(seen.count) processes as they show themselves, a shell, a script, and Python; read again only after a change" : bad.prefix(4).joined(separator: "; "))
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
        // the clock set back to before the last count: a count dated later than now is not among the cards this week
        let back = t0.addingTimeInterval(1810 + 3601 - 3600)
        let seen = r.note([busy], now: back)[busy] ?? []
        if seen.contains(where: { $0 > back.addingTimeInterval(60) }) { bad.append("a count dated later than now is shown") }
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
