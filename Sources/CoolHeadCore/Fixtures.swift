import AppKit
import Foundation

/// Recorded examples and the card each should produce. `coolhead selftest` runs them; CI runs it on every pull request.
/// Add one with every catalogue entry or rule you change (see docs/DIAGNOSIS.md). A feature's own checks go in their
/// own file, Fixtures+<Feature>.swift, which the build lists in `suites` (see CONTRIBUTING.md).
public struct Fixture {
    public let id: String
    let evidence: Evidence
    let busyFor: TimeInterval
    let expectState: JobState
    let expectHeadline: String          // a phrase the headline must contain
    let expectAction: String?   // the start of the recommended fix's title

    /// Runs every example; returns (id, passed, what happened).
    /// Each feature's checks live in their own file, Fixtures+<Feature>.swift, as `<feature>Checks` and
    /// `<feature>Samples`. The build writes `suites` and `sampleSuites` from those file names (Plugins/Lists), so a new
    /// feature adds its file and nothing else.

    public static func runAll() -> [(String, Bool, String)] {
        let now = Date()
        // never offer to quit a language runtime: Homebrew's Python is an app bundle, and quitting it stops a job
        let py = Evidence.sample(name: "Python", path: "/opt/homebrew/Cellar/python@3.13/3.13.16/Frameworks/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python",
                                 args: ["python3", "job.py"], start: now, cores: 1)
        let chrome = Evidence.sample(name: "Google Chrome", path: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", start: now, cores: 1)
        let quit = [("never-quit-python", py.quittableApp == nil, "Python.app is not offered to quit"),
                    ("quit-real-app", chrome.quittableApp == "Google Chrome", "Google Chrome can be offered to quit")]
        // the shared case report must never carry anything private
        let secret = "/Users/alice/Secret Project"
        let leaky = Evidence(pid: 4242, name: "Python", path: "\(secret)/.venv/bin/python3",
                             args: ["python3", "\(secret)/run_payroll.py", "--token=abc123"], cwd: secret,
                             start: now.addingTimeInterval(-7200), mine: true, coresNow: 2, coresAverage: 2, performanceShare: 0.6,
                             memoryBytes: 2_000_000_000,
                             ancestors: [.init(pid: 4100, name: "zsh", path: "/bin/zsh", args: ["zsh", "-c", "cd '\(secret)' && ./go.sh"])],
                             writing: ["\(secret)/payroll-out.log"], locks: [.init(path: "\(secret)/.lock", note: "held by alice for payroll")],
                             progress: Progress(file: "\(secret)/payroll-out.log", line: "alice: 40/100 payslips", done: 40, total: 100,
                                                unit: "payslips", minutesLeft: nil, lineTime: now.addingTimeInterval(-5400)),
                             bytesWrittenDuringSample: 0, lastOutput: now.addingTimeInterval(-5400), lastLine: "alice: 40/100 payslips",
                             savesAsItGoes: false, workStart: now.addingTimeInterval(-7200))
        let leakyCard = Card.make(leaky, now: now, busySince: now.addingTimeInterval(-7200))
        let report = CaseReport.make(leaky, card: leakyCard, mac: MacState(), busySince: now.addingTimeInterval(-7200), now: now)
            + CaseReport.title(leaky, card: leakyCard)
        let found = ["alice", "Secret", "payroll", "payslips", "abc123", "go.sh", "4242", ".venv", "/Users"].filter { report.contains($0) }
        let mds = Evidence.sample(name: "mds_stores", path: "/System/Library/Frameworks/CoreServices.framework/Frameworks/Metadata.framework/Support/mds_stores",
                                  start: now, cores: 1)
        let mdsReport = CaseReport.make(mds, card: Card.make(mds, now: now), mac: MacState(), busySince: now, now: now)
        // the problem report's activity log names processes only as the case report would
        var leakyCardLive = LiveCard(id: "x", pid: 4242, card: leakyCard, details: leaky.lines())
        leakyCardLive.reportSubject = CaseReport.subject(leaky)
        let problem = ProblemReport.make(kind: ProblemReport.kinds[0], words: "",
                                         activity: [.init(t: now, text: "Card: \(leakyCardLive.reportSubject), cannot tell"),
                                                    .init(t: now, text: "Stop pressed for \(leakyCardLive.reportSubject): stopped")],
                                         cards: [leakyCardLive], mac: MacState(), now: now)
        let problemFound = ["alice", "Secret", "payroll", "payslips", "abc123", "go.sh", "4242", ".venv", "/Users"].filter { problem.contains($0) }
        let privacy = [("problem-report-leaks-nothing", problemFound.isEmpty, problemFound.isEmpty ? "no private detail in the problem report" : "leaked: \(problemFound)"),
                       ("case-report-leaks-nothing", found.isEmpty, found.isEmpty ? "no private detail in the report" : "leaked: \(found)"),
                       ("case-report-names-macos", mdsReport.contains("mds_stores (part of macOS)"), "macOS processes keep their name"),
                       // the report says what the card said, in the card's words
                       ("case-report-state-words", CaseReport.stateWords(.stalled) == "probably stuck" && CardTemplate.Verdict.probablyStuck.sentence.contains(CaseReport.stateWords(.stalled)), CaseReport.stateWords(.stalled)),
                       // the issue's title is the person's few words, tidied and kept short; the kind only when none were typed
                       ("problem-report-title", ProblemReport.title(kind: "Something else", summary: "  Chrome's limit\ndid not lift ") == "Problem: Chrome's limit did not lift"
                            && ProblemReport.title(kind: "Something else", summary: "") == "Problem: Something else"
                            && ProblemReport.title(kind: "x", summary: String(repeating: "word ", count: 20)).count <= "Problem: ".count + ProblemReport.summaryLimit
                            && ProblemReport.issueURL(title: ProblemReport.title(kind: "x", summary: "Menu icon stuck"), words: "", report: "")?.absoluteString.contains("title=Problem:%20Menu%20icon%20stuck") == true
                            // about a managed item: what Cool Head did, then what went wrong; Something else takes the few words
                            && ProblemReport.heldTitle(doing: "Chrome's memory limit", problem: ProblemReport.heldProblems[0], summary: "") == "Problem: Chrome's memory limit caused an app to crash or quit"
                            && ProblemReport.heldTitle(doing: "Chrome's memory limit", problem: "Did not help", summary: "") == "Problem: Chrome's memory limit did not help"
                            && ProblemReport.heldTitle(doing: "Chrome's memory limit", problem: "Something else", summary: "tabs blank") == "Problem: Chrome's memory limit: tabs blank",
                        ProblemReport.title(kind: "Something else", summary: "  Chrome's limit\ndid not lift "))]
        // review of 15 November 2026: each finding that was fixed keeps a check here
        var review: [(String, Bool, String)] = []
        // F2: a job whose progress line is old but which is writing now is working, not stuck
        let saving = Evidence(pid: 1, name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model",
                              start: now.addingTimeInterval(-4 * 3600), mine: true, coresNow: 1, coresAverage: 1, performanceShare: nil,
                              memoryBytes: 0, ancestors: [], writing: ["/Users/x/Model/train.log", "/Users/x/Model/checkpoint.bin"], locks: [],
                              progress: Progress(file: "/Users/x/Model/train.log", line: "500/500 epochs done", done: 500, total: 500,
                                                 unit: "epochs", minutesLeft: nil, lineTime: now.addingTimeInterval(-7200)),
                              bytesWrittenDuringSample: 50_000_000, lastOutput: now, lastLine: nil, savesAsItGoes: false, workStart: nil)
        let sc = Card.make(saving, now: now, busySince: now.addingTimeInterval(-7200))
        review.append(("F2-writing-is-not-stuck", sc.state == .working, "a job saving its result is \(sc.state.rawValue)"))
        // F5: dates and battery figures are not progress
        let date = Progress.parse("11/15/2026 10:00:01 server started", file: "", time: now)
        let battery = Progress.parse("Battery 38% · Mac using 21 W", file: "", time: now)
        let real = Progress.parse("25600/26512 passages, 178.4 min, about 6 min left", file: "", time: now)
        review.append(("F5-dates-and-battery-not-progress", date == nil && battery == nil && real?.fraction != nil,
                       "date \(date == nil ? "ignored" : "misread"), battery \(battery == nil ? "ignored" : "misread"), real progress \(real?.fraction != nil ? "read" : "missed")"))
        // F6: never Stop for macOS's own programs or an app's main program
        let login = Evidence.sample(name: "loginwindow", path: "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
                                    start: now.addingTimeInterval(-86400), cores: 1)
        let xcode = Evidence.sample(name: "Xcode", path: "/Applications/Xcode.app/Contents/MacOS/Xcode", start: now.addingTimeInterval(-86400), cores: 1)
        let noStop = [login, xcode].allSatisfy { !Card.make($0, now: now, busySince: now.addingTimeInterval(-7200)).fixes.contains { $0.kind == .stop } }
        review.append(("F6-no-stop-for-macos-or-apps", noStop, "loginwindow and Xcode are not offered Stop"))
        // F7: Quit only for an app's own main program, not a helper inside another app
        let helper = Evidence.sample(name: "Simulator", path: "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app/Contents/MacOS/Simulator",
                                     start: now, cores: 1)
        review.append(("F7-quit-only-main-programs", helper.quittableBundle == nil && xcode.quittableBundle == "/Applications/Xcode.app",
                       "a helper inside Xcode cannot be quit as Xcode"))
        // F18: a catalogue name only counts for macOS's own copy
        review.append(("F18-name-needs-macos-path", Pattern.match(name: "bird", path: "/Users/x/bin/bird", pid: 99999) == nil
                       && Pattern.match(name: "bird", path: "/System/Library/PrivateFrameworks/CloudDocsDaemon.framework/Versions/A/Support/bird", pid: 99999) != nil,
                       "someone's own program called bird is not taken for iCloud"))
        // F22: secrets in command lines are hidden
        let shown = Redact.args(["tool", "--token=abc123", "--password", "hunter2", "https://me:pw123@example.com/x"]).joined(separator: " ")
        review.append(("F22-secrets-hidden", !shown.contains("abc123") && !shown.contains("hunter2") && !shown.contains("pw123"), shown))
        // memory advice: grouping and options with their risks
        let chromeHelper = MemoryAdvice.group(pid: 10, path: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", args: [], footprint: 300)
        let pyJob = MemoryAdvice.group(pid: 11, path: "/opt/homebrew/Cellar/python@3.13/3.13.16/Frameworks/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python", args: ["python3", "index.py"], footprint: 300)
        review.append(("memory-groups", chromeHelper?.key == "/Applications/Google Chrome.app" && chromeHelper?.kind == .browser && pyJob?.kind == .job,
                       "Chrome's helpers count as Chrome; a Python script counts as a job"))
        var tight = MacState(); tight.memoryPressure = "warning"; tight.swapUsedMB = 1500; tight.swapTotalMB = 3000
        let browserCard = MemoryAdvice.card([MemGroup(key: "c", name: "Google Chrome", kind: .browser, bundle: "/Applications/Google Chrome.app", bytes: 5_500_000_000, count: 41)], mac: tight, now: now, tabMemoryOn: false)
        // closing the heaviest tabs is recommended: with Limit Chrome retired (it did nothing, see ChromeLimit) there's no
        // one-click option for Chrome's memory that keeps the tabs, and Restart is never recommended (see BrowserRestart)
        review.append(("memory-browser", browserCard.recommended?.id == "tabs"
                       && browserCard.betterThanRecommended.isEmpty
                       && browserCard.fixes.contains { $0.kind == .quitApp("/Applications/Google Chrome.app") && $0.consequence.contains("closes all its tabs") }
                       && browserCard.headline.contains("Google Chrome uses the most, 5.1 GB"), browserCard.headline))
        // Chrome's memory limit, retired: Chrome only applies it when an organization manages the Mac (see
        // ChromeLimit), so it's no longer offered, for Chrome first or second, and what an earlier Cool Head wrote is
        // removed, only when Cool Head wrote it. Written and removed for real on a scratch settings domain, never on
        // Chrome's.
        let chromeGroup = [MemGroup(key: "c", name: "Google Chrome", kind: .browser, bundle: "/Applications/Google Chrome.app", bytes: 5_500_000_000, count: 41)]
        let driveFirst = MemoryAdvice.card([MemGroup(key: "g", name: "Google Drive", kind: .app, bundle: "/Applications/Google Drive.app", bytes: 4_700_000_000, count: 3)]
                                           + chromeGroup, mac: tight, now: now, tabMemoryOn: false)
        let noLimit = ![browserCard, driveFirst].contains { $0.fixes.contains { $0.title.hasPrefix("Limit Chrome") } }
            && !browserCard.explanation.contains("limit")
        let scratch = "io.github.thephildiamond.coolhead.selftest-chrome", scratchMark = "selftestChromeLimitMB"
        _ = ChromeLimit.remove(domain: scratch, marker: scratchMark)
        let earlier = ChromeLimit.writeAsEarlierVersions(4096, domain: scratch, marker: scratchMark)
        let didRemove = ChromeLimit.remove(domain: scratch, marker: scratchMark)
        let gone = ChromeLimit.keys.allSatisfy { ChromeLimit.value($0, scratch) == nil } && UserDefaults.standard.integer(forKey: scratchMark) == 0
        // someone else's setting: not Cool Head's, so never removed
        CFPreferencesSetAppValue("MemorySaverModeSavings" as CFString, 1 as CFNumber, scratch as CFString); CFPreferencesAppSynchronize(scratch as CFString)
        let leftAlone = ChromeLimit.status(domain: scratch, marker: scratchMark) == .notSet && !ChromeLimit.remove(domain: scratch, marker: scratchMark)
            && (ChromeLimit.value("MemorySaverModeSavings", scratch) as? Int) == 1
        CFPreferencesSetAppValue("MemorySaverModeSavings" as CFString, nil, scratch as CFString); CFPreferencesAppSynchronize(scratch as CFString)
        review.append(("chrome-limit-retired", noLimit && earlier && didRemove && gone && leftAlone,
                       "not offered \(noLimit); an earlier version's settings written \(earlier), removed \(didRemove), all gone \(gone); others' settings left alone \(leftAlone)"))
        // Show each tab's memory: offered on Chrome's card until Chrome's own setting is on, read from Local State
        func hover(_ json: String) -> Bool? { ChromeHoverMemory.isOn(Data(json.utf8)) }
        let reads = [hover(#"{"browser":{"hovercard":{"memory_usage_enabled":true}}}"#), hover(#"{"browser":{"hovercard":{"memory_usage_enabled":false}}}"#),
                     hover(#"{"browser":{}}"#), hover("not json")]
        let tabMemory = { (on: Bool) in MemoryAdvice.card(chromeGroup, mac: tight, now: now, tabMemoryOn: on).fixes.first { $0.id == "tabmemory" } }
        let edgeTabMemory = card("Microsoft Edge").fixes.contains { $0.id == "tabmemory" }
        review.append(("chrome-tab-memory", reads == [true, false, true, nil] && tabMemory(false)?.kind == .openPage("/Applications/Google Chrome.app", "chrome://settings/appearance")
                       && tabMemory(true) == nil && !edgeTabMemory && ChromeHoverMemory.read(path: "/nonexistent/Local State") == nil,
                       "on, off, older Chrome, unreadable: \(reads.map { $0.map(String.init) ?? "nil" }); offered when off \(tabMemory(false) != nil); when on \(tabMemory(true) != nil); Edge \(edgeTabMemory)"))

        // a sync app using the most memory: quitting loses nothing, so it says so, and Pause syncing is there too
        // (noticed in the Chrome limit test, 15 November 2026: "Quit Google Drive" said "It'll ask to save first")
        let driveQuit = driveFirst.fixes.first { $0.id == "quit" }
        let drivePause = driveFirst.fixes.contains { if case .pauseSync = $0.kind { return true }; return false }
        review.append(("memory-sync-app", driveQuit?.title == "Quit Google Drive" && driveQuit?.recommended == true
                       && driveQuit?.consequence.contains("Nothing is lost") == true && drivePause,
                       "\(driveQuit?.title ?? "no quit"): \(driveQuit?.consequence ?? ""); Pause syncing offered \(drivePause)"))
        // Restart Chrome, keeping your tabs: offered for Chromium browsers among the three biggest, never recommended,
        // right before Quit (both Caution, ordered by impact), with what doesn't come back said plainly
        let restartFix = browserCard.fixes.first { $0.id == "restart" }
        let browserOrder = browserCard.fixes.map(\.id).joined(separator: " ")
        let driveOrder = driveFirst.fixes.map(\.id).joined(separator: " ")
        func card(_ name: String) -> Card {
            MemoryAdvice.card([MemGroup(key: name, name: name, kind: .browser, bundle: "/Applications/\(name).app", bytes: 5_500_000_000, count: 41)], mac: tight, now: now, tabMemoryOn: false)
        }
        let edgeRestart = card("Microsoft Edge").fixes.first { $0.id == "restart" }
        let notChromium = ["Safari", "Firefox", "Arc", "Opera"].filter { card($0).fixes.contains { $0.id == "restart" } }
        let restartCard = restartFix?.title == "Restart Google Chrome and keep your tabs"
            && restartFix?.kind == .restartBrowser("/Applications/Google Chrome.app") && restartFix?.recommended == false
            && restartFix?.consequence == "This closes and opens it again, to free memory it built up. Your tabs open again. Incognito windows, unsent typing, and downloads in progress do not."
            && browserOrder == "tabs restart quit saver tabmemory" && driveOrder == "quit restart quit2 pause"
            && edgeRestart?.consequence.contains("InPrivate windows") == true && notChromium.isEmpty
            && BrowserRestart.note(.stillOpen, name: "Google Chrome").text.contains("so it was not reopened") && BrowserRestart.note(.stillOpen, name: "Google Chrome").failed
            && !BrowserRestart.note(.restarted(seconds: 3), name: "Google Chrome").failed
        review.append(("restart-browser-option", restartCard, "Chrome first: \(browserOrder); Chrome second: \(driveOrder); Edge \(edgeRestart != nil); offered for others \(notChromium)"))
        let dockerCard = MemoryAdvice.card([MemGroup(key: "d", name: "Docker", kind: .app, bundle: "/Applications/Docker.app", bytes: 4_000_000_000, count: 3)], mac: tight, now: now)
        let dockerQuit = dockerCard.fixes.first { $0.id == "quit" }
        review.append(("memory-app-risk", dockerQuit?.consequence.contains("stops all containers") == true && dockerQuit?.recommended == false,
                       "Quit Docker says it stops every container, and is not recommended"))
        var jobGroup = MemGroup(key: "job-1", name: "job", kind: .job, bundle: nil, bytes: 3_000_000_000, count: 1)
        jobGroup.evidence = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "index.py"], cwd: "/Users/x/Archive",
                                            start: now.addingTimeInterval(-3 * 3600), cores: 4)
        let jobCard = MemoryAdvice.card([jobGroup], mac: tight, now: now)
        // the job's size is in the headline, so Stop it says only what it costs
        review.append(("memory-job-stop", jobCard.headline.contains("uses the most, 2.8 GB") && jobCard.fixes.contains { $0.kind == .stop && !$0.consequence.contains("GB") && $0.consequence.contains("lose up to") },
                       "a memory-heavy job can be stopped, with what it costs; its size is the headline's"))
        // each figure once on the memory cards: the headline's size isn't said again by an option or the explanation, and
        // another app's Quit carries its own figure in its title. A text check over the sample cards: two different
        // figures that round alike would show as one, and a repeat that rounds apart wouldn't (stage 5 is the gate)
        var repeated: [String] = []
        for (id, c) in Wording.samples() where id.hasPrefix("memory-") {
            let figures = Fixture.memoryFigures(c.headline)
            for f in c.fixes { for g in Fixture.memoryFigures(f.title + " " + f.consequence) where figures.contains(g) { repeated.append("\(id) \(f.id) \(g)") } }
            for g in Fixture.memoryFigures(c.explanation) where figures.contains(g) { repeated.append("\(id) explanation \(g)") }
        }
        let slackCard = MemoryAdvice.card([MemGroup(key: "n", name: "node", kind: .other, bundle: nil, bytes: 3_000_000_000, count: 1),
                                           MemGroup(key: "/Applications/Slack.app", name: "Slack", kind: .app, bundle: "/Applications/Slack.app", bytes: 1_200_000_000, count: 1)],
                                          mac: tight, now: now)
        let quit2 = slackCard.fixes.first { $0.id == "quit2" }
        review.append(("memory-figure-once", repeated.isEmpty && quit2?.title == "Quit Slack instead to free 1.1 GB" && quit2?.consequence.contains("GB") == false,
                       repeated.isEmpty ? "\(quit2?.title ?? "no quit2"): \(quit2?.consequence ?? "")" : repeated.joined(separator: "; ")))
        // each figure once on the busy cards: how hard, how long, and since when are the headline's, and aren't said again
        // lower down (a text check over the sample cards, like memory-figure-once; stage 5 is the gate)
        let busyIDs = ["job-stalled", "job-no-signs", "job-unknown-warm-on-battery-during-a-game", "job-with-progress", "intel-app-27",
                       "browser-tab", "chrome-tab", "chrome-tab-in-front-warm", "chrome-extension", "chrome-graphics", "safari-tab",
                       "web-page-drawing", "web-page-in-app", "macos-service-for-app", "macos-unknown-normal-priority", "cap-half",
                       "job-just-started", "hang-not-responding-new", "hang-not-responding-settled"]
        let samples = Dictionary(Wording.samples().map { ($0.0, $0.1) }, uniquingKeysWith: { a, _ in a })
        var busyRepeats: [String] = busyIDs.filter { samples[$0] == nil }.map { "\($0) missing" }
        for id in busyIDs { if let c = samples[id] {
            let head = Fixture.busyFigures(c.headline)
            for g in Fixture.busyFigures(c.explanation + " " + c.fixes.map { $0.title + " " + $0.consequence }.joined(separator: " ")) where head.contains(g) {
                busyRepeats.append("\(id) \(g)")
            }
        } }
        func stopOf(_ id: String) -> String? { samples[id]?.fixes.first { $0.kind == .stop }?.consequence }
        // a job whose work began before its busy streak: what's at stake isn't the headline's time, so it's said in full
        let olderWork = Card.make(Evidence.sample(name: "node", path: "/opt/homebrew/bin/node", args: ["node", "server.js"], cwd: "/Users/x/Site",
                                                  start: now.addingTimeInterval(-3 * 3600), cores: 1.2), now: now, busySince: now.addingTimeInterval(-3600))
        let busyWords = samples["job-stalled"]?.explanation == "" && stopOf("job-stalled")?.hasPrefix("You lose no work from after ") == true
            && stopOf("job-no-signs") == "Use this only if you know what it is. You may lose the work it did."
            && olderWork.fixes.first { $0.kind == .stop }?.consequence == "Use this only if you know what it is. You may lose up to 3 hours of its work."
            && samples["job-with-progress"]?.explanation.hasPrefix("Its own log reports this.") == true
            && samples["job-just-started"].map { $0.headline.hasPrefix("train.py started at ") && $0.headline.hasSuffix(". Wait a few minutes.") } == true
            && samples["hang-not-responding-new"]?.headline == "Foo is not responding."      // a verdict that stands on its own
        review.append(("busy-figure-once", busyRepeats.isEmpty && busyWords,
                       busyRepeats.isEmpty ? "stalled: \(stopOf("job-stalled") ?? "-"); no signs: \(stopOf("job-no-signs") ?? "-"); older work: \(olderWork.fixes.first { $0.kind == .stop }?.consequence ?? "-")"
                                           : busyRepeats.joined(separator: "; ")))
        // the card template (docs/BRAND.md, Card template; docs/CARD-TEMPLATE.md): every sample card is written
        // from its slots, its headline is the template's, and its words keep the rules (no negative contractions, no present
        // perfect, no idioms, one word for each idea, options that start with This or a fixed phrase)
        var templateProblems: [String] = []
        for (id, c) in samples.sorted(by: { $0.key < $1.key }) {
            guard let t = c.template else { templateProblems.append("\(id): not from the template"); continue }
            if c.headline != t.headline { templateProblems.append("\(id): headline is not the template's") }
            templateProblems += CardTemplate.problems(c).map { "\(id) \($0)" }
        }
        // the terms footer: a card that says memory or storage brings up their definition, once however many cards do;
        // one that says neither doesn't; a card never carries it itself (CardTemplate.problems)
        let memoryCard = samples["memory-chrome"], warmBattery = samples["hardware-battery-warm"]
        let storageOnly = Card(state: .working, headline: "Your storage is nearly full.", explanation: "", fixes: [])
        let memoryOnly = Card(state: .working, headline: "Pages uses a lot of memory.", explanation: "", fixes: [])
        let defined = { (cs: [Card]) in CardTemplate.terms(for: cs).map(\.id) }
        let termsOK = memoryCard.map { defined([$0]) == ["memory-storage"] } == true && warmBattery.map { defined([$0]).isEmpty } == true
            && defined([storageOnly]) == ["memory-storage"] && defined([memoryOnly]) == ["memory-storage"]
            && defined([memoryOnly, storageOnly] + (memoryCard.map { [$0] } ?? [])) == ["memory-storage"]
            && samples.values.allSatisfy { c in (CardTemplate.text(c).range(of: #"\b(?:[Mm]emory|[Ss]torage)\b"#, options: .regularExpression) != nil) == !defined([c]).isEmpty }
        review.append(("terms-footer", termsOK, "\(samples.values.filter { !defined([$0]).isEmpty }.count) sample cards bring up: \(CardTemplate.terms.map(\.definition).joined(separator: " "))"))
        // and on inputs the samples don't cover (an independent review's counterexamples): every catalogue entry, calm and
        // long; hangs with programs waiting on them; the memory card with every note at once and storage nearly full; an
        // extra, a rule line, and the CPU limit added to a card; a crash loop that stopped across midnight. The same rules,
        // and each card from the template.
        let (varied, unmatched) = Fixture.variedCards(now, samples: samples)
        for (name, c) in varied {
            guard let t = c.template else { templateProblems.append("\(name): not from the template"); continue }
            if c.headline != t.headline { templateProblems.append("\(name): headline is not the template's") }
            if c.explanation.hasPrefix(" ") { templateProblems.append("\(name): explanation starts with a space") }
            templateProblems += CardTemplate.problems(c).map { "\(name) \($0)" }
        }
        review.append(("card-template", templateProblems.isEmpty && unmatched.isEmpty,
                       templateProblems.isEmpty && unmatched.isEmpty ? "all \(samples.count) sample cards and \(varied.count) varied ones from the template, words kept" : (templateProblems + unmatched.map { "unmatched catalogue entry \($0)" }).joined(separator: "; ")))
        // No warning offers only "wait". Every card that needs a look must have an option that does something (stop,
        // slow, quit, look up, or share).
        func actionable(_ c: Card) -> Bool {
            c.fixes.contains { f in
                switch f.kind { case .wait, .guide: return false; default: return true }      // showing how isn't doing
            }
        }
        let warnings = all(now).map { f in Card.make(f.evidence, now: now, busySince: now.addingTimeInterval(-f.busyFor)) }
            .filter { $0.state == .stalled || $0.state == .unknown } + [browserCard, dockerCard, jobCard,
            MemoryAdvice.card([MemGroup(key: "m", name: "WindowServer", kind: .macOS, bundle: nil, bytes: 3_000_000_000, count: 1)], mac: tight, now: now)]
        let bare = warnings.filter { !actionable($0) }.map(\.headline)
        review.append(("no-warning-only-waits", bare.isEmpty, bare.isEmpty ? "all \(warnings.count) warnings have a real option" : "only wait: \(bare)"))
        // waiting on a card hides it until its time unless it gets worse: a "needs a look" card that becomes
        // "stuck" (or tight memory that becomes critical) outranks what was waited on
        let unknownCard = LiveCard(id: "1-unknown", pid: 1, card: Card(state: .unknown, headline: "", explanation: "", fixes: []), details: [])
        let stuckCard = LiveCard(id: "1-stalled", pid: 1, card: Card(state: .stalled, headline: "", explanation: "", fixes: []), details: [])
        let memWarn = LiveCard(id: "memory-warning", pid: nil, card: Card(state: .unknown, headline: "", explanation: "", fixes: []), details: [])
        let memCrit = LiveCard(id: "memory-critical", pid: nil, card: Card(state: .unknown, headline: "", explanation: "", fixes: []), details: [])
        review.append(("wait-returns-only-if-worse", unknownCard.severity == 1 && stuckCard.severity == 2 && memWarn.severity == 1 && memCrit.severity == 2
                       && unknownCard.cause == stuckCard.cause, "waited at 1; returns at 2 for the same cause"))
        // A warm Mac isn't shown as green: what adds to the heat is flagged. A busy job on a warm Mac says it's adding
        // heat, offers running it cooler, and counts as a heat cause (severity 1), so the badge is yellow; the same job
        // on a cool Mac stays calm (severity 0).
        let job = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "export.py"], cwd: "/Users/x/Photos",
                                  start: now.addingTimeInterval(-2 * 3600), cores: 2)
        let warmCard = Card.make(job, now: now, busySince: now.addingTimeInterval(-3600), warm: true)
        let coolCard = Card.make(job, now: now, busySince: now.addingTimeInterval(-3600), warm: false)
        let working = Card(state: .working, headline: "", explanation: "", fixes: [])
        var warmLive = LiveCard(id: "2-working", pid: 2, card: working, details: [])
        warmLive.heatCause = true
        let coolLive = LiveCard(id: "2-working", pid: 2, card: working, details: [])
        review.append(("heat-flags-causes", warmCard.explanation.contains("adds heat") && !coolCard.explanation.contains("heat")
                       && warmCard.fixes.contains { $0.kind == .cooler } && warmLive.severity == 1 && coolLive.severity == 0,
                       warmCard.explanation))
        // The option order: risky options are labelled, not moved, so the options stay grouped by who does them and
        // ordered by impact, which is more intuitive and consistent. Recommended first, and a task for you gives way to
        // a safe one-click option (One Click First); then by result (fixes the cause, eases, informs); at equal result,
        // Caution after the rest; then the older ranking. Waiting is not in the list (a clock instead).
        let shuffled = Card(state: .unknown, headline: "", explanation: "", fixes: [
            Fix(id: "share", title: "", consequence: "", kind: .share),
            Fix(id: "stop", title: "", consequence: "", kind: .stop),
            Fix(id: "wait", title: "", consequence: "", kind: .wait(now)),
            Fix(id: "quit", title: "", consequence: "", kind: .quitApp("/Applications/X.app")),
            Fix(id: "lookup", title: "", consequence: "", kind: .lookUp("x"), recommended: true),
            Fix(id: "cooler", title: "", consequence: "", kind: .cooler),
            Fix(id: "find", title: "", consequence: "", kind: .guide([]))])
        let order = shuffled.fixes.map(\.id).joined(separator: " ")
        let everyCard = all(now).map { f in Card.make(f.evidence, now: now, busySince: now.addingTimeInterval(-f.busyFor), warm: true) }
        let allSorted = everyCard.allSatisfy { c in
            let keys = c.fixes.map { [$0.recommended ? 0 : 1, -$0.result.rawValue, $0.caution ? 1 : 0, Card.rank($0)] }
            return keys == keys.sorted { $0.lexicographicallyPrecedes($1) } && !c.fixes.contains { if case .wait = $0.kind { return true }; return false }
                && c.fixes.filter(\.recommended).count <= 1 }
        review.append(("option-order", order == "cooler quit stop find lookup share" && allSorted, order))
        // Games are protected: a game is calm and never offered Run it cooler; while warm it recommends lower settings;
        // quitting warns about unsaved progress; other busy work is offered to run cooler
        let game = Evidence.sample(name: "BloonsTD6", path: "/Users/x/Library/Application Support/Steam/steamapps/common/BloonsTD6/BloonsTD6.app/Contents/MacOS/BloonsTD6",
                                   start: now.addingTimeInterval(-2 * 3600), cores: 0.6)
        let gameCalm = Card.make(game, now: now, busySince: now.addingTimeInterval(-7200))
        let gameWarm = Card.make(game, now: now, busySince: now.addingTimeInterval(-7200), warm: true)
        let rival = Card.make(job, now: now, busySince: now.addingTimeInterval(-3600), gameRunning: "BloonsTD6")
        review.append(("games-are-protected", gameCalm.state == .working && gameCalm.headline.contains("is a game") && gameCalm.recommended == nil
                       && !gameWarm.fixes.contains { $0.kind == .cooler } && gameWarm.recommended?.id == "settings"
                       && gameWarm.fixes.contains { $0.kind == .quitApp("/Users/x/Library/Application Support/Steam/steamapps/common/BloonsTD6/BloonsTD6.app") && $0.consequence.contains("Save your game") }
                       && rival.fixes.first { $0.kind == .cooler }?.consequence.contains("lets BloonsTD6 run faster") == true
                       && rival.explanation.contains("slows BloonsTD6"),
                       rival.explanation))
        // Chrome without quitting: a tab, an extension, and the graphics process are told apart by their launch
        // arguments; a tab in the background is slowed, a tab in the browser you're using gets Energy Saver instead;
        // Close just that tab comes before Quit; the graphics process is never slowed
        let chromeApp = "/Applications/Google Chrome.app"
        let tabExe = chromeApp + "/Contents/Frameworks/Google Chrome Framework.framework/Versions/157.0.8103.51/Helpers/Google Chrome Helper (Aperitif Renderer).app/Contents/MacOS/Google Chrome Helper (Aperitif Renderer)"
        let tabE = Evidence.sample(name: "Google Chrome Helper (Aperitif Renderer)", path: tabExe, args: [tabExe, "--type=renderer", "--renderer-client-id=5"], start: now.addingTimeInterval(-3600), cores: 1.5)
        let extE = Evidence.sample(name: "Google Chrome Helper (Aperitif Renderer)", path: tabExe, args: [tabExe, "--type=renderer", "--extension-process"], start: now.addingTimeInterval(-3600), cores: 0.8)
        let gpuE = Evidence.sample(name: "Google Chrome Helper (Aperitif)", path: tabExe, args: [tabExe, "--type=gpu-process"], start: now.addingTimeInterval(-3600), cores: 0.9)
        let busy10 = now.addingTimeInterval(-600)
        let tabBack = Card.make(tabE, now: now, busySince: busy10)
        let tabFront = Card.make(tabE, now: now, busySince: busy10, frontApp: chromeApp)
        let extCard = Card.make(extE, now: now, busySince: busy10)
        let gpuCard = Card.make(gpuE, now: now, busySince: busy10)
        func ids(_ c: Card) -> String { c.fixes.map(\.id).joined(separator: " ") }
        let stopTitle = tabBack.fixes.first { (f: Fix) in f.kind == Fix.Kind.stop }?.title
        // how hard it's working is the headline's, and only there
        let c1 = tabBack.headline.hasPrefix("A Google Chrome tab is still working hard after ") && tabBack.explanation == "Only Google Chrome knows which tab."
            && tabBack.recommended?.title == "Run this tab cooler"
        let c2 = tabFront.recommended?.title == "Turn on Energy Saver"
        let c3 = tabBack.fixes.contains { $0.kind == Fix.Kind.openPage(chromeApp, "chrome://settings/performance") }
        let c4 = ids(tabBack).contains("closetab quit") && ids(extCard).hasSuffix("stopext quit") && stopTitle == "Close just that tab"
        // One Click First: the extension is run cooler; turning it off, which fixes the cause, is a task tagged as better
        let c5 = extCard.recommended?.kind == Fix.Kind.cooler
            && extCard.betterThanRecommended.contains { $0.kind == Fix.Kind.openPage(chromeApp, "chrome://extensions") } && extCard.headline.contains("extension")
        let c6 = gpuCard.recommended?.title == "Turn on Energy Saver" && !gpuCard.fixes.contains { $0.kind == Fix.Kind.cooler }
        let chromeOK = c1 && c2 && c3 && c4 && c5 && c6 && Card.subject(tabE) == "Google Chrome tab"
        review.append(("chrome-without-quitting", chromeOK, "background tab: \(ids(tabBack)); in front: \(tabFront.recommended?.title ?? "none"); extension: \(ids(extCard)); graphics: \(ids(gpuCard))"))
        let gd = Evidence.sample(name: "Google Drive", path: "/Applications/Google Drive.app/Contents/MacOS/Google Drive",
                                 args: ["/Applications/Google Drive.app/Contents/MacOS/Google Drive", "--single_process"],
                                 start: now.addingTimeInterval(-3 * 3600), cores: 2)
        // Battery: on battery, a heavy job (a script or tool, never an app) recommends Run it cooler and says it's draining
        // the battery; plugged in, it doesn't
        let heavy = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "export.py"], cwd: "/Users/x/Photos",
                                    start: now.addingTimeInterval(-2 * 3600), cores: 2)
        let steady = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "index.py"], cwd: "/Users/x/Notes",
                                     start: now.addingTimeInterval(-2 * 3600), cores: 1.2)
        let min15 = now.addingTimeInterval(-900), hour = now.addingTimeInterval(-3600)
        func drains(_ c: Card) -> Bool { c.drainsBattery && c.recommended?.kind == Fix.Kind.cooler && c.explanation.contains("uses a lot of battery power") }
        // Above 50% battery, only the really hungry or long-running are; below it, any steady load
        let hungryAt80 = Card.make(heavy, now: now, busySince: min15, battery: 80)          // 2 cores, 15 minutes: yes
        let steadyAt80 = Card.make(steady, now: now, busySince: min15, battery: 80)         // 1.2 cores, 15 minutes: no
        let longAt80 = Card.make(steady, now: now, busySince: hour, battery: 80)            // 1.2 cores, an hour: yes
        let steadyAt40 = Card.make(steady, now: now, busySince: min15, battery: 40)         // below half: yes
        let plugged = Card.make(heavy, now: now, busySince: min15)
        let appMain = Evidence.sample(name: "Xcode", path: "/Applications/Xcode.app/Contents/MacOS/Xcode", start: now.addingTimeInterval(-7200), cores: 2)
        let appOnBat = Card.make(appMain, now: now, busySince: min15, battery: 30)
        let gdBat = Card.make(gd, now: now, busySince: min15, battery: 40)
        // a sync app on battery: Run it cooler (one click) is recommended, and Pause syncing is still offered
        let syncKind = gdBat.recommended?.kind == Fix.Kind.cooler && gdBat.fixes.contains { if case .pauseSync = $0.kind { return true }; return false }
        let batteryLimits = drains(hungryAt80) && !drains(steadyAt80) && !steadyAt80.drainsBattery && drains(longAt80) && drains(steadyAt40)
        let batteryOK = batteryLimits && !plugged.drainsBattery && !plugged.explanation.contains("battery")
            && !appOnBat.drainsBattery && !appOnBat.explanation.contains("battery") && syncKind
        review.append(("battery-slows-jobs", batteryOK, "hungry at 80%: \(drains(hungryAt80)), steady at 80%: \(drains(steadyAt80)), long at 80%: \(drains(longAt80)), steady at 40%: \(drains(steadyAt40))"))
        // a job a unit froze: listed, then let go for real as Cool Head starts or quits, with nothing left on the list
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["20"]
        if Fixture.start(sleeper) {
            let spid = sleeper.processIdentifier
            usleep(200_000)
            let pw = Watcher()
            let lc = LiveCard(id: "p", pid: spid, start: Proc.bsd(spid)?.start, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            let paused = { let held = pw.hold(lc) { kill($0, SIGSTOP); usleep(150_000); return true }; return held && pw.pausedJobs.contains { $0.pid == spid } }() && Proc.bsd(spid)?.stopped == true
            pw.resumeAllPaused(why: "selftest")
            usleep(100_000)
            let resumed = Proc.bsd(spid)?.stopped == false && pw.pausedJobs.isEmpty
            Fixture.end(sleeper)
            review.append(("pause-and-resume", paused && resumed, "paused \(paused), resumed \(resumed)"))
        }
        // Trust: a trusted item is calm, but flagged anyway if it looks stuck, the Mac is hot, or it has been busy
        // nonstop for 8 hours, so nothing is hidden indefinitely
        let scriptJob = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "export.py"], cwd: "/Users/x/Photos",
                                        start: now.addingTimeInterval(-3600), cores: 2)
        let fooHelper = Evidence.sample(name: "Foo Helper", path: "/Applications/Foo.app/Contents/Frameworks/Foo Helper.app/Contents/MacOS/Foo Helper",
                                     start: now, cores: 1)
        let system = Evidence.sample(name: "mds_stores", path: "/System/Library/Frameworks/CoreServices.framework/mds_stores", start: now, cores: 1)
        let keys = Trust.key(scriptJob) == "script:/Users/x/Photos/export.py" && Trust.key(fooHelper) == "app:/Applications/Foo.app" && Trust.key(system) == nil
        let limits = Trust.overLimit(state: .working, thermal: "fair", busyFor: 3600) == nil
            && Trust.overLimit(state: .unknown, thermal: "nominal", busyFor: 7 * 3600) == nil
            && Trust.overLimit(state: .stalled, thermal: "nominal", busyFor: 60) == "it is probably stuck"
            && Trust.overLimit(state: .working, thermal: "serious", busyFor: 60) == "your Mac is hot"
            && Trust.overLimit(state: .working, thermal: "nominal", busyFor: 9 * 3600) == "it is busy past the limit for trusted programs"
        var calm = LiveCard(id: "3-unknown", pid: 3, card: Card(state: .unknown, headline: "", explanation: "", fixes: []), details: [])
        calm.trusted = true
        review.append(("trust-has-limits", keys && limits && !calm.needsLook && calm.severity == 0,
                       "keys \(keys), limits \(limits), trusted card calm \(!calm.needsLook)"))
        // Run it cooler, for real, on a child process of our own (problem report, 15 November 2026: it said "macOS
        // didn't apply it" because getpriority can't report the setting; it is confirmed by scheduling priority now)
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["20"]
        if Fixture.start(child) {
            let cpid = child.processIdentifier
            usleep(200_000)
            let lc = LiveCard(id: "t", pid: cpid, start: Proc.bsd(cpid)?.start, card: Card(state: .working, headline: "", explanation: "", fixes: []), details: [])
            let w = Watcher()
            let on = w.setCooler(lc, on: true), down = Proc.schedulingPriority(cpid) ?? -1
            let off = w.setCooler(lc, on: false), up = Proc.schedulingPriority(cpid) ?? -1
            Fixture.end(child)
            func ok(_ o: Watcher.Outcome) -> Bool { if case .done(_) = o { return true }; return false }
            review.append(("run-it-cooler-really-works", ok(on) && ok(off) && down <= 4 && up > 4,
                           "background priority \(down), back to \(up)"))
        }
        // each feature's own checks, from its own file (Fixtures+<Feature>.swift); see `suites`
        for suite in suites { review += suite(now) }
        // last, once every check has run: nothing a check started is still running
        review.append(noneLeftRunning())
        return quit + privacy + review + all(now).map { f in
            let c = Card.make(f.evidence, now: now, busySince: now.addingTimeInterval(-f.busyFor))
            var problems: [String] = []
            if c.state != f.expectState { problems.append("state \(c.state.rawValue), expected \(f.expectState.rawValue)") }
            if !c.headline.contains(f.expectHeadline) { problems.append("headline \"\(c.headline)\" lacks \"\(f.expectHeadline)\"") }
            if let a = f.expectAction, !(c.recommended?.title.hasPrefix(a) ?? false) {
                problems.append("recommended \"\(c.recommended?.title ?? "none")\", expected \"\(a)…\"")
            }
            return (f.id, problems.isEmpty, problems.isEmpty ? c.headline : problems.joined(separator: "; "))
        }
    }

    static func all(_ now: Date) -> [Fixture] {
        let hour: TimeInterval = 3600
        func ago(_ s: TimeInterval) -> Date { now.addingTimeInterval(-s) }
        return [
            Fixture(id: "job-with-progress", evidence: .sample(
                        name: "Python", path: "/opt/homebrew/bin/python3", args: ["python3", "build.py", "index"], cwd: "/Users/x/Photo Export",
                        start: ago(2 * hour), cores: 6,
                        progress: Progress(file: "/tmp/build.log", line: "25600/26512 passages, 178.4 min, about 6 min left",
                                           done: 25600, total: 26512, unit: "passages", minutesLeft: 6, lineTime: ago(60))),
                    busyFor: 2 * hour, expectState: .working, expectHeadline: "96% done", expectAction: nil),
            Fixture(id: "job-stalled", evidence: .sample(
                        name: "python3", path: "/usr/bin/python3", args: ["python3", "train.py"], cwd: "/Users/x/Model",
                        start: ago(5 * hour), cores: 1,
                        progress: Progress(file: "/tmp/train.log", line: "120/500 epochs", done: 120, total: 500, unit: "epochs",
                                           minutesLeft: nil, lineTime: ago(2 * hour))),
                    busyFor: 5 * hour, expectState: .stalled, expectHeadline: "probably stuck", expectAction: "Stop it"),
            Fixture(id: "job-waiting", evidence: .sample(
                        name: "python3", path: "/usr/bin/python3", args: ["python3", "sync.py"], cwd: "/Users/x/Sync",
                        start: ago(hour), cores: 0, lastLine: "waiting for the compute lock (pid 999)"),
                    busyFor: 0, expectState: .waiting, expectHeadline: "waits for another job", expectAction: nil),
            Fixture(id: "job-no-signs", evidence: .sample(
                        name: "node", path: "/opt/homebrew/bin/node", args: ["node", "server.js"], cwd: "/Users/x/Site",
                        start: ago(3 * hour), cores: 1.2),
                    busyFor: 3 * hour, expectState: .unknown, expectHeadline: "more than usual", expectAction: "Run it cooler"),
            Fixture(id: "spotlight-normal", evidence: .sample(name: "mds_stores", path: "/System/Library/Frameworks/CoreServices.framework/mds_stores",
                                                             start: ago(48 * hour), cores: 1.5),
                    busyFor: 0.5 * hour, expectState: .working, expectHeadline: "Spotlight is preparing your files", expectAction: nil),
            Fixture(id: "spotlight-long", evidence: .sample(name: "mds_stores", path: "/System/Library/Frameworks/CoreServices.framework/mds_stores",
                                                           start: ago(48 * hour), cores: 1.5),
                    busyFor: 5 * hour, expectState: .unknown, expectHeadline: "longer than usual", expectAction: "Search the web"),
            Fixture(id: "kernel-task-long", evidence: .sample(name: "kernel_task", path: nil, start: ago(72 * hour), cores: 2, pid: 0),
                    busyFor: 2 * hour, expectState: .unknown, expectHeadline: "keeping the chip cool",
                    expectAction: "Find what is heating the Mac"),
            Fixture(id: "browser-tab", evidence: .sample(
                        name: "Google Chrome Helper (Renderer)",
                        path: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)",
                        start: ago(4 * hour), cores: 1),
                    busyFor: hour, expectState: .unknown, expectHeadline: "A Google Chrome tab", expectAction: "Find the busy tab"),
            Fixture(id: "docker-vm", evidence: .sample(name: "com.docker.virtualization",
                                                      path: "/Applications/Docker.app/Contents/MacOS/com.docker.virtualization",
                                                      start: ago(10 * hour), cores: 1),
                    busyFor: 10 * hour, expectState: .working, expectHeadline: "Docker's virtual machine is running. This is normal.", expectAction: nil),
        ]
    }
}

extension Evidence {
    /// A made-up process for examples and tests.
    static func sample(name: String, path: String?, args: [String] = [], cwd: String? = nil, start: Date, cores: Double,
                       progress: Progress? = nil, lastLine: String? = nil, pid: pid_t = 99999, lastOutput: Date? = nil) -> Evidence {
        Evidence(pid: pid, name: name, path: path, args: args, cwd: cwd, start: start, mine: true, coresNow: cores,
                 coresAverage: cores, performanceShare: nil, memoryBytes: 500_000_000, ancestors: [], writing: [], locks: [],
                 progress: progress, bytesWrittenDuringSample: 0, lastOutput: lastOutput ?? progress?.lineTime, lastLine: lastLine ?? progress?.line,
                 savesAsItGoes: false, workStart: start)
    }
}

extension Fixture {
    /// Sizes in a memory card's words ("5.1 GB", "600 MB"), for checking each is said once.
    /// Figures a busy card gives: shares, cores, durations, times of day, and macOS versions, as the card writes them.
    static func busyFigures(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"[0-9][0-9,.]*(%| cores?| hours?| minutes?| days?|am|pm)|macOS [0-9]+"#)
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
    }
    static func memoryFigures(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: "[0-9][0-9,.]* (GB|MB)")
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
    }
}

extension Fixture {
    /// Cards on inputs the samples do not cover (an independent review's counterexamples), for the checks that read
    /// every card (card-template, figure-once, headline-length): every catalogue entry, calm and long; hangs with
    /// programs waiting on them; the memory card with every note at once and storage nearly full; an extra, a rule
    /// line, and the CPU limit added to a card; the two cards about the Mac as a whole, warm with no cause and fast
    /// charging; and a crash loop that stopped across midnight, with a two-word name (the longest form of its headline).
    /// Also the catalogue entries no made-up process matched.
    static func variedCards(_ now: Date, samples: [String: Card]) -> (cards: [(String, Card)], unmatched: [String]) {
        var varied: [(String, Card)] = []
        // every entry in the catalogue, not only the samples' six: a process that matches it, calm and running long
        var unmatched: [String] = []
        for k in Pattern.catalogue {
            let name = k.names.first ?? "worker"
            let path = k.pathContains.first.map { "/System/Library/PrivateFrameworks/\($0)/\(name)" } ?? "/usr/libexec/\(name)"
            let e = catalogueProcess(name, path, mine: false, start: now.addingTimeInterval(-48 * 3600), cores: 1)
            guard Pattern.match(name: e.name, path: e.path, pid: e.pid)?.id == k.id else { unmatched.append(k.id); continue }
            varied.append(("catalogue \(k.id) calm", Card.make(e, now: now, busySince: now.addingTimeInterval(-300))))
            varied.append(("catalogue \(k.id) long", Card.make(e, now: now, busySince: now.addingTimeInterval(-min(k.usualHours.map { $0 * 2 } ?? 20, 20) * 3600))))
        }
        for x in catalogueExamples(now) where unmatched.contains(x.id) {
            unmatched.removeAll { $0 == x.id }
            varied.append(("catalogue \(x.id) calm", Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-300))))
            varied.append(("catalogue \(x.id) long", Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-x.long))))
        }
        let pausedJob = Evidence.sample(name: "python3", path: "/usr/bin/python3", args: ["python3", "export.py"], cwd: "/Users/x/Photos", start: now.addingTimeInterval(-7200), cores: 0)
        let appE = Evidence.sample(name: "Foo", path: "/Applications/Foo.app/Contents/MacOS/Foo", start: now.addingTimeInterval(-7200), cores: 1.5)
        varied += [("hang drive", Hang.card(.diskWait, pausedJob, stuckFor: 300, waiting: ["ffmpeg"], volumes: ["Backup"], now: now)),
                   ("hang paused in Terminal", Hang.card(.paused, pausedJob, stuckFor: 3600, waiting: ["ffmpeg", "ffmpeg"], terminal: "/System/Applications/Utilities/Terminal.app", now: now)),
                   ("hang not responding", Hang.card(.notResponding, appE, stuckFor: 60, waiting: ["helper"], now: now))]
        var full = MacState(); full.memoryPressure = "critical"; full.swapUsedMB = 3000; full.swapTotalMB = 4000; full.swappedOutMB = 900; full.diskFreeBytes = 9_000_000_000
        varied.append(("memory, every note", MemoryAdvice.card([MemGroup(key: "c", name: "Google Chrome", kind: .browser, bundle: "/Applications/Google Chrome.app", bytes: 5_500_000_000, count: 41)],
                                                         mac: full, now: now, context: MemoryContext(week: PressureHistory.Week(count: 3, minutes: 0, chromeCount: 3), chrome: chromeParts(now, browserGB: 3.2), companion: .notInstalled),
                                                         buildData: 14_000_000_000, tabMemoryOn: false)))
        if let rule = samples["app-on-the-graphics-chip"] { varied.append(("rule line", rule.underRule(app: true))) }
        if let cap = samples["job-no-signs"] { varied.append(("cpu limit offered", cap.offeringCap(app: false, cores: 3))) }
        if let intel = samples["intel-app-26"] { varied.append(("intel extra", intel)) }
        // the cards about the Mac as a whole (Watcher.macCards), as the panel makes them: warm with the busiest program
        // and full memory, warm with neither, and fast charging
        varied += [("warm, busiest program and full memory", Watcher.warmCard(busiest: ("mds_stores", 0.4), memoryFull: true, now: now)),
                   ("warm, nothing named", Watcher.warmCard(busiest: nil, memoryFull: false, now: now)),
                   ("fast charging", Watcher.chargingCard(watts: 61.4, now: now))]
        // a crash loop that stopped across midnight, with a two-word name: the longest form of its headline
        let midnight = Calendar.current.startOfDay(for: now)
        varied += CrashLoops.cards([CrashLoops.Loop(app: "Google Chrome", bundle: nil, count: 5, first: midnight.addingTimeInterval(-57 * 60),
                                                    last: midnight.addingTimeInterval(27 * 60))], now: midnight.addingTimeInterval(3 * 3600))
            .map { ("crash loop across midnight, two-word name", $0.card) }
        return (varied, unmatched)
    }
}
