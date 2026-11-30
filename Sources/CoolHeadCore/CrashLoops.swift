import Foundation

/// An app that crashes again and again (research rule 22, node N-017): a crash loop never stays up long enough to look
/// busy, so it shows only in macOS's crash reports. Read from the reports' file names and first lines only (the app's
/// name, its bundle ID, the time and the kind of report), never the crash details. The person's own folder is always
/// readable; macOS's system folder only on an administrator's account (it belongs to the `_analyticsusers` group).
/// Mac restarts and panics are read separately, in Hardware.swift.
public enum CrashLoops {
    public struct Crash: Equatable {
        public var app: String
        public var bundle: String?
        public var time: Date
        public init(app: String, bundle: String?, time: Date) { self.app = app; self.bundle = bundle; self.time = time }
    }

    public struct Loop: Equatable {
        public var app: String
        public var bundle: String?
        public var count: Int
        public var first: Date
        public var last: Date
        /// Some of its crashes were its helpers' ("Google Chrome Helper (Renderer)"), counted with it.
        public var helpers = false
    }

    /// Cool Head's own threshold, not Apple's: 5 or more crashes of one app in the last 24 hours. One crash is
    /// ordinary; a handful in a day means it can't stay running.
    public static let minimum = 5
    public static let window: TimeInterval = 24 * 3600

    /// Cool Head's own line, not from a source: a run of crashes counts as stopped when the latest is over an hour old.
    /// A stopped run is shown calm, and needs nothing unless it starts again.
    public static let stoppedAfter: TimeInterval = 3600

    /// The app a helper belongs to, by the name macOS gives its crash report: "Google Chrome Helper (Renderer)" and
    /// "Google Chrome Helper" belong to "Google Chrome". A helper crashes as part of its app, so they are one run, not one
    /// card each. Only a name that ends in " Helper", or " Helper" and a part in brackets, is a helper's: "Mail Helper
    /// Pro" and "Foo Helpers" are apps of their own, and " Helper" alone names no app.
    public static func parent(_ name: String) -> String {
        let all = NSRange(name.startIndex..., in: name)
        guard let m = helperName.firstMatch(in: name, range: all), let app = Range(m.range(at: 1), in: name) else { return name }
        return String(name[app])
    }
    static let helperName = try! NSRegularExpression(pattern: #"^(.*\S) Helper(?: \([^()]*\))?$"#)

    /// A tool for testing apps, whose crashes are expected while testing: Google Chrome for Testing (its bundle ID, or
    /// its name for a helper without one) and Cool Head's own test tools, named coolhead-test-.
    public static func isTestTool(_ c: Crash) -> Bool {
        (c.bundle?.hasPrefix(chromeForTesting) ?? false) || c.app.hasPrefix("Google Chrome for Testing") || c.app.hasPrefix("coolhead-test-")
    }

    static let chromeForTesting = "com.google.chrome.for.testing"

    public static let folders = [NSHomeDirectory() + "/Library/Logs/DiagnosticReports", "/Library/Logs/DiagnosticReports"]

    /// The time in a report's header: "2026-11-17 09:15:02.00 -0800".
    static let stamp: [DateFormatter] = ["yyyy-MM-dd HH:mm:ss.SS Z", "yyyy-MM-dd HH:mm:ss Z"].map { f in
        let d = DateFormatter(); d.locale = Locale(identifier: "en_US_POSIX"); d.dateFormat = f; return d
    }

    /// A crash report's first line (macOS 12 and later): a JSON header. Only app crashes (`bug_type` 309) count; hang,
    /// memory and other reports share the folder.
    public static func parseHeader(_ line: String) -> Crash? {
        guard let data = line.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (o["bug_type"] as? String) == "309",
              let name = (o["app_name"] as? String) ?? (o["name"] as? String), !name.isEmpty,
              let ts = o["timestamp"] as? String,
              let time = stamp.lazy.compactMap({ $0.date(from: ts) }).first else { return nil }
        return Crash(app: name, bundle: (o["bundleID"] as? String).flatMap { $0.isEmpty ? nil : $0 }, time: time)
    }

    /// Apps with `minimum` or more crashes in the `window` before `now`, most crashes first. macOS's own (a `com.apple.`
    /// bundle ID) aren't counted: the card's advice, updating the app, is for apps you installed.
    public static func loops(_ crashes: [Crash], now: Date) -> [Loop] {
        let groups = Dictionary(grouping: recent(crashes, now: now).filter { !isTestTool($0) }) { parent($0.app) }
        return groups.compactMap { name, g -> Loop? in
            guard g.count >= minimum, let first = g.map(\.time).min(), let last = g.map(\.time).max() else { return nil }
            return Loop(app: name, bundle: g.filter { $0.app == name }.compactMap(\.bundle).min(), count: g.count, first: first, last: last,
                        helpers: g.contains { $0.app != name })
        }.sorted { ($0.count, $0.app) > ($1.count, $1.app) }
    }

    /// Test tools' crashes in the window, by tool (helpers with their app), most first.
    public static func testTools(_ crashes: [Crash], now: Date) -> [(name: String, count: Int)] {
        Dictionary(grouping: recent(crashes, now: now).filter(isTestTool)) { c in
            c.bundle?.hasPrefix(chromeForTesting) == true ? "Google Chrome for Testing" : parent(c.app)
        }
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $0.name) > ($1.count, $1.name) }
    }

    /// "a", "a and b", "a, b, and c".
    static func series(_ items: [String]) -> String {
        items.count < 3 ? items.joined(separator: " and ") : items.dropLast().joined(separator: ", ") + ", and " + items[items.count - 1]
    }

    /// Crashes in the window, not macOS's own.
    static func recent(_ crashes: [Crash], now: Date) -> [Crash] {
        crashes.filter { $0.time <= now && now.timeIntervalSince($0.time) <= window && !($0.bundle?.hasPrefix("com.apple.") ?? false) }
    }

    static let console = "/System/Applications/Utilities/Console.app"

    /// This Mac's crash cards: one for each app crashing in a loop, and one, calm, for test tools.
    public static func cards(_ crashes: [Crash], now: Date) -> [LiveCard] {
        cards(loops(crashes, now: now), now: now) + testToolsCard(testTools(crashes, now: now))
    }

    /// A run read as one time: its first and last crash show the same time and are under a minute apart, so the night
    /// the clocks go back, 1:30am and the 1:30am an hour later are two times.
    static func oneTime(_ first: Date, _ last: Date, time: (Date) -> String = Fmt.time) -> Bool {
        time(first) == time(last) && last.timeIntervalSince(first) < 60
    }

    /// One card for each app crashing in a loop. While it keeps crashing, the text gives the count and what it costs,
    /// and the options look it up and show the reports; once it stops, the card is calm and says when it ran.
    public static func cards(_ loops: [Loop], now: Date) -> [LiveCard] {
        loops.map { l in
            let includes = l.helpers ? "The count includes the programs \(l.app) runs as parts of it. " : ""
            let once = oneTime(l.first, l.last), span = Fmt.range(l.first, l.last)
            // when they took place, the day first (Fmt.range): a run within one minute is one time, said as a burst so it
            // does not read as one crash ("yesterday at 11:50pm, all within a minute")
            let when = once ? "\(Fmt.at(l.first)), all within a minute" : span
            // while it crashes, "starting" and "the latest" say it is still going; a shared day is said once, first
            let lead = Fmt.dayFirst(l.first), shared = Fmt.daySaid(l.first) == Fmt.daySaid(l.last)
            let going = shared ? (lead.isEmpty ? "" : " \(lead),") + " starting at \(Fmt.clock(l.first)), the latest at \(Fmt.clock(l.last))"
                : ", starting \(Fmt.at(l.first, sayToday: true)), the latest \(Fmt.at(l.last, sayToday: true))"
            let stopped = now.timeIntervalSince(l.last) > stoppedAfter
            let reports = Fix.openApp("console", "See the crash reports", bundle: console, steps: "Choose Crash Reports, then \(l.app).")
            let card = stopped
                ? Card(state: .quiet,
                       CardTemplate(l.app, .words("crashed \(l.count) times \(when), then stopped"), nil,
                                    evidence: [includes + "It needs nothing now. If it starts crashing again, this card warns you."]),
                       fixes: [reports])
                : Card(state: .unknown,
                       CardTemplate(l.app, .words("crashed \(l.count) times\(once ? " " + when : going)"), .moreThanUsual,
                                    evidence: [includes + "An app that crashes this often cannot stay open, and macOS writes a report each time, which takes about a minute of work."],
                                    effect: ["Update it first, and if it keeps crashing, reinstall it or tell its developer."]),
                       fixes: [Card.lookUp("\(l.app) keeps crashing on Mac", recommended: true), reports])
            var c = LiveCard(id: "crash-loop-\(l.app)", pid: nil, card: card, details: [])
            c.nerdy = NerdyStuff.facts([], source: .reports,
                                         verdict: ["Shown when an app that is not macOS's own crashes \(minimum) times or more in \(Fmt.duration(window)), its helpers counted with it; calm once \(Fmt.duration(stoppedAfter)) passes with no crash."],
                                         card: c.card, before: [
                                            .init("Crashes in the last 24 hours", "\(l.count), \(when)", .reports,
                                                  check: "ls -lt ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports | head -20")]
                                            // when Cool Head counted it over: an hour after the latest crash with none after it
                                            + (stopped ? [.init("Counted as stopped", "\(Fmt.at(l.last.addingTimeInterval(stoppedAfter), sayToday: true)), "
                                                                + "\(stoppedAfter == 3600 ? "an hour" : Fmt.duration(stoppedAfter)) after the latest crash", .reports)] : []),
                                         identity: ["App: \(l.app)" + (l.bundle.map { ", \($0)" } ?? "")])
            c.causeKey = "crash-loop-\(l.app)"
            c.displaySubject = l.app
            c.reportSubject = "an app that keeps crashing"
            return c
        }
    }

    /// One calm card for test tools that crashed in the window, naming each with its count; none when none crashed.
    public static func testToolsCard(_ tools: [(name: String, count: Int)]) -> [LiveCard] {
        guard !tools.isEmpty else { return [] }
        let total = tools.reduce(0) { $0 + $1.count }
        let list = tools.map { "\($0.name) \($0.count == 1 ? "once" : "\($0.count) times")" }
        let names = series(tools.map(\.name))
        let listed = list.count == 1 ? list[0] : list.dropLast().joined(separator: ", ") + (list.count > 2 ? "," : "") + " and " + list[list.count - 1]
        var c = LiveCard(id: "crash-test-tools", pid: nil, card: Card(
            state: .quiet,
            CardTemplate("Test tools", .words("crashed \(total == 1 ? "once" : "\(total) times") in the last day, which is expected while testing"), nil,
                         evidence: [tools.count == 1 ? "The tool is \(tools[0].name), used for testing apps. It is no cause for concern."
                                                     : "These are tools for testing apps: \(listed). They are no cause for concern."]),
            fixes: [Fix.openApp("console", "See the crash reports", bundle: console, steps: "Choose Crash Reports.")]),
            details: [])
        c.nerdy = NerdyStuff.facts([], source: .reports,
                                     verdict: ["Shown calm for Google Chrome for Testing and Cool Head's own coolhead-test- tools, whose crashes are expected while testing."],
                                     card: c.card, before: [
                                        .init("Test tool crashes in the last 24 hours", listed, .reports,
                                              check: "ls -lt ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports | head -20")],
                                     identity: [(tools.count == 1 ? "Tool: " : "Tools: ") + names])
        c.causeKey = "crash-test-tools"
        c.displaySubject = "Test tools"
        c.reportSubject = "test tools that crashed"
        return [c]
    }

    /// This Mac's crashes in the last 24 hours, from both folders, and whether the system folder could be read. Only
    /// files changed in the window are opened, and only their first line is read.
    public static func read(now: Date = Date()) -> (crashes: [Crash], systemReadable: Bool) {
        var out: [Crash] = []
        var systemReadable = false
        let fm = FileManager.default
        for folder in folders {
            guard let names = try? fm.contentsOfDirectory(atPath: folder) else { continue }
            if folder.hasPrefix("/Library") { systemReadable = true }
            for name in names where name.hasSuffix(".ips") {
                let path = folder + "/" + name
                guard let changed = (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date,
                      now.timeIntervalSince(changed) <= window,
                      let h = FileHandle(forReadingAtPath: path) else { continue }
                let head = (try? h.read(upToCount: 4096)) ?? Data()
                try? h.close()
                let first = String(decoding: head, as: UTF8.self).split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
                if let c = parseHeader(first) { out.append(c) }
            }
        }
        return (out, systemReadable)
    }
}
