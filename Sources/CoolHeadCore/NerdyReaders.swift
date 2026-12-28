import CryptoKit
import Foundation
import Security

/// Nerdy stuff's Version, Developer, and Launch item, under What it is, read for a busy or stuck process's card
/// (NerdyStuff.Origin). None of it needs a permission: the program's own files, and the launch folders anyone can read.
public enum Origins {
    /// The folders launch items are kept in, other than macOS's own (whose programs are Apple's).
    public static var launchFolders: [String] { [NSHomeDirectory() + "/Library/LaunchAgents", "/Library/LaunchAgents", "/Library/LaunchDaemons"] }

    /// A process's origin. Its version and signature are read once per program file and Info.plist, and again when
    /// either changes (an update replaces them); its launch item is looked up in the launch folders (see `Cache`).
    /// A script's program is its interpreter, so a script gets no version or developer, which would be the
    /// interpreter's. When the program's file changed after the process started (an update replaced it, or its details
    /// changed), Nerdy stuff says so, since the version and developer read may then be the new file's.
    public static func read(_ e: Evidence, launchFolders dirs: [String] = launchFolders, now: Date = Date()) -> NerdyStuff.Origin? {
        guard let path = e.path, let a = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        let app = bundle(of: path)
        let plistDate = app.flatMap { (try? FileManager.default.attributesOfItem(atPath: $0 + "/Contents/Info.plist"))?[.modificationDate] as? Date }
        let key = [path, "\((a[.systemFileNumber] as? Int) ?? 0)", stamp(a[.modificationDate] as? Date), stamp(plistDate)].joined(separator: "|")
        var o: NerdyStuff.Origin
        if let k = known.value[key] { o = k } else {
            o = NerdyStuff.Origin(version: version(app: app), signature: signature(path))
            known.withLock { if $0.count >= 500 { $0.removeAll() }; $0[key] = o }
        }
        if e.runsCode { o.version = nil; o.signature = nil }
        if let changed = changeTime(path), let start = e.start, changed > start.addingTimeInterval(1), o.version != nil || o.signature != nil {
            o.changedAt = changed
        }
        o.launchItem = launchItem(for: path, args: e.args, job: e.job, in: dirs, now: now)
        return o
    }
    static let known = Locked<[String: NerdyStuff.Origin]>([:])

    /// A file's status change time: set by macOS whenever the file is made or changed, and never set back, unlike its
    /// modification and creation dates, which an updater can keep from the original.
    static func changeTime(_ path: String) -> Date? {
        var s = stat()
        guard stat(path, &s) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(s.st_ctimespec.tv_sec) + TimeInterval(s.st_ctimespec.tv_nsec) / 1e9)
    }

    static func stamp(_ d: Date?) -> String { d.map { "\($0.timeIntervalSince1970)" } ?? "-" }

    /// The app a program file belongs to. Chrome runs from a copy of itself in a temporary folder, its app's folder
    /// renamed to end ".app.bundle" (".../code_sign_clone/code_sign_clone.H8dDjs/Google Chrome.app.bundle/Contents/MacOS/
    /// Google Chrome"): that copy is the app, so its own Info.plist and signature are read. Nothing the process says
    /// about itself (its first argument) is taken, since any process can say anything there.
    public static func bundle(of path: String) -> String? {
        if let b = Evidence.bundle(path) { return b }
        guard path.contains("/code_sign_clone/"), let r = path.range(of: ".app.bundle/"),
              path[r.upperBound...].hasPrefix("Contents/MacOS/") else { return nil }
        return String(path[..<r.lowerBound]) + ".app.bundle"
    }

    /// An app's version from its Info.plist, read from the file itself (Bundle keeps an old copy after an update).
    static func version(app: String?) -> String? {
        guard let app, let data = FileManager.default.contents(atPath: app + "/Contents/Info.plist"),
              let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return nil }
        let v = ((d["CFBundleShortVersionString"] as? String) ?? (d["CFBundleVersion"] as? String))?.trimmingCharacters(in: .whitespaces)
        return v?.isEmpty == false ? v : nil
    }

    /// What a program's code signature says, checked by macOS on the signature and the Info.plist it seals, not on
    /// every page of code or every file of the app: that takes up to 2 seconds for a big app, against a few
    /// milliseconds, and macOS itself refuses to run a page of code that does not match. Nil when macOS gives no answer.
    public static func signature(_ path: String) -> NerdyStuff.Origin.Signature? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        let quick = SecCSFlags(rawValue: kSecCSDoNotValidateResources | kSecCSDoNotValidateExecutable)
        switch SecStaticCodeCheckValidity(code, quick, nil) {
        case errSecSuccess: break
        case errSecCSUnsigned: return .unsigned
        case errSecCSSignatureFailed, errSecCSSignatureInvalid, errSecCSInfoPlistFailed: return .broken
        default: return nil
        }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return nil }
        let flags = (d[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        if flags & SecCodeSignatureFlags.adhoc.rawValue != 0 { return .adHoc }
        if meets(code, "anchor apple", quick) { return .apple }
        let team = (d[kSecCodeInfoTeamIdentifier as String] as? String).flatMap { $0.isEmpty ? nil : $0 }
        // Apple's marker on the certificate it signs Mac App Store apps with
        if meets(code, "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.9] exists", quick) { return .appStore(teamID: team) }
        let leaf = (d[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first
        return signature(certificate: leaf.flatMap { SecCertificateCopySubjectSummary($0) as String? } ?? "", teamID: team)
    }

    static func meets(_ code: SecStaticCode, _ text: String, _ flags: SecCSFlags) -> Bool {
        var r: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &r) == errSecSuccess, let r else { return false }
        return SecStaticCodeCheckValidity(code, flags, r) == errSecSuccess
    }

    /// The developer from the signing certificate's name: "Developer ID Application: Google LLC (EQHXZ8M8AV)" is
    /// Google LLC, with its Team ID. Apple's certificate for iPhone and iPad apps is the App Store's. Any other
    /// certificate is named by its kind alone, without its Team ID ("Apple Development"), or as one of its own: it
    /// carries a person's own name and team, often the person reading.
    static func signature(certificate summary: String, teamID: String?) -> NerdyStuff.Origin.Signature {
        if summary == "Apple iPhone OS Application Signing" { return .appStore(teamID: teamID) }
        var s = summary
        if let r = s.range(of: #"\s*\([A-Z0-9]{10}\)$"#, options: .regularExpression) { s.removeSubrange(r) }
        guard let r = s.range(of: ": ") else { return .otherCertificate(kind: nil) }
        let kind = String(s[..<r.lowerBound])
        return kind == "Developer ID Application" ? .developer(name: String(s[r.upperBound...]), teamID: teamID) : .otherCertificate(kind: kind)
    }

    /// A launch item: its plist, its label, the program it starts as the plist gives it and with any links followed,
    /// the interpreter its "#!" line names when that program is a script (as a family, `family`), and the arguments it
    /// gives it after the program's own name.
    public struct LaunchItem: Equatable {
        public let plist: String
        public let label: String
        public let given: String
        public let program: String
        public let interpreter: String?
        public let arguments: [String]
        public var script: Bool { interpreter != nil }
    }

    /// Every launch item in these folders with a label and a program given by its full path, in the folders' order.
    public static func launchItems(in dirs: [String]) -> [LaunchItem] {
        dirs.flatMap { dir in
            ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".plist") }.sorted()
                .compactMap { file -> LaunchItem? in
                    let path = dir + "/" + file
                    guard let data = FileManager.default.contents(atPath: path),
                          let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
                          let label = d["Label"] as? String, let prog = BackgroundAgents.program(d) else { return nil }
                    let argv = (d["ProgramArguments"] as? [String]) ?? []
                    // a program given by name, which launchd finds on PATH, is kept for launchd's label alone
                    let full = prog.hasPrefix("/")
                    return LaunchItem(plist: path, label: label, given: prog, program: full ? (prog as NSString).resolvingSymlinksInPath : prog,
                                      interpreter: full ? interpreter(prog) : nil, arguments: Array(argv.dropFirst()))
                }
        }
    }

    /// The interpreter a script's "#!" line names, as a family ("/usr/bin/env python3" is python): nil for a program
    /// that is not a script. Only a file on this Mac's own disks is opened, and without waiting, so a pipe or a stuck
    /// network drive in a launch item can never hold Cool Head up.
    static func interpreter(_ path: String, otherVolume: (String) -> Bool = onOtherVolume) -> String? {
        let resolved = (path as NSString).resolvingSymlinksInPath
        guard !otherVolume(resolved) else { return nil }
        let fd = Darwin.open(resolved, O_RDONLY | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        // macOS reads up to 512 bytes of a "#!" line
        var buf = [UInt8](repeating: 0, count: 512)
        let n = Darwin.read(fd, &buf, buf.count)
        guard n > 2, buf[0] == UInt8(ascii: "#"), buf[1] == UInt8(ascii: "!") else { return nil }
        let line = String(decoding: buf[2..<n].prefix { $0 != UInt8(ascii: "\n") }, as: UTF8.self)
        let words = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard let first = words.first else { return nil }
        // "/usr/bin/env python3": the program env runs
        let named = (first as NSString).lastPathComponent == "env" ? words.dropFirst().first { !$0.hasPrefix("-") } : first
        return named.map(family)
    }

    /// Whether a path is on another volume (an external or network drive), whose files may not answer.
    static func onOtherVolume(_ path: String) -> Bool {
        ["/Volumes/", "/Network/", "/System/Volumes/Data/Volumes/", "/System/Volumes/Data/Network/", "/private/var/automount/", "/net/"]
            .contains { path.hasPrefix($0) }
    }

    /// An interpreter's family by its file's name, so the names one runs under match: python, python3, python3.12, and
    /// Python are python; sh, bash, zsh, and dash are sh (macOS's /bin/sh runs bash).
    static func family(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent.lowercased()
        let base = String(name.prefix { $0.isLetter })
        return ["sh", "bash", "zsh", "dash", "ksh"].contains(base) ? "sh" : base
    }

    /// Whether this launch item started this process: its program given its arguments, seen as the process sees it.
    /// A shell or interpreter runs under its own path ("/bin/sh" runs as /bin/bash; /usr/bin/python3 starts another
    /// Python), so the program the item names may be the process's first argument instead; a script runs as its
    /// interpreter, with the script's path among the first arguments; and an item that gives an interpreter a script
    /// by its full path matches by those arguments. Never by the program alone, so an item that runs a shell or
    /// Python is not taken for every shell or Python.
    /// The script rule needs the process to be the interpreter the script's first line names, or a runtime (a script's
    /// first line may hand it to another: pip's launcher runs /bin/sh, which starts Python), so an editor or a pager given
    /// the script's path is not taken for the item; the interpreter rule needs a runtime of the item's family.
    static func matches(_ i: LaunchItem, path me: String, args: [String]) -> Bool {
        guard i.given.hasPrefix("/") else { return false }
        let rest = Array(args.dropFirst())
        if (i.program == me || args.first == i.given) && rest == i.arguments { return true }
        if let interp = i.interpreter, family(me) == interp || Evidence.isRuntime(path: me, name: ""),
           let at = args.prefix(3).dropFirst().firstIndex(where: { ($0 as NSString).resolvingSymlinksInPath == i.program }) {
            return Array(args[(at + 1)...]) == i.arguments
        }
        if let first = i.arguments.first, first.hasPrefix("/"), Evidence.isRuntime(path: i.given, name: ""),
           family(me) == family(i.given), rest == i.arguments { return true }
        return false
    }

    /// The launch item that starts this process. Known when its environment can be read: launchd names the job it
    /// started (Proc.job), so the item is the one with that label, or none when the label is no item's in these folders
    /// (an app, a shell, or Apple's own). Only when it can't be read (another user's process) is it matched by program
    /// and arguments, the first in the folders' order (your own folder first). The process's path is macOS's own
    /// (proc_pidpath), with any links already followed. Another user's process whose arguments cannot be read matches
    /// only an item that gives none.
    static func launchItem(for path: String, args: [String], job: Evidence.Job = .unread, in dirs: [String], now: Date = Date()) -> (plist: String, label: String)? {
        let items = launchCache.items(dirs, now: now)
        switch job {
        case .label(let label): return items.first { $0.label == label }.map { ($0.plist, $0.label) }
        case .none: return nil
        case .unread: return items.first { matches($0, path: path, args: args) }.map { ($0.plist, $0.label) }
        }
    }

    /// The plists are read again when a folder or any plist in it has a new date (Apple's own plist tools save a plist
    /// in place, without changing its folder's), checked at most every 30 seconds.
    final class Cache: @unchecked Sendable {
        let lock = NSLock()
        var key = ""
        var dirs: [String] = []
        var checked: Date?
        var list: [LaunchItem] = []
        /// How many times the plists were read, and their dates looked at, for the selftest.
        var reads = 0, checks = 0
        static let every: TimeInterval = 30

        func items(_ dirs: [String], now: Date = Date()) -> [LaunchItem] {
            lock.lock(); defer { lock.unlock() }
            if dirs == self.dirs, let c = checked, now >= c, now.timeIntervalSince(c) < Cache.every { return list }
            let fm = FileManager.default
            checks += 1
            let date = { (p: String) in Origins.stamp((try? fm.attributesOfItem(atPath: p))?[.modificationDate] as? Date) }
            let k = dirs.map { d in
                d + ":" + date(d) + ((try? fm.contentsOfDirectory(atPath: d)) ?? []).filter { $0.hasSuffix(".plist") }.sorted()
                    .map { "|\($0):" + date(d + "/" + $0) }.joined()
            }.joined(separator: "\n")
            // a program given through a link is followed again at each check, so a link moved to another program is
            // seen within 30 seconds, though no plist or folder changed
            // (not one on another volume, whose files may not answer, nor one given by name, which launchd finds on PATH)
            let moved = list.contains { $0.given.hasPrefix("/") && !Origins.onOtherVolume($0.program)
                && ($0.given as NSString).resolvingSymlinksInPath != $0.program }
            if k != key || dirs != self.dirs || moved { list = Origins.launchItems(in: dirs); key = k; reads += 1 }
            self.dirs = dirs
            checked = now
            return list
        }
    }
    static let launchCache = Cache()
}

/// What was installed or updated in the last 7 days, from macOS's own record of installs (EtreCheck's Software
/// Installs), for the Your Mac header put before a card's Nerdy stuff when it is copied.
public enum Installs {
    public struct Item: Equatable {
        public let name: String
        public let version: String
        /// The last time it was installed in the 7 days.
        public let date: Date
        /// How many times it was installed in the 7 days.
        public var times: Int
        public init(name: String, version: String, date: Date, times: Int = 1) {
            self.name = name; self.version = version; self.date = date; self.times = times
        }
    }

    static let keep: TimeInterval = 7 * 86400

    /// The installs in the 7 days before `now`, newest first, one row for each name and version with how many times
    /// (a helper that reinstalls itself twice a day would otherwise fill the five). Not macOS's background security
    /// data (XProtect's, Gatekeeper's, and the malware removal tool's lists), which update by themselves every few days.
    public static func recent(_ history: [[String: Any]], now: Date) -> [Item] {
        var rows: [String: Item] = [:]
        for e in history {
            guard let date = e["date"] as? Date, date <= now.addingTimeInterval(60), now.timeIntervalSince(date) <= keep,
                  let name = (e["displayName"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
                  e["contentType"] as? String != "config-data", e["processName"] as? String != "XProtectUpdateService" else { continue }
            let version = ((e["displayVersion"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
            let k = name + "\u{0}" + version
            if let r = rows[k] {
                rows[k] = Item(name: name, version: version, date: max(r.date, date), times: r.times + 1)
            } else {
                rows[k] = Item(name: name, version: version, date: date)
            }
        }
        return rows.values.sorted { $0.date != $1.date ? $0.date > $1.date : $0.name < $1.name }
    }

    /// From the file, read again at most once an hour.
    public static func recent(now: Date = Date()) -> [Item] {
        let list: [[String: Any]] = cache.withLock { c in
            if let read = c.read, now.timeIntervalSince(read) >= 0, now.timeIntervalSince(read) < 3600 { return c.list }
            let data = FileManager.default.contents(atPath: NerdyStuff.Source.installHistory.rawValue)
            c = (now, (data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [[String: Any]]) ?? [], c.reads + 1)
            return c.list
        }
        return recent(list, now: now)
    }
    static let cache = Locked<(read: Date?, list: [[String: Any]], reads: Int)>((nil, [], 0))

    /// The header's line: at most five, newest first, each with its version (unless its name ends with it, as
    /// "macOS Tahoe 26.1" does), how many times if more than once, and when.
    public static func line(_ items: [Item]) -> String {
        let head = "Installed or updated, last 7 days (\(NerdyStuff.Source.installHistory.rawValue)): "
        guard !items.isEmpty else { return head + "nothing" }
        let each = items.prefix(5).map { i in
            NerdyStuff.redactedText(i.version.isEmpty || i.name.hasSuffix(i.version) ? i.name : "\(i.name) \(i.version)")
                + (i.times > 1 ? ", \(i.times) times, the last at \(Fmt.time(i.date))" : " at \(Fmt.time(i.date))")
        }
        return head + each.joined(separator: "; ") + (items.count > 5 ? "; and \(items.count - 5) more" : "")
    }
}

/// Cool Head's card record: when each busy or stuck card appeared, kept 7 days, so Nerdy stuff can say how often a card
/// like it showed this week. A card is kept as a scrambled ID, never a name: a SHA-256 of the program and the kind of
/// card, keyed with a random value made on this Mac, so the record alone does not say which programs were busy (someone
/// using your account who guesses a name could still test the guess). Kept in Cool Head's preferences, key `cardRecord`,
/// with the random value under `cardRecordSalt`; SECURITY.md says so.
public final class CardRecord: @unchecked Sendable {
    public struct Entry: Codable, Equatable {
        public var id: String
        public var at: Date
    }
    /// What is kept: each count, and when each card was last shown.
    struct Stored: Codable {
        var counts: [Entry]
        var seen: [Entry]
    }
    public static let key = "cardRecord", saltKey = "cardRecordSalt"
    static let keep: TimeInterval = 7 * 86400
    /// A card shown again within an hour of when it was last shown is the same showing: a card can drop off and come
    /// back as a reading moves around its threshold, and Cool Head can be restarted.
    static let again: TimeInterval = 3600
    /// When each card was last shown is saved at least this often while cards show, so a restart knows.
    static let saveEvery: TimeInterval = 300
    /// A change in the cards shown is saved at most this often (a count at once), so a card coming and going with
    /// every reading is not a write every few seconds.
    static let showingEvery: TimeInterval = 60
    static let maxEntries = 500

    let defaults: UserDefaults
    let lock = NSLock()
    var counts: [Entry]
    var seen: [String: Date]
    var salt: Data?
    var saved: Date?
    var showing: Set<String> = []
    /// The cards shown changed since the last save.
    var showingChanged = false
    /// How many times it was saved, for the selftest.
    var saves = 0

    public init(_ d: UserDefaults = .standard) {
        defaults = d
        let s = d.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        counts = s?.counts ?? []
        seen = Dictionary((s?.seen ?? []).map { ($0.id, $0.at) }, uniquingKeysWith: { max($0, $1) })
        salt = d.data(forKey: Self.saltKey).flatMap { $0.count == 32 ? $0 : nil }
    }

    /// What a card's program is kept as before it is scrambled: as Always trust names it (an app's bundle ID, a
    /// script's path, a program's path), or its path or name for a part of macOS. `readFiles` false for a process
    /// waiting on a drive: its path alone, since an app's bundle ID is read from its Info.plist, which may be on that drive.
    public static func program(_ e: Evidence, readFiles: Bool = true) -> String {
        let path = e.path
        guard readFiles else { return "program:" + (path ?? e.name) }
        // Chrome's copy of itself in a temporary folder, by its app's bundle ID, as Chrome itself is
        if let p = path, let b = Origins.bundle(of: p), b.hasSuffix(".app.bundle") { return Trust.key(appPath: b) }
        return Trust.key(path: path, name: e.name, args: e.args, cwd: e.cwd) ?? path ?? e.name
    }

    /// The kind of a busy card: a browser's tab, extension, and graphics cards apart from the browser's own.
    public static func busyKind(_ e: Evidence) -> String { "busy" + (e.browserPart.map { "-\($0)" } ?? "") }

    public static func id(program: String, kind: String, salt: Data) -> String {
        var h = SHA256()
        h.update(data: salt)
        h.update(data: Data((program + "\u{0}" + kind).utf8))
        return h.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// The ID this card is kept as. The random value is made the first time it is needed.
    public func id(_ e: Evidence, kind: String, readFiles: Bool = true) -> String {
        let program = Self.program(e, readFiles: readFiles)
        lock.lock(); defer { lock.unlock() }
        return Self.id(program: program, kind: kind, salt: saltLocked())
    }

    private func saltLocked() -> Data {
        if let salt { return salt }
        var b = [UInt8](repeating: 0, count: 32)
        let s = SecRandomCopyBytes(kSecRandomDefault, b.count, &b) == errSecSuccess ? Data(b) : Data((UUID().uuidString + UUID().uuidString).utf8.prefix(32))
        defaults.set(s, forKey: Self.saltKey)
        salt = s
        return s
    }

    /// Notes the cards shown now. A card counts once each time it appears after not being shown for an hour; while it
    /// shows, when it was last shown is kept current. Returns, for each, when cards like it appeared in the last 7 days,
    /// this time included. A time later than now (the clock was set back while it showed) is recent: the same showing.
    public func note(_ shown: [String], now: Date) -> [String: [Date]] {
        lock.lock(); defer { lock.unlock() }
        let soon = now.addingTimeInterval(60)
        let before = (counts.count, seen.count)
        counts.removeAll { now.timeIntervalSince($0.at) > Self.keep }
        seen = seen.filter { now.timeIntervalSince($0.value) <= Self.keep }
        var changed = before != (counts.count, seen.count)
        let ids = Set(shown)
        for id in ids.sorted() {
            // shown within the hour; or later than now, when the clock was set back while it showed: the same showing
            let recent = seen[id].map { now.timeIntervalSince($0) < Self.again } ?? false
            if !recent { counts.append(Entry(id: id, at: now)); changed = true }
            seen[id] = now
        }
        if counts.count > Self.maxEntries { counts.removeFirst(counts.count - Self.maxEntries); changed = true }
        if seen.count > Self.maxEntries {
            seen = Dictionary(uniqueKeysWithValues: seen.sorted { $0.value > $1.value }.prefix(Self.maxEntries).map { ($0.key, $0.value) })
        }
        if ids != showing { showingChanged = true; showing = ids }
        // since the last save; a save later than now (the clock was set back) is due at once
        let since = saved.map { now.timeIntervalSince($0) } ?? .infinity
        if changed || (showingChanged && (since >= Self.showingEvery || since < 0)) || (!ids.isEmpty && (since >= Self.saveEvery || since < 0)) {
            save(now)
        }
        return Dictionary(uniqueKeysWithValues: ids.map { id in (id, counts.filter { $0.id == id && $0.at <= soon }.map(\.at)) })
    }

    /// Saves what is not saved yet: at quit.
    public func flush(now: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        if showingChanged { save(now) }
    }

    private func save(_ now: Date) {
        saved = now
        saves += 1
        showingChanged = false
        if counts.isEmpty && seen.isEmpty { defaults.removeObject(forKey: Self.key); return }
        let s = Stored(counts: counts, seen: seen.map { Entry(id: $0.key, at: $0.value) }.sorted { $0.id < $1.id })
        defaults.set(try? JSONEncoder().encode(s), forKey: Self.key)
    }
}
