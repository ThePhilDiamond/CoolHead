import AppKit
import Foundation

/// Checks for Restart Chrome, keeping your tabs (see BrowserRestart.swift).
extension Fixture {
    /// Restarting for real, on a throwaway app of our own (never a browser): a copy of this program in its own bundle,
    /// which writes down how it was opened. It quits when asked, comes back with --restore-last-session, and isn't
    /// reopened when it declines to quit. COOLHEAD_SELFTEST_DIR says where to build it (a temporary folder otherwise);
    /// each run builds its own copy, with an identifier and a folder of its own, so selftests run at the same time (one
    /// per pull request being worked on) never open, quit, rebuild or unblock each other's app. Runs only from the
    /// coolhead command-line program.
    ///
    /// Every copy it opens is ended once each check is over, however the check went, and the next check says whether
    /// any was left; the app also ends itself once this run has gone (see BrowserRestart.runTestApp). 26 November 2026:
    /// a copy opened with --restore-last-session on 17 November was still running, its folder long gone.
    ///
    /// Opening the app puts it on macOS's list of apps, so it is taken off that list before its folder is deleted, on
    /// every path (see withTestApp), and the last checks say whether it was, after this run and after one that gives up
    /// part way. 30 November 2026: the list had 1,775 of these apps, one for each selftest run.
    static func browserRestartChecks(_ now: Date) -> [(String, Bool, String)] {
        guard let program = Bundle.main.executablePath, (program as NSString).lastPathComponent == "coolhead" else { return [] }
        let env = ProcessInfo.processInfo.environment["COOLHEAD_SELFTEST_DIR"]
        let base = URL(fileURLWithPath: env ?? NSTemporaryDirectory() + "coolhead-selftest-restart", isDirectory: true)
        // this run's own folder and identifier: a run that shared them would rebuild the app, erase launches.txt and
        // refuse-quit, and quit the app under the other (16 November 2026: 3 of 6 failed with two at once, "declining
        // to quit" finding it restarted)
        let folder = base.appendingPathComponent("run-\(getpid())", isDirectory: true)
        let id = BrowserRestart.testAppID(run: getpid())
        let afterRun = TestAppEnd()
        guard var out = withTestApp(in: folder, id: id, program: program, end: afterRun, { app, exec in
            restartChecks(app: app, exec: exec, folder: folder, id: id)
        }) else {
            return [("restart-browser-really-works", false, "could not build the test app")]
        }
        let runListed = stillListed(appIn: folder)
        out.append(("restart-test-app-off-the-list", afterRun.off && afterRun.watchedLongEnough && afterRun.deleted && runListed == false,
                    "taken off macOS's list of apps \(afterRun.off), watched \(afterRun.watchNote), then deleted \(afterRun.deleted); still on the list afterward \(runListed.map(String.init) ?? "unknown, lsregister could not be asked")"))
        // a check that gives up part way, its app open: the app is still taken off the list and deleted
        struct GaveUp: Error {}
        let gaveUpFolder = base.appendingPathComponent("run-\(getpid())-gave-up", isDirectory: true)
        let gaveUp = TestAppEnd()
        var opened = false
        _ = try? withTestApp(in: gaveUpFolder, id: id + "-gave-up", program: program, end: gaveUp) { app, exec in
            opened = openNewCopy(app, exec)
            throw GaveUp()
        }
        let listed = stillListed(appIn: gaveUpFolder)
        out.append(("restart-test-app-off-the-list-when-a-check-gives-up",
                    opened && gaveUp.leftOpen == 0 && gaveUp.off && gaveUp.watchedLongEnough && gaveUp.deleted && listed == false,
                    "opened \(opened); copies left open \(gaveUp.leftOpen); taken off macOS's list of apps \(gaveUp.off), watched \(gaveUp.watchNote), then deleted \(gaveUp.deleted); still on the list afterward \(listed.map(String.init) ?? "unknown, lsregister could not be asked")"))
        return out
    }

    /// What `withTestApp` did with the app once its work was over.
    final class TestAppEnd {
        var leftOpen = -1, off = false, deleted = false, removal = BrowserRestart.Removal()
        /// Watched for `BrowserRestart.watch` seconds once taken off, with lsregister answering every time.
        var watchedLongEnough: Bool { removal.watched >= BrowserRestart.watch && removal.couldNotAsk == 0 }
        var watchNote: String {
            String(format: "for %.1f seconds", removal.watched) + ", back on the list \(removal.cameBack) times"
                + (removal.couldNotAsk > 0 ? ", lsregister could not be asked \(removal.couldNotAsk) times" : "")
        }
    }

    /// Builds the selftest's app in `folder`, with identifier `id`, and runs `work` with its path and its program's real
    /// path; nil if it couldn't be built. However `work` ends, a check that gives up part way included, every copy of the
    /// app is then ended, the app taken off macOS's list of apps while it is still there to name, and `folder` deleted;
    /// `end` says how that went.
    static func withTestApp<T>(in folder: URL, id: String, program: String, end: TestAppEnd = TestAppEnd(),
                               _ work: (_ app: String, _ exec: String) throws -> T) rethrows -> T? {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var exec: String?
        defer {
            if let exec { endAll(running: exec); end.leftOpen = processes(running: exec).count }
            end.removal = BrowserRestart.removeTestApp(in: folder)
            end.off = end.removal.off
            end.deleted = !FileManager.default.fileExists(atPath: folder.path)
        }
        guard let app = try? BrowserRestart.makeTestApp(in: folder, program: program, id: id) else { return nil }
        let real = realPath(app + "/Contents/MacOS/restarttest")
        exec = real
        return try work(app, real)
    }

    /// Whether macOS's list of apps still has the selftest's app in `folder`, though the app has been deleted. Asking
    /// macOS for apps by identifier doesn't show one deleted, and reading the whole list (lsregister -dump) takes 9
    /// seconds on a Mac with many apps; but lsregister -u, given a folder at the app's path, succeeds only if the list
    /// has an app there, and takes it off. So it is asked with an empty folder there for a moment: an app still on the
    /// list is found and taken off, and nothing is left either way. Asked once no copy runs (see `withTestApp`); nil if
    /// lsregister couldn't be asked.
    static func stillListed(appIn folder: URL) -> Bool? {
        let fm = FileManager.default
        let app = BrowserRestart.testApp(in: folder)
        let made = !fm.fileExists(atPath: folder.path)
        try? fm.createDirectory(at: app, withIntermediateDirectories: true)
        defer { if made { try? fm.removeItem(at: folder) } }
        switch BrowserRestart.unregister(app.path) {
        case .removed: return true
        case .notListed: return false
        case .couldNotAsk: return nil
        }
    }

    /// Opens a new copy of the app at `app` and waits up to 10 seconds for its program, `exec`, to run. A new copy:
    /// macOS, asked to open an app with an identifier it lists as running, brings that copy forward and opens nothing
    /// (16 November 2026), and it can still list a copy just ended.
    static func openNewCopy(_ app: String, _ exec: String) -> Bool {
        let config = NSWorkspace.OpenConfiguration(); config.activates = false; config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: config) { _, _ in }
        let end = Date().addingTimeInterval(10)
        while processes(running: exec).isEmpty { if Date() > end { return false }; RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        return true
    }

    /// This run's checks, on its app at `app`, whose program is `exec`, in `folder`.
    static func restartChecks(app: String, exec: String, folder: URL, id: String) -> [(String, Bool, String)] {
        // each check, then every copy it left ended; how many were still there afterward
        func endCopiesAfter<T>(_ check: () -> T) -> (T, left: Int) {
            let r = check()
            endAll(running: exec)
            return (r, processes(running: exec).count)
        }
        func waitUntil(_ seconds: Double, _ ok: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !ok() { if Date() > end { return false }; RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return true
        }
        let refuse = folder.appendingPathComponent("refuse-quit")
        let (restart, afterRestart) = endCopiesAfter { restartTest(app: app, folder: folder, id: id) }
        // a check that gives up while the app is open and declining to quit, as one that failed part way would: still
        // declining when it is ended
        FileManager.default.createFile(atPath: refuse.path, contents: nil)
        let (declining, afterDeclining) = endCopiesAfter { openNewCopy(app, exec) }
        try? FileManager.default.removeItem(at: refuse)
        // the app ends by itself once the run it belongs to has gone, as when the selftest is stopped part way: here it
        // belongs to a sleeper, which is ended
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep"); sleeper.arguments = ["20"]
        let ((selfOpened, selfEnded), afterSelf) = endCopiesAfter { () -> (Bool, Bool) in
            guard Fixture.start(sleeper), BrowserRestart.setOwner(sleeper.processIdentifier, in: folder) else { return (false, false) }
            defer { BrowserRestart.setOwner(getpid(), in: folder) }
            let opened = openNewCopy(app, exec)
            end(sleeper)
            return (opened, opened && waitUntil(5) { processes(running: exec).isEmpty })
        }
        end(sleeper)
        return [restart,
                ("restart-test-app-never-left-open", afterRestart == 0 && declining && afterDeclining == 0,
                 "copies left after the restart check \(afterRestart); after a check that gave up while it declined to quit (opened \(declining)) \(afterDeclining)"),
                ("restart-test-app-ends-with-its-run", selfOpened && selfEnded && afterSelf == 0,
                 "opened \(selfOpened); ended by itself once the run it belonged to had gone \(selfEnded)")]
    }

    /// Waits for `work` on a background thread while the main run loop keeps turning (macOS may answer on it).
    static func runOffMain<T>(_ work: @escaping () -> T) -> T {
        let slot = Slot()
        DispatchQueue.global().async { let v = work(); DispatchQueue.main.async { slot.value = v } }
        while slot.value == nil { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        return slot.value as! T
    }

    private final class Slot: @unchecked Sendable { var value: Any? }

    static func restartTest(app: String, folder: URL, id: String) -> (String, Bool, String) {
        let launches = folder.appendingPathComponent("launches.txt"), refuse = folder.appendingPathComponent("refuse-quit")
        func lines() -> [String] { ((try? String(contentsOf: launches, encoding: .utf8)) ?? "").split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init) }
        func waitUntil(_ seconds: Double, _ ok: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !ok() { if Date() > end { return false }; RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
            return true
        }
        let url = URL(fileURLWithPath: app)
        func running() -> [NSRunningApplication] {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path }
        }
        // first open, as a person would: no arguments
        let config = NSWorkspace.OpenConfiguration(); config.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in }
        // and finished launching: before then macOS often won't send it the request to quit (8 December 2026: of 20
        // copies asked the moment they appeared, 15 were refused, the failure "the quit request could not be sent")
        func launched() -> Bool { let r = running(); return !r.isEmpty && r.allSatisfy(\.isFinishedLaunching) }
        // and seen from a background thread, where restartBlocking looks (see visibleOffMain below)
        func ready() -> Bool {
            launched() && runOffMain { NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .contains { $0.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path } }
        }
        let opened = waitUntil(10) { lines().count == 1 } && waitUntil(5) { ready() }
        // the first copy by number and start time, as restartBlocking watches it, so a number reused by a new process
        // isn't taken for it
        let first = running().first.map { ($0.processIdentifier, Proc.bsd($0.processIdentifier)?.start) }
        let firstPID = first?.0
        var steps: [String] = []
        let restarted = runOffMain { BrowserRestart.restartBlocking(bundle: app, wait: 10, activate: false, log: { steps.append($0) }) }
        let back = waitUntil(10) { lines().count == 2 } && waitUntil(5) { running().contains { $0.processIdentifier != firstPID } }
        let l = lines()
        let args = l.count == 2 && !l[0].contains(BrowserRestart.argument) && l[1] == BrowserRestart.argument
        // read once, as soon as the new copy is seen: restartBlocking reopens only once the first copy has gone, so one
        // still running here would be a restart that reopened too soon, which waiting would hide
        let left = first.flatMap { pid, start in Proc.bsd(pid).flatMap { b in (start.map { abs(b.start.timeIntervalSince($0)) < 1 } ?? true) ? b : nil } }
        let oldGone = first != nil && left == nil
        // while it declines to quit (as a browser asking about a download would), it is left open and not reopened.
        // First wait until the reopened copy is visible from a background thread, where restartBlocking looks: right
        // after opening, it can be seen from the main thread a moment before (GitHub's build machine, 15 November 2026:
        // this step once found it "not running").
        func visibleOffMain() -> Bool {
            runOffMain { NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .contains { $0.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path } }
        }
        let readyToDecline = waitUntil(10) { ready() }
        FileManager.default.createFile(atPath: refuse.path, contents: nil)
        let declined = runOffMain { BrowserRestart.restartBlocking(bundle: app, wait: 3, activate: false) }
        let leftAlone = declined == .stillOpen && lines().count == 2 && !running().isEmpty
        // quit and reopen with no arguments, as for a leaking app that isn't a browser (see Leaks)
        try? FileManager.default.removeItem(at: refuse)
        let readyForPlain = waitUntil(10) { ready() }
        let plain = runOffMain { BrowserRestart.restartBlocking(bundle: app, wait: 10, activate: false, arguments: []) }
        let plainBack = waitUntil(10) { lines().count == 3 } && lines().last == ""
        // tidy up: let it quit, and check there is then nothing to restart. The reopened copy can become visible a moment
        // after it starts, so wait for it first, and ask whatever is running to quit until nothing is (GitHub's build
        // machine and this Mac, 17 November 2026: a copy that appeared after Quit was sent stayed open, or was found
        // running by the last step)
        _ = waitUntil(10) { visibleOffMain() && !running().isEmpty }
        let quit = waitUntil(10) {
            let r = running()
            r.forEach { $0.terminate() }
            return r.allSatisfy { Proc.bsd($0.processIdentifier) == nil }
        }
        if !quit { running().forEach { $0.forceTerminate() } }
        _ = waitUntil(5) { !visibleOffMain() }
        let none = runOffMain { BrowserRestart.restartBlocking(bundle: app, wait: 3, activate: false) } == .notRunning
        let ok = opened && { if case .restarted = restarted { return true }; return false }() && back && args && oldGone && leftAlone && quit && none
            && { if case .restarted = plain { return plainBack }; return false }()
        return ("restart-browser-really-works", ok,
                "opened \(opened); \(restarted) (\(steps.joined(separator: ", "))); reopened \(back) with \(l.last ?? "nothing"); old copy gone \(oldGone)\(left.map { b in String(format: " (still running as %@, number %d, started %.1f s before the check, %@)", b.name, b.pid, Date().timeIntervalSince(b.start), b.stopped ? "stopped" : "not stopped") } ?? ""); declining to quit\(readyToDecline ? "" : " (it had not finished launching after 10 seconds)"): \(declined), not reopened \(leftAlone); quit and reopened plain\(readyForPlain ? "" : " (it had not finished launching after 10 seconds)") \(plain), with no arguments \(plainBack); tidied \(quit) \(none)")
    }

    /// No sample cards of its own for `coolhead wording`.
    static func browserRestartSamples(_ now: Date) -> [(String, Card)] { [] }
}
