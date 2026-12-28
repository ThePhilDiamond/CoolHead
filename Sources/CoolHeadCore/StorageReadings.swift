import Foundation

/// What the storage watch keeps between readings (see StorageWatch.swift for the rules, and the app's StorageCards.swift
/// for when each is read). Three records, each with its own lifetime:
///
/// - `History`, free storage every 5 minutes: saved in Cool Head's settings, so a restart of Cool Head keeps the hours
///   behind a fall.
/// - `WriteLog`, what each of the person's own programs has written: in memory only.
/// - `FolderLog`, the sizes of the folders Cool Head can read, measured only while storage falls: in memory only.
extension StorageWatch {
    /// The readings of free storage, oldest first.
    ///
    /// Lifetime: a reading is added every 5 minutes, after each wake, and when the panel opens (at most once a minute).
    /// Readings older than 48 hours are dropped as each one is added, and so is any reading later than the new one (the
    /// clock was set back), so the list stays in order. It is never cleared otherwise: a gap of more than 15 minutes
    /// (the Mac asleep, or Cool Head not running) is kept, and the fall rule passes over it. It is saved after each
    /// reading under `key` and read once, when Cool Head starts. Only the storage card reads it.
    public struct History: Equatable {
        public private(set) var points: [Point] = []
        public static let key = "storageReadings"
        public static let keep: TimeInterval = 48 * 3600
        /// A ceiling well above 48 hours of readings every 5 minutes (576), for readings taken more often.
        public static let maxPoints = 1200

        public init(_ points: [Point] = []) {
            for p in points.sorted(by: { $0.at < $1.at }) { add(p) }
        }

        public mutating func add(_ p: Point) {
            points.removeAll { $0.at >= p.at || p.at.timeIntervalSince($0.at) > Self.keep }
            points.append(p)
            if points.count > Self.maxPoints { points.removeFirst(points.count - Self.maxPoints) }
        }

        /// As saved: one array of numbers for each reading (seconds since 2001, the date's own measure, so it reads back
        /// exactly; free bytes; and the important-usage figure or -1), about a third the size of named fields.
        public func encoded() -> Data? {
            try? JSONEncoder().encode(points.map { [$0.at.timeIntervalSinceReferenceDate, Double($0.free), $0.important.map { Double($0) } ?? -1] })
        }

        /// From what was saved; readings older than 48 hours before `now`, later than `now` (the clock was set back), or
        /// not in the saved shape are left out.
        public static func decoded(_ data: Data?, now: Date) -> History {
            guard let data, let rows = try? JSONDecoder().decode([[Double]].self, from: data) else { return History() }
            let points = rows.compactMap { r -> Point? in
                guard r.count == 3, r[0].isFinite, r[1] >= 0, r[1] < 1e15 else { return nil }
                let at = Date(timeIntervalSinceReferenceDate: r[0])
                guard at <= now, now.timeIntervalSince(at) <= keep else { return nil }
                return Point(at: at, free: UInt64(r[1]), important: r[2] >= 0 && r[2] < 1e15 ? UInt64(r[2]) : nil)
            }
            return History(points)
        }
    }

    /// One reading of a program of the person's own: what it has written since it started (`ri_diskio_byteswritten`).
    public struct ProcessWrites: Equatable {
        public var pid: Int32
        public var start: Date
        public var name: String
        public var path: String
        public var app: String?
        public var written: UInt64
        public init(pid: Int32, start: Date, name: String, path: String, app: String? = nil, written: UInt64) {
            self.pid = pid; self.start = start; self.name = name; self.path = path; self.app = app; self.written = written
        }
    }

    /// What each of the person's own programs has written, at each reading, for the programs that have written at least
    /// `tracked` since they started.
    ///
    /// Lifetime: a program is added at the first reading at which it has written `tracked`, and a sample is added at
    /// each reading after. Samples older than 48 hours are dropped, all but the newest of them, which stays as the
    /// starting point. A program missing from readings is kept for `missing` (one failed read loses nothing, and one
    /// that ended still counts for what it wrote, with no Quit option), then dropped; a process ID that comes back
    /// with another start time is another program. Kept in memory only: after Cool Head starts again, a program's
    /// writing is counted from Cool Head's first reading, unless it started during the fall. Only the storage card
    /// reads it.
    public struct WriteLog {
        struct Key: Hashable { var pid: Int32; var start: Date }
        struct Entry {
            var about: ProcessWrites
            var samples: [(at: Date, written: UInt64)]
            var seen: Date
        }
        var entries: [Key: Entry] = [:]
        /// The latest reading, so a program not in it is known to have ended or been missed.
        var latest: Date?
        /// How long a program missing from readings is kept.
        public static let missing: TimeInterval = 30 * 60
        /// A program that wrote less than this is not kept. A program first kept part-way through a fall is counted from
        /// its first sample, so what it wrote before then (under this, plus one reading's writing) is left out.
        public static let tracked: UInt64 = 100_000_000

        public init() {}

        public var count: Int { entries.count }

        public mutating func note(_ readings: [ProcessWrites], at: Date) {
            var next: [Key: Entry] = [:]
            // missing from this reading: kept for a while, as it was
            for (k, e) in entries where e.seen <= at && at.timeIntervalSince(e.seen) <= Self.missing { next[k] = e }
            latest = at
            for r in readings {
                let k = Key(pid: r.pid, start: r.start)
                if var e = entries[k] {
                    e.about = r; e.seen = at
                    // a sample later than this one is from a clock set back: dropped, so samples stay in order
                    e.samples.removeAll { $0.at >= at }
                    e.samples.append((at, r.written))
                    if let i = e.samples.lastIndex(where: { at.timeIntervalSince($0.at) > History.keep }), i > 0 { e.samples.removeFirst(i) }
                    next[k] = e
                } else if r.written >= Self.tracked {
                    next[k] = Entry(about: r, samples: [(at, r.written)], seen: at)
                }
            }
            entries = next
        }

        /// What each program wrote from `since` to its latest sample: from its newest sample at or before `since`; from
        /// nothing, when it started at or after `since`; otherwise from its first sample. A program not in the latest
        /// reading carries no app, so its card offers no Quit.
        public func writers(since: Date) -> [Writer] {
            entries.values.compactMap { e in
                guard let last = e.samples.last else { return nil }
                let from: UInt64
                if let b = e.samples.last(where: { $0.at <= since }) { from = b.written }
                else if e.about.start >= since { from = 0 }
                else { from = e.samples.first?.written ?? last.written }
                guard last.written > from else { return nil }
                return Writer(name: e.about.name, pid: e.about.pid, path: e.about.path, app: e.seen == latest ? e.about.app : nil, bytes: last.written - from)
            }
            .sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.pid < $1.pid }
        }
    }

    /// A folder Cool Head measures while storage falls, and what to call it.
    public struct Folder: Equatable {
        public var path: String
        public var owner: String
        public var app: String?
        public var holds: String
        public init(path: String, owner: String, app: String? = nil, holds: String) {
            self.path = path; self.owner = owner; self.app = app; self.holds = holds
        }
    }

    /// The folders' sizes at each scan during one fall.
    ///
    /// Lifetime: the first scan is taken once a fall has run 1 hour, then one every 30 minutes while it lasts. Scans from
    /// before the fall began are dropped, and all of them go when storage stops falling. Kept in memory only. Only the
    /// storage card reads it.
    public struct FolderLog: Equatable {
        public struct Scan: Equatable {
            public var at: Date
            public var sizes: [String: UInt64]
            public var folders: [String: Folder]
            public init(at: Date, folders: [(Folder, UInt64)]) {
                self.at = at
                sizes = Dictionary(folders.map { ($0.0.path, $0.1) }, uniquingKeysWith: max)
                self.folders = Dictionary(folders.map { ($0.0.path, $0.0) }, uniquingKeysWith: { a, _ in a })
            }
        }
        public private(set) var scans: [Scan] = []
        /// A fall must have run this long before the first scan, and scans are this far apart.
        public static let firstAfter: TimeInterval = 3600
        public static let every: TimeInterval = 30 * 60

        public init() {}

        /// Whether a scan is due now, for the run of falling hours that ends now: once it has run an hour, fallen 1 GB,
        /// and either free storage is under the line or the rate reaches it within 3 days, so a slow decline that can
        /// never make a card never walks the folders. Never when storage is not falling.
        public func due(_ run: Fall?, free: UInt64, now: Date) -> Bool {
            guard let run, now.timeIntervalSince(run.since) >= Self.firstAfter, run.fallen >= namedAtLeast else { return false }
            if free >= almostFull {
                guard let at = almostFullAt(free: free, fall: run, now: now), at.timeIntervalSince(now) <= horizon else { return false }
            }
            guard let last = scans.last, last.at >= run.since, last.at <= now else { return true }
            return now.timeIntervalSince(last.at) >= Self.every
        }

        /// Keeps only the scans of the run that is going on; all of them go when storage stops falling.
        public mutating func keepScansOfRun(_ run: Fall?) {
            guard let run else { scans = []; return }
            scans.removeAll { $0.at < run.since }
        }

        public mutating func note(_ s: Scan) {
            scans.removeAll { $0.at >= s.at }
            scans.append(s)
        }

        /// Each folder's growth from its first measurement in this fall to its last, in the time between.
        public func growth() -> [Growth] {
            guard let last = scans.last else { return [] }
            return last.sizes.compactMap { path, size -> Growth? in
                guard let first = scans.first(where: { $0.sizes[path] != nil }), first.at < last.at,
                      let was = first.sizes[path], size > was, let f = last.folders[path] else { return nil }
                return Growth(owner: f.owner, app: f.app, holds: f.holds, path: path, grew: size - was, during: last.at.timeIntervalSince(first.at))
            }
            .sorted { $0.grew != $1.grew ? $0.grew > $1.grew : $0.path < $1.path }
        }
    }

    // MARK: Which folders

    /// A folder whose children are measured one by one, and what they hold.
    public struct Root: Equatable {
        public var path: String
        public var holds: String
        public init(path: String, holds: String) { self.path = path; self.holds = holds }
    }

    /// The folders Cool Head measures, all readable without a privacy prompt: the person's caches, logs, and developer
    /// files, and their own cache and temporary folders under /private/var/folders. Other apps' Containers, Mail,
    /// Messages, Photos, Safari, the Trash, and iPhone backups are never walked.
    public static func roots(home: String = NSHomeDirectory(), userCache: String? = darwinFolder(_CS_DARWIN_USER_CACHE_DIR),
                             userTemp: String? = darwinFolder(_CS_DARWIN_USER_TEMP_DIR)) -> [Root] {
        [Root(path: home + "/Library/Caches", holds: "cache files"),
         userCache.map { Root(path: $0, holds: "cache files") },
         userTemp.map { Root(path: $0, holds: "temporary files") },
         Root(path: home + "/Library/Logs", holds: "logs"),
         Root(path: home + "/Library/Developer", holds: "developer files")].compactMap { $0 }
    }

    /// Google Chrome's own folder, measured whole, since its parts (profiles) are not apps.
    public static func chromeFolder(home: String = NSHomeDirectory()) -> String { home + "/Library/Application Support/Google/Chrome" }

    /// The person's own cache or temporary folder under /private/var/folders, without its last slash.
    public static func darwinFolder(_ name: Int32) -> String? {
        let n = confstr(name, nil, 0)
        guard n > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: n)
        guard confstr(name, &buf, n) > 0 else { return nil }
        let s = String(cString: buf)
        return s.hasSuffix("/") ? String(s.dropLast()) : s
    }

    /// A folder's owner from its own name: a name shaped like a bundle ID (com.microsoft.VSCode) is looked up with
    /// `app`, which gives the installed app's name, and its bundle path when it is an app the person can quit; any other
    /// name is the owner itself.
    public static func owner(_ name: String, app: (String) -> (name: String, bundle: String?)?) -> (String, String?) {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }), let a = app(name) { return (a.name, a.bundle) }
        return (name, nil)
    }

    /// Whether an app at this path is one the person can quit from a card: an app in Applications (or a folder in it),
    /// and not an app inside another app's bundle, such as Chrome's helper apps, which quit with their app.
    public static func quittable(_ path: String, home: String = NSHomeDirectory()) -> Bool {
        guard path.hasSuffix(".app"), path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/") else { return false }
        return !(path as NSString).deletingLastPathComponent.split(separator: "/").contains { $0.hasSuffix(".app") }
    }

    /// Every child of each root, and Chrome's folder whole, with its size (`totalFileAllocatedSize`; a file by its own
    /// size). Sizes only: no file is opened. Takes a while for big folders, so it runs off the main thread. A child that
    /// cannot be read, or is a link, is left out.
    public static func scan(_ roots: [Root], chrome: (path: String, bundle: String?)?,
                            app: (String) -> (name: String, bundle: String?)?) -> [(Folder, UInt64)] {
        var out: [(Folder, UInt64)] = []
        for r in roots {
            guard let children = try? FileManager.default.contentsOfDirectory(atPath: r.path) else { continue }
            for c in children.sorted() {
                let path = r.path + "/" + c
                guard let size = size(path) else { continue }
                let (owner, bundle) = Self.owner(c, app: app)
                out.append((Folder(path: path, owner: owner, app: bundle, holds: r.holds), size))
            }
        }
        if let chrome, let size = size(chrome.path) {
            out.append((Folder(path: chrome.path, owner: "Google Chrome", app: chrome.bundle, holds: "data"), size))
        }
        return out
    }

    /// Space a file or folder takes on disk; nil when it is not there or is a link (a link's own values say it is neither
    /// a folder nor a file, so it is never followed).
    public static func size(_ path: String) -> UInt64? {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey, .isDirectoryKey]
        guard let v = try? URL(fileURLWithPath: path).resourceValues(forKeys: keys) else { return nil }
        if v.isDirectory == true { return Leftovers.size(of: path) }
        return v.isRegularFile == true ? UInt64(v.totalFileAllocatedSize ?? 0) : nil
    }

    // MARK: The update

    /// The macOS update installed in the last day, whose files macOS usually clears within about a day; nil otherwise.
    public static func recentUpdate(_ u: BackgroundWork.Update?, now: Date) -> (name: String, at: Date)? {
        guard let u, u.date <= now, now.timeIntervalSince(u.date) <= 86400 else { return nil }
        return ("macOS " + u.version, u.date)
    }
}
