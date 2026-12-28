import Foundation

/// What network software is installed on this Mac, for the card of `nehelper`: macOS's helper for network extensions (a VPN, a
/// traffic filter, a DNS proxy), which runs as root and is started by whatever has one installed. Cool Head can read which
/// network extensions are installed and which VPNs are connected; it cannot read which of them keeps `nehelper` busy, so the
/// card says what is installed and never names a cause (a statement is written only from a source).
///
/// Sources, both run as the person with no password (tested on macOS 27.2.1, 10 December 2026):
/// - `systemextensionsctl list`, whose section `com.apple.system_extension.network_extension` lists each extension with its
///   state (`[activated enabled]` is one macOS runs);
/// - `scutil --nc list`, macOS's list of network connection services, each `(Connected)` or `(Disconnected)`.
///
/// Lifetime: the facts are kept in memory for a minute, so a card shown for a while does not run two tools every tick, and
/// are never saved. Nothing leaves the Mac.
public enum NetworkExtensions {
    /// macOS's helper for network extensions (`/usr/libexec/nehelper`; Apple's NetworkExtension framework).
    public static let helperName = "nehelper"

    public struct VPN: Equatable {
        public let name: String
        public let connected: Bool
        public init(name: String, connected: Bool) { self.name = name; self.connected = connected }
    }

    public struct Facts: Equatable {
        /// Network extensions macOS runs ([activated enabled]), by the name the app gave them; nil when the list could not be read.
        public var extensions: [String]?
        /// VPN services; nil when the list could not be read.
        public var vpns: [VPN]?
        public init(extensions: [String]?, vpns: [VPN]?) { self.extensions = extensions; self.vpns = vpns }

        /// The extensions macOS runs, as a list for a sentence ("Proton VPN WireGuard"); nil when none was read.
        public var extensionList: String? {
            guard let e = extensions, !e.isEmpty else { return nil }
            return Facts.namesForSentence(e).text
        }

        /// The one sentence for a card, from what was read; nil when neither list said anything, so a failed read says nothing.
        /// "Proton VPN WireGuard is turned on, and no VPN is connected." Only what the lists say: an extension is "turned on"
        /// when macOS runs it ([activated enabled]); one waiting for approval, turned off, or waiting to be removed is not
        /// counted, and so is not called absent. Names are those apps and profiles give themselves: each is cut to 30
        /// characters, repeats are dropped, and over three are counted.
        public var sentence: String? {
            var parts: [String] = []
            if let e = extensions {
                if e.isEmpty { parts.append("no network extension is turned on") }
                else { let n = Facts.namesForSentence(e); parts.append("\(n.text) \(n.count == 1 ? "is" : "are") turned on") }
            }
            if let v = vpns, !v.isEmpty {
                let on = v.filter(\.connected).map(\.name)
                if on.isEmpty { parts.append("no VPN is connected") }
                else { let n = Facts.namesForSentence(on); parts.append("\(n.text) \(n.count == 1 ? "is" : "are") connected") }
            }
            guard !parts.isEmpty else { return nil }
            let s = parts.joined(separator: ", and ")
            return s.prefix(1).uppercased() + s.dropFirst() + "."
        }
    }

    // MARK: parsing

    /// The names of the network extensions macOS runs, from `systemextensionsctl list`; nil when its network extension
    /// section is missing (the output was not what was expected), which is not the same as an empty section.
    public static func parseExtensions(_ text: String) -> [String]? {
        var inSection = false, seen = false
        var names: [String] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("---") {
                inSection = line.contains("com.apple.system_extension.network_extension")
                seen = seen || inSection
                continue
            }
            guard inSection else { continue }
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            // enabled, active, team, "bundle (version)", name, [state]
            guard f.count >= 6, f[5].contains("[activated enabled]"), !f[4].isEmpty else { continue }
            names.append(f[4])
        }
        return seen ? names : nil
    }

    /// The VPN services, from `scutil --nc list` ("* (Disconnected) UUID VPN (com.wireguard.macos) "Name" [VPN:...]"). A
    /// phone or modem (PPP) is not a VPN. Nil when the output has no list header.
    public static func parseVPNs(_ text: String) -> [VPN]? {
        guard text.contains("Available network connection services") else { return nil }
        // a VPN service is "VPN (app)", "IPSec", or the built-in "PPP --> en0 ... [PPP:L2TP]" (or PPTP); a phone or modem is
        // "[PPP:Modem]". The name is between the first and last quote before the bracketed kind, so a quote inside it is kept.
        return text.split(separator: "\n").compactMap { line in
            guard let m = line.firstMatch(of: #/\((Connected|Connecting|Disconnected|Disconnecting|Invalid)\)\s+\S+\s+(\S+)\b.*?"(.*)"\s*\[([^\]]*)\]\s*$/#) else { return nil }
            let kind = String(m.4)
            guard m.2 == "VPN" || m.2 == "IPSec" || kind == "PPP:L2TP" || kind == "PPP:PPTP" else { return nil }
            return VPN(name: String(m.3), connected: m.1 == "Connected")
        }
    }

    // MARK: reading

    static let cache = Locked<(read: Date?, value: Facts?)>((nil, nil))
    /// A reading is kept for a minute; a failed one for 10 seconds, so a tool that is failing is not run every tick.
    static let keep: TimeInterval = 60, keepFailed: TimeInterval = 10

    /// The facts now; `run` is the tool runner (the selftest gives its own). The tools run outside the lock, so a slow one
    /// holds nobody else; two callers at once may both run them, and the later answer is kept.
    static func read(now: Date = Date(), run: (String, [String]) -> Data? = Hardware.run) -> Facts? {
        let kept = cache.withLock { $0 }
        if let at = kept.read, now.timeIntervalSince(at) >= 0, now.timeIntervalSince(at) < (kept.value == nil ? keepFailed : keep) { return kept.value }
        func text(_ path: String, _ args: [String]) -> String? { run(path, args).map { String(decoding: $0, as: UTF8.self) } }
        let f = Facts(extensions: text("/usr/bin/systemextensionsctl", ["list"]).flatMap(parseExtensions),
                      vpns: text("/usr/sbin/scutil", ["--nc", "list"]).flatMap(parseVPNs))
        let value = f.extensions == nil && f.vpns == nil ? nil : f
        cache.withLock { $0 = (now, value) }
        return value
    }
}

extension NetworkExtensions.Facts {
    /// Names for a sentence: repeats dropped, each cut to 30 characters, at most three, then "and 2 more".
    static func namesForSentence(_ names: [String]) -> (text: String, count: Int) {
        var seen = Set<String>(), unique: [String] = []
        for n in names where seen.insert(n).inserted { unique.append(n.count > 30 ? String(n.prefix(30)) + "…" : n) }
        guard unique.count > 3 else { return (Fmt.list(unique), unique.count) }
        return (Fmt.list(Array(unique.prefix(3)) + ["\(unique.count - 3) more"]), unique.count)
    }
}
