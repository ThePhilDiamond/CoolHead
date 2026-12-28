import Darwin
import Foundation

/// The one list of what Cool Head never stops, freezes, slows, or limits, whatever a card, a rule, or a limit asks:
/// every option that acts on a process (Watcher), the CPU limiter (CPULimiting), and Always cooler's rules ask it, and
/// anything a rule or limit already touches that turns out to be on it is released on the next sample, so it can't be
/// held by mistake. Cards ask `offersActions`, which goes one step further (below).
///
/// What's on it, and why:
/// - Cool Head itself, and its helpers: slowing itself would slow everything it does for you.
/// - Security, device management and VPN software (SecuritySoftware, below): stopping one can leave the Mac
///   unprotected, break an employer's rules, or look like tampering.
/// - macOS's own services: a program in macOS's folders that macOS started (its parent is launchd), such as nehelper
///   or WindowServer. A program in those folders that you started (a shell loop, /usr/bin/zip from Terminal) is your
///   work, and so is a script macOS's own interpreter runs for you; neither is on the list.
/// - Anything that isn't yours: another user's, or macOS's own (run as root). macOS doesn't let Cool Head change them,
///   so offering would be advice that can't work.
/// - A process whose program can't be read: Cool Head can't tell what it is, so it leaves it alone.
public enum Protected {
    public enum Reason: Equatable, Sendable {
        case coolHead
        case security(String)
        case macOS
        case notYours
        case unknown

        /// Why Cool Head won't act on it, as a clause: the panel shows "That did not work: <why>." when an action is
        /// refused, and the log says "Released <what>: <why>".
        public var why: String {
            switch self {
            case .coolHead: return "it is part of Cool Head"
            // the product isn't named: this goes into the activity log, which a problem report can carry to GitHub,
            // and which security tool an employer runs isn't for a public report
            case .security: return "it is security software, which Cool Head never slows or stops"
            case .macOS: return "it is part of macOS, and Cool Head never slows or stops macOS's own work"
            case .notYours: return "it is not yours, so macOS does not let Cool Head change it"
            case .unknown: return "Cool Head cannot tell what it is"
            }
        }
    }

    /// Why Cool Head leaves this process alone, or nil when it may act on it. `startedByMacOS`: its parent is launchd
    /// (or can't be read). A shell or language runtime in macOS's folders (Evidence.isRuntime) runs someone's script or
    /// command, so it's never macOS's own. `script`: it runs a script (Evidence.script), so a program that can't be read
    /// still counts as yours.
    /// `app`: where Cool Head is installed (see isCoolHead).
    public static func reason(path: String?, name: String, mine: Bool, startedByMacOS: Bool, script: Bool,
                              app: String = Bundle.main.bundlePath) -> Reason? {
        if let p = path, isCoolHead(p, app: app) { return .coolHead }
        if let p = SecuritySoftware.product(path: path, name: name) { return .security(p.name) }
        if let p = path, CaseReport.isMacOS(p), startedByMacOS, !Evidence.isRuntime(path: p, name: name) { return .macOS }
        if !mine { return .notYours }
        if path == nil && !script { return .unknown }
        return nil
    }

    /// The same, for a card's process.
    public static func reason(_ e: Evidence) -> Reason? {
        reason(path: e.path, name: e.name, mine: e.mine, startedByMacOS: e.ancestors.first.map { $0.pid == 1 } ?? true,
               script: e.runsCode)
    }

    /// The same, for a running process by its number, as rules, limits, and paused jobs hold them: read afresh each
    /// time, so a number reused by another process is judged as that process. Nil only when it has gone (there's
    /// nothing to protect). macOS doesn't let an app read a process run as root, as most of macOS's own are, so one
    /// that is running but can't be read isn't yours.
    public static func reason(pid: pid_t) -> Reason? {
        if pid == getpid() { return .coolHead }
        guard let b = Proc.bsd(pid) else {
            if kill(pid, 0) == 0 { return .unknown }
            return errno == EPERM ? .notYours : nil
        }
        return reason(path: Proc.path(pid), name: b.name, mine: b.uid == getuid(), startedByMacOS: b.ppid <= 1, script: false)
    }

    /// An app chosen with Always cooler's + button: nil when it may have a rule. Links are followed first:
    /// /Applications/Safari.app is a link to macOS's own copy.
    public static func reason(appPath given: String) -> Reason? {
        let appPath = resolvedPath(given)
        if isCoolHead(appPath + "/") { return .coolHead }
        let name = ((appPath as NSString).lastPathComponent as NSString).deletingPathExtension
        if let p = SecuritySoftware.product(path: appPath + "/", name: name) { return .security(p.name) }
        if CaseReport.isMacOS(appPath) { return .macOS }
        return nil
    }

    /// Whether a card offers to stop, pause, slow, or limit it. Further than `reason`: a card never offers it for any
    /// program in macOS's folders, even one you started (/usr/bin/zip from Terminal), since it can't tell you what
    /// stopping that breaks; a script macOS's interpreter runs for you is still yours.
    public static func offersActions(_ e: Evidence) -> Bool {
        reason(e) == nil && !(!e.runsCode && (e.path.map(CaseReport.isMacOS) ?? true))
    }

    /// Whether a card offers to quit or force quit it, as the Apple menu's Force Quit does: an app you opened, macOS's
    /// own included (Safari, Mail), but never security software, Cool Head, or what isn't yours.
    public static func offersQuit(_ e: Evidence) -> Bool { allowsForceQuit(reason(e), path: e.path) }

    /// Whether Force quit may end it: anything not on the list, and an app of macOS's that you open, as the Apple menu's
    /// Force Quit lists them: one in an Applications folder (Mail, Safari) or Finder; never one of macOS's services, or
    /// a part of macOS that happens to be an app (the Dock, Control Center, the login window).
    public static func allowsForceQuit(_ r: Reason?, path: String?) -> Bool {
        guard let r else { return true }
        guard r == .macOS, let p = path, let at = p.range(of: ".app/Contents/MacOS/") else { return false }
        let bundle = String(p[..<at.lowerBound]) + ".app"
        return Served.isUserOpened(bundle) || bundle == "/System/Library/CoreServices/Finder.app"
    }

    /// Why a quit or restart option can't be offered for this app (security software, or Cool Head itself), or nil;
    /// macOS's own apps, such as Safari, can be quit like any other. Card.init leaves such options out of every card.
    public static func quitRefusal(_ k: Fix.Kind) -> Reason? {
        switch k {
        case .quitApp(let b), .restartBrowser(let b):
            let r = reason(appPath: b)
            return r == .macOS ? nil : r
        default: return nil
        }
    }

    /// The path with every link followed, as the kernel reports a program's (/private/var, not /var: Foundation's
    /// resolvingSymlinksInPath takes /private off again, so it never matches the kernel's); as given if it can't be.
    static func resolvedPath(_ path: String) -> String {
        guard let r = realpath(path, nil) else { return path }
        defer { free(r) }
        return String(cString: r)
    }

    /// Inside Cool Head's own app (the app, its command-line tool, its Chrome helper), wherever it's installed.
    /// `app`: where Cool Head is; the selftest, which doesn't run from inside it, gives one. The kernel reports a
    /// program's path with links followed and in the disk's own letter case, which the app's own path may not be (opened
    /// through a link, or typed in another case), so both are compared that way.
    static func isCoolHead(_ path: String, app: String = Bundle.main.bundlePath) -> Bool {
        guard app.hasSuffix(".app") else { return false }
        let real = resolvedPath(app).lowercased()
        return path.lowercased().hasPrefix(real + "/") || path.lowercased().hasPrefix(app.lowercased() + "/")
    }
}

/// Security, device management and VPN software. Cool Head never offers to stop, slow or quit it: stopping one can
/// leave the Mac unprotected, break an employer's rules, or look like tampering.
///
/// The product list is from System Sentinel's `SecurityAgents.swift` (MIT License, Copyright (c) 2026 Andrew Baker,
/// https://github.com/andrewbakercloudscale/system-sentinel); see THIRD_PARTY_NOTICES.md.
public enum SecuritySoftware {
    public enum Kind { case security, vpn }

    static let known: [(match: [String], name: String, kind: Kind)] = [
        (["avasecurity", "ava.reveal", "avareveal", "ava-reveal", "ava_reveal"], "Ava Reveal", .security),
        (["forcepoint", "websense", "fpneo"], "Forcepoint", .security),
        (["code42", "incydr"], "Code42 Incydr", .security),
        (["digitalguardian", "dgagent", "com.dg."], "Digital Guardian", .security),
        (["symantec", "edpa"], "Symantec", .security),
        (["netskope", "stagentsvc"], "Netskope", .security),
        (["crowdstrike", "falcond"], "CrowdStrike Falcon", .security),
        (["sentinelone", "sentineld", "sentinelagent"], "SentinelOne", .security),
        (["wdav", "com.microsoft.wdav", "microsoft defender"], "Microsoft Defender", .security),
        (["jamf.protect", "jamfprotect"], "Jamf Protect", .security),
        (["mcafee", "trellix"], "Trellix (McAfee)", .security),
        (["sophos"], "Sophos", .security),
        (["carbonblack", "cbagentd"], "Carbon Black", .security),
        (["paloaltonetworks", "cortex xdr", "com.paloaltonetworks.cortex"], "Cortex XDR", .security),
        (["elastic-endpoint", "co.elastic.endpoint"], "Elastic Endpoint", .security),
        (["ampdaemon", "com.cisco.endpoint", "cisco.amp"], "Cisco Secure Endpoint", .security),
        (["eset"], "ESET", .security),
        (["kaspersky"], "Kaspersky", .security),
        (["tanium"], "Tanium", .security),
        (["teramind"], "Teramind", .security),
        (["activtrak"], "ActivTrak", .security),
        (["zscaler"], "Zscaler", .security),
        (["intunemdm", "com.microsoft.intune", "companyportal", "company portal"], "Microsoft Intune", .security),
        (["jamf"], "Jamf", .security),
        (["kandji"], "Kandji", .security),
        (["mosyle"], "Mosyle", .security),
        (["addigy"], "Addigy", .security),
        (["workspaceone", "airwatch", "hubcli"], "Workspace ONE", .security),
        (["cloudflare warp", "warp-svc", "com.cloudflare.1dot1dot1dot1"], "Cloudflare WARP", .vpn),
        (["tailscale"], "Tailscale", .vpn),
        (["globalprotect", "pangps"], "GlobalProtect", .vpn),
        (["vpnagentd", "acvpnagent", "anyconnect"], "Cisco Secure Client", .vpn),
        (["openvpn"], "OpenVPN", .vpn),
        (["wireguard"], "WireGuard", .vpn),
        (["nordvpn"], "NordVPN", .vpn),
        (["fortitray", "forticlient", "fortivpn"], "FortiClient", .vpn),
    ]

    /// The product a process belongs to, from its path, name and app's bundle identifier. A pattern must start a word
    /// ("eset" matches ESET or com.eset, never the middle of "Reset"). macOS's own programs are never matched. Folders
    /// count only where software is installed (/Applications, /Library, /opt, /usr/local); anywhere else (your own
    /// folders, a temporary folder, another disk) only the program's own name and the apps it's inside count:
    /// ~/dev/sophos-demo/server is the person's work, not Sophos.
    public static func product(path: String?, name: String) -> (name: String, kind: Kind)? {
        if let p = path, CaseReport.isMacOS(p) { return nil }
        let installed = ["/Applications/", "/Library/", "/opt/", "/usr/local/"]
        let place = path.map { p in
            installed.contains(where: p.hasPrefix) ? p : p.split(separator: "/").filter { $0.hasSuffix(".app") }.joined(separator: " ") + " " + (p as NSString).lastPathComponent
        } ?? ""
        var text = name + " " + place
        if let p = path, let r = p.range(of: ".app/"), let id = Bundle(path: String(p[..<r.lowerBound]) + ".app")?.bundleIdentifier {
            text += " " + id
        }
        let t = text.lowercased()
        func starts(_ pattern: String) -> Bool {
            var from = t.startIndex
            while let r = t.range(of: pattern, range: from..<t.endIndex) {
                if r.lowerBound == t.startIndex || !t[t.index(before: r.lowerBound)].isLetter { return true }
                from = t.index(after: r.lowerBound)
            }
            return false
        }
        return known.first { $0.match.contains(where: starts) }.map { ($0.name, $0.kind) }
    }
}

/// Apps that keep a folder in step with the cloud. Busy while catching up is normal; pausing is the fix that loses
/// nothing (from System Sentinel's advice, adapted).
public enum SyncApps {
    static let known: [String: String] = [
        "com.google.drivefs": "Google Drive",
        "com.getdropbox.dropbox": "Dropbox",
        "com.microsoft.OneDrive": "OneDrive",
        "com.microsoft.OneDrive-mac": "OneDrive",
        "com.box.desktop": "Box",
    ]

    /// The sync app a process belongs to (any process inside its app bundle), by bundle identifier.
    public static func app(bundle: String?) -> String? {
        guard let b = bundle else { return nil }
        if let id = Bundle(path: b)?.bundleIdentifier { return known[id] }
        // not installed here (as in the selftest): by the app's own name
        let name = ((b as NSString).lastPathComponent as NSString).deletingPathExtension
        return Set(known.values).contains(name) ? name : nil
    }
}
