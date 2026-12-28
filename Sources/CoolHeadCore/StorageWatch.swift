import Foundation

/// Storage that fills by itself (notes/storage-research.md and notes/storage-watch-design.md, kept on the owner's Mac):
/// a runaway cache, a looping log, or a sync that keeps writing fills the startup disk in hours or days, and once it is
/// full apps cannot save and macOS cannot add swap. Cool Head watches free space, works out how fast it falls and when
/// it reaches the line where it is low, and names the cause only from facts it carries: a folder it can read
/// that grew, or a program of the person's own that wrote, in the same hours. Where neither accounts for it, the card
/// says so.
///
/// This file holds the rules and the cards, from readings it is given; StorageReadings.swift keeps the readings, and
/// the app's StorageCards.swift takes them.
public enum StorageWatch {
    /// One reading of the startup disk: free space without what macOS may clear (`volumeAvailableCapacity`), and with
    /// it (`volumeAvailableCapacityForImportantUsage`), whose gap is about what macOS can clear by itself.
    public struct Point: Equatable, Codable {
        public var at: Date
        public var free: UInt64
        public var important: UInt64?
        public init(at: Date, free: UInt64, important: UInt64? = nil) { self.at = at; self.free = free; self.important = important }
    }

    /// A steady fall: how long it ran while the Mac was awake, how much fell in that time, the rate, and when it began
    /// (the reading its first falling change starts from), so writers and folders are measured over the same time.
    public struct Fall: Equatable {
        /// The awake time, to the nearest hour, for the card's words; the rules read `awake` itself.
        public var hours: Int
        public var fallen: UInt64
        /// Bytes an hour, counting only time with readings (a sleeping Mac writes nothing and counts no time).
        public var perHour: Double
        public var since: Date
        /// Seconds with readings from `since` to the latest reading, steps and gaps left out.
        public var awake: TimeInterval
        public init(hours: Int, fallen: UInt64, perHour: Double, since: Date, awake: TimeInterval? = nil) {
            self.hours = hours; self.fallen = fallen; self.perHour = perHour; self.since = since
            self.awake = awake ?? Double(hours) * 3600
        }
    }

    /// A program of the person's own that wrote while storage fell: its bytes written in the same hours
    /// (`proc_pid_rusage`, `ri_diskio_byteswritten`). Bytes written are not growth (a program can write the same file
    /// many times), so a writer is the probable cause, never the cause.
    public struct Writer: Equatable {
        public var name: String
        public var pid: Int32
        public var path: String
        /// The app it belongs to (its bundle path), when it is an app the person can quit.
        public var app: String?
        public var bytes: UInt64
        public init(name: String, pid: Int32, path: String, app: String? = nil, bytes: UInt64) {
            self.name = name; self.pid = pid; self.path = path; self.app = app; self.bytes = bytes
        }
    }

    /// A folder Cool Head can read that grew while storage fell, measured twice (`totalFileAllocatedSize`): growth is a
    /// measurement, so a folder is named as the cause without "probably".
    public struct Growth: Equatable {
        /// Who the folder belongs to, by its own name: a folder named for a bundle ID belongs to that app.
        public var owner: String
        /// The owner's app (bundle path), when it is an app the person can quit.
        public var app: String?
        /// What the folder holds, in plain words: "cache files", "temporary files", "logs".
        public var holds: String
        public var path: String
        public var grew: UInt64
        /// The time between the two measurements.
        public var during: TimeInterval
        public init(owner: String, app: String?, holds: String, path: String, grew: UInt64, during: TimeInterval) {
            self.owner = owner; self.app = app; self.holds = holds; self.path = path; self.grew = grew; self.during = during
        }
    }

    public enum Cause: Equatable {
        case folder(Growth)
        case writer(Writer)
        case unknown
    }

    // MARK: The rules (Cool Head's own lines, each with its reason in the design note)

    /// Almost full: the memory card's line, so the two cards never disagree (MemoryAdvice.lowDiskBytes, 30 GB).
    public static let almostFull: UInt64 = MemoryAdvice.lowDiskBytes
    /// A fall counts once it has run at least 3 hours, every hour falling, and fallen at least 2 GB.
    public static let minimumHours = 3
    public static let minimumFall: UInt64 = 2_000_000_000
    /// It shows while the rate reaches the line within 3 days.
    public static let horizon: TimeInterval = 3 * 86400
    /// A fall this fast shows sooner: 1 hour and 20 GB, since a runaway can fill a disk in less than 3 hours (one case
    /// on macOS 26.0 fell from 270 GB to 1.2 GB in about 2 hours; research N-025 F4).
    public static let fastHours = 1
    public static let fastFall: UInt64 = 20_000_000_000
    /// A change this large between two readings is a step, not a fall: macOS clearing space, a snapshot, an update, or
    /// a large copy. Steps are left out of the rate, so one never makes or breaks a fall. A run of large falls is not a
    /// step but a runaway (more than 36 GB an hour at a reading every 5 minutes), so a large fall counts when the change
    /// before or after it is also a large fall.
    public static let step: UInt64 = 3_000_000_000
    /// Readings further apart than this (the Mac slept, or Cool Head was not running) add no time and no change; but a
    /// rise of a step or more across them (a restart that freed space) ends a fall.
    public static let gap: TimeInterval = 15 * 60
    /// A fall is still going on only while the last 30 minutes awake fell; it ends 30 minutes after storage stops
    /// falling (or after the person quits what filled it), not an hour after.
    public static let stillFalling: TimeInterval = 30 * 60
    /// A folder or a writer is named when it accounts for at least half of the fall in the same time, and 1 GB.
    public static let share = 0.5
    public static let namedAtLeast: UInt64 = 1_000_000_000

    /// The steady fall that ends at the latest reading, or nil: a run (below) long and large enough to count.
    public static func fall(_ points: [Point]) -> Fall? {
        guard let r = run(points) else { return nil }
        let steady = r.awake >= Double(minimumHours) * 3600 && r.fallen >= minimumFall
        let fast = r.awake >= Double(fastHours) * 3600 && r.fallen >= fastFall
        return steady || fast ? r : nil
    }

    /// The run of falling hours that ends at the latest reading, however short or small, or nil when storage is not
    /// falling now. Time is the Mac's awake time, counted back from the latest reading in hours: readings further apart
    /// than `gap` are passed over (but a rise of a step or more across them ends the run), the last 30 minutes must fall,
    /// and the first hour that does not fall ends the run.
    public static func run(_ points: [Point]) -> Fall? {
        let p = points.sorted { $0.at < $1.at }
        // each pair's change and time
        let pairs = zip(p, p.dropFirst()).map { a, b in (at: b.at, dt: b.at.timeIntervalSince(a.at), d: Double(b.free) - Double(a.free)) }
        func largeFall(_ i: Int) -> Bool {
            pairs.indices.contains(i) && pairs[i].dt > 0 && pairs[i].dt <= gap && pairs[i].d <= -Double(step)
        }
        // walking back from the latest reading: `back` is the awake time after the pair's end
        var counted: [(back: TimeInterval, start: Date, dt: TimeInterval, d: Double)] = []
        var back: TimeInterval = 0
        for i in pairs.indices.reversed() {
            let x = pairs[i]
            guard x.dt > 0 else { continue }
            if x.dt > gap {
                if x.d >= Double(step) { break }               // space freed while Cool Head was not reading
                continue                                       // asleep: passed over
            }
            // a step on its own is left out; a large fall next to another large fall is a runaway, and counts
            if abs(x.d) >= Double(step), !(largeFall(i) && (largeFall(i - 1) || largeFall(i + 1))) { continue }
            counted.append((back, x.at.addingTimeInterval(-x.dt), x.dt, x.d))
            back += x.dt
        }
        // still falling: the last 30 minutes awake fell
        guard counted.filter({ $0.back < stillFalling }).reduce(0, { $0 + $1.d }) < 0 else { return nil }
        // hours of awake time, counted back; an hour whose whole change is not a fall ends the run
        var change: [Int: Double] = [:]
        for x in counted { change[Int(x.back / 3600), default: 0] += x.d }
        var hours: Set<Int> = []
        for h in 0...(change.keys.max() ?? 0) {
            guard let c = change[h], c < 0 else { break }
            hours.insert(h)
        }
        // the run begins at its first falling change, so steady readings before it, in the same hour, add no time
        guard let since = counted.filter({ hours.contains(Int($0.back / 3600)) && $0.d < 0 }).map(\.start).min() else { return nil }
        let run = counted.filter { hours.contains(Int($0.back / 3600)) && $0.start >= since }
        let fallen = -run.reduce(0) { $0 + $1.d }, awake = run.reduce(0) { $0 + $1.dt }
        guard fallen > 0, awake > 0 else { return nil }
        return Fall(hours: max(1, Int((awake / 3600).rounded())), fallen: UInt64(fallen), perHour: fallen / awake * 3600, since: since, awake: awake)
    }

    /// When free space reaches the line at this rate (now, at the line itself); nil when it is already under it.
    public static func almostFullAt(free: UInt64, fall: Fall, now: Date) -> Date? {
        guard free >= almostFull, fall.perHour > 0 else { return nil }
        return now.addingTimeInterval(Double(free - almostFull) / fall.perHour * 3600)
    }

    /// The cause, from facts only: a folder that grew by at least half the fall in the same time, then a writer that
    /// wrote at least half the fall in the same hours, each at least 1 GB; otherwise unknown.
    public static func cause(_ f: Fall, folders: [Growth], writers: [Writer]) -> Cause {
        if let g = folders.filter({ $0.grew >= max(namedAtLeast, UInt64(f.perHour * $0.during / 3600 * share)) }).max(by: { $0.grew < $1.grew }) {
            return .folder(g)
        }
        if let w = writers.filter({ $0.bytes >= max(namedAtLeast, UInt64(Double(f.fallen) * share)) }).max(by: { $0.bytes < $1.bytes }) {
            return .writer(w)
        }
        return .unknown
    }

    // MARK: Words

    /// Parts of macOS that the research found filling storage, in plain words, with what Cool Head knows of each.
    /// Only these are described; any other program is named by its own name.
    static let parts: [String: (plain: String, note: String?)] = [
        "iconservicesagent": ("The part of macOS that stores app icons", "Clearing its store needs an administrator's password, which Cool Head does not ask for."),
        "mediaanalysisd": ("The part of macOS that analyzes photos and videos", nil),
        "bird": ("iCloud Drive", nil),
        "cloudd": ("iCloud", nil),
        "fileproviderd": ("The part of macOS that syncs cloud drives", nil),
    ]

    /// Storage as Finder counts it, without a ".0": "14 GB", "1.9 GB", "6 GB".
    static func gigabytesText(_ b: UInt64) -> String { MemoryAdvice.diskGB(b).replacingOccurrences(of: ".0 GB", with: " GB") }
    static func rate(_ f: Fall) -> String { gigabytesText(UInt64(f.perHour)) }
    /// Free storage on an almost-full card, rounded down in whole GB from 10 GB, so a figure under the line never
    /// reads as the line itself ("29 GB", never "30 GB", at 29.6 GB).
    static func freeText(_ b: UInt64) -> String { Double(b) >= 10_000_000_000 ? "\(b / 1_000_000_000) GB" : gigabytesText(b) }
    /// "Visual Studio Code's", "Photos'".
    static func possessive(_ name: String) -> String { name.hasSuffix("s") ? name + "'" : name + "'s" }

    /// The effect every storage card ends with (research section 3: writes fail, screenshots vanish unsaved, and
    /// macOS cannot add swap).
    /// Low storage first, since it affects more people day to day: with little free space macOS cannot add the swap
    /// files memory needs, so the Mac slows (research rows 1 and 4), and below about 30 GB a macOS update may not
    /// install (Oakley); then full, where saves fail.
    static let full = "When storage is low, the Mac may slow and macOS may not install updates; when it is full, apps cannot save your work."

    /// The icon store's options (research: Howard Oakley's two commands, then a restart; the store comes back in 2 days
    /// to 2 weeks; no report shows a restart alone shrinking it, and none shows it failing). The person types the
    /// commands and their own password: Cool Head runs nothing as an administrator.
    static let clearIcons = Fix.guide("icons", "Clear the icon store yourself",
        "This shows the steps. You type your administrator's password in Terminal, and macOS builds the store again. It can grow again within two weeks.",
        steps: ["Save your work, and back up your Mac.",
                "Open Terminal, in Applications, then Utilities.",
                "These two commands delete the icon store and the Dock's icon caches, and nothing else. macOS builds them again, so none of your files are lost.",
                "The risk is a typing mistake: sudo lets a command change any file, and a wrong path can delete other files. Copy each command; do not type it.",
                "Click Copy beside the first command, paste it in Terminal, and press Return. Type your password when asked; Terminal does not show it.",
                "Do the same with the second command.",
                "Restart your Mac. App icons may look blank for a moment while macOS builds the store again."],
        commands: [4: iconCommands[0], 5: iconCommands[1]],
        recommended: true)
    /// Howard Oakley's two commands, exactly as he gives them (Eclectic Light, 2019; the same paths reported on macOS 26).
    static let iconCommands = ["sudo rm -rfv /Library/Caches/com.apple.iconservices.store",
                               "sudo find /private/var/folders/ \\( -name com.apple.dock.iconcache -or -name com.apple.iconservices \\) -exec rm -rfv {} \\;"]
    static let restartForIcons = Fix.guide("restart", "Restart your Mac",
        "This shows how. A restart alone is not known to shrink this store, so it may not free the space.",
        steps: ["Save your work.", "Choose \(Fmt.path("Apple menu", "Restart"))."])

    static let diskUtility = "/System/Applications/Utilities/Disk Utility.app"
    static let snapshots = Fix.openApp("snapshots", "See Time Machine's snapshots", bundle: diskUtility,
                                       steps: "Choose View, then Show APFS Snapshots, then the Data volume. Delete the oldest first, and keep the newest.")

    // MARK: The card

    /// This Mac's storage card, or none: a fall that reaches the line within 3 days, or storage already low.
    /// One card at most, since it is about one disk.
    public static func cards(_ points: [Point], folders: [Growth] = [], writers: [Writer] = [],
                             buildData: UInt64? = nil, update: (name: String, at: Date)? = nil, now: Date) -> [LiveCard] {
        guard let last = points.max(by: { $0.at < $1.at }) else { return [] }
        let f = fall(points)
        let cause: Cause = f.map { StorageWatch.cause($0, folders: folders, writers: writers) } ?? .unknown
        let clearable = last.important.map { $0 > last.free ? $0 - last.free : 0 } ?? 0
        let clearSentence = clearable >= namedAtLeast ? "macOS can clear about \(gigabytesText(clearable)) more by itself when it needs the room." : nil
        let updateSentence = update.map { "\($0.name) installed \(Fmt.at($0.at)), and macOS usually clears its update files in about a day." }

        var card: Card
        let falling: Bool
        if last.free >= almostFull {
            guard let f, let at = almostFullAt(free: last.free, fall: f, now: now), at.timeIntervalSince(now) <= horizon else { return [] }
            let (evidence, effect, fixes) = words(cause, f)
            card = Card(state: .unknown,
                        CardTemplate("Your Mac's storage", .words("is still filling, by about \(rate(f)) an hour"),
                                     .almostFullAt(at), evidence: evidence, effect: effect),
                        fixes: fixes)
            falling = true
        } else {
            // already low: the fall, where there is one, is evidence, and its cause follows it
            var evidence = [updateSentence, clearSentence].compactMap { $0 }
            var fixes: [Fix] = []
            if let f {
                evidence.append("It fell by about \(rate(f)) an hour in the last \(Fmt.duration(Double(f.hours) * 3600)).")
                if cause != .unknown {
                    let (e, _, causeFixes) = words(cause, f, timeSaid: true)
                    evidence += e
                    fixes += causeFixes.filter { $0.id != "disk" }
                }
            }
            if let b = Leftovers.buildDataFix(bytes: buildData) { fixes.append(b) }
            fixes.append(MemoryAdvice.freeDisk)
            // one recommendation: the cause's own, else Xcode's build data (one click), else making room
            let first = fixes.firstIndex { $0.id == "quit" } ?? fixes.firstIndex { $0.id == "icons" } ?? fixes.firstIndex { $0.id == "builddata" }
                ?? fixes.firstIndex { $0.id == "disk" }
            fixes = fixes.enumerated().map { i, x in var y = x; y.recommended = i == first; return y }
            card = Card(state: .unknown,
                        CardTemplate("Your Mac's storage", .words("has \(freeText(last.free)) free"), .almostFull, evidence: evidence, effect: [full]),
                        fixes: fixes)
            falling = false
        }
        card.names = names(cause)
        var c = LiveCard(id: "storage", pid: nil, card: card, details: [])
        c.nerdy = nerdyStuff(c.card, last: last, fall: f, cause: cause, update: update, now: now)
        c.causeKey = "storage"
        c.displaySubject = "Your Mac's storage"
        c.reportSubject = falling ? "storage that keeps filling" : "storage that is low"
        return [c]
    }

    static func isIconCause(_ cause: Cause) -> Bool { if case .writer(let w) = cause { return w.name == "iconservicesagent" }; return false }

    /// The names a card shows, so the word checks leave them out.
    /// An app's name from its bundle path: "/Applications/Docker.app" is "Docker".
    static func appName(_ bundle: String) -> String { ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension }

    static func names(_ cause: Cause) -> [String] {
        switch cause {
        case .folder(let g): return [g.owner]
        case .writer(let w):
            var n = parts[w.name] == nil ? [w.name] : []
            if let a = w.app.map(appName), !n.contains(a) { n.append(a) }
            return n
        case .unknown: return []
        }
    }

    /// The evidence, effect, and options for a cause, on a falling card.
    /// `timeSaid`: the card has already said how long storage fell, so a writer's time is "that time", not the figure again.
    static func words(_ cause: Cause, _ f: Fall, timeSaid: Bool = false) -> (evidence: [String], effect: [String], fixes: [Fix]) {
        let hours = Fmt.duration(Double(f.hours) * 3600)
        var disk = MemoryAdvice.freeDisk; disk.recommended = false
        switch cause {
        case .folder(let g):
            var fixes: [Fix] = []
            let steps = (g.app != nil ? "Quit \(g.owner) first. Then move" : "Move") + " the folder to the Trash, and empty the Trash to free the space."
            if let app = g.app {
                fixes.append(Fix(id: "quit", title: "Quit \(g.owner) to stop it", consequence: "This stops its \(g.holds) from growing. " + CardTemplate.Loss.asksToSave.sentence,
                                 kind: .quitApp(app), recommended: true))
            }
            fixes.append(Fix(id: "folder", title: "Show its \(g.holds) in Finder", consequence: "This shows the folder in Finder, so you can move it to the Trash.",
                             kind: .reveal(g.path, steps), recommended: g.app == nil))
            return (["\(possessive(g.owner)) \(g.holds) grew \(gigabytesText(g.grew)) in the last \(Fmt.duration(g.during))."], [full], fixes)
        case .writer(let w):
            let part = parts[w.name]
            let who = part?.plain ?? w.name
            if w.name == "iconservicesagent" {
                return (["\(who) is probably causing it: it wrote \(gigabytesText(w.bytes)) \(timeSaid ? "in that time" : "in the same \(hours)")."], [full] + [part?.note].compactMap { $0 },
                        [clearIcons, restartForIcons, disk])
            }
            var fixes: [Fix] = []
            if let app = w.app, part == nil {
                fixes.append(Fix(id: "quit", title: "Quit \(appName(app)) to stop it", consequence: "This stops what it writes. " + CardTemplate.Loss.asksToSave.sentence,
                                 kind: .quitApp(app), recommended: true))
            }
            fixes.append(Card.lookUp("\(w.name) fills storage on Mac", recommended: fixes.isEmpty))
            fixes.append(disk)
            return (["\(who) is probably causing it: it wrote \(gigabytesText(w.bytes)) \(timeSaid ? "in that time" : "in the same \(hours)")."], [full] + [part?.note].compactMap { $0 }, fixes)
        case .unknown:
            disk.recommended = true
            return (["Cool Head cannot see what fills it: no folder it can read grew this much, and no app or program wrote this much.",
                     "Parts of macOS that Cool Head cannot read, such as Time Machine's snapshots and Spotlight, may fill storage like this."],
                    [full], [disk, snapshots, Card.share])
        }
    }

    static func nerdyStuff(_ card: Card, last: Point, fall f: Fall?, cause: Cause, update: (name: String, at: Date)?, now: Date) -> NerdyStuff {
        var saw: [NerdyStuff.Reading] = [.init("Free storage", freeText(last.free), .diskSpace, at: last.at, check: "df -H /")]
        if let i = last.important { saw.append(.init("Free for important use, with what macOS can clear", gigabytesText(i), .importantSpace, at: last.at)) }
        if let f {
            saw.append(.init("Fall", "\(gigabytesText(f.fallen)) in \(Fmt.duration(f.awake)) awake, about \(rate(f)) an hour", .storageReadings))
            if let at = almostFullAt(free: last.free, fall: f, now: now) {
                saw.append(.init("Reaches \(gigabytesText(almostFull)) free", (Fmt.dayFirst(at).isEmpty ? "" : Fmt.dayFirst(at) + " ") + "at about \(Fmt.clock(at)), at this rate", .storageReadings))
            }
        }
        var identity: [String] = []
        switch cause {
        case .folder(let g):
            saw.append(.init("Folder growth", "\(g.path), \(gigabytesText(g.grew)) in \(Fmt.duration(g.during))", .folderSize, check: "du -sh \"\(g.path)\""))
            identity = ["Folder: \(g.path)", "Owner: \(g.owner)" + (g.app.map { ", \($0)" } ?? "")]
        case .writer(let w):
            saw.append(.init("Bytes written by \(w.name)", "\(gigabytesText(w.bytes)) in the same \(Fmt.duration(Double(f?.hours ?? 0) * 3600))", .rusage))
            identity = ["Program: \(w.name), PID \(w.pid)", "Path: \(w.path)"]
        case .unknown:
            break
        }
        if let u = update { saw.append(.init("Installed", "\(u.name), \(Fmt.at(u.at))", .installHistory)) }
        return NerdyStuff.facts([], source: .storageReadings, verdict: [
            "Shown when free storage falls by \(gigabytesText(minimumFall)) or more in at least \(minimumHours) hours awake, or by \(gigabytesText(fastFall)) or more in \(fastHours) hour awake, falling in every hour and in the last \(Int(stillFalling / 60)) minutes, and the rate reaches \(gigabytesText(almostFull)) free within \(Int(horizon / 86400)) days; or when less than \(gigabytesText(almostFull)) is free.",
            "Time asleep, or with Cool Head not running, is left out; a rise of \(gigabytesText(step)) or more across it ends the fall.",
            "A change of \(gigabytesText(step)) or more between two readings is left out of the rate, as macOS clearing space, a snapshot, an update, or a large copy, unless the change before or after it is also a fall that large.",
            "A folder is named when it grew by at least half the fall in the same time and \(gigabytesText(namedAtLeast)); a program, when it wrote that much in the same hours. Writing is not growth, so a program is the probable cause.",
        ] + (isIconCause(cause) ? ["The steps to clear the icon store are Howard Oakley's (Eclectic Light, 2019); the same paths are reported on macOS 26."] : []),
        card: card, now: now, before: saw, identity: identity)
    }
}
