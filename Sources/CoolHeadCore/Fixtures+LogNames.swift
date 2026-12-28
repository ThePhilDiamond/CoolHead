import Darwin
import Foundation

extension Fixture {
    static func logNamesSamples(_ now: Date) -> [(String, Card)] { [] }

    /// The activity log goes into a problem report, so no line in it may name a program, app, or helper that could be
    /// the person's own (see `CaseReport.publicName`). Each line that is written from a name, not from a card's
    /// `reportSubject`, is written here for one with a private name, on this selftest's own processes.
    static func logNamesChecks(_ now: Date) -> [(String, Bool, String)] {
        let home = "/Users/alice/SecretPayroll"
        /// What `body` logged, and whether it logged something with no private name in it.
        func logged(_ id: String, _ w: Watcher, also: [String] = [], _ body: () -> Void) -> (String, Bool, String) {
            let before = w.activity.count
            body()
            let lines = w.activity.dropFirst(before).map(\.text)
            let ok = !lines.isEmpty && !(lines + also).contains { l in ["alice", "secret", "payroll"].contains { l.lowercased().contains($0) } }
            return (id, ok, (lines + also).joined(separator: " | "))
        }
        var checks: [(String, Bool, String)] = []

        let known = [CaseReport.publicName("/System/Applications/Mail.app"), CaseReport.publicName("/usr/bin/python3")]
        let withheld = [CaseReport.publicName("\(home)/SecretPayroll.app"), CaseReport.publicName("/Applications/coolhead-test-SecretPayroll.app"),
                        CaseReport.publicName("\(home)/bin/payroll"), CaseReport.publicName("/System/Volumes/Data\(home)/SecretPayroll.app"),
                        CaseReport.publicName(nil), CaseReport.publicName("")]
        checks.append(("log-names-policy", known == ["Mail", "python3"] && withheld.allSatisfy { $0 == nil },
                       "named: \(known.map { $0 ?? "-" }); withheld: \(withheld.map { $0 ?? "-" })"))

        let helper = BackgroundAgents.Agent(label: "com.alice.secretpayroll", plist: "\(home)/a.plist", program: "\(home)/helper", owner: "SecretPayroll")
        let agentWatcher = Watcher.blank()
        agentWatcher.turnsOn = { _ in true }
        checks.append(logged("log-names-helper", agentWatcher, also: [helper.reportName, helper.reportLine, helper.reportDoing]) { agentWatcher.turnOnAgent(helper) })

        // the reminders are saved, so what this Mac had saved is put back
        let saved = UserDefaults.standard.data(forKey: "syncPauses")
        let syncWatcher = Watcher.blank()
        let pause = SyncPause(name: "SecretPayroll", bundle: "\(home)/SecretPayroll.app", until: now)
        checks.append(logged("log-names-sync", syncWatcher, also: [pause.reportName, pause.reportLine(due: true), pause.reportLine(due: false), pause.reportDoing]) {
            syncWatcher.addSyncPause(name: pause.name, bundle: pause.bundle, until: now.addingTimeInterval(3600))
            syncWatcher.syncResumed(pause.name)
        })
        UserDefaults.standard.set(saved, forKey: "syncPauses")

        let restartWatcher = Watcher.blank()
        checks.append(logged("log-names-restart", restartWatcher) {
            restartWatcher.logRestart("Quit and reopen", bundle: "\(home)/SecretPayroll.app", step: "asked it to quit")
        })

        // a stand-in app running one tool, to slow, list, or speed up
        func standIn(_ id: String, _ body: (Watcher, pid_t, pid_t) -> Void) {
            let app = Process()
            app.executableURL = URL(fileURLWithPath: "/bin/sh")
            app.arguments = ["-c", "/usr/bin/tail -f /dev/null & wait"]
            guard Fixture.start(app) else { checks.append((id, false, "could not start the test shell")); return }
            defer { Fixture.end(app) }
            let a = app.processIdentifier, deadline = Date().addingTimeInterval(60)
            var tool: pid_t?
            while tool == nil && Date() < deadline { tool = Proc.children(of: a).first { Proc.path($0) == "/usr/bin/tail" }; usleep(20_000) }
            guard let tool else { checks.append((id, false, "the test shell started no tool")); return }
            let w = Watcher.blank()
            w.toolsStore = ToolsCooler(defaults: nil)
            body(w, a, tool)
            _ = w.toolsStore.releaseAll(set: { w.setBackground($0, $1) })
        }
        standIn("log-names-tools") { w, app, tool in
            var listed: [String] = []
            let line = logged("log-names-tools", w) {
                _ = w.coolTools(app: app, name: "SecretPayroll", bundle: "\(home)/SecretPayroll.app", members: [tool])
                listed = w.toolsItems.map(\.reportSubject)
            }
            checks.append((line.0, line.1 && listed == ["an app's tools"], line.2 + " | listed: \(listed)"))
        }
        standIn("log-names-busiest") { w, app, tool in
            w.programPath = { _ in "\(home)/bin/secretpayroll" }
            var listed: [String] = []
            let line = logged("log-names-busiest", w) {
                _ = w.setCoolerBusiest([app: [tool]])
                listed = w.toolsItems.map(\.reportSubject)
            }
            checks.append((line.0, line.1 && line.2.contains("(a program)") && listed == ["a program's busy programs"], line.2 + " | listed: \(listed)"))
        }
        standIn("log-names-speed-up-found") { w, _, tool in
            w.programPath = { _ in "\(home)/bin/secretpayroll" }
            guard let start = Proc.bsd(tool)?.start, w.setBackground(tool, true) else {
                checks.append(("log-names-speed-up-found", false, "could not slow the test program")); return
            }
            checks.append(logged("log-names-speed-up-found", w) {
                _ = w.undoSlowedBySomething(.init(pid: tool, start: start.timeIntervalSince1970, name: "SecretPayroll"))
            })
        }

        let own = MemGroup(key: "app", name: "SecretPayroll", kind: .app, bundle: "/Applications/coolhead-test-SecretPayroll.app", bytes: 1, count: 1)
        let user = Watcher.memoryUser(own)
        checks.append(("log-names-memory", user == "a program (its name is withheld)", user))
        return checks
    }
}
