import Foundation

/// Checks for the network extension readings (NetworkExtensions) and the `nehelper` card they go on, from the real output of
/// `systemextensionsctl list` and `scutil --nc list` on a Mac with one network extension and VPN profiles, all disconnected
/// (10 December 2026, macOS 27.2.1; profile names changed). `nehelper` then read 85 to 91% of a core, threads at priority 31.
extension Fixture {
    static let systemExtensionsList = """
    3 extension(s)
    --- com.apple.system_extension.network_extension (Go to 'System Settings > General > Login Items & Extensions > Network Extensions' to modify these system extension(s))
    enabled\tactive\tteamID\tbundleID (version)\tname\t[state]
    *\t*\tJ6S6Q257EK\tch.protonvpn.mac.WireGuard-Extension (6.5.2/3624198.2610060731)\tProton VPN WireGuard\t[activated enabled]
    *\t\tJ6S6Q257EK\tcom.example.filter (1.0/1)\tExample Filter\t[terminated waiting to uninstall on reboot]
    --- com.apple.system_extension.driver_extension (Go to 'System Settings > General > Login Items & Extensions > Driver Extensions' to modify these system extension(s))
    enabled\tactive\tteamID\tbundleID (version)\tname\t[state]
    *\t*\tQED4VVPZWA\tcom.logi.ghub.hidfilter (1.1.24.951033/1.1.24)\tLogitech G HUB HID Driver Extension\t[activated enabled]
    """

    static let connectionList = """
    Available network connection services in the current set (*=enabled):
    * (Disconnected)   FE492A79-2A31-4F3E-B4E6-BD89BF432E32 PPP --> MT65xx Preloader "MT65xx Preloader"               [PPP:Modem]
    * (Disconnected)   52916AB6-B60D-4486-9EC3-C5DF1435AF23 VPN (com.wireguard.macos) "Work-Tunnel"             [VPN:com.wireguard.macos]
    * (Disconnected)   FA9F6565-BC82-4180-B418-AF8890613B43 VPN (ch.protonvpn.mac) "ProtonVPN"                      [VPN:ch.protonvpn.mac]
    """

    static func nehelper(cores: Double = 0.9, now: Date) -> Evidence {
        let start = now.addingTimeInterval(-5 * 3600)
        let path = "/usr/libexec/nehelper"
        return Evidence(pid: 51149, name: "nehelper", path: path, args: [path], cwd: nil, start: start, mine: false,
                        coresNow: cores, coresAverage: 0.3, performanceShare: nil, memoryBytes: 4_000_000,
                        ancestors: [Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])], writing: [],
                        locks: [], progress: nil, bytesWrittenDuringSample: 0, lastOutput: nil, lastLine: nil, savesAsItGoes: false, workStart: start)
    }

    /// No example card yet: a card's wording goes to Phil as a render first (`coolhead wording` would list it).
    static func networkExtensionsSamples(_ now: Date) -> [(String, Card)] { [] }

    static func networkExtensionsChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let installed = NetworkExtensions.parseExtensions(systemExtensionsList)
        let vpns = NetworkExtensions.parseVPNs(connectionList)

        // only an extension macOS runs ([activated enabled]) counts, and only the network section: not a filter waiting to be
        // removed, and not a driver
        review.append(("net-ext-parse-extensions", installed == ["Proton VPN WireGuard"],
                       "\(installed ?? [])"))
        // a phone or modem (PPP) is not a VPN; each VPN is read connected or not
        review.append(("net-ext-parse-vpns", vpns == [.init(name: "Work-Tunnel", connected: false), .init(name: "ProtonVPN", connected: false)]
                       && NetworkExtensions.parseVPNs(connectionList.replacingOccurrences(of: "(Disconnected)   FA9F", with: "(Connected)   FA9F"))?.last
                           == .init(name: "ProtonVPN", connected: true), "\(vpns ?? [])"))
        // output that is not what was expected reads as unread (nil), not as "none installed"; an empty section reads empty
        let empty = "0 extension(s)\n--- com.apple.system_extension.network_extension (x)\nenabled\tactive\tteamID\tbundleID (version)\tname\t[state]\n"
        review.append(("net-ext-unread-is-not-none", NetworkExtensions.parseExtensions("") == nil && NetworkExtensions.parseExtensions("garbled") == nil
                       && NetworkExtensions.parseVPNs("") == nil && NetworkExtensions.parseExtensions(empty) == [], "unread: nil; empty section: []"))

        // the sentence says what is read: installed, and connected or not; nothing when nothing was read
        let facts = NetworkExtensions.Facts(extensions: installed, vpns: vpns)
        let on = NetworkExtensions.Facts(extensions: ["A", "B"], vpns: [.init(name: "Home", connected: true)])
        let s1 = facts.sentence == "Proton VPN WireGuard is turned on, and no VPN is connected."
            && on.sentence == "A and B are turned on, and Home is connected."
            && NetworkExtensions.Facts(extensions: [], vpns: []).sentence == "No network extension is turned on."
            && NetworkExtensions.Facts(extensions: nil, vpns: nil).sentence == nil
            && NetworkExtensions.Facts(extensions: nil, vpns: [.init(name: "Home", connected: false)]).sentence == "No VPN is connected."
        review.append(("net-ext-sentence", s1, facts.sentence ?? "nil"))

        // a built-in L2TP VPN is a VPN (scutil lists it as PPP), a modem is not; a quote in a name is kept; names are capped
        let l2tp = "Available network connection services in the current set (*=enabled):\n* (Connected)   AAAA PPP --> en0 \"Office \"Main\" VPN\"   [PPP:L2TP]\n* (Disconnected)   BBBB PPP --> x \"Phone\"   [PPP:Modem]\n"
        let l2 = NetworkExtensions.parseVPNs(l2tp)
        let many = NetworkExtensions.Facts(extensions: ["A", "A", "B", "C", "D", "E", String(repeating: "x", count: 50)], vpns: nil).sentence
        review.append(("net-ext-l2tp-quotes-names", l2 == [.init(name: "Office \"Main\" VPN", connected: true)]
                       && many == "A, B, C, and 3 more are turned on." , "\(l2 ?? []) | \(many ?? "nil")"))

        // an extension waiting for approval or removal is not counted as turned on, and the sentence does not say none is installed
        let waiting = "--- com.apple.system_extension.network_extension (x)\nenabled\tactive\tteamID\tbundleID (version)\tname\t[state]\n\t\tT\tb (1/1)\tAwaiting App\t[activated waiting for user]\n"
        review.append(("net-ext-waiting-not-counted", NetworkExtensions.parseExtensions(waiting) == []
                       && NetworkExtensions.Facts(extensions: [], vpns: nil).sentence?.contains("installed") == false, "turned on only"))

        // the reading is kept for a minute (the tools run once), and a failed run is not kept as an answer
        var runs = 0
        func tool(_ path: String, _ args: [String]) -> Data? { runs += 1; return (path.hasSuffix("scutil") ? connectionList : systemExtensionsList).data(using: .utf8) }
        let t0 = Date(timeIntervalSince1970: 5_000_000)
        NetworkExtensions.cache.value = (nil, nil)
        let a = NetworkExtensions.read(now: t0, run: tool), runsAfterFirst = runs
        _ = NetworkExtensions.read(now: t0.addingTimeInterval(30), run: tool)
        let cachedOnce = runs == runsAfterFirst
        _ = NetworkExtensions.read(now: t0.addingTimeInterval(61), run: tool)
        let again = runs == 2 * runsAfterFirst
        NetworkExtensions.cache.value = (nil, nil)
        let failed = NetworkExtensions.read(now: t0, run: { _, _ in nil })
        // a failed reading is kept 10 seconds, not a minute: the tools run again after that
        var reruns = 0
        _ = NetworkExtensions.read(now: t0.addingTimeInterval(5), run: { _, _ in reruns += 1; return nil })
        _ = NetworkExtensions.read(now: t0.addingTimeInterval(11), run: { _, _ in reruns += 1; return nil })
        let failKept = reruns == 2
        NetworkExtensions.cache.value = (nil, nil)
        review.append(("net-ext-read-kept-a-minute", a == facts && cachedOnce && again && failed == nil && failKept, "first \(a?.sentence ?? "nil"); runs \(runs)"))

        // the card: the helper's card says what is installed, never a cause, and says Cool Head cannot read why; any other
        // unknown service never gets the sentence; at background priority it keeps "normal"
        let e = nehelper(now: now)
        let r = BackgroundWork.Reading(cool: false, network: facts)
        let card = Card.make(e, now: now, busySince: now.addingTimeInterval(-5 * 60), background: r)
        let other = Card.make(unknownService(now: now), now: now, busySince: now.addingTimeInterval(-5 * 60), background: BackgroundWork.Reading(cool: false, network: facts))
        let unreadFacts = Card.make(e, now: now, busySince: now.addingTimeInterval(-5 * 60), background: BackgroundWork.Reading(cool: false, network: NetworkExtensions.Facts(extensions: nil, vpns: nil)))
        let causeWords = ["because", "caused by", "is the cause", "is using it"]
        let c1 = card.explanation.contains("nehelper is macOS's helper for network extensions, such as a VPN, a traffic filter, or a DNS proxy, and Cool Head cannot read which one keeps it busy. Proton VPN WireGuard is turned on, and no VPN is connected.")
            && !card.explanation.contains("adds heat") && !card.explanation.contains("battery")
            && !card.headline.contains("normal") && !causeWords.contains { card.explanation.contains($0) }
            && !other.explanation.contains("Proton") && !other.explanation.contains("network extensions")
            && !unreadFacts.explanation.contains("turned on") && unreadFacts.explanation.contains("does not know")
        review.append(("net-ext-card", c1, "\(card.headline) \(card.explanation) | other: \(other.explanation) | unread: \(unreadFacts.explanation)"))

        // the way to see what network software is installed: exact clicks naming the extension Cool Head read, only when one was
        // read, never for another service or at background priority, and always beside Search the web
        let step = card.fixes.first { $0.id == "network-extensions" }
        let noneOn = Card.make(e, now: now, busySince: now.addingTimeInterval(-5 * 60), background: BackgroundWork.Reading(cool: false, network: NetworkExtensions.Facts(extensions: [], vpns: [])))
        let lowCard = Card.make(e, now: now, busySince: now.addingTimeInterval(-5 * 60), background: BackgroundWork.Reading(cool: true, network: facts))
        let watching = Card.make(e, now: now, busySince: now.addingTimeInterval(-2 * 3600), background: r)
        let b1 = step?.title == "See what network software is installed"
            && step?.consequence == "This opens System Settings. Click General, then Login Items & Extensions. Scroll down to Extensions and click By Category. Find Network Extensions: it lists Proton VPN WireGuard. Cool Head does not turn anything off."
            && card.fixes.map(\.id) == ["network-extensions", "lookup"] && !(step?.recommended ?? true) && watching.fixes.map(\.id) == ["network-extensions", "lookup"]
            && watching.explanation.contains("cannot read which one keeps it busy")
            && !other.fixes.contains { $0.id == "network-extensions" } && !unreadFacts.fixes.contains { $0.id == "network-extensions" }
            && !noneOn.fixes.contains { $0.id == "network-extensions" } && !lowCard.fixes.contains { $0.id == "network-extensions" }
        // a name that ends in a period does not give two periods
        let dotted = Card.make(e, now: now, busySince: now.addingTimeInterval(-5 * 60), background: BackgroundWork.Reading(cool: false, network: NetworkExtensions.Facts(extensions: ["Foo Inc."], vpns: nil)))
        let b2 = dotted.fixes.first { $0.id == "network-extensions" }?.consequence.contains("it lists Foo Inc. Cool Head does not turn anything off.") == true
        review.append(("net-ext-where-to-look", b1 && b2, step?.consequence ?? "no step"))

        // the watcher's reading carries the facts for the helper only: another service gets none, and a kept reading is used
        NetworkExtensions.cache.value = (now, facts)
        let helperRead = BackgroundWork.read(nehelper(now: now), busySince: nil, efficiencyCores: 4, now: now, track: false)
        let otherRead = BackgroundWork.read(unknownService(now: now), busySince: nil, efficiencyCores: 4, now: now, track: false)
        NetworkExtensions.cache.value = (nil, nil)
        review.append(("net-ext-read-only-for-the-helper", helperRead.network == facts && otherRead.network == nil,
                       "helper: \(helperRead.network?.sentence ?? "nil"); other: \(otherRead.network?.sentence ?? "nil")"))

        // the free and Pro line is one set (Phil, 10 December 2026): the explanations are free, the list of past bursts is Pro; a
        // part moved into the set needs Pro
        let part = SlowdownSources.Part.networkExtensionFacts, bursts = SlowdownSources.Part.earlierBursts
        review.append(("net-ext-gate", SlowdownSources.available(part, pro: false) && SlowdownSources.available(part, pro: true)
                       && !SlowdownSources.available(bursts, pro: false) && SlowdownSources.available(bursts, pro: true)
                       && !SlowdownSources.available(part, pro: false, proOnly: [part]) && SlowdownSources.available(part, pro: true, proOnly: [part]),
                       "Pro only: \(SlowdownSources.proOnly)"))
        return review
    }
}
