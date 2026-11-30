import Foundation

/// Checks for what the storage watch keeps between readings (see StorageReadings.swift): the saved history of free
/// storage, across a restart of Cool Head; what each program wrote over a fall; the folders' growth over a fall; and the
/// folders measured. Every lifetime rule written there has a check here.
extension Fixture {
    static func storageReadingsSamples(_ now: Date) -> [(String, Card)] { [] }

    static func storageReadingsChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        typealias S = StorageWatch
        func pt(_ hoursAgo: Double, _ freeGB: Double) -> S.Point { .init(at: now.addingTimeInterval(-hoursAgo * 3600), free: UInt64(freeGB * gb)) }

        // the history: kept in order, a reading later than a new one (the clock set back) dropped, 48 hours kept
        var h = S.History()
        h.add(pt(50, 100)); h.add(pt(47, 99)); h.add(pt(1, 98)); h.add(pt(2, 97))
        let inOrder = h.points.map(\.free) == [UInt64(99 * gb), UInt64(97 * gb)]
        h.add(pt(0, 96))
        let trimmed = h.points.count == 3 && h.points.first?.free == UInt64(99 * gb)
        var big = S.History()
        for i in 0..<(S.History.maxPoints + 10) { big.add(.init(at: now.addingTimeInterval(Double(i - S.History.maxPoints - 10) * 60), free: 1)) }
        // saved and read back; a reading from the future (the clock set back since), one over 48 hours old, a row of the
        // wrong shape, and a saved value that is not readings are left out
        var saved = S.History([pt(3, 50), pt(2, 49)]); saved.add(.init(at: now, free: 48_000_000_000, important: 60_000_000_000))
        let back = S.History.decoded(saved.encoded(), now: now)
        let roundTrip = back == saved && back.points.last?.important == 60_000_000_000 && back.points.first?.important == nil
        let t = now.timeIntervalSinceReferenceDate
        let rows: [[Double]] = [[t + 600, 1e9, -1], [t - 49 * 3600, 1e9, -1], [1, 2], [t - 60, -5, -1], [t - 60, 2e9, 3e9]]
        let odd = S.History.decoded(try? JSONEncoder().encode(rows), now: now)
        let junk = S.History.decoded(Data("not readings".utf8), now: now).points.isEmpty && S.History.decoded(nil, now: now).points.isEmpty
        let rH = inOrder && trimmed && big.points.count == S.History.maxPoints && roundTrip
            && odd.points == [S.Point(at: Date(timeIntervalSinceReferenceDate: t - 60), free: 2_000_000_000, important: 3_000_000_000)] && junk
        review.append(("storage-history-lifetime", rH, "in order \(inOrder); 48 hours \(trimmed); ceiling \(big.points.count); saved and read \(roundTrip) (\(back.points.count) of \(saved.points.count), important \(back.points.map { $0.important.map { MemoryAdvice.diskGB($0) } ?? "none" }.joined(separator: ", "))); odd rows kept \(odd.points.count) of 5; junk \(junk)"))

        // across a restart of Cool Head: 3 hours of falling read and saved, Cool Head quits, starts again 30 minutes later
        // and reads 4 hours more; the gap adds no time and no change, and the fall runs across it, from the first part's start
        let before = storagePoints(hours: 7.5, perHour: 1, endFree: 40, flat: 1, now: now).filter { $0.at <= now.addingTimeInterval(-4.5 * 3600) }
        let first = S.History(before)
        var second = S.History.decoded(first.encoded(), now: now.addingTimeInterval(-4 * 3600))
        for p in storagePoints(hours: 4, perHour: 1, endFree: 40, flat: 0, now: now) { second.add(p) }
        let across = S.fall(second.points)
        let fallStart = now.addingTimeInterval(-7.5 * 3600)
        let rR = second.points.count == before.count + 49 && across?.hours == 8 && abs((across?.perHour ?? 0) / gb - 1) < 0.05
            && abs((across?.since.timeIntervalSince(fallStart) ?? 999)) < 1 && S.cards(second.points, now: now).count == 1
        review.append(("storage-history-restart", rR, "fall across a 30-minute restart: \(across.map { "\($0.hours) h, \(S.gbText(UInt64($0.perHour)))/h, from \(Int(now.timeIntervalSince($0.since) / 60)) minutes ago" } ?? "none")"))

        // a run starts at its first counted reading; it is any length (the folders' first scan waits for 1 hour of it),
        // and none while free storage is not falling
        let nine = S.fall(storagePoints(hours: 9, perHour: 1.9, endFree: 31, now: now))
        let short = S.run(storagePoints(hours: 0.5, perHour: 1, endFree: 31, now: now))
        let steady = S.run(storagePoints(hours: 3, perHour: 0, endFree: 31, now: now))
        let rS = nine.map { abs($0.since.timeIntervalSince(now.addingTimeInterval(-9 * 3600))) < 1 } == true && short?.hours == 1
            && short.map { abs($0.since.timeIntervalSince(now.addingTimeInterval(-1800))) < 1 } == true && S.fall(storagePoints(hours: 0.5, perHour: 1, endFree: 31, now: now)) == nil
            && steady == nil
        review.append(("storage-fall-since", rS, "9 hours begins \(nine.map { Int(now.timeIntervalSince($0.since) / 60) } ?? -1) minutes ago; a 30-minute run: \(short.map { "\($0.hours) h" } ?? "none"); steady: \(steady == nil ? "none" : "a run")"))

        // the write log: a program counted from its sample at the fall's start; one started during the fall from nothing;
        // one first seen part-way (Cool Head started late) from its first sample; one under 100 MB never kept; one that
        // ended dropped; a process ID that comes back with another start time is another program, which started during
        // the fall
        let since = now.addingTimeInterval(-3 * 3600)
        let early = now.addingTimeInterval(-86400), late = now.addingTimeInterval(-3600)
        func pw(_ pid: Int32, _ start: Date, _ name: String, _ gbs: Double) -> S.ProcessWrites {
            .init(pid: pid, start: start, name: name, path: "/Applications/\(name).app/Contents/MacOS/\(name)", app: "/Applications/\(name).app", written: UInt64(gbs * gb))
        }
        var log = S.WriteLog()
        log.note([pw(10, early, "Steady", 2), pw(11, early, "Tiny", 0.05), pw(12, early, "Ends", 3)], at: now.addingTimeInterval(-4 * 3600))
        log.note([pw(10, early, "Steady", 3), pw(11, early, "Tiny", 0.06), pw(12, early, "Ends", 4)], at: since)
        log.note([pw(10, early, "Steady", 6), pw(11, early, "Tiny", 0.07), pw(12, early, "Ends", 4.5), pw(13, late, "Starts", 1.5)], at: late)
        log.note([pw(10, early, "Steady", 9), pw(11, early, "Tiny", 0.08), pw(13, late, "Starts", 2.5), pw(12, late, "Reused", 0.2)], at: now)
        let w = Dictionary(uniqueKeysWithValues: log.writers(since: since).map { ($0.name, $0.bytes) })
        var lateLog = S.WriteLog()
        lateLog.note([pw(10, early, "Steady", 6)], at: late)
        lateLog.note([pw(10, early, "Steady", 9)], at: now)
        // samples over 48 hours old go, but the newest of them stays as a starting point; a clock set back drops the
        // samples later than the new one
        var old = S.WriteLog()
        for hAgo in [60.0, 55, 50, 1, 0] { old.note([pw(20, now.addingTimeInterval(-70 * 3600), "Old", 10 - hAgo / 10)], at: now.addingTimeInterval(-hAgo * 3600)) }
        let oldSamples = old.entries.values.first?.samples.count ?? 0
        let fromOld = old.writers(since: now.addingTimeInterval(-49 * 3600)).first?.bytes
        var setBack = S.WriteLog()
        setBack.note([pw(30, early, "Back", 1)], at: now.addingTimeInterval(-3600))
        setBack.note([pw(30, early, "Back", 2)], at: now)
        setBack.note([pw(30, early, "Back", 3)], at: now.addingTimeInterval(-1800))
        let backSamples = setBack.entries.values.first?.samples.map(\.at)
        let rW = w["Steady"] == UInt64(6 * gb) && w["Starts"] == UInt64(2.5 * gb) && w["Tiny"] == nil && w["Ends"] == nil && w["Reused"] == UInt64(0.2 * gb)
            && log.count == 3 && lateLog.writers(since: since).first?.bytes == UInt64(3 * gb)
            && oldSamples == 3 && fromOld == UInt64(5 * gb)
            && backSamples == [now.addingTimeInterval(-3600), now.addingTimeInterval(-1800)]
        review.append(("storage-write-log", rW, "\(w.sorted { $0.key < $1.key }.map { "\($0.key) \(S.gbText($0.value))" }.joined(separator: ", ")); kept \(log.count); first seen late \(lateLog.writers(since: since).first.map { S.gbText($0.bytes) } ?? "none"); 48 hours: \(oldSamples) samples, \(fromOld.map { S.gbText($0) } ?? "none"); clock set back: \(backSamples?.count ?? 0) samples"))

        // the folder log: no scan before a fall has run 1 hour, then one every 30 minutes; growth from a folder's first
        // measurement to its last; a folder seen once, or one that shrank, has none; all go when the fall ends
        let vscode = S.Folder(path: "/x/Caches/com.microsoft.VSCode", owner: "Visual Studio Code", app: "/Applications/Visual Studio Code.app", holds: "cache files")
        let logs = S.Folder(path: "/x/Logs/Noisy", owner: "Noisy", holds: "logs")
        let fresh = S.Folder(path: "/x/Caches/New", owner: "New", holds: "cache files")
        let run = S.Fall(hours: 2, fallen: 4_000_000_000, perHour: 2_000_000_000, since: now.addingTimeInterval(-2 * 3600))
        let youngRun = S.Fall(hours: 1, fallen: 1_000_000_000, perHour: 2_000_000_000, since: now.addingTimeInterval(-1800))
        var fl = S.FolderLog()
        let dueNone = fl.due(nil, now: now), dueYoung = fl.due(youngRun, now: now), dueFirst = fl.due(run, now: now)
        fl.note(.init(at: now.addingTimeInterval(-3 * 3600), folders: [(vscode, UInt64(1))]))         // from an earlier fall
        fl.follow(run)
        let droppedOld = fl.scans.isEmpty
        fl.note(.init(at: now.addingTimeInterval(-3600), folders: [(vscode, UInt64(2 * gb)), (logs, UInt64(5 * gb))]))
        let dueSoon = fl.due(run, now: now.addingTimeInterval(-3600 + 20 * 60)), dueLater = fl.due(run, now: now.addingTimeInterval(-1800))
        fl.note(.init(at: now, folders: [(vscode, UInt64(6 * gb)), (logs, UInt64(4 * gb)), (fresh, UInt64(9 * gb))]))
        let grown = fl.growth()
        var ended = fl; ended.follow(nil)
        let rF = !dueNone && !dueYoung && dueFirst && droppedOld && !dueSoon && dueLater
            && grown == [S.Growth(owner: "Visual Studio Code", app: "/Applications/Visual Studio Code.app", holds: "cache files", path: vscode.path, grew: UInt64(4 * gb), during: 3600)]
            && ended.scans.isEmpty
        review.append(("storage-folder-log", rF, "due: none \(dueNone), 30 minutes \(dueYoung), 2 hours \(dueFirst), 20 minutes after a scan \(dueSoon), 30 minutes after \(dueLater); earlier fall's scan dropped \(droppedOld); growth \(grown.map { "\($0.owner) \(S.gbText($0.grew))" }); after the fall \(ended.scans.count) scans"))

        // the card names the folder from the log, as the app passes it
        let falling = storagePoints(hours: 5, perHour: 2.8, endFree: 33, now: now)
        let card = S.cards(falling, folders: grown, writers: [], now: now).first
        let rC = card?.card.explanation.contains("Visual Studio Code's cache files grew 4 GB in the last 1 hour.") == true
        review.append(("storage-folder-on-card", rC, card?.card.explanation ?? "no card"))

        // a folder's owner from its name: a bundle ID with an app found; anything else, the name itself
        var asked: [String] = []
        func lookup(_ id: String) -> (name: String, bundle: String?)? {
            asked.append(id)
            let apps: [String: (String, String?)] = ["com.microsoft.VSCode": ("Visual Studio Code", "/Applications/Visual Studio Code.app"), "com.apple.Siri": ("Siri", nil)]
            return apps[id].map { (name: $0.0, bundle: $0.1) }
        }
        let owners = ["com.microsoft.VSCode", "com.apple.Siri", "com.apple.iconservices", "Xcode", "com..x", "foo.bar"].map { S.owner($0, app: lookup) }
        let rO = owners.map(\.0) == ["Visual Studio Code", "Siri", "com.apple.iconservices", "Xcode", "com..x", "foo.bar"]
            && owners.map(\.1) == ["/Applications/Visual Studio Code.app", nil, nil, nil, nil, nil]
            && asked == ["com.microsoft.VSCode", "com.apple.Siri", "com.apple.iconservices"]
        // an app the person can quit: in Applications or a folder in it, never a helper app inside another app's bundle
        // (found on a real Mac: Chrome's helper's cache folder was offered Quit)
        let q = ["/Applications/Visual Studio Code.app", "/Applications/Utilities/Thing.app", "/h/Applications/Mine.app",
                 "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app",
                 "/System/Applications/Notes.app", "/Applications/NotAnApp", "/Library/Apps/Other.app"].map { S.quittable($0, home: "/h") }
        let rQ = q == [true, true, true, false, false, false, false]
        // a program inside an app is quit by quitting its app, so the option names the app
        let helper = S.Writer(name: "com.docker.backend", pid: 3, path: "/Applications/Docker.app/Contents/MacOS/com.docker.backend",
                              app: "/Applications/Docker.app", bytes: 9_000_000_000)
        let quitTitle = S.cards(storagePoints(hours: 5, perHour: 2, endFree: 12, now: now), writers: [helper], now: now).first?.card.fixes.first { $0.id == "quit" }?.title
        review.append(("storage-app-quittable", rQ && quitTitle == "Quit Docker to stop it", "\(q); a helper's option: \(quitTitle ?? "none")"))
        review.append(("storage-folder-owner", rO, owners.map { "\($0.0)\($0.1 == nil ? "" : " (can quit)")" }.joined(separator: "; ") + "; looked up \(asked.count) of 6"))

        // the roots, and a scan of a made-up tree: each child by its size, files too, links and unreadable roots left out,
        // and Chrome's folder whole
        let roots = S.roots(home: "/h", userCache: "/c", userTemp: "/t")
        let noDarwin = S.roots(home: "/h", userCache: nil, userTemp: nil)
        let rRoots = roots.map(\.path) == ["/h/Library/Caches", "/c", "/t", "/h/Library/Logs", "/h/Library/Developer"]
            && roots.map(\.holds) == ["cache files", "cache files", "temporary files", "logs", "developer files"] && noDarwin.count == 3
        let dir = NSTemporaryDirectory() + "coolhead-selftest-storage-\(getpid())-\(UUID().uuidString.prefix(8))"
        let fm = FileManager.default
        var scanned: [(S.Folder, UInt64)] = []
        if (try? fm.createDirectory(atPath: dir + "/Caches/com.example.app/sub", withIntermediateDirectories: true)) != nil {
            fm.createFile(atPath: dir + "/Caches/com.example.app/sub/a", contents: Data(count: 200_000))
            fm.createFile(atPath: dir + "/Caches/loose.log", contents: Data(count: 50_000))
            try? fm.createSymbolicLink(atPath: dir + "/Caches/link", withDestinationPath: dir + "/Caches/com.example.app")
            try? fm.createDirectory(atPath: dir + "/Chrome", withIntermediateDirectories: true)
            fm.createFile(atPath: dir + "/Chrome/Local State", contents: Data(count: 10_000))
            scanned = S.scan([S.Root(path: dir + "/Caches", holds: "cache files"), S.Root(path: dir + "/Missing", holds: "logs")],
                             chrome: (dir + "/Chrome", nil), app: { $0 == "com.example.app" ? (name: "Example", bundle: nil) : nil })
            try? fm.removeItem(atPath: dir)
        }
        let byName = Dictionary(uniqueKeysWithValues: scanned.map { (($0.0.path as NSString).lastPathComponent, $0) })
        let rScan = rRoots && scanned.count == 3 && (byName["com.example.app"]?.1 ?? 0) >= 200_000 && byName["com.example.app"]?.0.owner == "Example"
            && (byName["loose.log"]?.1 ?? 0) >= 50_000 && byName["link"] == nil
            && byName["Chrome"]?.0.owner == "Google Chrome" && byName["Chrome"]?.0.holds == "data" && !fm.fileExists(atPath: dir)
        review.append(("storage-folder-scan", rScan, "roots \(rRoots); \(scanned.map { "\(($0.0.path as NSString).lastPathComponent) \($0.1 / 1000) KB, \($0.0.owner)" }.joined(separator: "; ")); cleaned \(!fm.fileExists(atPath: dir))"))

        // the update: within a day, by its version; not after a day, not from the future, not when none
        let u = BackgroundWork.Update(version: "26.2", date: now.addingTimeInterval(-2 * 3600))
        let rU = S.recentUpdate(u, now: now)?.name == "macOS 26.2"
            && S.recentUpdate(.init(version: "26.2", date: now.addingTimeInterval(-25 * 3600)), now: now) == nil
            && S.recentUpdate(.init(version: "26.2", date: now.addingTimeInterval(600)), now: now) == nil && S.recentUpdate(nil, now: now) == nil
        // inputs the samples miss: readings out of order, a reading of 0 free, and a folder and a writer exactly at half the
        // fall (named) and a byte under (not)
        let ordered = storagePoints(hours: 6, perHour: 2, endFree: 40, now: now)
        var shuffled = ordered; shuffled.reverse(); shuffled.swapAt(3, 40)
        let zero = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 0, now: now), now: now).first?.card.headline
        let f12 = S.Fall(hours: 6, fallen: 12_000_000_000, perHour: 2_000_000_000, since: now.addingTimeInterval(-6 * 3600))
        func folder(_ b: UInt64) -> S.Growth { .init(owner: "Edge", app: nil, holds: "logs", path: "/x/Edge", grew: b, during: 4 * 3600) }
        func writer(_ b: UInt64) -> S.Writer { .init(name: "edge", pid: 1, path: "/x/edge", bytes: b) }
        let edges = [S.cause(f12, folders: [folder(4_000_000_000)], writers: []), S.cause(f12, folders: [folder(3_999_999_999)], writers: []),
                     S.cause(f12, folders: [], writers: [writer(6_000_000_000)]), S.cause(f12, folders: [], writers: [writer(5_999_999_999)])]
        let rV = S.fall(shuffled) == S.fall(ordered) && S.fall(ordered) != nil && zero == "Your Mac's storage has 0 GB free. It is almost full."
            && edges == [.folder(folder(4_000_000_000)), .unknown, .writer(writer(6_000_000_000)), .unknown]
        review.append(("storage-varied-inputs", rV, "out of order \(S.fall(shuffled) == S.fall(ordered)); 0 free: \(zero ?? "no card"); at half and a byte under: \(edges.map { if case .unknown = $0 { return "none" } else { return "named" } }.joined(separator: ", "))"))

        review.append(("storage-recent-update", rU, "2 hours ago: \(S.recentUpdate(u, now: now)?.name ?? "none")"))
        return review
    }
}
