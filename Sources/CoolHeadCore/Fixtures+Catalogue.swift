import Foundation

/// Checks for the catalogue's entries (see Catalogue.swift), and an example card for each, shown by `coolhead wording`.
extension Fixture {
    /// A macOS or app process as Cool Head would see it: `mine` false for processes run by macOS's own users.
    static func catalogueProcess(_ name: String, _ path: String, mine: Bool = true, start: Date, cores: Double, gpu: Double? = nil) -> Evidence {
        var e = Evidence(pid: 99999, name: name, path: path, args: [path], cwd: nil, start: start, mine: mine, coresNow: cores,
                         coresAverage: cores, performanceShare: nil, memoryBytes: 500_000_000, ancestors: [], writing: [], locks: [],
                         progress: nil, bytesWrittenDuringSample: 0, lastOutput: nil, lastLine: nil, savesAsItGoes: false, workStart: start)
        e.gpuShare = gpu
        return e
    }

    /// One example process for each entry this file covers, with how long it has been busy in the "long" example.
    static func catalogueExamples(_ now: Date) -> [(id: String, evidence: Evidence, long: TimeInterval)] {
        let start = now.addingTimeInterval(-48 * 3600)
        func makeEvidence(_ name: String, _ path: String, mine: Bool = true, cores: Double = 1, gpu: Double? = nil) -> Evidence {
            catalogueProcess(name, path, mine: mine, start: start, cores: cores, gpu: gpu)
        }
        return [
            ("sound", makeEvidence("coreaudiod", "/usr/sbin/coreaudiod", mine: false, cores: 1.5), 3600),
            ("contacts-sync", makeEvidence("peopled", "/System/Library/PrivateFrameworks/People.framework/peopled", cores: 0.8), 3 * 3600),
            ("messages-sync", makeEvidence("imagent", "/System/Library/PrivateFrameworks/IMCore.framework/imagent.app/Contents/MacOS/imagent"), 5 * 3600),
            ("aerial-downloads", makeEvidence("idleassetsd", "/usr/libexec/idleassetsd", mine: false, cores: 0.6), 3 * 3600),
            ("displaylink", makeEvidence("DisplayLink Manager", "/Applications/DisplayLink Manager.app/Contents/MacOS/DisplayLink Manager", cores: 1.4), 2 * 3600),
            ("local-ai-model", makeEvidence("ollama", "/Applications/Ollama.app/Contents/Resources/ollama", cores: 0.6, gpu: 0.8), 2 * 3600),
            ("time-machine", makeEvidence("backupd", "/System/Library/CoreServices/backupd.bundle/Contents/Resources/backupd", mine: false, cores: 1.2), 4 * 3600),
        ]
    }

    /// The example cards: each entry while it's usual, and once it's gone on longer than usual; Docker while running.
    static func catalogueSamples(_ now: Date) -> [(String, Card)] {
        let docker = catalogueProcess("com.docker.virtualization", "/Applications/Docker.app/Contents/MacOS/com.docker.virtualization",
                                      start: now.addingTimeInterval(-10 * 3600), cores: 1)
        return [("catalogue-docker-vm", Card.make(docker, now: now, busySince: now.addingTimeInterval(-10 * 3600)))]
            + catalogueExamples(now).flatMap { x in
                [("catalogue-\(x.id)", Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-5 * 60))),
                 ("catalogue-\(x.id)-long", Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-x.long)))]
            }
    }

    static func catalogueChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        func entry(_ id: String) -> Pattern? { Pattern.catalogue.first { $0.id == id } }

        // Docker's Resource Saver (on by default) stops the virtual machine 5 minutes after the last container: the card
        // says it ends, and still offers to quit Docker, saying that stops every container
        let docker = catalogueSamples(now).first { $0.0 == "catalogue-docker-vm" }?.1
        let dockerOK = entry("docker-vm")?.endsOnItsOwn == true
            && docker?.headline == "Docker's virtual machine is running. This is normal."
            && docker?.explanation.contains("for 5 minutes after the last one stops. It stops on its own.") == true
            && docker?.fixes.contains { $0.id == "quit" && $0.consequence == "This stops every container." } == true
        review.append(("catalogue-docker-stops-when-idle", dockerOK, docker.map { $0.headline + " " + $0.explanation } ?? "no card"))

        // how work ends, each line from an Apple page (support.apple.com/102321, 105081, 104984); Photos says nothing of a Mac
        // being plugged in, which Apple states only for an iPhone or iPad
        let spot = entry("spotlight")?.usually ?? "", photos = entry("photos-analysis")?.usually ?? "", tmLine = entry("time-machine")?.usually ?? ""
        review.append(("catalogue-how-it-ends", spot.contains("It ends when indexing finishes, which can take hours or days, and sooner while your Mac is not in use and is plugged in.")
                       && photos.contains("while you are not using Photos") && photos.contains("a few days") && !photos.contains("plugged in") && tmLine.hasPrefix("A backup ends when it finishes,") && tmLine.filter { $0 == "." }.count == 1 // one sentence, so a backup's own cause still fits on the card
                       && entry("spotlight")?.endsOnItsOwn == false && entry("photos-analysis")?.endsOnItsOwn == false,
                       spot))

        // every example matches its own entry; macOS's names count only for macOS's own copy
        var wrong: [String] = []
        for x in catalogueExamples(now) {
            let found = Pattern.match(name: x.evidence.name, path: x.evidence.path, pid: x.evidence.pid)?.id
            if found != x.id { wrong.append("\(x.evidence.name) matched \(found ?? "nothing"), expected \(x.id)") }
        }
        for (name, path) in [("peopled", "/Users/x/bin/peopled"), ("coreaudiod", "/opt/homebrew/bin/coreaudiod"), ("imagent", "/Users/x/imagent")]
            where Pattern.match(name: name, path: path, pid: 99999) != nil { wrong.append("\(name) at \(path) matched") }
        // the other names each entry covers
        let others = [("contactsd", "/System/Library/Frameworks/Contacts.framework/Support/contactsd", "contacts-sync"),
                      ("CallHistorySyncHelper", "/System/Library/PrivateFrameworks/CallHistory.framework/Support/CallHistorySyncHelper", "contacts-sync"),
                      ("IMDPersistenceAgent", "/System/Library/PrivateFrameworks/IMDPersistence.framework/XPCServices/IMDPersistenceAgent.xpc/Contents/MacOS/IMDPersistenceAgent", "messages-sync"),
                      ("LM Studio", "/Applications/LM Studio.app/Contents/MacOS/LM Studio", "local-ai-model"),
                      ("ollama", "/opt/homebrew/Cellar/ollama/0.13.0/bin/ollama", "local-ai-model")]
        for (name, path, id) in others where Pattern.match(name: name, path: path, pid: 99999)?.id != id { wrong.append("\(name) did not match \(id)") }
        review.append(("catalogue-entries-match", wrong.isEmpty, wrong.isEmpty ? "\(catalogueExamples(now).count + others.count) processes match their entries" : wrong.joined(separator: "; ")))

        // while usual: calm, saying what is normal; once longer than usual: the entry's advice is recommended, as steps
        // when there's no app to open (Messages' imagent is a .app inside a framework, not an app anyone opens)
        var cards: [String] = []
        for x in catalogueExamples(now) {
            guard let k = entry(x.id) else { cards.append("\(x.id) missing"); continue }
            let calm = Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-5 * 60))
            let long = Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-x.long))
            if calm.state != .working || calm.headline != "\(k.doing). This is normal." || !calm.explanation.hasPrefix(k.usually) { cards.append("\(x.id) usual: \(calm.headline) \(calm.explanation)") }
            if long.state != .unknown || !long.headline.contains("longer than usual") || !Fixture.followsAdvice(long, k.whenLong) { cards.append("\(x.id) long: \(long.headline) → \(long.recommended?.title ?? "none")") }
            if case .openApp(let b, _) = long.recommended?.kind, b.contains(".framework/") { cards.append("\(x.id) opens \(b)") }
        }
        let imagent = catalogueExamples(now).first { $0.id == "messages-sync" }!.evidence
        let helper = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"
        if imagent.appBundle != nil || Evidence.bundle(helper) != "/Applications/Google Chrome.app" { cards.append("bundle: imagent \(imagent.appBundle ?? "none"), Chrome helper \(Evidence.bundle(helper) ?? "none")") }
        review.append(("catalogue-cards", cards.isEmpty, cards.isEmpty ? "\(catalogueExamples(now).count) entries: calm while usual, their advice once longer" : cards.joined(separator: "; ")))

        // Skip this backup: on Time Machine's card while it backs up, usual or long, and with a build folder, whose fix stays
        // the recommendation; never recommended, since a backup is normal; not once it's quiet, and on no other entry
        let tm = catalogueExamples(now).first { $0.id == "time-machine" }!.evidence
        func skipOption(_ c: Card) -> Fix? { c.fixes.first { $0.id == "skip" } }
        func cardAfter(_ e: Evidence, _ busy: TimeInterval, feed: BackupFeed? = nil) -> Card {
            Card.make(e, now: now, busySince: now.addingTimeInterval(-busy), backupFeed: feed)
        }
        let quietTM = catalogueProcess("backupd", "/System/Library/CoreServices/backupd.bundle/Contents/Resources/backupd", mine: false, start: now.addingTimeInterval(-3600), cores: 0.05)
        let feed = BackupFeed(who: "xcodebuild", path: "/Users/you/Library/Developer/Xcode/DerivedData")
        let usualTM = cardAfter(tm, 5 * 60), longTM = cardAfter(tm, 4 * 3600), fedTM = cardAfter(tm, 50 * 60, feed: feed), quietCard = cardAfter(quietTM, 5 * 60)
        var skipWrong: [String] = []
        for (name, c) in [("usual", usualTM), ("long", longTM), ("with a build folder", fedTM)] {
            guard let f = skipOption(c) else { skipWrong.append("\(name): not offered"); continue }
            if f.recommended || c.recommended?.id == "skip" { skipWrong.append("\(name): recommended") }
            guard case .guide(let steps) = f.kind, steps.count == 2, steps[0].contains("Skip This Backup"), steps[1].contains("Show in Menu Bar") else { skipWrong.append("\(name): not Time Machine's own steps"); continue }
        }
        if fedTM.recommended?.id != "backup" { skipWrong.append("with a build folder: recommends \(fedTM.recommended?.id ?? "none")") }
        if skipOption(quietCard) != nil { skipWrong.append("quiet: offered") }
        let elsewhere = catalogueExamples(now).filter { $0.id != "time-machine" }.flatMap { [cardAfter($0.evidence, 5 * 60), cardAfter($0.evidence, $0.long)] }.filter { skipOption($0) != nil }
        if !elsewhere.isEmpty { skipWrong.append("offered on \(elsewhere.map(\.headline))") }
        review.append(("catalogue-skip-backup", skipWrong.isEmpty, skipWrong.isEmpty
            ? "Time Machine usual, long, and with a build folder: offered, not recommended; quiet and \(catalogueExamples(now).count - 1) other entries: none"
            : skipWrong.joined(separator: "; ")))

        // work that goes on while something uses it (Pattern.stretch) is never said to "usually take" a time: once long, the
        // card says it is still working after how long without a break, when it works, and what that means; every other entry keeps
        // its usual time. Every entry, through a process that matches it (variedCards), not only the samples.
        let ongoing = ["kernel-task", "sound", "displaylink", "local-ai-model"]
        var stretchWrong: [String] = []
        let marked = Pattern.catalogue.filter { $0.stretch != nil }.map(\.id)
        if Set(marked) != Set(ongoing) { stretchWrong.append("marked \(marked), expected \(ongoing)") }
        let varied = variedCards(now, samples: [:])
        for k in Pattern.catalogue {
            // an entry with no set time is never long (catalogue-no-set-time)
            guard k.usualHours != nil else { continue }
            guard let long = varied.cards.first(where: { $0.0 == "catalogue \(k.id) long" })?.1 else { stretchWrong.append("\(k.id): no long card"); continue }
            let text = long.explanation, why = long.diagnosis?.saw ?? ""
            if let s = k.stretch {
                if !text.hasPrefix("It is still \(s.working) after ") || !text.contains(" without a break. " + s.works)
                    || text.contains("usually takes") || !why.hasSuffix("without a break, longer than it usually works at a time") {
                    stretchWrong.append("\(k.id): \(text) | \(why)")
                }
            } else if !text.contains("it usually takes less than") || !why.hasSuffix("it usually takes") {
                stretchWrong.append("\(k.id): \(text) | \(why)")
            }
        }
        // Nerdy stuff's line says "at a time" for the same entries
        let nerdy = catalogueExamples(now).compactMap { x -> String? in
            guard let k = entry(x.id) else { return nil }
            let n = NerdyStuff.busy(x.evidence, card: Card.make(x.evidence, now: now, busySince: now.addingTimeInterval(-x.long)),
                                    busySince: now.addingTimeInterval(-x.long), now: now)
            let line = n.verdict.first { $0.hasPrefix("Usually: ") } ?? "none"
            return line.contains(" at a time, ") == (k.stretch != nil) ? nil : "\(x.id) Nerdy stuff: \(line)"
        }
        stretchWrong += nerdy
        // kernel_task's words written out here, not read from its entry, so a changed entry shows up; then the cases that
        // must not say it: quiet now, or busy for a time the watcher never measured (only since the process started)
        let heat = { (cores: Double) in Evidence.sample(name: "kernel_task", path: nil, start: now.addingTimeInterval(-72 * 3600), cores: cores, pid: 0) }
        let measured = Card.make(heat(2), now: now, busySince: now.addingTimeInterval(-2 * 3600))
        if measured.explanation != "It is still working after 2 hours without a break. It works only while your Mac is hot, so this long means something keeps heating it." {
            stretchWrong.append("kernel_task measured: \(measured.explanation)")
        }
        let heatNerdy = NerdyStuff.busy(heat(2), card: measured, busySince: now.addingTimeInterval(-2 * 3600), now: now)
        if !(heatNerdy.verdict.contains { $0.hasPrefix("Usually: under 1 hour at a time, ") }) {
            stretchWrong.append("kernel_task Nerdy stuff: \(heatNerdy.verdict.first { $0.hasPrefix("Usually: ") } ?? "none")")
        }
        let spotlight = { (cores: Double) in catalogueProcess("mds_stores", "/System/Library/Frameworks/CoreServices.framework/mds_stores", mine: false,
                                                               start: now.addingTimeInterval(-48 * 3600), cores: cores) }
        let notLong: [(String, Card)] = [
            ("kernel_task unmeasured", Card.make(heat(2), now: now)),
            ("kernel_task quiet", Card.make(heat(0.05), now: now, busySince: now.addingTimeInterval(-2 * 3600))),
            ("Spotlight quiet", Card.make(spotlight(0.05), now: now, busySince: now.addingTimeInterval(-5 * 3600))),
        ]
        for (name, c) in notLong {
            let said = c.explanation + " | " + (c.diagnosis?.saw ?? "")
            if said.contains("still") || said.contains("without a break") || said.contains("longer than") || said.contains("usually takes less than") {
                stretchWrong.append("\(name): \(said)")
            }
        }
        // a sign the cases above are live: the same Spotlight, busy and measured, is still long
        if !(Card.make(spotlight(1.5), now: now, busySince: now.addingTimeInterval(-5 * 3600)).diagnosis?.saw ?? "").contains("still busy after 5 hours") {
            stretchWrong.append("Spotlight busy for 5 hours: not long")
        }
        review.append(("catalogue-ongoing-work", stretchWrong.isEmpty, stretchWrong.isEmpty
            ? "\(marked.count) entries that work while something uses them say how long without a break, only while busy and measured; \(Pattern.catalogue.count - marked.count) others keep their usual time; a quiet card is never long"
            : stretchWrong.joined(separator: "; ")))

        // work with no set time (usualHours nil: a screen being drawn, a virtual machine): Nerdy stuff says there is none,
        // and its card keeps its usual text however long it has run, measured by the watcher or only since it started.
        // The sentences are written out here, not read from the entries.
        var noTime: [String] = []
        let untimed = Pattern.catalogue.filter { $0.usualHours == nil }.map(\.id)
        if untimed != ["windowserver", "docker-vm"] { noTime.append("with no set time: \(untimed)") }
        // a large number standing in for "no time" is what printed "under 1000 hours"
        noTime += Pattern.catalogue.filter { ($0.usualHours ?? 1) > 24 }.map { "\($0.id): a usual time of \($0.usualHours ?? 0) hours" }
        let long = 2000.0 * 3600
        let endless: [(id: String, name: String, path: String, usually: String, line: String)] = [
            ("windowserver", "WindowServer", "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer",
             "It works harder with external displays, screen recording, or many windows open.",
             "Usually: no set time, from Cool Head's catalogue (Test: CPU rises with a second display or a screen recording running). After a day without a break, Cool Head calls it probably stuck, and stuck if a restart does not clear it, as it does any part of macOS."),
            ("docker-vm", "com.docker.virtualization", "/Applications/Docker.app/Contents/MacOS/com.docker.virtualization",
             "It runs while your containers do, and for 5 minutes after the last one stops.",
             "Usually: no set time, so Cool Head never calls it longer than usual, from Cool Head's catalogue (Docker Desktop documentation: Resource Saver mode (on by default; stops the virtual machine 5 minutes after the last container stops))."),
        ]
        for x in endless {
            let e = catalogueProcess(x.name, x.path, start: now.addingTimeInterval(-long), cores: 1)
            for (how, since) in [("measured", now.addingTimeInterval(-long)), ("since it started", nil)] as [(String, Date?)] {
                let c = Card.make(e, now: now, busySince: since)
                let said = c.headline + " " + c.explanation + " | " + (c.diagnosis?.saw ?? "")
                if c.state != .working || !c.headline.hasSuffix("This is normal.") || !c.explanation.hasPrefix(x.usually)
                    || said.contains("usually takes") || said.contains("longer than") || c.fixes.contains(where: { $0.id == "advice" }) {
                    noTime.append("\(x.id) \(how): \(said)")
                }
                if x.id == "docker-vm" && !c.fixes.contains(where: { $0.id == "quit" }) { noTime.append("docker-vm \(how): no Quit option") }
                let line = NerdyStuff.busy(e, card: c, busySince: since, now: now).verdict.first { $0.hasPrefix("Usually: ") } ?? "none"
                if line != x.line { noTime.append("\(x.id) \(how) Nerdy stuff: \(line)") }
            }
            // after a day, what each line says happens: macOS's own is called probably stuck, with the same line in its
            // Nerdy stuff; Docker's, even handed the same reading, keeps its usual card
            let since = now.addingTimeInterval(-30 * 3600)
            let day = Card.make(e, now: now, busySince: since, background: .init(stuck: .init(since: since, afterRestart: false)))
            let line = NerdyStuff.busy(e, card: day, busySince: since, now: now).verdict.first { $0.hasPrefix("Usually: ") } ?? "none"
            if day.headline.hasSuffix("It is probably stuck.") != (x.id == "windowserver") || line != x.line {
                noTime.append("\(x.id) after a day: \(day.headline) | \(line)")
            }
            // the same once a restart has not cleared it
            let again = Card.make(e, now: now, busySince: since, background: .init(stuck: .init(since: since, afterRestart: true)))
            let againLine = NerdyStuff.busy(e, card: again, busySince: since, now: now).verdict.first { $0.hasPrefix("Usually: ") } ?? "none"
            if again.headline.hasSuffix("It is stuck.") != (x.id == "windowserver") || againLine != x.line {
                noTime.append("\(x.id) after a restart: \(again.headline) | \(againLine)")
            }
        }
        review.append(("catalogue-no-set-time", noTime.isEmpty, noTime.isEmpty
            ? "\(untimed.count) entries with no set time say so in Nerdy stuff, and keep their usual card after 2000 hours"
            : noTime.joined(separator: "; ")))

        // every entry names its source, and its text follows the house style: no em dashes or exclamation marks
        let style = Pattern.catalogue.filter { k in
            k.source.isEmpty || ([k.doing, k.usually, k.whenLong, k.risk ?? "", k.stretch?.works ?? ""] + (k.steps ?? [])).contains { $0.contains("\u{2014}") || $0.contains("!") }
        }.map(\.id)
        review.append(("catalogue-sources-and-style", style.isEmpty, style.isEmpty ? "\(Pattern.catalogue.count) entries name a source" : "check \(style)"))
        return review
    }

    /// The card recommends the entry's advice, or, where that advice is a task or only tells you more, an option in one
    /// click that helps without Caution (the one-click rule in `Card.init`).
    static func followsAdvice(_ c: Card, _ advice: String) -> Bool {
        guard let r = c.recommended else { return false }
        if r.title == advice { return true }
        guard let a = c.fixes.first(where: { $0.title == advice }), a.doer == .you || a.result < .eases else { return false }
        return r.doer == .coolHead && !r.caution && r.result >= .eases
    }
}
