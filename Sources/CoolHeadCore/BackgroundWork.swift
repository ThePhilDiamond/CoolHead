import Darwin
import Foundation

/// How to read macOS's own background work (research rules 13, 16 and 17): by the priority its threads run at and how
/// long it has gone on, not by % CPU.
///
/// - **Priority (rule 13).** Threads at priority 4 or lower are macOS's background band (background and maintenance
///   quality of service, which XNU's `thread_policy.c` maps to MAXPRI_THROTTLE): they run on the efficiency cores near
///   their lowest speed and make little heat however busy they look (Howard Oakley, Eclectic Light, 9 May 2025 and
///   17 February 2026, measured). Heat comes from work at 31 and above. Exception: chips with only two efficiency cores
///   (M1 Pro, M1 Max) speed them up once two or more background threads are busy, so nothing is said there.
///   Other users' threads can't be read with `proc_pidinfo` (denied without root); /bin/ps, which runs as root, shows
///   them (`ps -M`), so that is what is read.
/// - **After an update (rule 17).** Spotlight re-indexes and Photos re-analyses for hours or days after a macOS update
///   (Apple 102321; Howard Oakley). The last update is read from /Library/Receipts/InstallHistory.plist.
/// - **Stuck (rule 16).** macOS's background work busy for more than a day is a fault, not work; still busy after a restart
///   is a fault only Apple can fix (dasd on macOS 27 for days; spotlightknowledged on 26.1; OS X Daily, 26 October
///   2026; MacRumors). To know it survived a restart, Cool Head keeps the names of macOS's own services that are busy,
///   with when they started and when they were last busy, and nothing else.
public enum BackgroundWork {
    /// What is known about one of macOS's own processes, for its card.
    public struct Reading: Equatable {
        /// True when its busy threads are in macOS's background band (and the chip keeps that cool); nil when unknown.
        public var cool: Bool?
        /// The last macOS update, when it was recent enough to explain indexing and analysis.
        public var update: Update?
        /// When it is stuck: busy since then, and whether a restart came in between.
        public var stuck: Stuck?
        /// For macOS's helper for network extensions (`nehelper`) only: which extensions are turned on and which VPNs are connected (NetworkExtensions).
        public var network: NetworkExtensions.Facts?
        public init(cool: Bool? = nil, update: Update? = nil, stuck: Stuck? = nil, network: NetworkExtensions.Facts? = nil) {
            self.cool = cool; self.update = update; self.stuck = stuck; self.network = network
        }
    }

    public struct Update: Equatable {
        public let version: String
        public let date: Date
        public init(version: String, date: Date) { self.version = version; self.date = date }
    }

    public struct Stuck: Equatable {
        public let since: Date
        public let afterRestart: Bool
        public init(since: Date, afterRestart: Bool) { self.since = since; self.afterRestart = afterRestart }
    }

    /// Busy this long, macOS's own work is stuck.
    public static let stuckAfter: TimeInterval = 24 * 3600
    /// Indexing and analysis are expected for this long after an update ("hours or days"; about a week is the limit).
    public static let afterUpdate: TimeInterval = 7 * 24 * 3600

    // MARK: priority

    /// One thread: its recent CPU (percent of one core) and scheduling priority.
    public struct Thread: Equatable {
        public let cpu: Double
        public let priority: Int
        public init(cpu: Double, priority: Int) { self.cpu = cpu; self.priority = priority }
    }

    /// Whether busy threads like these run cool: at least 90% of their CPU in the background band (priority 4 or lower),
    /// and not two or more of them on a chip with only two efficiency cores. Nil when too little is busy to tell.
    public static func cool(_ threads: [Thread], efficiencyCores: Int) -> Bool? {
        let total = threads.reduce(0) { $0 + $1.cpu }
        guard total >= 5 else { return nil }
        let low = threads.filter { $0.priority <= 4 }
        if efficiencyCores == 2 && low.filter({ $0.cpu >= 5 }).count >= 2 { return false }
        return low.reduce(0) { $0 + $1.cpu } / total >= 0.9
    }

    /// The threads of a process, from `ps -M` (lines like "  560   0.0 S     4T   0:00.08   0:00.59": %CPU, state,
    /// priority with its policy letter).
    public static func parseThreads(_ text: String) -> [Thread] {
        text.split(separator: "\n").compactMap { line in
            guard let m = line.firstMatch(of: #/\s(\d+(?:\.\d+)?)\s+\S+\s+(\d+)[A-Z]\s/#),
                  let cpu = Double(m.1), let pri = Int(m.2) else { return nil }
            return Thread(cpu: cpu, priority: pri)
        }
    }

    public static func threads(_ pid: pid_t) -> [Thread] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-M", "-p", "\(pid)"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return parseThreads(String(decoding: data, as: UTF8.self))
    }

    // MARK: the last update

    /// The latest full macOS update in the install history (not Rapid Security Responses or background security fixes).
    public static func lastUpdate(history: [[String: Any]]) -> Update? {
        history.compactMap { e -> Update? in
            guard let name = e["displayName"] as? String, name.hasPrefix("macOS "), !name.contains("Security"),
                  let version = e["displayVersion"] as? String, version.first?.isNumber == true,
                  let date = e["date"] as? Date else { return nil }
            return Update(version: version, date: date)
        }.max { $0.date < $1.date }
    }

    /// Read again at most once an hour.
    public static func lastUpdate(now: Date = Date()) -> Update? {
        updateCache.with { c in
            if let read = c.read, now.timeIntervalSince(read) < 3600 { return c.value }
            let data = FileManager.default.contents(atPath: "/Library/Receipts/InstallHistory.plist")
            let list = data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [[String: Any]]
            c = (now, list.flatMap { lastUpdate(history: $0) })
            return c.value
        }
    }
    static let updateCache = Locked<(read: Date?, value: Update?)>((nil, nil))

    // MARK: stuck

    /// Only macOS's own programs are ever called stuck (a script macOS's interpreter runs is yours, not macOS's).
    public static func canBeStuck(_ e: Evidence) -> Bool { !e.runsCode && e.path.map(CaseReport.isMacOS) == true }

    /// What is kept per service: when it began, when it was last seen busy, and the boot it was seen in.
    public struct Record: Codable, Equatable {
        public var since: Date
        public var last: Date
        public var boot: Date
        public var restarted: Bool
        /// How long the Mac slept since `since`, which never counts as busy.
        public var asleep: TimeInterval = 0
    }

    /// A break longer than this ends a stretch of work: the service quiet or unseen, or the Mac asleep (see BusyBreak).
    public static let breakEnds: TimeInterval = 3600

    /// Notes that a macOS service is busy now, and says whether it is stuck. A record counts only if the service was seen
    /// busy within the last hour, or if its stretch (busySince) was already under way
    /// when it last was. One from an earlier boot counts only if it was busy within the hour before this boot and again
    /// within the hour after it: it carried on until the restart and started again after it.
    /// `asleep`: how long the Mac slept since busySince. A day means a day awake, and the Stuck given back says so.
    public static func note(_ name: String, busySince: Date, asleep: TimeInterval = 0, now: Date, boot: Date, records: inout [String: Record]) -> Stuck? {
        var since = busySince, slept = asleep, restarted = false
        // a record's start, when it is the earlier one, brings the sleep counted since it
        func carry(_ r: Record) {
            if r.since <= busySince { since = r.since; slept = max(r.asleep, asleep) }
        }
        if let r = records[name] {
            if r.boot < boot.addingTimeInterval(-60) {
                if r.last >= boot.addingTimeInterval(-breakEnds), busySince <= boot.addingTimeInterval(breakEnds) {
                    carry(r); restarted = true
                }
            } else if now.timeIntervalSince(r.last) <= breakEnds || busySince <= r.last {
                carry(r); restarted = r.restarted
            }
        }
        records[name] = Record(since: since, last: now, boot: boot, restarted: restarted, asleep: slept)
        // forget services not busy for two days
        records = records.filter { now.timeIntervalSince($0.value.last) < 2 * 24 * 3600 }
        let awakeSince = since.addingTimeInterval(slept)
        return now.timeIntervalSince(awakeSince) >= stuckAfter ? Stuck(since: awakeSince, afterRestart: restarted) : nil
    }

    public static let recordsKey = "macOSStretch"
    /// Where records were kept before a break ended a stretch: their starts reach back through quiet and sleep, so they
    /// are never read, and are removed.
    static let oldRecordsKey = "macOSBusy"

    /// The Mac slept: every record's stretch leaves that out. After a sleep long enough to end every stretch, the records
    /// are dropped instead: a look during one of its brief wakes would otherwise keep a start from before the sleep.
    static func slept(_ asleep: TimeInterval, ended: Bool, _ defaults: UserDefaults) {
        if ended { defaults.removeObject(forKey: recordsKey); return }
        guard var records = saved(defaults) else { return }
        records = records.mapValues { var r = $0; r.asleep += asleep; return r }
        defaults.set(try? JSONEncoder().encode(records), forKey: recordsKey)
    }

    static func saved(_ defaults: UserDefaults) -> [String: Record]? {
        if defaults.object(forKey: oldRecordsKey) != nil { defaults.removeObject(forKey: oldRecordsKey) }
        return defaults.data(forKey: recordsKey).flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) }
    }

    /// The same, with the records kept in Cool Head's preferences.
    public static func note(_ name: String, busySince: Date, asleep: TimeInterval = 0, now: Date = Date()) -> Stuck? {
        var records = saved(.standard) ?? [:]
        let stuck = note(name, busySince: busySince, asleep: asleep, now: now, boot: boot, records: &records)
        UserDefaults.standard.set(try? JSONEncoder().encode(records), forKey: recordsKey)
        return stuck
    }

    /// When this Mac last started (`kern.boottime`).
    public static let boot: Date = {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 else { return Date.distantPast }
        return Date(timeIntervalSince1970: Double(tv.tv_sec) + Double(tv.tv_usec) / 1e6)
    }()

    // MARK: the card

    /// "2 days ago", "yesterday", "5 hours ago", "under an hour ago".
    public static func ago(_ d: Date, now: Date) -> String {
        let s = now.timeIntervalSince(d)
        if s < 3600 { return "under an hour ago" }
        if s < 24 * 3600 { let h = Int(s / 3600); return h == 1 ? "an hour ago" : "\(h) hours ago" }
        if s < 48 * 3600 { return "yesterday" }
        return "\(Int(s / (24 * 3600))) days ago"
    }

    /// "over a day", "3 days".
    static func span(_ s: TimeInterval) -> String { s < 48 * 3600 ? "more than a day" : "\(Int(s / (24 * 3600))) days" }

    static let feedbackAssistant = "/System/Library/CoreServices/Applications/Feedback Assistant.app"
    static let systemSettings = "/System/Applications/System Settings.app"

    /// The card for macOS's own work that is stuck, in place of the usual one; nil when it isn't, or when it's work macOS
    /// expects after an update and the update was recent. What Cool Head thinks, a brief disclaimer, then its advice: a
    /// restart first; once a restart hasn't cleared it, a macOS update or telling Apple, since only Apple can fix it.
    /// One of macOS's own background services: a program in macOS's folders that launchd started (or whose parents
    /// can't be read, as for root's services), not a command someone ran from a shell (/usr/bin/zip from Terminal).
    public static func isService(_ e: Evidence) -> Bool {
        guard !e.runsCode, let p = e.path, CaseReport.isMacOS(p) else { return false }
        return e.ancestors.first.map { $0.pid == 1 } ?? true
    }

    /// A macOS service nobody catalogued (research rule 6): names change every release, so an unknown one is "part of
    /// macOS, working in the background", normal when it runs at background priority; never silence, never alarm.
    /// Nothing to press but Look it up (waiting is the card's clock); a day or more busy is the stuck card's (rule 16).
    static func unknownCard(_ e: Evidence, _ r: Reading?, busyFor: TimeInterval, active: Bool, reading: CardTemplate.Reading,
                            evidence: [String], effect: [String], now: Date) -> Card {
        let subject = e.name
        if !active { return Card(state: .quiet, CardTemplate(subject, .quiet, nil), fixes: []) }
        let low = r?.cool == true
        // an hour or more above background priority: it needs a look, and the stuck card takes over after a day
        let watch = !low && busyFor >= 3600
        // "This is normal" is said only where there is a source for it: work at background priority, which runs on the
        // efficiency cores and makes little heat (rule 13). Work above it, or whose priority could not be read (no reading is above it), is not
        // called normal: Cool Head cannot read why it is busy, and says that (10 December 2026: nehelper at 90% of a core,
        // threads at priority 31, was called normal)
        let how = low ? "It runs at low priority, so it makes little heat." : nil
        // no "if you stop it, macOS starts it again": this card offers no Stop, like the catalogue's
        let next = watch ? "If it runs for a day, Cool Head shows what to try." : nil
        // what it is: for the network extension helper, what is turned on (a fact Cool Head reads, never a cause)
        let installed = e.name == NetworkExtensions.helperName ? r?.network?.sentence : nil
        // an hour above background priority says what is read (the priority), not "more than usual": Cool Head has no
        // record of what is usual for a service it does not know (12 December 2026)
        let above = watch && r?.cool == false ? "It runs at a priority above background work." : nil
        let unread = !low && !watch
        let what: String
        if installed != nil {
            // nothing read says which one keeps it busy, so none is named; said in the same sentence, so the card's
            // three-sentence limit keeps it when the hour card adds its own lines
            what = "\(subject) is macOS's helper for network extensions, such as a VPN, a traffic filter, or a DNS proxy"
                + (low ? "." : ", and Cool Head cannot read which one keeps it busy.")
        } else {
            what = "It is a part of macOS that Cool Head does not know"
                + (watch ? ", so Cool Head has no record of how long it usually works." : unread ? ", so Cool Head cannot read why it is busy." : ".")
        }
        // the way to see what network software is installed, only when Cool Head read at least one extension turned on
        var fixes: [Fix] = []
        if installed != nil, !low, let list = r?.network?.extensionList {
            fixes.append(Fix.openApp("network-extensions", "See what network software is installed", bundle: systemSettings,
                                     steps: "Click General, then Login Items & Extensions. Scroll down to Extensions and click By Category. Find Network Extensions: it lists \(list.hasSuffix(".") ? String(list.dropLast()) : list). Cool Head does not turn anything off."))
        }
        return Card(state: watch ? .unknown : .working,
                    CardTemplate(subject, low ? .words("runs in the background") : reading, low ? .normal : nil,
                                 evidence: [what, installed, above, how].compactMap { $0 } + evidence,
                                 effect: effect + [next].compactMap { $0 }),
                    fixes: fixes + [Card.lookUp(e.name, recommended: false)])
    }

    public static func stuckCard(_ e: Evidence, _ r: Reading?, now: Date) -> Card? {
        guard let s = r?.stuck, canBeStuck(e) else { return nil }
        if r?.update != nil, Pattern.match(name: e.name, path: e.path, pid: e.pid)?.afterUpdate == true { return nil }
        let long = span(now.timeIntervalSince(s.since))
        if !s.afterRestart {
            return Card(state: .unknown, CardTemplate(e.name, .words("is still busy after \(long)"), .probablyStuck,
                                                      evidence: ["It is a part of macOS, and its background work does not usually run this long."]),
                        fixes: [Fix.guide("restart", "Restart your Mac", "This shows how. Save your work first.", steps: ["Save your work.", "Choose \(Fmt.path("Apple menu", "Restart"))."], recommended: true),
                                Card.share])
        }
        return Card(state: .unknown, CardTemplate(e.name, .words("is still busy after \(long) and a restart"), .stuck,
                                                  evidence: ["It is a part of macOS, so this is a fault in macOS that only Apple can fix."],
                                                  effect: ["Cool Head does not know the cause."]),
                    fixes: [Fix.openApp("update", "Check for a macOS update", bundle: systemSettings, steps: "Choose \(Fmt.path("General", "Software Update")).", recommended: true),
                            Fix.openApp("feedback", "Tell Apple", bundle: feedbackAssistant, steps: "Choose New Feedback, then macOS, and say how long \(e.name) was busy, and that a restart did not help."),
                            Card.share])
    }

    // MARK: reading one process

    /// Everything above, for one of macOS's own processes on this Mac. `track` keeps the record that tells a restart
    /// apart (the watcher); a one-off look (`coolhead why`) doesn't.
    public static func read(_ e: Evidence, busySince: Date?, asleep: TimeInterval = 0, efficiencyCores: Int, now: Date = Date(), track: Bool) -> Reading {
        var r = Reading()
        r.cool = cool(threads(e.pid), efficiencyCores: efficiencyCores)
        if e.name == NetworkExtensions.helperName, SlowdownSources.available(.networkExtensionFacts, pro: false) { r.network = NetworkExtensions.read(now: now) }
        if let u = lastUpdate(now: now), now.timeIntervalSince(u.date) < afterUpdate { r.update = u }
        if track, let s = busySince { r.stuck = note(e.name, busySince: s, asleep: asleep, now: now) }
        return r
    }
}
