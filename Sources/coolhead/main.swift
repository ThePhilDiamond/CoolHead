import Darwin
import Foundation
import CoolHeadCore
import CoolHeadChromeLink

// the selftest's throwaway app (a copy of this program in a bundle of its own): it records how it was opened, and
// waits to be asked to quit, so the selftest can restart it the way Cool Head restarts a browser
if BrowserRestart.isTestApp(Bundle.main.bundleIdentifier) { BrowserRestart.runTestApp() }

/// Everything this program prints is plain text: the marks that underline menu items in the panel are dropped (see
/// MenuWords.swift).
func print(_ s: String = "", terminator: String = "\n") { Swift.print(Fmt.plain(s), terminator: terminator) }

let usage = """
coolhead: the tools for working on Cool Head's code. No app contains this program.

  coolhead overhead            watches Cool Head's own CPU, memory and graphics-chip use for 5 minutes, beside its
                               limits; --for <seconds> for longer, --app <path> to choose a copy, --check to fail
                               past a limit
  coolhead size <app> <zip>    the app and the extension's store zip, installed, beside their size limit (for CI)
  coolhead selftest            checks every recorded example gives the card it should
  coolhead wording             every card's text, from the recorded examples, to read the wording in one place
                               (--verbose: as verbose mode shows them)
  coolhead ranking [--write]   which card and option every sample gets; --write records it for the selftest
  coolhead cards [--json|--why] every kind of card about a busy process: its rule and samples; --why reviews why lines
"""

let argv = CommandLine.arguments.dropFirst()
switch argv.first {
case "link-test":
    // For testing the link by hand: runs Cool Head's end of it at a socket the test names (never Cool Head's own while
    // Cool Head runs), says memory is slowing the Mac, prints what the extension says, and after 20 seconds asks it to
    // put hidden tabs to sleep. Usage: coolhead link-test <socket path> [seconds]
    guard CommandLine.arguments.count > 2 else { print("Usage: coolhead link-test <socket path> [seconds]"); exit(2) }
    let server = ChromeLinkServer()
    guard server.start(path: CommandLine.arguments[2]) else { print("Could not listen there."); exit(1) }
    let seconds = CommandLine.arguments.count > 3 ? Double(CommandLine.arguments[3]) ?? 60 : 60
    let state = ChromeLink.State(memory: .slowed, freeMB: ChromeLinkServer.freeMB(), chromeMB: 0, hiddenTabsMB: nil, extensionsMB: nil, auto: true)
    let started = Date()
    var asked = false, last = ChromeLinkServer.Summary()
    while Date().timeIntervalSince(started) < seconds {
        server.publish(state)
        let now = server.summary
        if now != last { print("linked: \(now.connected); report: \(now.report.map { "asleep \($0.asleep), held \($0.held), level \($0.level.rawValue)" } ?? "none")"); last = now }
        if !asked, now.connected, Date().timeIntervalSince(started) > 20 {
            asked = true
            server.request(.sleepHidden) { r in print("request answered: \(r.map { "\($0.ok) \($0.done)" } ?? "no answer")") }
        }
        usleep(2_000_000)
    }
    server.stop()
case "wording":
    // --verbose: as verbose mode shows them, with each reading's figure and the whole explanation
    let verbose = argv.dropFirst().first == "--verbose"
    for (id, c) in Wording.samples() { print("[\(id)]"); print(Wording.text(c, verbose: verbose)) }
    // verbose mode's key readings, in place of the explanation, for every made-up card with Nerdy stuff
    if verbose {
        let now = Date()
        let made = Wording.nerdySamples(now: now).map { ($0.key, $0.value) } + Fixture.nerdyLiveSamples(now).compactMap { id, c in c.nerdy.map { (id, $0) } }
        for (id, n) in made.sorted(by: { $0.0 < $1.0 }) {
            print("[\(id), key readings]")
            for r in n.key() { print("  \(r.name): \(r.value)") }
            print("")
        }
    }
case "ranking":
    // every sample card's winner and options (see Ranking.swift); --write records them in GoldenRanking.swift
    let lines = Ranking.lines()
    if argv.dropFirst().first == "--write" {
        let explained = Ranking.explanationLines()
        do {
            try Ranking.source(lines).write(to: Ranking.file, atomically: true, encoding: .utf8)
            try Ranking.explanationsSource(explained).write(to: Ranking.explanationsFile, atomically: true, encoding: .utf8)
        } catch { print("coolhead: could not write the golden files: \(error.localizedDescription)"); exit(1) }
        print("Wrote \(lines.count) lines to \(Ranking.file.path) and \(explained.count) to \(Ranking.explanationsFile.path)")
    } else {
        for l in lines { print(l) }
    }
case "cards":
    if argv.dropFirst().first == "--why" {
        // every situation the samples and checks give Card.make, and the made-up overlaps, each varied in warmth,
        // battery, a game and the front app: each pattern of sentences in the "why" line, with examples
        var seen: [Situation] = []
        Card.observer = { seen.append($0) }
        _ = Wording.samples()
        _ = Fixture.runAll()
        Card.observer = nil
        seen += Fixture.overlaps().map(\.1)
        var patterns: [String: [String]] = [:]
        var missing: [String] = []
        var count = 0
        for s in seen {
            for warm in [false, true] { for battery in [nil, 30] as [Int?] { for game in [nil, "Lumen"] as [String?] {
                for front in [nil, s.e.appBundle] as [String?] {
                    let v = Situation(s.e, now: s.now, busySince: s.busySince, warm: warm, gameRunning: game, frontApp: front, battery: battery,
                                      syncFeed: s.syncFeed, agent: s.agent, backupFeed: s.backupFeed, disguise: s.disguise, background: s.background, apps: s.apps)
                    let (card, choice) = Ranker.choose(v)
                    count += 1
                    let line = "[\(choice.winner)] \(card.headline) | " + (choice.line ?? "(nothing to explain)")
                    for m in Decision.missing(card, id: choice.winner) where !missing.contains(m) { missing.append(m) }
                    if !(patterns[choice.pattern] ?? []).contains(line) { patterns[choice.pattern, default: []].append(line) }
                }
            } } }
        }
        print("\(seen.count) situations, \(count) variations, \(patterns.count) patterns\n")
        if !missing.isEmpty { print("## Missing facts (\(missing.count))"); for m in missing.sorted() { print("- " + m) }; print("") }
        for (p, lines) in patterns.sorted(by: { $0.key < $1.key }) {
            print("## \(p) (\(lines.count) distinct)")
            for l in lines { print("- " + l) }
            print("")
        }
    } else if argv.dropFirst().first == "--json" {
        let data = try JSONSerialization.data(withJSONObject: Ranker.list(), options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    } else {
        for line in Ranker.listText() { print(line) }
    }
case "overhead":
    // watches Cool Head's own programs, read from outside without touching them (see Overhead.swift); each line is
    // printed as it comes, so a CI log shows the watch going
    setvbuf(stdout, nil, _IOLBF, 0)
    var seconds = 300.0, chosen: String?, check = false, windows = false
    var rest = Array(argv.dropFirst())
    let overheadUsage = "Usage: coolhead overhead [--for <seconds>] [--app <path to Cool Head.app>] [--check] [--windows]"
    while !rest.isEmpty {
        let a = rest.removeFirst()
        if a == "--check" { check = true; continue }
        if a == "--windows" { windows = true; continue }
        guard ["--for", "--app"].contains(a), let v = rest.first else { print(overheadUsage); exit(2) }
        rest.removeFirst()
        if a == "--app" { chosen = Overhead.real(v) } else if let s = Double(v), s >= Overhead.every, s <= 7 * 86_400 { seconds = s } else {
            print("--for needs a number of seconds, from \(Int(Overhead.every)) to a week (604800)."); exit(2)
        }
    }
    let app: String
    if let chosen {
        guard Overhead.bundle(of: chosen + "/Contents/MacOS/Cool Head") != nil else { print("\(chosen) is not a Cool Head app."); exit(2) }
        guard Overhead.apps(Overhead.running()).contains(chosen) else { print("Cool Head is not running from \(chosen)."); exit(1) }
        app = chosen
    } else {
        let apps = Overhead.apps(Overhead.running())
        guard apps.count == 1 else {
            print(apps.isEmpty ? "Cool Head is not running." : "Several copies of Cool Head are running; choose one with --app:\n" + apps.map { "  " + $0 }.joined(separator: "\n"))
            exit(apps.isEmpty ? 1 : 2)
        }
        app = apps[0]
    }
    let length = seconds.truncatingRemainder(dividingBy: 60) == 0 ? Fmt.duration(seconds) : String(format: "%g seconds", seconds)
    // --windows: only list Cool Head's windows on screen now, and whether each counts as open
    if windows {
        let lines = Overhead.windowLines(Set(Overhead.running()[app] ?? []))
        print(lines.isEmpty ? "No window of Cool Head's is on screen." : lines.joined(separator: "\n"))
        exit(0)
    }
    print("Watching Cool Head at \(app) for \(length), reading it every \(Int(Overhead.every)) seconds.")
    var watch = Overhead.Watch()
    let began = ProcessInfo.processInfo.systemUptime
    func since() -> Double { ProcessInfo.processInfo.systemUptime - began }
    // whether a window was seen open since the reading before, this one included; a stretch counts as open if one was
    var seenOpen = false, pids: [pid_t] = [], said = 0
    while true {
        // the time of day first: a program started after it is in this reading's list or counts whole at the next
        let t = since(), wall = Date()
        pids = Overhead.running()[app] ?? []
        let openNow = Overhead.windowOpen(Set(pids))
        let chip = GPU.reading()
        let reading = Overhead.read(app: app, pids: pids, gpu: chip.connections, skipped: chip.skipped)
        watch.add(reading.parts, unread: reading.unread, unreadApp: reading.unreadApp, time: t, wall: wall, open: seenOpen || openNow)
        seenOpen = openNow
        if Int(t / 60) > said, let a = watch.averageClosed {
            said = Int(t / 60)
            print("  after \(Fmt.duration(t)): \(String(format: "%.2f%%", a * 100)) of one core on average with the panel closed")
        }
        // done, or Cool Head has quit, which the verdict says
        if t >= seconds || !watch.appAtEnd { break }
        while since() < t + Overhead.every {
            usleep(UInt32(min(Overhead.look, max(0.01, t + Overhead.every - since())) * 1_000_000))
            if Overhead.windowOpen(Set(pids)) { seenOpen = true }
        }
    }
    print("")
    for line in watch.lines { print(line) }
    print("Programs watched: " + (watch.appPIDs.sorted().map { "the app (pid \($0))" } + watch.otherPIDs.sorted().map { "\(Proc.path($0).map { ($0 as NSString).lastPathComponent } ?? "a helper") (pid \($0))" }).joined(separator: ", "))
    print("Not counted: programs Cool Head runs for a moment, such as ps, as Activity Monitor does not count them either.")
    for line in watch.verdict { print(line) }
    exit(check && !watch.passes ? 1 : 0)
case "size":
    // the built app and the packaged extension, as installed, beside the size limit (see Overhead+Size.swift)
    let parts = Array(argv.dropFirst())
    guard parts.count == 2 else { print("Usage: coolhead size <path to Cool Head.app> <path to the extension's zip>"); exit(2) }
    guard let app = Overhead.Size.appBytes(parts[0]) else { print("\(parts[0]) is not a Cool Head app (with Contents/MacOS/Cool Head), or part of it could not be read."); exit(1) }
    guard let zip = FileManager.default.contents(atPath: parts[1]), let ext = Overhead.Size.zipContents(zip) else {
        print("Could not read \(parts[1]) as Cool Head for Chrome's zip (a whole zip with its manifest.json)."); exit(1)
    }
    let report = Overhead.Size.Report(app: app, extensionInstalled: ext.bytes, extensionDownload: UInt64(zip.count))
    for line in report.lines { print(line) }
    exit(report.within ? 0 : 1)
case "selftest":
    // stopped part way (Control-C, a time limit, its terminal closed): end everything the checks started, then stop.
    // Each child leads a process group of its own, so the terminal's signal never reaches them, and they would run on.
    // A selftest killed outright (SIGKILL) can't do this; its guard (ParentGuard) ends them when the pipe to it closes
    _ = StartedGroups.shared      // starts the guard that ends the children if this is killed outright
    let stops: [DispatchSourceSignal] = [SIGINT, SIGTERM, SIGHUP].map { sig in
        signal(sig, SIG_IGN)
        let s = DispatchSource.makeSignalSource(signal: sig, queue: .global())
        s.setEventHandler { StartedGroups.shared.endAllNow(); _exit(128 + sig) }   // at once: the checks still run on the main thread
        s.resume()
        return s
    }
    let results = Fixture.runAll()
    stops.forEach { $0.cancel() }
    for (id, ok, note) in results { print("\(ok ? "pass" : "FAIL")  \(id)  \(note)") }
    let failed = results.filter { !$0.1 }.count
    print("\(results.count - failed) of \(results.count) passed")
    exit(failed == 0 ? 0 : 1)
default:
    print(usage)
}
