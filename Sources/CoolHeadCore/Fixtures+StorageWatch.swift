import Foundation

/// Checks for the storage card (see StorageWatch.swift): a fall needs 3 hours, every hour falling, and 2 GB; steps and
/// sleep are left out of the rate; the card shows only while the rate reaches the almost-full line within 3 days, or
/// once storage is almost full; and a cause is named only when a folder grew, or a program wrote, at least half the fall.
extension Fixture {
    static let gb: Double = 1_000_000_000

    /// Readings every 5 minutes for `hours`, falling `perHour` GB an hour to `endFree` GB at `now`, after `flat` hours
    /// that do not change.
    static func storagePoints(hours: Double, perHour: Double, endFree: Double, flat: Double = 2, clearable: Double = 0, now: Date) -> [StorageWatch.Point] {
        let n = Int(hours * 12), f = Int(flat * 12)
        let falling = (0...n).map { i -> StorageWatch.Point in
            let free = (endFree + perHour * Double(n - i) / 12) * gb
            return .init(at: now.addingTimeInterval(-Double(n - i) * 300), free: UInt64(free.rounded()), important: UInt64((free + clearable * gb).rounded()))
        }
        let before = (1...max(f, 1)).reversed().map { i -> StorageWatch.Point in
            let free = (endFree + perHour * hours) * gb
            return .init(at: now.addingTimeInterval(-hours * 3600 - Double(i) * 300), free: UInt64(free.rounded()), important: UInt64((free + clearable * gb).rounded()))
        }
        return (f > 0 ? before : []) + falling
    }

    static func icons(_ gbWritten: Double) -> StorageWatch.Writer {
        .init(name: "iconservicesagent", pid: 812, path: "/System/Library/CoreServices/iconservicesagent", bytes: UInt64(gbWritten * gb))
    }

    static func codeCache(_ grew: Double, during: TimeInterval) -> StorageWatch.Growth {
        .init(owner: "Visual Studio Code", app: "/Applications/Visual Studio Code.app", holds: "cache files",
              path: NSHomeDirectory() + "/Library/Caches/com.microsoft.VSCode", grew: UInt64(grew * gb), during: during)
    }

    static func storageWatchChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        typealias S = StorageWatch
        func fallText(_ f: S.Fall?) -> String { f.map { "\($0.hours) h, \(S.gbText($0.fallen)), \(S.gbText(UInt64($0.perHour)))/h" } ?? "none" }

        // a fall: 3 hours and 2 GB, not 2 hours or 1.5 GB; it ends at the first hour that does not fall
        let nine = S.fall(storagePoints(hours: 9, perHour: 1.9, endFree: 31, now: now))
        let two = S.fall(storagePoints(hours: 2, perHour: 3, endFree: 31, now: now))
        let small = S.fall(storagePoints(hours: 4, perHour: 0.3, endFree: 31, now: now))
        let r1 = nine?.hours == 9 && abs((nine?.perHour ?? 0) / gb - 1.9) < 0.05 && two == nil && small == nil
        review.append(("storage-fall-threshold", r1, "9 hours: \(fallText(nine)); 2 hours: \(fallText(two)); 0.3 GB an hour: \(fallText(small))"))

        // an hour that rises ends the run; a step (macOS clearing 10 GB, a 5 GB copy) is left out, so it neither ends
        // the run nor counts in the rate; a sleeping hour is passed over
        // 1 GB an hour down from 6 to 5 hours ago, up from 5 to 4 hours ago, then down again to now
        let rise = (0...72).map { i -> StorageWatch.Point in
            let h = Double(72 - i) / 12                     // hours before now
            let free = 31 + (h <= 4 ? h : h <= 5 ? 4 - (h - 4) : 3 + (h - 5))
            return .init(at: now.addingTimeInterval(-h * 3600), free: UInt64((free * gb).rounded()))
        }
        let rose = S.fall(rise)
        var purge = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now)
        for i in purge.indices where purge[i].at > now.addingTimeInterval(-3 * 3600) { purge[i].free += 10_000_000_000 }
        var copy = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now)
        for i in copy.indices where copy[i].at > now.addingTimeInterval(-2 * 3600) { copy[i].free -= 5_000_000_000 }
        let slept = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now).filter {
            !($0.at > now.addingTimeInterval(-4.5 * 3600) && $0.at < now.addingTimeInterval(-2.5 * 3600))
        }
        let p = S.fall(purge), c = S.fall(copy), s = S.fall(slept)
        let r2 = rose?.hours == 4 && p?.hours == 6 && abs((p?.perHour ?? 0) / gb - 1) < 0.05 && c?.hours == 6 && abs((c?.perHour ?? 0) / gb - 1) < 0.05
            && (s?.hours ?? 0) >= 4 && abs((s?.perHour ?? 0) / gb - 1) < 0.05
        // a runaway: large falls in a run count (more than 36 GB an hour, every reading a step), and 20 GB in 1 hour is
        // enough; 18 GB in 1.5 hours is not; two large falls an hour apart are still steps, each on its own
        let runaway = S.fall(storagePoints(hours: 2, perHour: 132, endFree: 30, now: now))
        let quick = S.fall(storagePoints(hours: 1.5, perHour: 16, endFree: 60, now: now))
        let slowQuick = S.fall(storagePoints(hours: 1.5, perHour: 12, endFree: 60, now: now))
        var twoSteps = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now)
        for i in twoSteps.indices {
            if twoSteps[i].at > now.addingTimeInterval(-4 * 3600) { twoSteps[i].free -= 5_000_000_000 }
            if twoSteps[i].at > now.addingTimeInterval(-2 * 3600) { twoSteps[i].free -= 5_000_000_000 }
        }
        let t2 = S.fall(twoSteps)
        let runawayCard = S.cards(storagePoints(hours: 2, perHour: 132, endFree: 30, now: now), now: now)
        let rFast = runaway?.hours == 2 && abs((runaway?.perHour ?? 0) / gb - 132) < 2 && quick?.hours == 2 && abs((quick?.perHour ?? 0) / gb - 16) < 0.5 && slowQuick == nil
            && t2?.hours == 6 && abs((t2?.perHour ?? 0) / gb - 1) < 0.05 && runawayCard.count == 1
        review.append(("storage-fall-fast", rFast, "132 GB an hour for 2 hours: \(fallText(runaway)), \(runawayCard.first?.card.headline ?? "no card"); 24 GB in 1.5 hours: \(fallText(quick)); 18 GB in 1.5 hours: \(fallText(slowQuick)); two 5 GB steps 2 hours apart: \(fallText(t2))"))

        review.append(("storage-fall-steps-and-sleep", r2, "a rising hour: \(fallText(rose)); a purge: \(fallText(p)); a 5 GB copy: \(fallText(c)); asleep 2 hours: \(fallText(s))"))

        // the card shows while the line is within 3 days: 1 GB an hour from 50 GB (20 hours) shows, from 120 GB (90 hours) does not
        let soon = S.cards(storagePoints(hours: 6, perHour: 1, endFree: 50, now: now), now: now)
        let far = S.cards(storagePoints(hours: 6, perHour: 1, endFree: 120, now: now), now: now)
        let steady = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 50, now: now), now: now)
        let r3 = soon.count == 1 && far.isEmpty && steady.isEmpty && soon.first?.needsLook == true
        review.append(("storage-horizon", r3, "\(soon.first?.card.headline ?? "none") | 100 hours away: \(far.count) cards | steady: \(steady.count) cards"))

        // almost full under 30 GB, falling or not; the line itself is not under it
        let low = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 14, now: now), now: now)
        let atLine = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 30, now: now), now: now)
        let justUnder = S.cards([.init(at: now, free: S.almostFull - 1)], now: now)
        let r4 = low.first?.card.headline == "Your Mac's storage has 14 GB free. It is almost full." && atLine.isEmpty && justUnder.first?.card.headline == "Your Mac's storage has 29 GB free. It is almost full."
        review.append(("storage-almost-full", r4, "\(low.first?.card.headline ?? "none") | at 30 GB: \(atLine.count) cards | a byte under: \(justUnder.first?.card.headline ?? "none")"))

        // a cause: a folder that grew at least half the fall beats a writer; a writer needs half the fall and 1 GB
        let fall = S.Fall(hours: 6, fallen: 12_000_000_000, perHour: 2_000_000_000, since: now.addingTimeInterval(-6 * 3600))
        let folderWins = S.cause(fall, folders: [codeCache(5, during: 4 * 3600)], writers: [icons(11)])
        let smallFolder = S.cause(fall, folders: [codeCache(3, during: 4 * 3600)], writers: [icons(11)])
        let smallWriter = S.cause(fall, folders: [], writers: [icons(5.9)])
        let r5 = folderWins == .folder(codeCache(5, during: 4 * 3600)) && smallFolder == .writer(icons(11)) && smallWriter == .unknown
            && S.cause(S.Fall(hours: 3, fallen: 1_200_000_000, perHour: 400_000_000, since: now.addingTimeInterval(-3 * 3600)), folders: [], writers: [icons(0.9)]) == .unknown
        review.append(("storage-cause-rule", r5, "folder 5 GB of 8: \(folderWins); folder 3 GB of 8: \(smallFolder); writer 5.9 GB of 12: \(smallWriter)"))

        // the options: the cause's own quit first; a part of macOS has a search; an unknown cause has making room, the
        // snapshots, and sending the case; almost full recommends Xcode's build data where there is enough
        let ids = storageWatchSamples(now).map { ($0.0, $0.1.fixes.map(\.id), $0.1.recommended?.id ?? "none") }
        let want: [String: ([String], String)] = [
            "storage-filling-icons": (["icons", "restart", "disk"], "icons"),
            "storage-filling-fast": (["disk", "snapshots", "share"], "disk"),
            "storage-filling-folder": (["quit", "folder"], "quit"),
            "storage-filling-unknown": (["disk", "snapshots", "share"], "disk"),
            "storage-almost-full": (["builddata", "disk"], "builddata"),
            "storage-almost-full-after-update": (["disk"], "disk"),
            "storage-almost-full-falling": (["quit", "disk", "lookup"], "quit"),
        ]
        func matches(_ x: (String, [String], String)) -> Bool { guard let w = want[x.0] else { return false }; return w.0 == x.1 && w.1 == x.2 }
        let r6 = ids.count == want.count && ids.allSatisfy(matches)
        review.append(("storage-options", r6, ids.map { "\($0.0): \($0.1.joined(separator: ",")) → \($0.2)" }.joined(separator: "; ")))

        // the icon store's guide: Oakley's two commands, exactly, each in its own copyable pane under the step that says to
        // copy it, never typed into a step's words; and across every sample card, a command sits under a step that exists
        let iconFix = storageWatchSamples(now).first { $0.0 == "storage-filling-icons" }?.1.fixes.first { $0.id == "icons" }
        var iconSteps: [String] = []
        if case .guide(let st)? = iconFix?.kind { iconSteps = st }
        let exact = iconFix?.commands == [4: "sudo rm -rfv /Library/Caches/com.apple.iconservices.store",
                                          5: "sudo find /private/var/folders/ \\( -name com.apple.dock.iconcache -or -name com.apple.iconservices \\) -exec rm -rfv {} \\;"]
        let typed = iconSteps.filter { $0.contains("sudo rm") || $0.contains("sudo find") }
        var misplaced: [String] = []
        for (id, c) in Wording.samples(now: now) {
            for f in c.fixes where !f.commands.isEmpty {
                guard case .guide(let st) = f.kind else { misplaced.append("\(id) \(f.id): commands on an option that is not a guide"); continue }
                for (i, cmd) in f.commands where !st.indices.contains(i) || cmd.isEmpty { misplaced.append("\(id) \(f.id): command at step \(i + 1) of \(st.count)") }
            }
        }
        let rCmd = exact && typed.isEmpty && iconSteps.count == 7 && misplaced.isEmpty
        review.append(("storage-icon-commands", rCmd, "commands \(iconFix?.commands.keys.sorted().map { $0 + 1 } ?? []) of \(iconSteps.count) steps, exact \(exact); typed into steps \(typed.count); misplaced \(misplaced.isEmpty ? "none" : misplaced.joined(separator: "; "))"))

        // the words: every sample follows the template, and its Nerdy stuff keeps the clarity rules and names its sources
        let made = storageWatchLive(now)
        var bad: [String] = []
        let sources = NerdyStuff.Source.allCases.map(\.rawValue)
        for (id, c) in made {
            bad += CardTemplate.problems(c.card).map { "\(id): \($0)" }
            for l in c.nerdy?.lines() ?? [] { bad += CardTemplate.clarity(l).map { "\(id): \($0)" } }
            for r in c.nerdy?.saw ?? [] where !sources.contains(r.source.rawValue) { bad.append("\(id): \(r.name) names no source") }
            if c.nerdy == nil { bad.append("\(id): no Nerdy stuff") }
        }
        review.append(("storage-words", bad.isEmpty, bad.isEmpty ? "\(made.count) cards follow the template" : bad.joined(separator: "; ")))
        return review
    }

    /// The sample cards as the app makes them, with their Nerdy stuff.
    static func storageWatchLive(_ now: Date) -> [(String, LiveCard)] {
        typealias S = StorageWatch
        var out: [(String, LiveCard)] = []
        func add(_ id: String, _ cards: [LiveCard]) { if let c = cards.first { out.append((id, c)) } }
        // a part of macOS writing as storage falls: the icon store's runaway (research 2.3)
        add("storage-filling-icons", S.cards(storagePoints(hours: 9, perHour: 1.9, endFree: 31, clearable: 4, now: now), writers: [icons(17)], now: now))
        // a runaway nothing Cool Head can read accounts for, too fast for the 3-hour rule (research N-025 F4)
        add("storage-filling-fast", S.cards(storagePoints(hours: 1.5, perHour: 60, endFree: 120, now: now), now: now))
        // an app's cache folder growing
        add("storage-filling-folder", S.cards(storagePoints(hours: 5, perHour: 2.8, endFree: 44, now: now),
                                              folders: [codeCache(11, during: 4 * 3600)], now: now))
        // nothing Cool Head can read accounts for it
        add("storage-filling-unknown", S.cards(storagePoints(hours: 4, perHour: 6, endFree: 52, now: now),
                                               writers: [icons(0.4)], now: now))
        // almost full, not falling, with Xcode's build data to delete and space macOS can clear
        add("storage-almost-full", S.cards(storagePoints(hours: 6, perHour: 0, endFree: 14, clearable: 9, now: now), buildData: 8_400_000_000, now: now))
        // almost full after a macOS update
        add("storage-almost-full-after-update", S.cards(storagePoints(hours: 6, perHour: 0, endFree: 16, clearable: 0.5, now: now),
                                                        update: ("macOS 26.2", now.addingTimeInterval(-2 * 3600)), now: now))
        // almost full and still falling, with an app writing
        add("storage-almost-full-falling", S.cards(storagePoints(hours: 5, perHour: 2, endFree: 12, now: now),
                                                   writers: [.init(name: "Docker", pid: 2210, path: "/Applications/Docker.app/Contents/MacOS/com.docker.backend",
                                                                   app: "/Applications/Docker.app", bytes: 9_000_000_000)], now: now))
        return out
    }

    /// For `coolhead wording` and screenshots.
    static func storageWatchSamples(_ now: Date) -> [(String, Card)] {
        storageWatchLive(now).map { ($0.0, $0.1.card) }
    }
}
