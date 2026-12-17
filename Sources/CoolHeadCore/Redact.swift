import Foundation

/// Hides values that look like secrets (tokens, keys, passwords, credentials in web addresses) wherever a process's own
/// text is shown or copied, so they aren't pasted into an issue by accident. It goes by how a secret is written, so one
/// given with nothing to say what it is still shows.
public enum Redact {
    // MARK: the pieces

    /// What a name ends with when its value is a secret: --api-key, DB_PASS, "password". A pass that is a number is a
    /// step (ffmpeg -pass 2).
    private static let word = #"(?:token|key|secret|password|passwd|passphrase|requirepass|pwd|auth|bearer|credentials?|cookie|signature|session[-_]?id|(?<![a-z])(?:pass(?!["']?[\s=:]+\d(?:\s|$))|sid|sig|pw))"#
    /// What a name holds anywhere, when an = or a quoted name says it is one: AWS_SECRET_ACCESS_KEY_ID=.
    private static let part = #"(?:token|key|secret|password|passwd|pwd|auth|bearer|credential)"#
    /// A value, unless it is hidden already: in quotes with its spaces, quotes written \" too, or one word. A quote inside
    /// a word is part of it; one at its end closes something around it, as in -H 'X-Api-Key: abc'.
    private static let value = #"(?!\[hidden\])(?:\\+"(?:(?!\\+").)*\\+"|"(?:[^"\\]|\\.)*"|'[^']*'|(?:[^\s"'\\]|\\(?!["'])|\\*["'](?=[^\s"',;}\])]))+|["']\S*)"#
    /// Where a name starts, and the quote after one ("password": or \"password\":).
    private static let start = #"(?<![\w.-])"#, quote = #"\\*["']"#

    /// A program whose short option is a password's: `flags` as a pattern, case kept, since mysql's -P is a port.
    private static func program(_ names: String, _ flags: String) -> String {
        #"(\b(?:"# + names + #")\s(?:[^|;&]{0,200}?\s)?(?-i:"# + flags + "))" + value
    }

    /// Each pattern, and what is kept of a match before "[hidden]".
    private static let rules: [(NSRegularExpression, String)] = [
        // a whole Authorization or Cookie header, in its quotes, then one without
        (#"('(?:proxy-)?(?:authorization|(?:set-)?cookie)\s*[:=]\s*)[^']+"#, "$1[hidden]"),
        (#"("(?:proxy-)?(?:authorization|(?:set-)?cookie)\s*[:=]\s*)(?:[^"\\]|\\.)+"#, "$1[hidden]"),
        (#"((?:authorization|cookie)\s*[:=]\s*)(?!\[hidden\])(?:(?:bearer|basic|token|digest|negotiate|apikey)\s+)?"# + value, "$1[hidden]"),
        (#"(\bbearer\s+)(?!\[hidden\])[\w.~+/=-]{8,}"#, "$1[hidden]"),
        // ?access_token=abc&a=1 keeps what follows the &
        (#"([?&](?:[\w.-]{0,80}[-_.])?(?:api|access|auth|refresh|session)?(?:token|key|secret|password|passwd|pwd|auth|signature|sid|sig|pass|pw|sessionid)=)(?!\[hidden\])[^\s"'&]+"#, "$1[hidden]"),
        // TOKEN=abc, --token=abc, "password": "abc", password = abc
        ("(" + #"(?<![\w.?&-])[\w.-]{0,80}"# + part + #"[\w.-]{0,80}(?:"# + quote + #"\s*[=:]\s*|=))"# + value, "$1[hidden]"),
        ("(" + #"(?<![\w.?&-])[\w.-]{0,80}"# + word + "(?:" + quote + #"\]?\s*[=:]\s*|\s+=\s+|=))"# + value, "$1[hidden]"),
        // key:abc at the start of a word, so not a server's port or a folder inside one (https://auth.test:8443, /a/keys:/b)
        (#"((?:^|(?<=[\s"'{(,;|&]))[\w.-]{0,80}"# + part + #"[\w.-]{0,80}:)"# + value, "$1[hidden]"),
        // password: abc and X-Api-Key: abc; for a plain word (auth: fix it), only a value with a figure in it
        (#"((?:^|(?<=[\s"'{(,;|&]))(?:[\w.-]{0,80}(?:password|passwd|passphrase|secret)|[\w.]{1,80}[-_][\w.-]{0,80}"# + word + #"):\s+)"# + value, "$1[hidden]"),
        (#"((?:^|(?<=[\s"'{(,;|&]))"# + word + #":\s+)(?=\S*\d)"# + value, "$1[hidden]"),
        // --token abc
        ("(" + start + #"--?[\w.-]{0,80}"# + word + #"\s+)"# + value, "$1[hidden]"),
        // curl -u name:abc
        ("(" + start + #"(?:-u|--user|--proxy-user)[\s=]*["']?[^\s:"'/]+:)"# + value, "$1[hidden]"),
        // programs with a short option of their own
        (program("sshpass|mysql|mysqldump|mysqlimport|mysqlshow|mysqladmin|mariadb[\\w-]*", "-p"), "$1[hidden]"),
        (#"(\bsshpass\s+-p\s+)"# + value, "$1[hidden]"),
        (program("redis-cli|redis-benchmark", #"(?:-a|AUTH|auth)\s+"#), "$1[hidden]"),
        (program("mongo|mongosh|mongodump|mongorestore|mongoexport|mongoimport|yt-dlp|youtube-dl", #"-p\s+"#), "$1[hidden]"),
        (program("sqlcmd|bcp|mosquitto_pub|mosquitto_sub", #"-P\s*"#), "$1[hidden]"),
        (program(#"ldap\w+"#, #"-w\s*"#), "$1[hidden]"),
        (program("docker|podman|nerdctl|helm|az|oc|skopeo|buildah|crane", #"login\s(?:[^|;&]{0,200}?\s)?-p\s*"#), "$1[hidden]"),
        (program("openssl", #"-[kK]\s+"#), "$1[hidden]"),
        (program("security", #"-[pPw]\s+"#), "$1[hidden]"),
        (program("mysqladmin", #"password\s+"#), "$1[hidden]"),
        (program("smbclient|smbutil|rpcclient", #"-U\s*["']?[^\s%"']+%"#), "$1[hidden]"),
        // https://name:abc@host, to the last @, since a password can hold one
        (#"(//[^/\s:@]*:)(?!\[hidden\]@)[^\s/]+@"#, "$1[hidden]@"),
        // addresses that are themselves a key: a live stream's, and a webhook's
        (#"(\brtmps?://[^\s"']+/)(?!\[hidden\])[^\s"'/]+(?=[\s"']|$)"#, "$1[hidden]"),
        (#"(\bhooks\.slack\.com/(?:services|workflows|triggers)/|\bdiscord(?:app)?\.com/api/(?:v\d+/)?webhooks/\d+/|\bapi\.telegram\.org/bot)(?!\[hidden\])[^\s"'?]+"#, "$1[hidden]"),
        // tokens whose own first letters say what they are
        (#"(?-i:(?<![A-Za-z0-9])(gh[pousr]_|github_pat_|glpat-|xox[a-z]-|xapp-|sk-|[spr]k_(?:live|test)_|whsec_|shp[a-z]{2}_|pypi-|tskey-|ya29\.|AIza|SG\.|eyJ)[\w.-]{12,})"#, "$1[hidden]"),
        (#"(?-i:(?<![A-Za-z0-9])(hf_|npm_|AKIA|ASIA)[A-Za-z0-9]{16,})"#, "$1[hidden]"),
    ].map { (try! NSRegularExpression(pattern: $0.0, options: [.caseInsensitive]), $0.1) }

    /// The argument that is a whole header: -H, then "Authorization: Digest username=…". All of it after the name goes.
    private static let header = try! NSRegularExpression(pattern: #"^((?:-H|--header=)?\s*(?:proxy-)?(?:authorization|(?:set-)?cookie)\s*:\s*).+$"#,
                                                         options: [.caseInsensitive, .dotMatchesLineSeparators])
    private static let bareFlag = try! NSRegularExpression(pattern: #"^--?[\w.-]{0,80}"# + word + "$", options: [.caseInsensitive])

    // MARK: hiding

    public static func text(_ s: String) -> String { rules.reduce(s) { replace($1.0, in: $0, with: $1.1) } }

    /// A command line as one piece of text. Each argument is taken first, so a value with spaces goes whole, then all of
    /// them together, for a value whose meaning is in an argument before it (sshpass -p abc).
    public static func command(_ a: [String]) -> String { text(args(a).joined(separator: " ")) }

    /// Also hides the value after a bare secret flag: --token abc123
    public static func args(_ a: [String]) -> [String] {
        var out: [String] = []
        var hideNext = false
        for x in a {
            if hideNext, x.range(of: #"^\d$"#, options: .regularExpression) == nil { out.append("[hidden]"); hideNext = false; continue }
            hideNext = bareFlag.firstMatch(in: x, range: NSRange(x.startIndex..., in: x)) != nil
            out.append(text(replace(header, in: x, with: "$1[hidden]")))
        }
        return out
    }

    private static func replace(_ rule: NSRegularExpression, in s: String, with kept: String) -> String {
        rule.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: kept)
    }
}
