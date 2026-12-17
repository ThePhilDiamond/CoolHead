import Foundation

/// Checks for hiding secrets in a process's own text (see Redact): every usual way a command line or a log holds one, with
/// the value made up here, and ordinary commands left as they are.
extension Fixture {
    static func secretsChecks(_ now: Date) -> [(String, Bool, String)] {
        let s = "Zq7hunter2xK9", long = "12345678900123456789" + s
        // each way on its own, so a rule for one of them can't go without a check failing
        let written: [(String, [String])] = [
            ("flag", ["tool --token \(s) run", "tool -token \(s)", "tool --api-key \(s)", "tool --pass \(s)", "tool --passphrase \(s)", "cd x && tool --client-secret \(s) && y", "redis-server --requirepass \(s)", "tool --credentials \(s)", "tool --cookie \(s)"]),
            ("quoted", ["tool --token '\(s) \(s)'", "tool --password \"\(s) \(s)\"", "TOKEN='\(s) \(s)' tool", "tool --password=\"a\\\"b \(s)\""]),
            ("quote-inside", ["PASSWORD=Zq7\"\(s)", "tool --token=Zq7'\(s)", "password=\"\(s)", "TOKEN='\(s) tool", "tool --token Zq7'\(s)"]),
            ("equals", ["tool --token=\(s)", "AWS_SECRET_ACCESS_KEY_ID=\(s) aws", "DB_PASS=\(s) tool", "PASS=\(s) tool", "PGPASSWORD=\(s) psql", "password = \(s)", "os.environ[\"API_KEY\"] = \"\(s)\""]),
            ("colon", ["password: \(s)", "token:\(s)", "token:12\(s)", "api_key:/\(s)", "Token: \(s)", "{api_key:\(s)}", "cd x;token:\(s)"]),
            ("header", ["curl -H \"Authorization: Bearer \(s)\"", "curl -H 'Authorization: Basic \(s)'", "curl -H 'Authorization: \(s)'", "curl -H 'X-Api-Key: \(s)'", "curl -H 'Authorization: Negotiate \(s)'",
                        "curl -H 'Authorization: Digest username=\"a\", response=\"\(s)\"' x", "curl -H \"Authorization: AWS4-HMAC-SHA256 Credential=a/b, Signature=\(s)\"", "curl -H 'Cookie: a=b; c=\(s)' x", "curl -H \"Cookie: a=b; c=\(s)\" x", "Authorization: \(s)"]),
            ("bearer", ["sent Bearer \(s)"]),
            ("json", ["curl -d '{\"user\":\"a\",\"password\":\"\(s)\"}'", "{\"access_token\" : \"\(s) \(s)\"}", "sh -c \"curl -d '{\\\"password\\\":\\\"\(s) \(s)\\\"}'\"", "{\"cookie\":\"\(s)\"}"]),
            ("address", ["psql postgres://me:\(s)@h/db", "redis-cli -u redis://:\(s)@h", "git clone https://me:p@\(s)@h/a", "mount //me:\(s)@h/share"]),
            ("query", ["curl https://x.test/cb?access_token=\(s)&a=1", "curl 'https://x.test/?a=1&sig=\(s)'", "user=bob&password=\(s)&x=1", "https://x.test/?apikey=\(s)"]),
            ("user", ["curl -u me:\(s) https://x.test", "curl --user 'me:\(s)'", "curl --proxy-user=me:\(s)", "curl -ume:\(s)"]),
            ("mysql", ["mysql -u root -p\(s) db", "mysqldump -p\(s) db", "mariadb -p'\(s)' db"]), ("sshpass", ["sshpass -p \(s) ssh h"]), ("sshpass-joined", ["sshpass -p\(s) ssh h"]),
            ("redis", ["redis-cli -h h -a \(s) ping", "redis-cli AUTH \(s)"]), ("mongo", ["mongosh -u me -p \(s)", "yt-dlp -p \(s) x"]), ("sqlcmd", ["sqlcmd -U me -P \(s)", "mosquitto_pub -P \(s) -t x"]),
            ("ldap", ["ldapsearch -D x -w \(s)"]), ("login", ["docker login -u me -p \(s) r.test", "az login -p \(s)"]), ("openssl", ["openssl enc -aes-256-cbc -k \(s)"]),
            ("security", ["security add-generic-password -a me -w \(s)", "security unlock-keychain -p \(s)"]), ("mysqladmin", ["mysqladmin -u root password \(s)"]), ("smb", ["smbclient -U me%\(s) //h/x"]),
            ("stream", ["ffmpeg -i in.mov -f flv rtmp://live.test/app/live_\(s)"]),
            ("webhook", ["curl https://hooks.slack.com/services/T1/B1/\(s)", "curl https://discord.com/api/webhooks/123/\(s)", "curl https://api.telegram.org/bot12:\(s)/getMe"]),
            ("format", ["ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_", "glpat-", "xoxb-", "xapp-", "sk-", "sk_live_", "rk_test_", "whsec_", "shpat_", "pypi-", "tskey-", "ya29.", "AIza", "SG.", "eyJ", "hf_", "npm_", "AKIA", "ASIA"].map { "tool \($0)\(long)" }),
        ]
        var out: [(String, Bool, String)] = written.map { kind, texts in
            let shown = texts.map(Redact.text), bad = shown.filter { $0.contains(s) || !$0.contains("[hidden]") }
            return ("secrets-\(kind)", bad.isEmpty && shown == shown.map(Redact.text), bad.isEmpty ? shown[0] : bad.joined(separator: " | "))
        }

        // every name and program the rule lists, one at a time
        let names = ["token", "key", "secret", "password", "passwd", "passphrase", "requirepass", "pwd", "auth", "bearer", "credential", "credentials", "cookie", "signature", "session-id", "session_id", "sessionid", "pass", "sid", "sig", "pw"]
        var each = names.flatMap { ["tool --\($0) \(s)", "\($0)=\(s) tool", "curl -H '\($0): Zqhunterxk'", "{\"\($0)\":\"\(s)\"}"] }
        each += ["token", "key", "secret", "password", "passwd", "passphrase", "pwd", "auth", "signature", "sid", "sig", "pass", "pw", "sessionid", "apikey", "accesstoken", "my_key"].map { "srt://h?a=1&\($0)=\(s)" }
        each += ["token", "key", "secret", "password", "passwd", "pwd", "auth", "bearer", "credential"].flatMap { ["MY_\($0)_2=\(s) tool", "my_\($0)_2:\(s)"] }
        each += ["Bearer", "Basic", "Token", "Digest", "Negotiate", "ApiKey"].flatMap { ["Authorization: \($0) \(s)", "curl -H 'Proxy-Authorization: \($0) \(s)' x"] }
        each += ["sshpass", "mysql", "mysqldump", "mysqlimport", "mysqlshow", "mysqladmin", "mariadb", "mariadb-dump"].map { "\($0) -p\(s) x" }
        each += ["mongo", "mongosh", "mongodump", "mongorestore", "mongoexport", "mongoimport", "yt-dlp", "youtube-dl"].map { "\($0) -p \(s) x" }
        each += ["sqlcmd", "bcp", "mosquitto_pub", "mosquitto_sub"].map { "\($0) -P \(s) x" } + ["redis-cli", "redis-benchmark"].flatMap { ["\($0) -a \(s)", "\($0) auth \(s)"] }
        each += ["docker", "podman", "nerdctl", "helm registry", "az", "oc", "skopeo", "buildah"].map { "\($0) login -u me -p \(s) x" }
        each += ["-k ", "-K ", "-pass pass:", "-passin pass:", "-passout pass:"].map { "openssl enc \($0)\(s)" } + ["-p", "-P", "-w"].map { "security x \($0) \(s)" }
        each += ["smbclient", "smbutil", "rpcclient"].flatMap { ["\($0) -U me%\(s)", "\($0) -U 'me%\(s)'"] } + ["rtmp", "rtmps"].map { "ffmpeg \($0)://h/app/\(s)" }
        each += ["https://hooks.slack.com/workflows/\(s)", "https://hooks.slack.com/triggers/\(s)", "https://discordapp.com/api/v10/webhooks/1/\(s)", "curl -H 'Set-Cookie: \(s)'", "ldapmodify -w\(s)"] + ["password", "passwd", "passphrase", "secret", "X-Api-Key"].map { "\($0): Zqhunterxk" } + ["Cookie: Zqhunterxk", "curl -H \"Authorization: x y \(s)\" z"]
        let shows = each.filter { let r = Redact.text($0); return r.contains(s) || r.contains("Zqhunterxk") || !r.contains("[hidden]") }
        out.append(("secrets-each-name", shows.isEmpty, shows.isEmpty ? "\(each.count) ways" : shows.map(Redact.text).joined(separator: " | ")))

        // as a process holds them: each argument on its own, its quotes gone
        let split = [["sshpass", "-p", s, "ssh"], ["curl", "-H", "Authorization: Bearer \(s)"], ["curl", "-u", "me:\(s)"], ["sh", "-c", "tool --token \(s)"],
                     ["mysql", "-p" + s, "db"], ["tool", "--password", "\(s) \(s)"], ["tool", "--client-secret", s], ["tool", "-d", "{\"password\":\"\(s)\"}"],
                     ["curl", "-H", "Authorization: Digest username=\"a\", response=\"\(s)\"", "x"], ["curl", "-HCookie: a=b; c=\(s)"], ["curl", "-H", "Proxy-Authorization: x\n y \(s)"], ["curl", "-H", "Token: \(s)"], ["redis-cli", "-a", s]]
        let joined = split.map(Redact.command).filter { $0.contains(s) }
        out.append(("secrets-arguments", joined.isEmpty, joined.joined(separator: " | ")))

        // ordinary commands keep every word
        let plain = ["python3 train.py --keyframes 3 --max-tokens 500", "ssh-keygen -t ed25519", "git commit --author Bob -m monkey", "docker run -p 8080:80 img", "ssh -p 22 host",
                     "mkdir -p /a/b", "ps -u me", "sort -k 2 file", "node tokenize.js in.txt", "/Users/a/My Keys/app.py run", "mysql -u root -P 3306 db", "open https://x.test/a?b=1",
                     "task-force-one-two-three-four", "compass --run 5", "while :; do sleep 1; done", "step 40/100, 12 minutes left", "mysql -u root -p db",
                     "mysql -h h -P3306 db", "curl https://auth.example.com:8443/a", "curl http://keycloak:8080", "ssh -L 8080:auth-server:80 h", "docker run -v /Users/me/keys:/k img", "PATH=/Users/me/keys:/usr/bin tool",
                     "grep -r api_key= .", "ffmpeg -pass 2 -i in.mov", "git commit -m fix auth: handle an empty name", "open https://x.test/?author=Bob&monkey=1", "compass=north tool", "standard bearer of it", "docker pull asia-southeast1-docker.pkg.dev/a/b",
                     "run sk-1 and ghp_x", "npm_config_cache=/a/b npm i", "tool a-token-b c", "docker run -p 8080 login", "docker run --name login -p 8080:80 img", "openssl s_client -connect h:443", "Token: expired", "git commit -m \"auth: add login\"", "grep -n \"token: \" in.txt", "tool notes--token in.txt"]
        let changed = plain.filter { Redact.text($0) != $0 || Redact.command($0.components(separatedBy: " ")) != $0 }
        out.append(("secrets-plain-kept", changed.isEmpty, changed.map(Redact.text).joined(separator: " | ")))

        // what is around a secret stays
        let kept = [("{\"password\":\"\(s)\",\"id\":1}", "{\"password\":[hidden],\"id\":1}"), ("user=bob&password=\(s)&x=1", "user=bob&password=[hidden]&x=1"),
                    ("curl -H 'X-Api-Key: \(s)' https://x.test", "curl -H 'X-Api-Key: [hidden]' https://x.test"), ("tool --token \(s) --fast in.txt", "tool --token [hidden] --fast in.txt")]
        let lost = kept.filter { Redact.text($0.0) != $0.1 }
        let header = Redact.command(["curl", "-H", "Authorization: Bearer \(s)", "https://x.test"])
        out.append(("secrets-around-kept", lost.isEmpty && header == "curl -H Authorization: [hidden] https://x.test", (lost.map { Redact.text($0.0) } + [header]).joined(separator: " | ")))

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
        for (word, count) in [("a", 200_000), ("key", 30_000), ("-u ", 20_000), ("mysql ", 15_000), ("--token ", 20_000), ("token=\"", 10_000), ("://", 20_000), ("sk-", 30_000), ("word ", 200_000), ("rtmp://", 6_000)] {
            _ = Redact.text(String(repeating: word, count: count))
        }
        let took = Date().timeIntervalSince(began)
        out.append(("secrets-quick", took < 20, String(format: "%.1f s for ten made to be slow", took)))
        return out
    }

    /// No sample cards of its own for `coolhead wording`.
    static func secretsSamples(_ now: Date) -> [(String, Card)] { [] }
}
