import Foundation
import CoolHeadChromeLink

/// A card's Nerdy stuff, written from fixed slots, in this order, so every family says the same kinds of things in the
/// same places and a power user can check them (docs/CARD-TEMPLATE.md, Nerdy stuff):
///   What Cool Head saw: each reading the card is built on, with its exact figure, the macOS source it came from, when
///     it was read, and where there is one, a Terminal command that shows the same figure; then what else was busy.
///   Why this verdict: the rule that made the verdict, with its threshold, and which kind of card won and why.
///   Why this option: every option's facts (who does it, what it does about the problem, Caution, what it closes), and
///     why the recommended one was chosen.
///   What it is: the process or thing the card is about.
///   What Cool Head did: this card's lines from Cool Head's log, newest first.
/// A slot with nothing to say is left out; a list stops at five, with one line for the rest. Technical terms are fine
/// here, each said the same way every time; sources are named by their technical name, from a closed list.
public struct NerdyStuff {
    /// Where a reading came from: the macOS interface or file Cool Head read it from, by its technical name.
    public enum Source: String, CaseIterable {
        case rusage = "proc_pid_rusage"
        case ps = "ps"
        case taskInfo = "proc_pidinfo"
        case procArgs = "sysctl KERN_PROCARGS2"
        case openFiles = "proc_pidfdinfo"
        case gpu = "IORegistry, IOAccelerator AppUsage"
        case ownFile = "the file it writes"
        case coolHead = "Cool Head's readings, every 10 seconds"
        case psState = "ps, process state"
        case unresponsive = "SkyLight SLSEventIsAppUnresponsive"
        case thermal = "ProcessInfo.thermalState"
        case pressure = "sysctl kern.memorystatus_vm_pressure_level"
        case swap = "sysctl vm.swapusage"
        case swapouts = "host_statistics64, swapouts"
        case diskSpace = "URL volumeAvailableCapacity"
        case importantSpace = "URL volumeAvailableCapacityForImportantUsage"
        case storageReadings = "Cool Head's storage readings, every 5 minutes"
        case folderSize = "the folder's size, totalFileAllocatedSize"
        case battery = "IORegistry, AppleSmartBattery"
        case lowPower = "pmset -g custom"
        case assertions = "pmset -g assertions"
        case sleepLog = "pmset -g log"
        case smart = "NVMe SMART log"
        case reports = "DiagnosticReports"
        case policies = "CFPreferences, the browser's policy domain"
        case appsMemory = "proc_pid_rusage footprints, added up by app"
        case ports = "IORegistry, port-statistics"
        case physicalMemory = "ProcessInfo.physicalMemory"
        case powerlog = "powerlog, CurrentPowerlog.PLSQL"
        case systemProfiler = "system_profiler SPPowerDataType, read up to an hour earlier"
        case enrollment = "profiles status -type enrollment"
        case procPath = "proc_pidpath"
        case lowPowerNow = "ProcessInfo.isLowPowerModeEnabled"
        case chromeLink = "Cool Head for Chrome's report"
        case infoPlist = "the app's Info.plist"
        case codeSignature = "code signature, SecCodeCopySigningInformation"
        case launchd = "the launch item's plist"
        case cardRecord = "Cool Head's card record, 7 days"
        case installHistory = "/Library/Receipts/InstallHistory.plist"
        case fileChanged = "the program file's change time, stat"
    }

    public struct Reading {
        public var name: String
        public var value: String
        public var source: Source
        public var at: Date?
        /// A Terminal command that shows the same figure, for whoever wants to check it.
        public var check: String?
        /// The figure alone, where `value` also says how it was taken, for verbose mode's card.
        public var brief: String? = nil
        public init(_ name: String, _ value: String, _ source: Source, at: Date? = nil, check: String? = nil) {
            self.name = name; self.value = value; self.source = source; self.at = at; self.check = check
        }
        var lines: [String] {
            ["\(name): \(value) (\(source.rawValue)\(at.map { ", \(Fmt.time($0))" } ?? ""))"] + (check.map { ["  check: \($0)"] } ?? [])
        }
    }

    /// A list: its title, its rows biggest first, and how to total what's left past the first five.
    public struct List {
        public var title: String
        public var rows: [String]
        /// The line for the rows past the fifth: "and 13 more, 24% in total". Nil to say only how many.
        public var rest: String?
        public init(_ title: String, _ rows: [String], rest: String? = nil) { self.title = title; self.rows = rows; self.rest = rest }
        var lines: [String] {
            guard !rows.isEmpty else { return [] }
            let more = rows.count - NerdyStuff.cap
            return [title + ":"] + rows.prefix(NerdyStuff.cap).map { "  " + $0 } + (more > 0 ? ["  " + (rest ?? "and \(more) more")] : [])
        }
    }

    /// Sentences the card's template moved out of its explanation (beyond 3), first under What Cool Head saw.
    public var moved: [String] = []
    public var saw: [Reading] = []
    public var lists: [List] = []
    public var verdict: [String] = []
    public var option: [String] = []
    public var identity: [String] = []
    public var did: [String] = []
    /// For a script or command-line tool: what it is in plain words, each line with how Cool Head knows (see Provenance),
    /// first in the report, before the five parts.
    public var plain: [String] = []

    public init() {}

    /// Most rows a list shows before its line for the rest.
    public static let cap = 5
    /// The plain section's heading: not one of the five parts, which every card has in the same order.
    public static let plainHeading = "In plain words"
    public static let headings = ["What Cool Head saw", "Why this verdict", "Why this option", "What it is", "What Cool Head did"]

    /// The lines the panel shows and copies: each slot under its heading, empty slots left out.
    public func lines() -> [String] {
        let slots: [[String]] = [moved + saw.flatMap(\.lines) + lists.flatMap(\.lines), verdict, option, identity, did]
        return (plain.isEmpty ? [] : [NerdyStuff.plainHeading] + plain)
            + zip(NerdyStuff.headings, slots).flatMap { h, s in s.isEmpty ? [] : [h] + s }
    }

    /// A report's lines without its plain section, for what holds of the five parts alone.
    public static func withoutPlain(_ lines: [String]) -> [String] {
        guard lines.first == plainHeading else { return lines }
        return Array(lines.drop { $0 == plainHeading || !headings.contains($0) })
    }

    /// The key readings, for verbose mode's card in place of its explanation: each reading's name and figure, without
    /// its source or check (those stay in Nerdy stuff); then the first three rows of the first list; then what it is
    /// and the rule behind the verdict, named Rule on every card, whether or not its line starts with a name ("Busy:
    /// 0.5 cores or more…", "Shown when…"), so a reading and its rule never share a name.
    /// Readings with the same name (a process writing 3 files) share one row, their figures joined by "; ".
    public func key() -> [(name: String, value: String)] {
        var out: [(name: String, value: String)] = []
        for r in saw {
            let v = r.brief ?? r.value
            if let i = out.firstIndex(where: { $0.name == r.name }) { out[i].value += "; " + v } else { out.append((r.name, v)) }
        }
        if let l = lists.first, !l.rows.isEmpty {
            let title = l.title.replacingOccurrences(of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression)
            out.append((title, l.rows.prefix(3).map { $0.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression) }.joined(separator: "; ")))
        }
        if let line = identity.first, let r = line.range(of: ": ") { out.append((String(line[..<r.lowerBound]), String(line[r.upperBound...]))) }
        if let rule = verdict.first { out.append(("Rule", rule)) }
        return out
    }

    /// The Mac itself, put before the card's lines when they are copied (for a forum post or an issue), not shown on
    /// each card: what a helper asks first.
    /// `installs`: what was installed or updated in the last 7 days, read from InstallHistory.plist when not given.
    public static func yourMac(_ mac: MacState, now: Date = Date(), installs: [Installs.Item]? = nil) -> [String] {
        var out = ["Your Mac", "Model: \(CaseReport.model()), \(mac.cores) cores (\(mac.performanceCores) performance, \(mac.efficiencyCores) efficiency)"]
        let v = ProcessInfo.processInfo.operatingSystemVersionString
        out.append("macOS: \(v)")
        if mac.memoryGB > 0 { out.append(String(format: "Memory: %.0f GB", mac.memoryGB)) }
        let up = ProcessInfo.processInfo.systemUptime
        out.append("Up: " + (up >= 2 * 86400 ? "\(Int(up / 86400)) days, \(Int(up.truncatingRemainder(dividingBy: 86400) / 3600)) hours" : Fmt.duration(up))
                   + ", since \(Fmt.time(now.addingTimeInterval(-up)))")
        if let sp = ThisMac.space() { out.append("Startup disk: \(sp.text)") }
        out.append("Heat: \(mac.thermal) (ProcessInfo.thermalState); memory pressure: \(mac.memoryPressure)")
        out.append(Installs.line(installs ?? Installs.recent(now: now)))
        return out
    }

    /// A path as a Terminal command takes it: one word whatever its spaces, the home folder as ~ (outside the quotes,
    /// so the shell expands it), a ' inside escaped.
    public static func shellPath(_ p: String) -> String {
        let home = NSHomeDirectory()
        let q = { (s: String) in "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let p = Redact.text(p)
        return p.hasPrefix(home + "/") ? "~/" + q(String(p.dropFirst(home.count + 1))) : q(p)
    }

    /// Text from a process (a path, a command, a line of its log) as Nerdy stuff shows and copies it: secrets hidden
    /// (see Redact), the home folder as ~.
    public static func shown(_ s: String) -> String { Redact.text(s).replacingOccurrences(of: NSHomeDirectory(), with: "~") }

    // MARK: - Shared slots

    /// Why this option, from the options' own facts, the same for every card: each with who does it, what it does
    /// about the problem, and its Caution; the recommended one with the card's line saying why.
    public static func options(_ c: Card) -> [String] {
        c.fixes.map { f in
            // the tag in the sentence's case: only its first letter lowered, so a name in it keeps its capitals
            var facts = [f.doer == .coolHead ? "one click" : "you do it", f.impact.prefix(1).lowercased() + f.impact.dropFirst()]
            if f.caution { facts.append("Caution") }
            if f.closesSomething { facts.append("closes something") }
            if f.holdBack { facts.append("never put forward") }
            let head = "\(f.title): " + facts.joined(separator: ", ")
            guard f.recommended else { return head + "." }
            // the card's line, without its subject: "recommended because it helps in one click."
            let why = (c.why ?? "").replacingOccurrences(of: "Cool Head recommends this", with: "")
            return head + "; recommended" + (why.isEmpty || why == "." ? "." : why)
        }
    }

    /// What Cool Head did: this card's lines from Cool Head's log (anonymised as it was written), newest first: those
    /// written about this card's cause (see Watcher.log), not any that mention a name like it.
    public static func did(_ log: [Watcher.LogEntry], about key: String) -> [String] {
        guard !key.isEmpty else { return [] }
        return log.filter { $0.about == key }.suffix(cap).reversed().map { "\(Fmt.time($0.t)) \($0.text)" }
    }

    // MARK: - The Mac as a whole

    /// The Mac-wide readings a card rests on, from MacState, each with its source and a command to check it.
    public enum MacReading { case heat, pressure, swap, moved, disk, battery, power }
    public static func mac(_ s: MacState, _ which: [MacReading], at now: Date) -> [Reading] {
        var out: [Reading] = []
        for w in which {
            switch w {
            case .heat:
                out.append(Reading("Heat", "\(["fair": "warm", "serious": "hot", "critical": "hot"][s.thermal] ?? "normal") (macOS: \(s.thermal))", .thermal, at: now))
            case .pressure:
                out.append(Reading("Memory pressure", s.memoryPressure, .pressure, at: now,
                                   check: "sysctl kern.memorystatus_vm_pressure_level (1 is normal, 2 warning, 4 critical)"))
            case .swap where s.swapTotalMB > 0:
                out.append(Reading("Swap", String(format: "%.1f of %.1f GB", s.swapUsedMB / 1024, s.swapTotalMB / 1024), .swap, at: now, check: "sysctl vm.swapusage"))
            case .moved:
                if let mb = s.swappedOutMB { out.append(Reading("Moved to storage in the last 2 minutes", String(format: "%.0f MB", mb), .swapouts, at: now, check: "vm_stat 120 (pageouts and swapouts are pages; multiply by the page size it prints)")) }
            case .disk:
                if let d = s.diskFreeBytes { out.append(Reading("Startup disk free", MemoryAdvice.diskGB(d), .diskSpace, at: now, check: "df -H /")) }
            case .battery:
                if let b = s.batteryPercent { out.append(Reading("Charge", "\(b)%" + (s.charging ? ", charging" : ""), .battery, at: now, check: "pmset -g batt")) }
            case .power:
                if let w = s.batteryWatts, s.charging { out.append(Reading("Into the battery", String(format: "%.0f W", w), .battery, at: now, check: "ioreg -rn AppleSmartBattery (Voltage in mV times Amperage in mA)")) }
                if let w = s.macWatts { out.append(Reading("The Mac uses", String(format: "%.0f W", w), .battery, at: now)) }
                if let a = s.adapterWatts { out.append(Reading("Charger", "\(a) W", .battery, at: now)) }
            default: break
            }
        }
        return out
    }

    /// A card about the Mac or a part of it, from the facts its family gathered, each "Name: value" a reading from
    /// `source`, with the rule behind the card as its verdict.
    public static func facts(_ lines: [String], source: Source, verdict: [String], card c: Card, now: Date? = nil,
                             before: [Reading] = [], identity: [String] = [], log: [Watcher.LogEntry] = [], key: String = "") -> NerdyStuff {
        var n = NerdyStuff()
        n.moved = c.facts
        n.saw = before + lines.map { l in
            guard let r = l.range(of: ": ") else { return Reading("Note", l, source, at: now) }
            return Reading(String(l[..<r.lowerBound]), String(l[r.upperBound...]), source, at: now)
        }
        n.verdict = verdict
        n.option = options(c)
        n.identity = identity
        n.did = did(log, about: key)
        return n
    }

    // MARK: - Hangs, fast charging, warm with no cause

    /// A stuck process: the busy slots, with how it is stuck first, and the hang's own rule as the verdict.
    public static func hang(_ e: Evidence, card c: Card, kind: Hang.Kind, since: Date, now: Date, threshold: TimeInterval,
                            waiting: [String], log: [Watcher.LogEntry] = [], origin: Origin? = nil) -> NerdyStuff {
        var n = busy(e, card: c, busySince: nil, now: now, log: log, key: "pid-\(e.pid)", origin: origin)
        n.saw.insert(Reading("Stuck", "\(Hang.words(kind)), since \(Fmt.time(since)), \(Fmt.duration(now.timeIntervalSince(since)))",
                             kind == .notResponding ? .unresponsive : .psState, at: now,
                             check: kind == .notResponding ? nil : "ps -o pid,stat,command -p \(e.pid)"), at: 0)
        if !waiting.isEmpty { n.lists.append(List("Programs it started, waiting on it (\(Source.taskInfo.rawValue))", waiting)) }
        let how: String
        switch kind {
        case .paused: how = "paused (ps state T)"
        case .diskWait: how = "waiting on a drive (ps state U)"
        case .notResponding: how = "marked Not Responding by macOS"
        }
        // the hang's own rule, not the busy rule or the catalogue's usual time, which are about work, not a hang
        n.verdict = ["Stuck: \(how) for \(Fmt.duration(threshold)) or more before a card shows."] + n.verdict.filter { $0.hasPrefix("Card:") || $0.hasPrefix("Won on:") }
        return n
    }

    /// Fast charging adding heat.
    public static func charging(_ s: MacState, card c: Card, now: Date, log: [Watcher.LogEntry] = [], key: String = "") -> NerdyStuff {
        facts([], source: .battery, verdict: ["Fast charging: more than 15 W into the battery while macOS says warm or hotter."],
              card: c, before: mac(s, [.heat, .battery, .power], at: now), log: log, key: key)
    }

    /// Warm with no single cause, with the busiest programs, by cores, as name and cores.
    public static func warm(_ s: MacState, card c: Card, busiest: [(String, Double)], now: Date, log: [Watcher.LogEntry] = [], key: String = "") -> NerdyStuff {
        // the chip's load and the tasks ready to run decide which form the card takes (see Watcher.warmLive), so their
        // figures are shown beside the rules
        let rule = s.chipLoad.map { l in "Chip load in about the last 30 seconds: \(Int((l * 100).rounded()))%. From \(Int(ChipLoad.medium * 100))%, the card says many programs together keep the chip busy; under it, that nothing works hard." }
        let queue = s.readyNow.map { r in "Tasks ready to run in about the last 10 seconds: \(String(format: "%.1f", r)), on \(s.cores) cores. From \(Int(ChipLoad.heavy * 100))% chip load with at least twice as many tasks as cores for a minute, the card says everything is slower, and keeps saying so until 30 seconds without that." }
        // while the queue is held (QueueHold), the figure the card gives, from the last moment programs queued, which can
        // differ from the reading above in the 30 seconds it takes to clear
        let held = s.heldQueue.map { "Programs queued for at least a minute; at the last moment they did, \(String(format: "%.1f", $0)) tasks were ready to run." }
        // what the card is about, as warmLive and Watcher.wantsWarmCard decide it: a cool Mac has only the queue, and a
        // fast-charging one has the charging card for its heat, so neither verdict says heat no one explains
        let why = s.thermal == "nominal"
            ? "Slow, not warm: macOS says a normal temperature, and no program busy for more than a minute explains the queue for the chip."
            : Watcher.fastCharging(s)
            ? "Warm and slow: fast charging, on its own card, adds heat, and no program busy for more than a minute explains the queue for the chip."
            : "Warm with no single cause: macOS says warm or hotter, and no program busy for more than a minute, and no fast charging, explains it."
        var n = facts([], source: .thermal, verdict: [why] + [rule, queue, held].compactMap { $0 },
                      card: c, before: mac(s, [.heat, .pressure, .moved, .battery, .power], at: now), log: log, key: key)
        if !busiest.isEmpty { n.lists.append(List("Busiest, by cores (\(Source.coolHead.rawValue))", busiest.map { String(format: "%.2f  %@", $0.1, $0.0) })) }
        return n
    }

    // MARK: - The energy week

    /// The Power page's Nerdy stuff: every app's share, five shown with the rest totalled (copying copies all of them).
    public static func energy(_ rows: [String], shares: [Double]) -> NerdyStuff {
        var n = NerdyStuff()
        let past = shares.dropFirst(cap).reduce(0, +)
        n.lists = [List("Energy this week, by app or program (\(Source.powerlog.rawValue))", rows,
                        rest: "and \(max(0, rows.count - cap)) more, \(PowerHistory.share(past)) in total")]
        n.verdict = ["On the list above: the top three, then each whose share shows as \(Int(PowerHistory.moreFloor))% or more of the week's energy. Copying copies every one."]
        return n
    }

    // MARK: - Memory

    /// The memory card's Nerdy stuff: macOS's readings, the biggest users by footprint (five, then the rest totalled),
    /// and the rule that makes memory tight.
    /// `chrome`: what Cool Head for Chrome reports, every linked profile together, while it is linked.
    public static func memory(_ groups: [MemGroup], mac s: MacState, card c: Card, now: Date, log: [Watcher.LogEntry] = [], key: String = "",
                              chrome: ChromeLinkServer.Summary? = nil) -> NerdyStuff {
        var n = facts([], source: .pressure, verdict: [
            "Tight: macOS says warning or critical, or it moved \(Int(MemoryAdvice.heavySwapMB)) MB or more to storage in 2 minutes while it says normal.",
            "On the card: \(Int(MemoryAdvice.movingSwapMB)) MB or more moved in 2 minutes; less than \(MemoryAdvice.diskGB(MemoryAdvice.lowDiskBytes)) free on the startup disk."],
            card: c, now: now,
            before: mac(s, [.pressure, .moved, .swap, .disk], at: now)
                + (s.memoryGB > 0 ? [Reading("Installed memory", String(format: "%.0f GB", s.memoryGB), .physicalMemory)] : []),
            log: log, key: key)
        let sorted = groups.sorted { $0.bytes > $1.bytes }
        let rest = sorted.dropFirst(cap)
        n.lists.append(List("Biggest, by footprint (\(Source.appsMemory.rawValue); 1 GB is 1,024 MB, as Activity Monitor counts)",
                            sorted.map { "\(Fmt.bytes($0.bytes))  \($0.name)" + ($0.count > 1 ? ", \($0.count) processes" : "") },
                            rest: "and \(rest.count) more, \(Fmt.bytes(rest.reduce(0) { $0 + $1.bytes })) in total"))
        if let chrome, chrome.connected, !chrome.reports.isEmpty { n.lists.append(chromeList(chrome)) }
        return n
    }

    /// What Cool Head for Chrome is doing, from its report, every linked profile together, so this card says what the
    /// extension says: its level, tabs asleep, protected and why, a session, duplicates and how many are awake, extensions
    /// paused, and what it would sleep, fold, or reload now and its Gmail tabs with Chat.
    /// The extension's reasons a tab stays awake (PROTOCOL.md, `held`), in the order its Protected list shows them, as
    /// words: "2 on a call", "3 in a session".
    static let heldWords: [(String, String)] = [("call", "on a call"), ("screen", "sharing the screen"), ("typing", "unsent typing"),
                                                ("sound", "playing sound"), ("kept", "kept"), ("pinned", "pinned"), ("session", "in a session")]

    static func chromeList(_ c: ChromeLinkServer.Summary) -> List {
        let t = ChromeLinkServer.together(c.reports)
        // the reasons Cool Head has words for, in the extension's order, then any it doesn't know yet (one a later
        // extension adds) by the extension's own name for it, so none is dropped
        let known = Set(heldWords.map(\.0))
        let held = heldWords.compactMap { r, words in t.held[r].map { "\($0) \(words)" } }
            + t.held.keys.filter { !known.contains($0) }.sorted().compactMap { r in t.held[r].map { "\($0) \(r)" } }
        let profiles = c.reports.count == 1 ? "" : ", \(c.reports.count) profiles together"
        // the Effort level, as the extension names it; profiles at different levels each say theirs
        let levels = c.reports.map(\.level.rawValue.capitalized)
        var rows = ["Level: " + (Set(levels).count == 1 ? levels[0] : levels.joined(separator: ", ")), "Tabs asleep: \(t.asleep)",
                    "Protected: " + (held.isEmpty ? "none" : held.joined(separator: ", "))]
        if t.sessions > 0 { rows.append("Session: on, \(t.sessionTabs) \(t.sessionTabs == 1 ? "tab" : "tabs")") }
        rows.append("Duplicate copies: \(t.duplicates)" + (c.duplicatesAwake.map { " (\($0) awake)" } ?? "") + "; extensions paused: \(t.resting)")
        var now: [String] = []
        if let n = c.toSleep { now.append("would sleep \(n)") }
        if let n = c.groupsToFold { now.append("groups to fold \(n)") }
        if let n = c.toReload { now.append("open for days \(n)") }
        if let n = c.chatTabs { now.append("Gmail tabs with Chat \(n)") }
        if !now.isEmpty { rows.append("Now: " + now.joined(separator: "; ")) }
        return List("Cool Head for Chrome (\(Source.chromeLink.rawValue)\(profiles))", rows)
    }

    // MARK: - Busy apps and jobs

    /// Where a program comes from, under What it is: its version, who signed it, and the launch item that starts it
    /// (EtreCheck's Launch Agents and Unsigned Files; notes on the design: a helper asks these first). Read by
    /// `Origins.read` for the watcher, made up for the samples.
    public struct Origin {
        /// What the program's code signature says, checked by macOS's Security framework (see `Origins.signature`).
        public enum Signature: Equatable {
            /// Signed by Apple itself (`anchor apple`).
            case apple
            /// Signed by Apple for the Mac App Store, for the developer with this Team ID.
            case appStore(teamID: String?)
            /// Signed with a Developer ID certificate: the developer's name ("Google LLC") and Team ID.
            case developer(name: String, teamID: String?)
            /// Signed with another kind of certificate ("Apple Development"), or one of its own: not named, since it
            /// carries a person's own name and team.
            case otherCertificate(kind: String?)
            /// Signed with no developer's certificate, as a program built on this Mac is.
            case adHoc
            case unsigned
            /// A signature that no longer matches the program.
            case broken
        }
        public var version: String?
        public var signature: Signature?
        /// The launch agent or daemon that started this process, as its plist's path and label.
        public var launchItem: (plist: String, label: String)?
        /// When the program's file last changed (its status change time, which no program can set back), where that was
        /// after the process started: an update replaced it, so the version and developer are the new file's.
        public var changedAt: Date?
        public init(version: String? = nil, signature: Signature? = nil, launchItem: (plist: String, label: String)? = nil, changedAt: Date? = nil) {
            self.version = version; self.signature = signature; self.launchItem = launchItem; self.changedAt = changedAt
        }

        /// The developer, in words.
        static func words(_ s: Signature) -> String {
            switch s {
            case .apple: return "Apple"
            case .appStore(let t): return "from the Mac App Store" + (t.map { ", Team ID \($0)" } ?? "")
            case .developer(let n, let t): return n + (t.map { ", Team ID \($0)" } ?? "")
            case .otherCertificate(let k): return "not named (" + (k.map { "\($0) certificate" } ?? "its own certificate") + ")"
            case .adHoc: return "none, signed ad hoc"
            case .unsigned: return "not signed"
            case .broken: return "unknown, the signature is broken"
            }
        }

        var lines: [String] {
            var out: [String] = []
            if let v = version { out.append("Version: \(v) (\(Source.infoPlist.rawValue))") }
            if let s = signature { out.append("Developer: \(Origin.words(s)) (\(Source.codeSignature.rawValue))") }
            if let r = changedAt {
                out.append("Program file: changed at \(Fmt.time(r)), after the process started (an update, or a change to its details), so the version and developer may be the new file's (\(Source.fileChanged.rawValue))")
            }
            if let l = launchItem { out.append("Launch item: \(shown(l.plist)), label \(shown(l.label)) (\(Source.launchd.rawValue))") }
            return out
        }
    }

    /// Its history, under What Cool Head saw: when a card like this one appeared in the last 7 days, from Cool Head's
    /// card record (`CardRecord`). What was installed or updated goes in the copied Your Mac header instead.
    public struct History {
        /// When this card appeared in the last 7 days, this time included.
        public var cards: [Date]
        public init(cards: [Date] = []) { self.cards = cards }
    }

    /// Adds the card's history to its Nerdy stuff, as its last reading (the watcher adds it once the panel's cards are
    /// known, so only cards shown are counted).
    public static func add(_ h: History, to n: inout NerdyStuff) {
        guard let first = h.cards.min() else { return }
        n.saw.append(Reading("Cards like this, last 7 days", h.cards.count == 1 ? "this is the first" : "\(h.cards.count), the first at \(Fmt.time(first))", .cardRecord))
    }

    /// A busy process's Nerdy stuff, from what Cool Head gathered about it (see Evidence).
    /// `alsoBusy`: the other busiest processes by cores, biggest first, as name and cores.
    public static func busy(_ e: Evidence, card c: Card, busySince: Date?, asleep: TimeInterval = 0, now: Date, alsoBusy: [(String, Double)] = [],
                            log: [Watcher.LogEntry] = [], key: String = "", origin: Origin? = nil) -> NerdyStuff {
        var n = NerdyStuff()
        n.moved = c.facts
        // CPU: Cool Head's own running average for the user's processes; ps's for others (macOS doesn't let an app read
        // another user's usage directly)
        let pct = Int((e.coresNow * 100).rounded())
        n.saw.append(Reading("CPU", String(format: "%.2f cores (%d%% in Activity Monitor), ", e.coresNow, pct)
                                    + (e.mine ? "a running average of readings every 10 seconds" : "ps's recent average"),
                             e.mine ? .rusage : .ps, at: now, check: "top -l 2 -pid \(e.pid) -stats pid,command,cpu"))
        n.saw[n.saw.count - 1].brief = String(format: "%.2f cores (%d%% in Activity Monitor)", e.coresNow, pct)
        if e.memoryBytes > 0 { n.saw.append(Reading("Memory (footprint)", Fmt.bytes(e.memoryBytes), .rusage, at: now)) }
        if let g = c.grew {
            // the medians the rule used, with where they come from, so the card's sentence can be checked
            n.saw.append(Reading("Memory growth", "\(Fmt.bytes(g.growth.from)) to \(Fmt.bytes(g.growth.to)) in \(MemoryGrowth.spanWords(g.span)) (the program with any helpers it has; the middle reading of the first and of the last quarter of Cool Head's record, a reading every 5 minutes, then every hour)", .coolHead, at: now))
        }
        if let g = e.gpuShare { n.saw.append(Reading("Graphics chip", "\(Int((g * 100).rounded()))% of its time", .gpu, at: now)) }
        if let s = busySince {
            let slept = asleep >= 60 ? ", not counting \(Fmt.duration(asleep)) your Mac was asleep" : ""
            n.saw.append(Reading("Busy since", "\(Fmt.time(s)), \(Fmt.duration(now.timeIntervalSince(s) - asleep))\(slept)", .coolHead))
        }
        if let p = e.progress {
            n.saw.append(Reading("Progress", shown(p.line), .ownFile, at: p.lineTime,
                                 check: "tail -n 20 \(shellPath(p.file))"))
            // the forecast's clock time, which the verdict leaves out when it is a day or more away (CardTemplate.Verdict)
            if let f = p.finish, f > now { n.saw.append(Reading("Finishes", "about \(Fmt.time(f))", .ownFile, at: p.lineTime)) }
        }
        for w in e.writing.prefix(3) { n.saw.append(Reading("Writing", shown(w), .openFiles)) }
        if !alsoBusy.isEmpty {
            n.lists.append(List("Also busy, by cores (\(Source.coolHead.rawValue))", alsoBusy.map { String(format: "%.2f  %@", $0.1, $0.0) }))
        }
        // the rule behind the verdict, then what the card made of it, and which kind of card won
        n.verdict.append("Busy: 0.5 cores or more, or \(Int((GPU.busyShare * 100).rounded()))% of the graphics chip, for \(Int(Watcher.busyMinute)) seconds before a card shows.")
        // a known macOS process: how long it usually takes (or works at a time), and where that comes from
        if let k = Pattern.match(name: e.name, path: e.path, pid: e.pid) {
            let from = "from Cool Head's catalogue (\(k.source))"
            if let hours = k.usualHours {
                n.verdict.append("Usually: under \(Fmt.duration(hours * 3600))\(k.stretch == nil ? "" : " at a time"), \(from).")
            } else if BackgroundWork.canBeStuck(e) {
                // no set time of its own, but the rule for all of macOS's work still applies (BackgroundWork.stuckAfter)
                n.verdict.append("Usually: no set time, \(from). After a day without a break, Cool Head calls it probably stuck, and stuck if a restart does not clear it, as it does any part of macOS.")
            } else {
                n.verdict.append("Usually: no set time, so Cool Head never calls it longer than usual, \(from).")
            }
        }
        if c.grew != nil {
            n.verdict.append("Memory growth: shown for a program of \(MemoryGrowth.floor / 1_000_000) MB or more with at least \(Int(MemoryGrowth.minimumSpan / 3600)) hours of readings and no gap longer than \(Int(MemoryGrowth.largestGap / 3600)) hours, when its last quarter is at least \(Int(MemoryGrowth.minimumRise / 1_000_000)) MB and \(MemoryGrowth.minimumRatio) times its first, and it rises in at least \(MemoryGrowth.risingSteps) of \(MemoryGrowth.parts - 1) steps and the last. Cool Head can read that memory rose, not why: long work, a growing document, and a fault look the same from outside.")
        }
        // which kind of card won, its score, and the factor that put it ahead of the closest
        if let ch = c.choice {
            n.verdict.append("Card: \(ch.winner)" + (ch.scores[ch.winner].map { " (\($0.text))" } ?? "")
                             + (ch.others.isEmpty ? "." : "; also fitted: \(Fmt.list(ch.others))."))
            if let b = ch.because { n.verdict.append("Won on: \(b.kind).") }
        }
        n.option = options(c)
        n.identity.append("Process: \(e.name), PID \(e.pid)" + (e.mine ? "" : ", another user's"))
        if let p = e.path { n.identity.append("Path: \(shown(p))") }
        n.identity += origin?.lines ?? []
        if !e.args.isEmpty { n.identity.append("Command: \(shown(Redact.args(e.args).joined(separator: " "))) (\(Source.procArgs.rawValue))") }
        n.identity.append("Started by: \(e.startedBy)")
        if let l = e.launchCommand { n.identity.append("Launched as: \(shown(l))") }
        if let s = e.start { n.identity.append("Started: \(Fmt.time(s)), \(Fmt.duration(now.timeIntervalSince(s))) ago (\(Source.taskInfo.rawValue))") }
        if let d = e.cwd, d != "/" { n.identity.append("Folder: \(shown(d))") }
        for l in e.locks.prefix(2) { n.identity.append("Lock: \((l.path as NSString).lastPathComponent)" + (l.note.map { ", \(shown($0))" } ?? "")) }
        n.did = did(log, about: key)
        n.plain = c.provenance?.reportLines ?? []
        return n
    }
}
