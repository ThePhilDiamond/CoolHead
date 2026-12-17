import Foundation

/// Checks for hiding secrets in a process's own text (see Redact): every usual way a command line or a log holds one, with
/// the value made up here, and ordinary commands left as they are.
extension Fixture {
    static func secretsChecks(_ now: Date) -> [(String, Bool, String)] {
        let s = "Zq7hunter2xK9", long = "abcdefghij0123456789" + s
        let written: [(String, [String])] = [
            ("flag", ["tool --token \(s) run", "tool -token \(s)", "tool --api-key \(s)", "tool --pass \(s)", "tool --passphrase \(s)", "cd x && tool --client-secret \(s) && y"]),
            ("quoted", ["tool --token '\(s) \(s)'", "tool --password \"\(s) \(s)\"", "TOKEN='\(s) \(s)' tool", "tool --password=\"a\\\"b \(s)\""]),
            ("equals", ["tool --token=\(s)", "AWS_SECRET_ACCESS_KEY=\(s) aws", "DB_PASS=\(s) tool", "PASS=\(s) tool", "PGPASSWORD=\(s) psql", "password: \(s)"]),
            ("header", ["curl -H \"Authorization: Bearer \(s)\"", "curl -H 'Authorization: Basic \(s)'", "curl -H 'Authorization: token \(s)'", "curl -H 'Authorization: \(s)'", "curl -H 'X-Api-Key: \(s)'"]),
            ("bearer", ["sent Bearer \(s)"]),
            ("json", ["curl -d '{\"user\":\"a\",\"password\":\"\(s)\"}'", "{\"access_token\" : \"\(s) \(s)\"}"]),
            ("address", ["psql postgres://me:\(s)@h/db", "redis-cli -u redis://:\(s)@h", "curl https://x.test/cb?access_token=\(s)&a=1"]),
            ("user", ["curl -u me:\(s) https://x.test", "curl --user 'me:\(s)'", "curl --proxy-user=me:\(s)", "curl -ume:\(s)"]),
            ("program", ["sshpass -p \(s) ssh h", "sshpass -p\(s) ssh h", "mysql -u root -p\(s) db", "mysqldump -p\(s) db", "mariadb -p'\(s)' db"]),
            ("format", ["git clone https://ghp_\(long)@github.com/a/b", "tool sk-\(long)", "tool xoxb-\(long)", "tool glpat-\(long)", "tool github_pat_\(long)", "tool eyJ\(long).\(long)", "tool AKIA\(long)"]),
        ]
        var out: [(String, Bool, String)] = written.map { kind, texts in
            let shown = texts.map(Redact.text), bad = shown.filter { $0.contains(s) || !$0.contains("[hidden]") }
            return ("secrets-\(kind)", bad.isEmpty && shown == shown.map(Redact.text), bad.isEmpty ? shown[0] : bad.joined(separator: " | "))
        }

        // as a process holds them: each argument on its own, its quotes gone
        let split = [["sshpass", "-p", s, "ssh"], ["curl", "-H", "Authorization: Bearer \(s)"], ["curl", "-u", "me:\(s)"], ["sh", "-c", "tool --token \(s)"],
                     ["mysql", "-p" + s, "db"], ["tool", "--password", "\(s) \(s)"], ["tool", "--client-secret", s], ["tool", "-d", "{\"password\":\"\(s)\"}"]]
        let joined = split.map(Redact.command).filter { $0.contains(s) }
        out.append(("secrets-arguments", joined.isEmpty, joined.joined(separator: " | ")))

        // ordinary commands keep every word
        let plain = ["python3 train.py --keyframes 3 --max-tokens 500", "ssh-keygen -t ed25519", "git commit --author Bob -m monkey", "docker run -p 8080:80 img", "ssh -p 22 host",
                     "mkdir -p /a/b", "ps -u me", "sort -k 2 file", "node tokenize.js in.txt", "/Users/a/My Keys/app.py run", "mysql -u root -P 3306 db", "open https://x.test/a?b=1",
                     "task-force-one-two-three-four", "compass --run 5", "while :; do sleep 1; done", "step 40/100, 12 minutes left", "mysql -u root -p db"]
        let changed = plain.filter { Redact.text($0) != $0 || Redact.command($0.components(separatedBy: " ")) != $0 }
        out.append(("secrets-plain-kept", changed.isEmpty, changed.map(Redact.text).joined(separator: " | ")))

        // Nerdy stuff and a card's facts, from the process and the shell that started it
        let e = Evidence(pid: 99999, name: "tool", path: "/usr/local/bin/tool", args: ["sshpass", "-p", s, "tool"], cwd: "/tmp/token=\(s)", start: now, mine: true, coresNow: 1,
                         coresAverage: 1, performanceShare: nil, memoryBytes: 1_000_000, ancestors: [.init(pid: 99998, name: "sh", path: "/bin/sh", args: ["sh", "-c", "tool --token \(s)"])],
                         writing: ["/tmp/token=\(s).log"], locks: [.init(path: "/tmp/a.lock", note: "Bearer \(s)")],
                         progress: Progress(file: "/tmp/a.log", line: "40/100 password: \(s)", done: 40, total: 100, unit: "", minutesLeft: nil, lineTime: now),
                         bytesWrittenDuringSample: 0, lastOutput: now, lastLine: nil, savesAsItGoes: false, workStart: now)
        let lines = NerdyStuff.busy(e, card: Card.make(e, now: now), busySince: nil, now: now).lines() + e.lines()
        let leaks = lines.filter { $0.contains(s) }
        out.append(("secrets-nerdy-stuff", leaks.isEmpty && lines.filter { $0.hasPrefix("Launched as: ") && $0.contains("[hidden]") }.count == 2
                    && lines.filter { $0.hasPrefix("Command: ") && $0.contains("[hidden]") }.count == 2, leaks.joined(separator: " | ")))

        // command lines made to be slow: opening Nerdy stuff on one never hangs (the limit allows for a very busy Mac)
        let began = Date()
        for (word, count) in [("a", 200_000), ("key", 30_000), ("-u ", 20_000), ("mysql ", 15_000), ("--token ", 20_000), ("token=\"", 10_000), ("://", 20_000), ("sk-", 30_000)] {
            _ = Redact.text(String(repeating: word, count: count))
        }
        let took = Date().timeIntervalSince(began)
        out.append(("secrets-quick", took < 20, String(format: "%.1f s for eight made to be slow", took)))
        return out
    }

    /// No sample cards of its own for `coolhead wording`.
    static func secretsSamples(_ now: Date) -> [(String, Card)] { [] }
}
