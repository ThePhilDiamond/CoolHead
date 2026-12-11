import Foundation

/// Checks for the reading of a macOS service nobody catalogued (see BackgroundWork.unknownCard, research rule 6), and
/// the example cards `coolhead wording` shows.
extension Fixture {
    static let unknownServicePath = "/System/Library/PrivateFrameworks/SpotlightKnowledge.framework/Versions/A/Support/spotlightknowledged"

    static func unknownService(cores: Double = 1.2, mine: Bool = true, fromShell: Bool = false, path: String = unknownServicePath, now: Date) -> Evidence {
        let start = now.addingTimeInterval(-3 * 3600)
        let parents = fromShell ? [Evidence.Ancestor(pid: 4000, name: "zsh", path: "/bin/zsh", args: ["-zsh"])]
            : [Evidence.Ancestor(pid: 1, name: "launchd", path: "/sbin/launchd", args: [])]
        return Evidence(pid: 99999, name: (path as NSString).lastPathComponent, path: path, args: [path], cwd: nil, start: start, mine: mine,
                        coresNow: cores, coresAverage: cores, performanceShare: nil, memoryBytes: 300_000_000, ancestors: parents, writing: [],
                        locks: [], progress: nil, bytesWrittenDuringSample: 0, lastOutput: nil, lastLine: nil, savesAsItGoes: false, workStart: start)
    }

    /// The example cards (see Wording).
    static func unknownServiceSamples(_ now: Date) -> [(String, Card)] {
        let e = unknownService(now: now)
        return [("macos-unknown-low-priority", Card.make(e, now: now, busySince: now.addingTimeInterval(-40 * 60), background: .init(cool: true))),
                ("macos-unknown-normal-priority", Card.make(e, now: now, busySince: now.addingTimeInterval(-2 * 3600), background: .init(cool: false)))]
    }

    static func unknownServiceChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        func card(_ e: Evidence, _ r: BackgroundWork.Reading?, busy: TimeInterval) -> Card {
            Card.make(e, now: now, busySince: now.addingTimeInterval(-busy), background: r)
        }
        func words(_ c: Card) -> Int { (c.headline + " " + c.explanation).split(separator: " ").count }

        // which processes get the reading: macOS's services started by launchd (or whose parents can't be read), not a
        // macOS command someone ran from a shell, and not a catalogued service
        let r1 = BackgroundWork.isService(unknownService(now: now)) && !BackgroundWork.isService(unknownService(fromShell: true, path: "/usr/bin/zip", now: now))
            && !BackgroundWork.isService(Evidence.sample(name: "render", path: "/Users/x/bin/render", start: now, cores: 2))
        let catalogued = card(Fixture.catalogueProcess("mds_stores", "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/Metadata.framework/Versions/A/Support/mds_stores",
                                                       start: now.addingTimeInterval(-3600), cores: 1.2), nil, busy: 1800)
        let zip = card(unknownService(fromShell: true, path: "/usr/bin/zip", now: now), nil, busy: 1800)
        let r1b = r1 && !catalogued.explanation.contains("Cool Head does not know") && !zip.explanation.contains("part of macOS that Cool Head")
        review.append(("unknown-service-which", r1b, "service true; zip from a shell false; your own tool false | catalogued: \(catalogued.headline) | zip: \(zip.headline)"))

        // the card: part of macOS, not known by name; at low priority it says it uses little power; nothing to press but
        // Look it up (waiting is the card's clock), never Stop or Run it cooler; amber only after an hour at normal priority; quiet when quiet
        let e = unknownService(now: now)
        let low = card(e, .init(cool: true), busy: 2 * 3600)
        let normal = card(e, .init(cool: false), busy: 2 * 3600)
        let short = card(e, .init(cool: false), busy: 20 * 60)
        let unread = card(e, nil, busy: 20 * 60)
        let root = card(unknownService(mine: false, now: now), nil, busy: 20 * 60)
        let rootLong = card(unknownService(mine: false, now: now), .init(cool: false), busy: 2 * 3600)
        let quiet = card(unknownService(cores: 0.05, now: now), nil, busy: 20 * 60)
        let noAction = [low, normal, short, unread, root].allSatisfy { c in !c.fixes.contains { $0.kind == .stop || $0.kind == .cooler } }
        let r2 = low.headline == "spotlightknowledged runs in the background. This is normal."
            && low.explanation.hasPrefix("It is a part of macOS that Cool Head does not know. It runs at low priority") && low.state == .working
            && normal.explanation == "It is a part of macOS that Cool Head does not know, so Cool Head has no record of how long it usually works. It runs at a priority above background work. If it runs for a day, Cool Head shows what to try."
            && !normal.headline.contains("more than usual") && normal.template?.verdict == nil && normal.state == .unknown && short.state == .working
            && !short.explanation.contains("a day")
            && unread.explanation == "It is a part of macOS that Cool Head does not know, so Cool Head cannot read why it is busy."
            && !root.explanation.contains("If you stop it")
            && low.recommended == nil && low.fixes.map(\.id) == ["lookup"] && normal.recommended == nil && noAction && quiet.state == .quiet
            && [low, root].allSatisfy { words($0) <= 40 } && [normal, rootLong].allSatisfy { words($0) <= 55 } // the hour card also says it has no baseline and what is read
        review.append(("unknown-service-card", r2, "\(low.headline) \(low.explanation) | normal: \(normal.explanation) (\(normal.state)) | not read: \(unread.explanation) | quiet: \(quiet.headline)"))

        // "This is normal" only for work at background priority (rule 13): above it, or with its priority unread, a service
        // nobody catalogued is "busy, and Cool Head cannot read why", with no verdict (nehelper, 10 December 2026: 90% of a core
        // at priority 31, called normal)
        let loud = card(unknownService(cores: 0.9, now: now), .init(cool: false), busy: 5 * 60)
        let unrated = card(unknownService(cores: 0.9, now: now), nil, busy: 5 * 60)
        let r4 = [loud, unrated, short, unread].allSatisfy { !$0.headline.contains("normal") && $0.template?.verdict == nil && $0.explanation.contains("cannot read why it is busy") }
            && low.template?.verdict == .normal && !Triage.saysAProblem(loud) && loud.state == .working
        review.append(("unknown-service-not-normal-above-background", r4, "\(loud.headline) \(loud.explanation) | not read: \(unrated.headline) | low: \(low.headline)"))

        // an hour busy with the priority unread: the same card, and it does not say the priority is above background work (a
        // statement only from a reading); at low priority an hour is still "normal"
        let watchUnrated = card(e, nil, busy: 2 * 3600)
        review.append(("unknown-service-watch-says-only-what-is-read", watchUnrated.explanation == "It is a part of macOS that Cool Head does not know, so Cool Head has no record of how long it usually works. If it runs for a day, Cool Head shows what to try."
                       && watchUnrated.template?.verdict == nil && watchUnrated.state == .unknown, watchUnrated.explanation))

        // a day or more busy is still the stuck card's (rule 16)
        let stuck = Card.make(e, now: now, busySince: now.addingTimeInterval(-26 * 3600),
                              background: .init(cool: false, stuck: .init(since: now.addingTimeInterval(-26 * 3600), afterRestart: false)))
        review.append(("unknown-service-stuck-wins", stuck.headline.contains("probably stuck"), stuck.headline))
        return review
    }
}
