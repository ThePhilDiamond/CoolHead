import CryptoKit
import Foundation
import Security

/// Nerdy stuff's Version, Developer, and Launch item, under What it is, read for a busy or stuck process's card
/// (NerdyStuff.Origin). None of it needs a permission: the program's own files, and the launch folders anyone can read.
public enum Origins {
    /// The folders launch items are kept in, other than macOS's own (whose programs are Apple's).
    public static var launchFolders: [String] { [NSHomeDirectory() + "/Library/LaunchAgents", "/Library/LaunchAgents", "/Library/LaunchDaemons"] }

    /// A process's origin. Its version and signature are read once per program file, and again when the file changes
    /// (an update replaces it); its launch item is looked up in the launch folders, read again when one of them changes.
    public static func read(_ e: Evidence, launchFolders dirs: [String] = launchFolders) -> NerdyStuff.Origin? {
        guard let path = e.path, let a = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        let key = "\(path)|\((a[.systemFileNumber] as? Int) ?? 0)|\((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        var o: NerdyStuff.Origin
        if let k = known.value[key] { o = k } else {
            o = NerdyStuff.Origin(version: version(app: e.appBundle), signature: signature(path))
            known.with { if $0.count >= 500 { $0.removeAll() }; $0[key] = o }
        }
        o.launchItem = launchItem(for: path, args: e.args, in: dirs)
        return o
    }
    static let known = Locked<[String: NerdyStuff.Origin]>([:])

    /// An app's version from its Info.plist, read from the file itself (Bundle keeps an old copy after an update).
    static func version(app: String?) -> String? {
        guard let app, let data = FileManager.default.contents(atPath: app + "/Contents/Info.plist"),
              let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return nil }
        let v = ((d["CFBundleShortVersionString"] as? String) ?? (d["CFBundleVersion"] as? String))?.trimmingCharacters(in: .whitespaces)
        return v?.isEmpty == false ? v : nil
    }

    /// What a program's code signature says, checked by macOS: the program's own signature, not every file in its
    /// bundle (which can take seconds for a big app). Nil when macOS gives no answer.
    public static func signature(_ path: String) -> NerdyStuff.Origin.Signature? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        let quick = SecCSFlags(rawValue: kSecCSDoNotValidateResources)
        switch SecStaticCodeCheckValidity(code, quick, nil) {
        case errSecSuccess: break
        case errSecCSUnsigned: return .unsigned
        case errSecCSSignatureFailed, errSecCSSignatureInvalid: return .broken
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
        let name = leaf.flatMap { SecCertificateCopySubjectSummary($0) as String? }.map(developer) ?? "unknown"
        return .developer(name: name, teamID: team)
    }

    static func meets(_ code: SecStaticCode, _ text: String, _ flags: SecCSFlags) -> Bool {
        var r: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &r) == errSecSuccess, let r else { return false }
        return SecStaticCodeCheckValidity(code, flags, r) == errSecSuccess
    }

    /// The developer's name from the signing certificate's: "Developer ID Application: Google LLC (EQHXZ8M8AV)" is
    /// "Google LLC". Another kind of certificate is named by its kind alone ("Apple Development certificate"), since it
    /// carries a person's own name, often the person reading.
    static func developer(_ summary: String) -> String {
        var s = summary
        if let r = s.range(of: #"\s*\([A-Z0-9]{10}\)$"#, options: .regularExpression) { s.removeSubrange(r) }
        guard let r = s.range(of: ": ") else { return s }
        let kind = String(s[..<r.lowerBound])
        return kind == "Developer ID Application" ? String(s[r.upperBound...]) : kind + " certificate"
    }

    /// A launch item: its plist, its label, the program it starts (with any links in that path followed), and the
    /// arguments it gives it after the program's own name.
    public struct LaunchItem: Equatable {
        public let plist: String
        public let label: String
        public let program: String
        public let arguments: [String]
    }

    /// Every launch item in these folders with a label and a program given by its full path, in the folders' order.
    public static func launchItems(in dirs: [String]) -> [LaunchItem] {
        dirs.flatMap { dir in
            ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".plist") }.sorted()
                .compactMap { file -> LaunchItem? in
                    let path = dir + "/" + file
                    guard let data = FileManager.default.contents(atPath: path),
                          let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
                          let label = d["Label"] as? String, let prog = BackgroundAgents.program(d), prog.hasPrefix("/") else { return nil }
                    let argv = (d["ProgramArguments"] as? [String]) ?? []
                    return LaunchItem(plist: path, label: label, program: (prog as NSString).resolvingSymlinksInPath, arguments: Array(argv.dropFirst()))
                }
        }
    }

    /// The launch item that starts this process, the first in the folders' order (your own folder first): the same
    /// program given the same arguments, so an item that runs a shell or Python is not taken for every shell or Python.
    /// Another user's process whose arguments cannot be read matches only an item that gives none.
    static func launchItem(for path: String, args: [String], in dirs: [String]) -> (plist: String, label: String)? {
        let me = (path as NSString).resolvingSymlinksInPath, given = Array(args.dropFirst())
        return launchCache.items(dirs).first { $0.program == me && $0.arguments == given }.map { ($0.plist, $0.label) }
    }

    /// The plists are read again only when a folder's own date changes (a plist added, removed, or saved by
    /// replacing it, as most programs do).
    final class Cache: @unchecked Sendable {
        let lock = NSLock()
        var key = ""
        var list: [LaunchItem] = []
        func items(_ dirs: [String]) -> [LaunchItem] {
            let k = dirs.map { d in "\(d):\(((try? FileManager.default.attributesOfItem(atPath: d))?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)" }
                .joined(separator: "|")
            lock.lock(); defer { lock.unlock() }
            if k != key { list = Origins.launchItems(in: dirs); key = k }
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
        public let date: Date
        public init(name: String, version: String, date: Date) { self.name = name; self.version = version; self.date = date }
    }

    static let keep: TimeInterval = 7 * 86400

    /// The installs in the 7 days before `now`, newest first. Not macOS's background security data (XProtect's,
    /// Gatekeeper's, and the malware removal tool's lists), which update by themselves every few days.
    public static func recent(_ history: [[String: Any]], now: Date) -> [Item] {
        history.compactMap { e -> Item? in
            guard let date = e["date"] as? Date, date <= now.addingTimeInterval(60), now.timeIntervalSince(date) <= keep,
                  let name = (e["displayName"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
                  e["contentType"] as? String != "config-data", e["processName"] as? String != "XProtectUpdateService" else { return nil }
            return Item(name: name, version: ((e["displayVersion"] as? String) ?? "").trimmingCharacters(in: .whitespaces), date: date)
        }.sorted { $0.date > $1.date }
    }

    /// From the file, read again at most once an hour.
    public static func recent(now: Date = Date()) -> [Item] {
        let list: [[String: Any]] = cache.with { c in
            if let read = c.read, now.timeIntervalSince(read) >= 0, now.timeIntervalSince(read) < 3600 { return c.list }
            let data = FileManager.default.contents(atPath: NerdyStuff.Source.installHistory.rawValue)
            c = (now, (data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [[String: Any]]) ?? [])
            return c.list
        }
        return recent(list, now: now)
    }
    static let cache = Locked<(read: Date?, list: [[String: Any]])>((nil, []))

    /// The header's line: at most five, newest first, each with its version (unless its name ends with it, as
    /// "macOS Tahoe 26.1" does) and when.
    public static func line(_ items: [Item]) -> String {
        let head = "Installed or updated, last 7 days (\(NerdyStuff.Source.installHistory.rawValue)): "
        guard !items.isEmpty else { return head + "nothing" }
        let each = items.prefix(5).map { i in
            NerdyStuff.shown(i.version.isEmpty || i.name.hasSuffix(i.version) ? i.name : "\(i.name) \(i.version)") + " at \(Fmt.time(i.date))"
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
    public static let key = "cardRecord", saltKey = "cardRecordSalt"
    static let keep: TimeInterval = 7 * 86400
    /// A card shown again within an hour of its last count is the same showing: a card can drop off and come back as a
    /// reading moves around its threshold, and Cool Head can be restarted.
    static let again: TimeInterval = 3600
    static let maxEntries = 2000

    let defaults: UserDefaults
    let lock = NSLock()
    var entries: [Entry]
    var salt: Data?

    public init(_ d: UserDefaults = .standard) {
        defaults = d
        entries = d.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        salt = d.data(forKey: Self.saltKey).flatMap { $0.count == 32 ? $0 : nil }
    }

    /// What a card's program is kept as before it is scrambled: as Always trust names it (an app's bundle ID, a
    /// script's path, a program's path), or its path or name for a part of macOS.
    public static func program(_ e: Evidence) -> String { Trust.key(e) ?? e.path ?? e.name }

    /// The kind of a busy card: a browser's tab, extension, and graphics cards apart from the browser's own.
    public static func busyKind(_ e: Evidence) -> String { "busy" + (e.browserPart.map { "-\($0)" } ?? "") }

    public static func id(program: String, kind: String, salt: Data) -> String {
        var h = SHA256()
        h.update(data: salt)
        h.update(data: Data((program + "\u{0}" + kind).utf8))
        return h.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// The ID this card is kept as. The random value is made the first time a card is noted.
    public func id(_ e: Evidence, kind: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return Self.id(program: Self.program(e), kind: kind, salt: saltLocked())
    }

    private func saltLocked() -> Data {
        if let salt { return salt }
        var b = [UInt8](repeating: 0, count: 32)
        let s = SecRandomCopyBytes(kSecRandomDefault, b.count, &b) == errSecSuccess ? Data(b) : Data((UUID().uuidString + UUID().uuidString).utf8.prefix(32))
        defaults.set(s, forKey: Self.saltKey)
        salt = s
        return s
    }

    /// Notes the cards shown now: each that is new to the panel, and was not counted in the last hour, counts once.
    /// Returns, for each, when cards like it appeared in the last 7 days, this time included.
    public func note(_ shown: [(id: String, isNew: Bool)], now: Date) -> [String: [Date]] {
        lock.lock(); defer { lock.unlock() }
        let before = entries.count
        entries.removeAll { now.timeIntervalSince($0.at) > Self.keep }
        var changed = entries.count != before
        for s in shown where s.isNew {
            let counted = entries.contains { $0.id == s.id && $0.at <= now && now.timeIntervalSince($0.at) < Self.again }
            if !counted { entries.append(Entry(id: s.id, at: now)); changed = true }
        }
        if entries.count > Self.maxEntries { entries.removeFirst(entries.count - Self.maxEntries) }
        if changed {
            if entries.isEmpty { defaults.removeObject(forKey: Self.key) } else { defaults.set(try? JSONEncoder().encode(entries), forKey: Self.key) }
        }
        return Dictionary(shown.map { s in (s.id, entries.filter { $0.id == s.id }.map(\.at)) }, uniquingKeysWith: { a, _ in a })
    }
}
