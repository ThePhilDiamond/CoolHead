import Foundation

/// Checks for Nerdy stuff's additions (docs/CARD-TEMPLATE.md, Nerdy stuff): Version, Developer, and Launch item under
/// What it is (Origins), the card record behind "Cards like this, last 7 days" (CardRecord, Watcher.addHistory), and
/// the installs in the copied Your Mac header (Installs). The readers run on real files: this Mac's own Apple programs,
/// and programs, plists, and preferences the test makes and removes.
extension Fixture {
    static func nerdyAdditionsSamples(_ now: Date) -> [(String, Card)] { [] }

    static func nerdyAdditionsChecks(_ now: Date) -> [(String, Bool, String)] {
        [originWordsCheck(now), originReadCheck(now), launchItemCheck(now), cardRecordCheck(now), installsCheck(now)]
    }

    static let historyName = "Cards like this, last 7 days"

    static func originWordsCheck(_ now: Date) -> (String, Bool, String) {
        typealias O = NerdyStuff.Origin
        var bad: [String] = []
        let tag = " (\(NerdyStuff.Source.codeSignature.rawValue))"
        let cases: [(O.Signature, String)] = [
            (.apple, "Developer: Apple"),
            (.appStore(teamID: "ABCDE12345"), "Developer: from the Mac App Store, Team ID ABCDE12345"),
            (.developer(name: "Example Software Inc.", teamID: "ABCDE12345"), "Developer: Example Software Inc., Team ID ABCDE12345"),
            (.developer(name: "unknown", teamID: nil), "Developer: unknown"),
            (.adHoc, "Developer: none, signed ad hoc"),
            (.unsigned, "Developer: not signed"),
            (.broken, "Developer: unknown, the signature is broken"),
        ]
        for (s, want) in cases where O(signature: s).lines != [want + tag] { bad.append("\(s): \(O(signature: s).lines)") }
        let plist = NSHomeDirectory() + "/Library/LaunchAgents/com.example.helper.plist"
        let full = O(version: "4.2.1", signature: .apple, launchItem: (plist, "com.example.helper"))
        let want = ["Version: 4.2.1 (\(NerdyStuff.Source.infoPlist.rawValue))", "Developer: Apple" + tag,
                    "Launch item: ~/Library/LaunchAgents/com.example.helper.plist, label com.example.helper (\(NerdyStuff.Source.launchd.rawValue))"]
        if full.lines != want { bad.append("all three: \(full.lines)") }
        if !O().lines.isEmpty { bad.append("nothing read still writes lines") }
        // the name from a certificate's; a certificate of another kind names its kind, not the person in it
        for (summary, name) in [("Developer ID Application: Google LLC (EQHXZ8M8AV)", "Google LLC"),
                                ("Developer ID Application: Example (Mac) Ltd (ABCDE12345)", "Example (Mac) Ltd"),
                                ("Apple Development: Jane Doe (ABCDE12345)", "Apple Development certificate"),
                                ("Example Signer", "Example Signer")] where Origins.developer(summary) != name {
            bad.append("\(summary) is \(Origins.developer(summary))")
        }
        // on a busy card: under What it is, after the path and before the command, with the process first (verbose mode's row)
        let e = catalogueProcess("Example", "/Applications/Example.app/Contents/MacOS/Example", start: now.addingTimeInterval(-600), cores: 1.2)
        let n = NerdyStuff.busy(e, card: Card.make(e, now: now), busySince: now.addingTimeInterval(-600), now: now, origin: full)
        let at = { (p: String) in n.identity.firstIndex { $0.hasPrefix(p) } ?? -1 }
        if !(at("Process:") == 0 && at("Path:") < at("Version:") && at("Version:") < at("Developer:") && at("Developer:") < at("Launch item:")
             && at("Launch item:") < at("Command:")) {
            bad.append("What it is is out of order: \(n.identity)")
        }
        for p in CardTemplate.clarity(full.lines.joined(separator: "\n")) { bad.append(p) }
        return ("nerdy-origin-words", bad.isEmpty, bad.isEmpty ? "\(cases.count) signatures, the version and launch item, and their place" : bad.prefix(4).joined(separator: "; "))
    }

    static func originReadCheck(_ now: Date) -> (String, Bool, String) {
        let fm = FileManager.default
        var bad: [String] = [], notes: [String] = []
        if fm.fileExists(atPath: "/usr/bin/true") {
            let s = Origins.signature("/usr/bin/true")
            if s != .apple { bad.append("/usr/bin/true is \(String(describing: s))") }
        } else { notes.append("no /usr/bin/true") }
        let calc = "/System/Applications/Calculator.app"
        if fm.fileExists(atPath: calc) {
            let o = Origins.read(catalogueProcess("Calculator", calc + "/Contents/MacOS/Calculator", start: now, cores: 1))
            let want = NSDictionary(contentsOfFile: calc + "/Contents/Info.plist")?["CFBundleShortVersionString"] as? String
            if o?.signature != .apple || o?.version == nil || o?.version != want || o?.launchItem != nil {
                bad.append("Calculator: \(String(describing: o?.signature)), version \(o?.version ?? "none") against \(want ?? "none")")
            }
        } else { notes.append("no Calculator") }

        let dir = NSTemporaryDirectory() + "coolhead-selftest-origin-\(getpid())"
        defer { try? fm.removeItem(atPath: dir) }
        let app = dir + "/Example.app", exe = app + "/Contents/MacOS/Example"
        try? fm.createDirectory(atPath: app + "/Contents/MacOS", withIntermediateDirectories: true)
        func info(_ v: String) {
            (["CFBundleShortVersionString": v, "CFBundleIdentifier": "io.example.selftest"] as NSDictionary).write(toFile: app + "/Contents/Info.plist", atomically: true)
        }
        // an app of the test's own: unsigned, its version from its Info.plist, read again only when its program changes
        info("1.0")
        fm.createFile(atPath: exe, contents: Data("#!/bin/sh\nexit 0\n".utf8))
        let e = catalogueProcess("Example", exe, start: now, cores: 1)
        let first = Origins.read(e)
        if first?.version != "1.0" || first?.signature != .unsigned {
            bad.append("an unsigned app of its own: \(String(describing: first?.signature)), version \(first?.version ?? "none")")
        }
        info("2.0")
        if Origins.read(e)?.version != "1.0" { bad.append("read again although its program is the same file") }
        try? fm.removeItem(atPath: exe)
        fm.createFile(atPath: exe, contents: Data("#!/bin/sh\nexit 1\n".utf8))
        if Origins.read(e)?.version != "2.0" { bad.append("not read again once its program was replaced, as an update does") }
        if Origins.read(catalogueProcess("Gone", dir + "/gone", start: now, cores: 1)) != nil { bad.append("a missing program has an origin") }
        // a signature that no longer matches: a copy of an Apple program with a byte of its code changed in each part
        let copy = dir + "/true"
        if var d = fm.contents(atPath: "/usr/bin/true") {
            for off in sliceOffsets(d) where off + 0x4010 < d.count { d[off + 0x4010] ^= 0xFF }
            fm.createFile(atPath: copy, contents: d)
            let s = Origins.signature(copy)
            if s != .broken { bad.append("a changed copy of /usr/bin/true is \(String(describing: s))") }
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
                bad.isEmpty ? (["Apple, an app's version, unsigned, broken, and ad hoc read from files; read again when the program changes"] + notes).joined(separator: "; ")
                    : bad.prefix(4).joined(separator: "; "))
    }

    /// Where each architecture's program starts in a file: 0 for a single one, each slice's offset in a universal one.
    static func sliceOffsets(_ d: Data) -> [Int] {
        func be(_ i: Int) -> Int { d.count >= i + 4 ? d[i..<i + 4].reduce(0) { $0 << 8 | Int($1) } : 0 }
        guard be(0) == 0xCAFEBABE else { return [0] }
        return (0..<be(4)).map { be(8 + $0 * 20 + 8) }
    }

    static func launchItemCheck(_ now: Date) -> (String, Bool, String) {
        let fm = FileManager.default
        var bad: [String] = []
        let dir = NSTemporaryDirectory() + "coolhead-selftest-launch-\(getpid())"
        defer { try? fm.removeItem(atPath: dir) }
        let a = dir + "/agents", b = dir + "/daemons", bin = dir + "/bin"
        for d in [a, b, bin] { try? fm.createDirectory(atPath: d, withIntermediateDirectories: true) }
        let helper = bin + "/helper", link = bin + "/link"
        fm.createFile(atPath: helper, contents: Data("#!/bin/sh\n".utf8))
        try? fm.createSymbolicLink(atPath: link, withDestinationPath: helper)
        func put(_ path: String, _ d: [String: Any]) { (d as NSDictionary).write(toFile: path, atomically: true) }
        put(a + "/com.example.one.plist", ["Label": "com.example.one", "ProgramArguments": [link, "--quiet"]])
        put(a + "/com.example.relative.plist", ["Label": "com.example.relative", "Program": "helper"])
        put(a + "/nolabel.plist", ["Program": helper])
        put(b + "/com.example.two.plist", ["Label": "com.example.two", "Program": helper])
        put(b + "/com.example.shell.plist", ["Label": "com.example.shell", "ProgramArguments": ["/bin/sh", "-c", "echo example"]])
        let items = Origins.launchItems(in: [a, b])
        if items.map(\.label) != ["com.example.one", "com.example.shell", "com.example.two"] { bad.append("items read: \(items.map(\.label))") }
        // through a link, with its arguments; the same program given none is the item that gives none
        let found = Origins.launchItem(for: helper, args: [link, "--quiet"], in: [a, b])
        if found?.label != "com.example.one" || found?.plist != a + "/com.example.one.plist" { bad.append("found \(String(describing: found))") }
        if Origins.launchItem(for: helper, args: [helper], in: [a, b])?.label != "com.example.two" { bad.append("no arguments is not the item with none") }
        if Origins.launchItem(for: bin + "/other", args: [], in: [a, b]) != nil { bad.append("another program has a launch item") }
        // an item that runs a shell is not every shell
        if Origins.launchItem(for: "/bin/sh", args: ["/bin/sh", "-c", "echo example"], in: [a, b])?.label != "com.example.shell" { bad.append("the shell item is not found") }
        if Origins.launchItem(for: "/bin/sh", args: ["sh", "-c", "make"], in: [a, b]) != nil { bad.append("another shell is taken for the item's") }
        // a plist removed is seen at once: the folder's date changes
        try? fm.removeItem(atPath: a + "/com.example.one.plist")
        if Origins.launchItem(for: helper, args: [link, "--quiet"], in: [a, b]) != nil { bad.append("a removed plist is still read") }
        // and through Origins.read, as the watcher asks
        let o = Origins.read(catalogueProcess("helper", helper, start: now, cores: 1), launchFolders: [a, b])
        if o?.launchItem?.label != "com.example.two" { bad.append("Origins.read finds \(String(describing: o?.launchItem))") }
        return ("nerdy-launch-item", bad.isEmpty, bad.isEmpty ? "found by program and arguments, through a link; a shell item not every shell; a removed plist seen" : bad.joined(separator: "; "))
    }

    static func cardRecordCheck(_ now: Date) -> (String, Bool, String) {
        var bad: [String] = []
        let suite = "coolhead-selftest-card-record-\(getpid())"
        guard let d = UserDefaults(suiteName: suite) else { return ("nerdy-card-record", false, "no test preferences") }
        defer { d.removePersistentDomain(forName: suite) }
        let r = CardRecord(d)
        let e = catalogueProcess("Example", "/Applications/Example.app/Contents/MacOS/Example", start: now, cores: 1)
        let busy = r.id(e, kind: CardRecord.busyKind(e)), hang = r.id(e, kind: "hang-paused")
        if busy == hang { bad.append("a busy and a stuck card share an ID") }
        if busy.range(of: #"^[0-9a-f]{24}$"#, options: .regularExpression) == nil { bad.append("ID \(busy)") }
        // the watcher's own step, tick by tick
        var showing: Set<String> = []
        func tick(_ ids: [String?], _ at: Date) -> [String] {
            var live = ids.enumerated().map { i, id in
                var c = LiveCard(id: "c\(i)", pid: nil, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
                c.recordID = id
                c.nerdy = NerdyStuff()
                return c
            }
            Watcher.addHistory(&live, record: r, showing: &showing, now: at)
            return live.map { $0.nerdy?.saw.first { $0.name == historyName }?.value ?? "none" }
        }
        let t0 = now.addingTimeInterval(-3 * 86400)
        let first = "this is the first", two = "2, the first at \(Fmt.time(t0))"
        let steps: [(String, [String?], Date, [String])] = [
            ("new", [busy], t0, [first]),
            ("still showing", [busy], t0.addingTimeInterval(5), [first]),
            ("gone", [], t0.addingTimeInterval(10), []),
            ("back within the hour", [busy], t0.addingTimeInterval(1800), [first]),
            ("gone again", [], t0.addingTimeInterval(1810), []),
            ("back after 2 hours", [busy], t0.addingTimeInterval(7200), [two]),
            ("still showing an hour later", [busy], t0.addingTimeInterval(7200 + 3700), [two]),
            ("two stuck cards of one program, and a Mac card", [hang, hang, nil], t0.addingTimeInterval(7200 + 3710), [first, first, "none"]),
        ]
        for (what, ids, at, want) in steps {
            let got = tick(ids, at)
            if got != want { bad.append("\(what): \(got)") }
        }
        // a restart: the same ID and the record read back, so a card still showing is not counted again
        let r2 = CardRecord(d)
        if r2.id(e, kind: CardRecord.busyKind(e)) != busy { bad.append("a restart changes the ID") }
        if r2.note([(busy, true)], now: t0.addingTimeInterval(7200 + 600))[busy]?.count != 2 { bad.append("a restart counts a card again") }
        // scrambled: no name kept, and another Mac's random value gives another ID
        let json = d.data(forKey: CardRecord.key).map { String(decoding: $0, as: UTF8.self) } ?? ""
        if json.contains("Example") || json.contains("app:") || json.contains("Applications") || !json.contains(busy) { bad.append("stored: \(json.prefix(80))") }
        if CardRecord.id(program: CardRecord.program(e), kind: "busy", salt: Data(repeating: 7, count: 32)) == busy { bad.append("the ID does not depend on the random value") }
        // the last count kept until 7 days after it, then forgotten
        _ = r2.note([], now: t0.addingTimeInterval(7200 + 3710 + 7 * 86400 - 60))
        if d.data(forKey: CardRecord.key) == nil { bad.append("forgotten before 7 days") }
        _ = r2.note([], now: t0.addingTimeInterval(7200 + 3710 + 7 * 86400 + 1))
        if d.data(forKey: CardRecord.key) != nil { bad.append("kept after 7 days") }
        var n = NerdyStuff()
        NerdyStuff.add(.init(cards: []), to: &n)
        if !n.saw.isEmpty { bad.append("an empty history adds a reading") }
        return ("nerdy-card-record", bad.isEmpty, bad.isEmpty ? "\(steps.count) ticks, a restart, no names stored, forgotten after 7 days" : bad.prefix(4).joined(separator: "; "))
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
        ]
        let items = Installs.recent(h, now: now)
        if items.map(\.name) != ["Example App", "macOS Tahoe 26.1"] { bad.append("kept \(items.map(\.name))") }
        let head = "Installed or updated, last 7 days (\(NerdyStuff.Source.installHistory.rawValue)): "
        let line = Installs.line(items)
        if line != head + "Example App 4.2.1 at \(Fmt.time(now.addingTimeInterval(-3600))); macOS Tahoe 26.1 at \(Fmt.time(now.addingTimeInterval(-2 * 86400)))" {
            bad.append(line)
        }
        let seven = (1...7).map { Installs.Item(name: "App \($0)", version: "1.\($0)", date: now.addingTimeInterval(Double(-$0) * 3600)) }
        let long = Installs.line(seven)
        if !long.hasSuffix("; and 2 more") || long.components(separatedBy: "; ").count != 6 { bad.append(long) }
        if Installs.line([]) != head + "nothing" { bad.append(Installs.line([])) }
        let mac = NerdyStuff.yourMac(MacState(), now: now, installs: items)
        if mac.last != line { bad.append("Your Mac ends \(mac.last ?? "")") }
        for p in CardTemplate.clarity(line) { bad.append(p) }
        // this Mac's own record reads (only the count is shown)
        let here = Installs.recent(now: now).count
        return ("nerdy-installs", bad.isEmpty, bad.isEmpty ? "made-up history filtered, cut at five, in Your Mac; \(here) on this Mac this week" : bad.prefix(4).joined(separator: "; "))
    }
}
