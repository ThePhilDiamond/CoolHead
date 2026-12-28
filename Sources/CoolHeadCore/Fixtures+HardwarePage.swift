import AppKit
import Foundation

/// Checks for the Hardware tool's page (see HardwarePage.swift): the verdict puts the worst finding first and never
/// mentions the battery (it has its own page), how it's running follows the same level as the menu bar icon and names its worst cause, the figures
/// cover each part that can be read, one crash restart is explained in plain words with what to do, and the status line
/// gives the time of the last crash restart this week, or the drive's wear when there was none.
extension Fixture {
    static func hardwarePageChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        // This Mac's mini-dashboard (ThisMacDash): Storage, each part, then Memory; short values; problems open by themselves
        do {
            let r = HardwarePage.sample(), parts = HardwarePage.parts(r, now: now)
            let roomy = ThisMac.Space(free: 164_000_000_000, total: 494_000_000_000), tight = ThisMac.Space(free: 5_000_000_000, total: 245_000_000_000)
            let calm = PressureHistory.Week(count: 0, minutes: 0, chromeCount: 0)
            let t = ThisMacDash.tiles(space: roomy, parts: parts, week: calm)
            review.append(("this-mac-dash-order", t.map(\.id) == ["storage"] + parts.map(\.kind.rawValue) + ["memory"] && t.first?.value == "67% full",
                           t.map { "\($0.id): \($0.value)" }.joined(separator: ", ")))
            review.append(("this-mac-dash-no-storage", ThisMacDash.tiles(space: nil, parts: [], week: calm).map(\.id) == ["memory"], "without a disk reading, Memory alone"))
            let words = [(0, 0, "Not tight", 0), (0, 1, "Tight once", 0), (0, 4, "Tight 4 times", 0), (1, 3, "Slowed once", 1), (3, 0, "Slowed 3 times", 1)]
            let got = words.map { ThisMacDash.memory(PressureHistory.Week(count: $0.0, minutes: 5, chromeCount: 0, tightCount: $0.1, tightMinutes: 9)) }
            review.append(("this-mac-dash-memory", zip(words, got).allSatisfy { $0.0.2 == $0.1.value && $0.0.3 == $0.1.level },
                           got.map { "\($0.value) (\($0.level))" }.joined(separator: ", ")))
            // only something to act on makes a tile a button: on a healthy Mac, Storage alone (its gigabytes); verbose mode
            // adds the figures; a tile with nothing under it can't be opened
            var quiet = ThisMacDash.Choice(); quiet.press("ports", t, first: nil)
            func dull(_ tiles: [ThisMacDash.Tile]) -> [String] { tiles.filter { !$0.more }.map(\.id) }
            let wordy = ThisMacDash.tiles(space: roomy, parts: parts, week: calm, verbose: true)
            let tightOnce = PressureHistory.Week(count: 0, minutes: 0, chromeCount: 0, tightCount: 1, tightMinutes: 9)
            review.append(("this-mac-dash-more", dull(t) == ["temps", "drive", "crashes", "ports", "memory"] && dull(wordy) == ["crashes", "ports", "memory"]
                           && quiet.shown(t, first: nil) == nil && quiet.shown(t, first: "ports") == nil
                           && !ThisMacDash.memory(tightOnce).more && ThisMacDash.memory(tightOnce, verbose: true).more,
                           "nothing under: \(dull(t).joined(separator: ", ")); verbose: \(dull(wordy).joined(separator: ", "))"))
            // a drive nothing backs up opens (for its button) with nothing else under it, its health read or not; Chrome is
            // named only when it was the biggest; verbose mode reaches memory; a disk with any room never reads 100% full
            var fine = HardwarePage.sample(now: now); fine.timeMachine = .notSetUp
            var unread = fine; unread.drive = nil
            let buttons = [fine, unread].map { ThisMacDash.tiles(space: nil, parts: HardwarePage.parts($0, now: now), week: calm).first { $0.id == "drive" } }
            let nearly = ThisMacDash.tiles(space: ThisMac.Space(free: 5, total: 1000), parts: [], week: tightOnce, verbose: true)
            let noChrome = ThisMacDash.memoryAdvice(PressureHistory.Week(count: 1, minutes: 3, chromeCount: 0, tightCount: 1, tightMinutes: 3))
            var spare = HardwarePage.sample(now: now); spare.drive?.spare = 1; spare.drive?.spareThreshold = 10
            let spent = HardwarePage.parts(spare, now: now).first { $0.kind == .drive }
            var once = HardwarePage.sample(now: now); once.crashes = CrashRestarts(lastDate: now.addingTimeInterval(-86400), recent: [now.addingTimeInterval(-86400)])
            let calmCrash = HardwarePage.parts(once, now: now).first { $0.kind == .crashes }
            once.crashes.thisStartFollowedCrash = true
            let carded = HardwarePage.parts(once, now: now).first { $0.kind == .crashes }
            // a start that followed a crash opens with advice even after the week; "not a concern" never follows a named
            // cause; a warm battery is told to take a break, as its card says; one read is "1 read"
            var old = once; old.crashes = CrashRestarts(lastDate: now.addingTimeInterval(-9 * 86400), thisStartFollowedCrash: true, recent: [])
            let older = HardwarePage.parts(old, now: now).first { $0.kind == .crashes }
            let olderTile = ThisMacDash.tiles(space: nil, parts: HardwarePage.parts(old, now: now), week: calm).first { $0.id == "crashes" }
            var named = HardwarePage.sample(now: now)
            named.crashes = CrashRestarts(lastText: "userspace watchdog timeout: no successful checkins from WindowServer (2 induced crashes) in 120 seconds",
                                          lastDate: now.addingTimeInterval(-86400), recent: [now.addingTimeInterval(-86400)])
            let why = HardwarePage.parts(named, now: now).first { $0.kind == .crashes }?.lines.joined(separator: " ") ?? ""
            var warm = HardwarePage.sample(now: now); warm.battery?.temperatureC = 42; warm.battery?.charging = false
            let rest = HardwarePage.parts(warm, now: now).first { $0.kind == .temps }
            var oneRead = HardwarePage.sample(now: now); oneRead.drive?.mediaErrors = 1
            let drivePart = HardwarePage.parts(oneRead, now: now).first { $0.kind == .drive }
            let read = drivePart?.lines.joined(separator: " ") ?? ""
            review.append(("this-mac-dash-late", olderTile?.more == true && older?.test == true && older?.lines.last?.contains("try Safe Mode") == true
                           && why.contains("WindowServer") && !why.contains("not a concern")
                           && calmCrash?.lines.last?.contains("not a concern") == true
                           && rest?.level == 1 && rest?.lines.first?.contains("a break from heavy work") == true
                           && read.contains("correct 1 read.") && drivePart?.test == true,
                           "\(older?.lines.joined(separator: " ") ?? "-") | \(why) | \(rest?.lines.first ?? "-") | \(read)"))
            review.append(("this-mac-dash-gaps", buttons.allSatisfy { $0?.more == true && $0?.level == 1 && $0?.value == "Not backed up" }
                           && HardwarePage.verdict(unread, now: now).title == "Not backed up"
                           && nearly.map(\.value).first == "99% full" && nearly.last?.more == true && noChrome.count == 1
                           && spent?.lines.first == "It is running out of spare space. Back up now." && spent?.test == true
                           && calmCrash?.test == false && carded?.test == true && carded?.lines.last?.contains("on the card in the list") == true,
                           "\(buttons.map { $0?.value ?? "-" }), \(nearly.map(\.value)), \(spent?.lines.joined(separator: " ") ?? "-")"))
            // what to do: a drive nothing backs up is worth a look and says so; heat, ports, repeated crashes and slowing
            // memory each come with advice
            var bare = HardwarePage.sample(now: now); bare.timeMachine = .notSetUp
            let unbacked = HardwarePage.parts(bare, now: now).first { $0.kind == .drive }
            var hot = HardwarePage.sample(now: now); hot.battery?.temperatureC = 46
            hot.ports = [PortErrors(name: "USB-C port 1", overCurrent: 1), PortErrors(name: "USB-C port 2", failedToConnect: 1)]
            hot.crashes = CrashRestarts(lastDate: now.addingTimeInterval(-86400), recent: [now.addingTimeInterval(-86400), now.addingTimeInterval(-2 * 86400)])
            let told = HardwarePage.parts(hot, now: now)
            func said(_ k: HardwarePage.Part.Kind) -> String { told.first { $0.kind == k }?.lines.joined(separator: " ") ?? "" }
            let slowedChrome = ThisMacDash.memoryAdvice(PressureHistory.Week(count: 2, minutes: 5, chromeCount: 1, tightCount: 2, tightMinutes: 9))
            review.append(("this-mac-dash-advice", unbacked?.value == "Not backed up" && unbacked?.level == 1 && unbacked?.backup != nil
                           && HardwarePage.verdict(bare, now: now).title == "Not backed up" && HardwarePage.verdict(bare, now: now).about == .drive
                           && said(.temps).hasPrefix("Use the Mac on a hard surface")
                           && said(.ports).contains("Unplug that device, or try another port.") && said(.ports).contains("try another cable or port.")
                           && said(.crashes).contains("then try Safe Mode") && !said(.crashes).hasSuffix("what to try.")
                           && slowedChrome.count == 2 && ThisMacDash.memoryAdvice(tightOnce).isEmpty,
                           "\(unbacked?.value ?? "-"); \(said(.temps)) | \(said(.ports)) | \(said(.crashes)) | \(slowedChrome.joined(separator: " "))"))
            // healthy: nothing opens; low space opens Storage; a problem opens before a mere look, wherever it is
            let healthy = ThisMacDash.openFirst(t)
            let low = ThisMacDash.openFirst(ThisMacDash.tiles(space: tight, parts: parts, week: calm))
            let mixed = ThisMacDash.openFirst([.init(id: "storage", symbol: "", name: "", value: "", level: 1),
                                               .init(id: "ports", symbol: "", name: "", value: "", level: 2)])
            review.append(("this-mac-dash-opens", healthy == nil && low == "storage" && mixed == "ports",
                           "healthy \(healthy ?? "none"), low space \(low ?? "none"), look and problem \(mixed ?? "none")"))
            // presses: the self-opened tile closes and stays closed; another opens and closes; a tile that has gone is not shown
            let two = [ThisMacDash.Tile(id: "storage", symbol: "", name: "", value: "", level: 1),
                       ThisMacDash.Tile(id: "ports", symbol: "", name: "", value: "", level: 0)]
            var c = ThisMacDash.Choice(), seen = [c.shown(two, first: "storage")]
            for id in ["storage", "ports", "storage", "storage"] { c.press(id, two, first: "storage"); seen.append(c.shown(two, first: "storage")) }
            review.append(("this-mac-dash-press", seen == ["storage", nil, "ports", "storage", nil], seen.map { $0 ?? "none" }.joined(separator: ", ")))
            var g = ThisMacDash.Choice(); g.settle("storage"); g.press("ports", two, first: "storage")
            let gone = g.shown([two[0]], first: "storage"), back = g.shown(two, first: "storage")
            var shut = ThisMacDash.Choice(); shut.press("ports", two, first: nil); shut.press("ports", two, first: nil)
            var lone = ThisMacDash.Choice(); lone.settle("ports")
            review.append(("this-mac-dash-gone", gone == "storage" && back == "ports" && shut.shown(two, first: "storage") == nil
                           && lone.shown([two[0]], first: "storage") == nil,
                           "gone \(gone ?? "none"), back \(back ?? "none"), after a close \(shut.shown(two, first: "storage") ?? "none")"))
            // once settled, a change in the readings moves nothing; before, it follows them; a settled "nothing" stays nothing
            var s1 = ThisMacDash.Choice(); let early = [s1.shown(two, first: nil), s1.shown(two, first: "ports")]
            s1.settle("storage"); s1.settle("ports")
            var s2 = ThisMacDash.Choice(); s2.settle(nil)
            let held = [s1.shown(two, first: "ports"), s1.shown(two, first: nil), s2.shown(two, first: "ports")]
            review.append(("this-mac-dash-settles", early == [nil, "ports"] && held == ["storage", "storage", nil],
                           (early + held).map { $0 ?? "none" }.joined(separator: ", ")))
            // equal levels: the tile the verdict is about; a more serious one still wins
            let issue = HardwarePage.sample("issue", now: now)
            let about = HardwarePage.verdict(issue, now: now).about?.rawValue
            let its = ThisMacDash.openFirst(ThisMacDash.tiles(space: roomy, parts: HardwarePage.parts(issue, now: now), week: calm), about: about)
            let worse = ThisMacDash.openFirst([.init(id: "temps", symbol: "", name: "", value: "", level: 2),
                                               .init(id: "crashes", symbol: "", name: "", value: "", level: 1)], about: "crashes")
            review.append(("this-mac-dash-verdict", about == "crashes" && its == "crashes" && worse == "temps",
                           "verdict about \(about ?? "none"), opens \(its ?? "none"), with a hot part \(worse ?? "none")"))
        }
        func report(_ change: (inout HardwareReport) -> Void) -> HardwareReport {
            var r = HardwarePage.sample(now: now); change(&r); return r
        }
        let dayAgo = now.addingTimeInterval(-86400)
        var serviceBattery = BatteryHealth(); serviceBattery.condition = "Service Recommended"

        // the verdict, worst first: a drive fault outranks crash restarts; a battery needing service isn't this page's
        let cases: [(String, HardwareReport)] = [
            ("Drive and ports look healthy", report { $0.battery = serviceBattery }),
            ("Drive well worn", report { $0.drive?.percentUsed = 85 }),
            ("A port was overloaded", report { $0.ports = [PortErrors(name: "USB-C port 1", overCurrent: 2)] }),
            ("One crash restart", report { $0.crashes = CrashRestarts(lastDate: dayAgo, recent: [dayAgo]) }),
            ("Drive errors", report { $0.drive?.mediaErrors = 3 }),
            ("Crash restarts", report { $0.crashes = CrashRestarts(lastDate: dayAgo, recent: [dayAgo, dayAgo]) }),
            ("Drive needs a look", report { $0.drive?.criticalWarning = 1; $0.crashes = CrashRestarts(recent: [dayAgo, dayAgo]) }),
        ]
        let verdicts = cases.map { HardwarePage.verdict($0.1, now: now) }
        let v1 = zip(cases, verdicts).allSatisfy { $0.0.0 == $0.1.title }
            && verdicts.map(\.level) == [0, 1, 1, 1, 1, 2, 2]
            && !verdicts.contains { $0.meaning.lowercased().contains("battery") }
            && HardwarePage.verdict(report { $0.drive = nil }, now: now).title == "Ports look healthy"
            && HardwarePage.verdict(report { $0.drive = nil }, now: now).meaning.hasSuffix("The drive's health could not be read.")
        review.append(("hardware-page-verdict", v1, verdicts.map { "\($0.title): \($0.meaning)" }.joined(separator: " | ")))

        // each part with everything about it together: the drive's wear, writes, hours and temperature; a crash's time,
        // cause and what to do; which port and what happened
        let calmAll = HardwarePage.parts(report { _ in }, now: now)
        // Temperatures comes first; the checks below by position are of the other parts
        let calm = calmAll.filter { $0.kind != .temps }
        let issue = HardwarePage.parts(HardwarePage.sample("issue", now: now), now: now).filter { $0.kind != .temps }
        let ported = HardwarePage.parts(report { $0.ports = [PortErrors(name: "the MagSafe port", overCurrent: 2)] }, now: now).filter { $0.kind != .temps }
        // in parts, so the compiler checks each quickly (one long chain timed out on GitHub's build machine)
        let tiles: [String] = calm[0].tiles.map { $0.value + " " + $0.unit }
        let noDrive: [String] = HardwarePage.parts(report { $0.drive = nil }, now: now).map(\.value)
        var p1 = calmAll.map(\.kind) == [.temps, .drive, .crashes, .ports] && calmAll.map(\.level) == [0, 0, 0, 0]
        p1 = p1 && calm[0].value == "Healthy" && calm[0].lines.isEmpty && calm[0].backup == nil && calm[0].extra == ["Time Machine is set up to back it up."]
        p1 = p1 && tiles == ["3% life used", "18 TB written", "2,140 hours on"]
        let temps: [String] = calmAll[0].tiles.map { $0.value + " " + $0.unit }
        p1 = p1 && temps == ["\(Fmt.temperature(55)) chip", "\(Fmt.temperature(31)) battery", "\(Fmt.temperature(34)) drive"] && calmAll[0].value == "Normal" && calmAll[0].lines.isEmpty
        var hot = HardwarePage.sample(now: now); hot.battery?.temperatureC = 46; hot.chipC = nil
        let hotTemps = HardwarePage.parts(hot, now: now).first
        p1 = p1 && hotTemps?.value == "Hot" && hotTemps?.tiles.map(\.unit) == ["battery", "drive"]
        p1 = p1 && issue[0].value == "Well worn" && issue[0].tiles.first?.level == 1
        p1 = p1 && issue[0].backup == "Time Machine is not set up, so nothing backs this drive up."
        p1 = p1 && calm[1].value == "None this week" && calm[1].lines.isEmpty && calm[2].value == "No errors"
        p1 = p1 && issue[0].level == 1 && issue[1].value == "1 this week" && issue[1].level == 1
        p1 = p1 && issue[1].lines.count == 3 && issue[1].lines[0].hasPrefix("Last one ")
        p1 = p1 && issue[1].lines[1] == "WindowServer, the part of macOS that draws the screen, stopped responding, so macOS restarted. Software usually causes this, not hardware."
        p1 = p1 && issue[1].lines[2].contains("disconnect docks and hubs, then try Safe Mode")
        p1 = p1 && ported[2].value == "2 errors" && ported[2].lines == ["The MagSafe port: a device asked for too much power twice. Try another MagSafe cable or charger, and check the connector for dirt or damage."] && ported[2].level == 1
        p1 = p1 && noDrive == ["Normal", "Not read", "None this week", "No errors"]
        // in the unit this Mac is set to, either way
        p1 = p1 && Fmt.temperature(55, fahrenheit: false) == "55°C" && Fmt.temperature(55, fahrenheit: true) == "131°F"
            && Fmt.temperature(-1.4, fahrenheit: false) == "-1°C" && Fmt.temperature(100, fahrenheit: true) == "212°F"
        func describe(_ p: HardwarePage.Part) -> String {
            var t = "\(p.name): \(p.value)"
            if !p.tiles.isEmpty { t += " [" + p.tiles.map { $0.value + " " + $0.unit }.joined(separator: ", ") + "]" }
            if !p.lines.isEmpty { t += " / " + p.lines.joined(separator: " ") }
            if let b = p.backup { t += " / " + b }
            return t
        }
        review.append(("hardware-page-parts", p1, (calmAll + issue + ported).map(describe).joined(separator: " | ")))

        // how it's running: the same level as the menu bar icon. Whole while nothing slows it and nothing needs acting
        // on, even when warm; melting when macOS slows it a little, memory is tight, or something needs a look; in flames
        // when macOS slows it hard, memory is very tight, or something is stuck. The worst cause is named. Fans in words.
        typealias S = HardwarePage.Signs
        let cases2: [(String, S, Int, String)] = [
            ("nominal", S(), 0, "A normal temperature, at full speed."),
            ("fair", S(), 0, "Warm, but at full speed."),
            ("nominal", S(memoryTight: true), 1, "Your Mac is slower than it could be."),
            ("nominal", S(toWatch: 1), 1, "A normal temperature, at full speed."),
            ("fair", S(toWatch: 3), 1, "Warm, but at full speed."),
            ("fair", S(addingHeat: true), 1, "Your Mac is warm, and something running is adding to the heat."),
            ("serious", S(toWatch: 2), 1, "macOS is slowing your Mac a little to cool it."),
            ("nominal", S(resumeSync: true), 1, "It's time to resume syncing."),
            ("nominal", S(stuck: 1, memoryTight: true), 2, "A program is not making progress."),
            ("serious", S(memoryCritical: true), 2, "Everything on your Mac is slower."),
            ("critical", S(), 2, "macOS is slowing your Mac a lot to cool it. Give it a break on a hard surface, out of the sun."),
        ]
        let states = cases2.map { HardwarePage.running(thermal: $0.0, signs: $0.1, fans: .rpm([1_200, 1_250])) }
        let icons: [Int] = cases2.map { $0.2 }, meanings: [String] = cases2.map { $0.3 }
        var r1 = states.map(\.icon) == icons && states.map(\.meaning) == meanings
        r1 = r1 && states[0].fans == "Fans at 1,200 rpm and 1,250 rpm, barely audible."
            && HardwarePage.running(thermal: "nominal", fans: .rpm([4_800])).fans == "Fan at 4,800 rpm, working hard."
            && HardwarePage.running(thermal: "nominal", fans: HardwarePage.Fans.none).fans == "No fans: your Mac slows itself down to stay cool, silently."
            && HardwarePage.running(thermal: "nominal", fans: nil).fans == nil
        // with a tool open over the cards, the memory card is out of sight, so the top row says the cause too
        var tightHidden = S(memoryTight: true); tightHidden.cardsInView = false
        var fullHidden = S(memoryCritical: true); fullHidden.cardsInView = false
        r1 = r1 && HardwarePage.running(thermal: "nominal", signs: tightHidden, fans: nil).meaning == "Apps and programs are using almost all of your Mac's memory, so it is slower than it could be."
            && HardwarePage.running(thermal: "serious", signs: fullHidden, fans: nil).meaning == "Apps and programs are using all of your Mac's memory, so everything is slower."
        review.append(("hardware-page-running", r1, zip(cases2, states).map { "\($0.0.0) \($0.1.icon): \($0.1.meaning)" }.joined(separator: " | ")))

        // the dials: a step each, never an amount. Chip load by its share over about 30 seconds (Light, Medium from half,
        // Heavy from 80%; "…" and no needle before a reading), memory by macOS's own pressure (OK, Tight, Full); the needle
        // in the middle of its level's zone; the labels under them
        let chips = [0.2, 0.49, 0.5, 0.79, 0.8, 1.0].map { HardwarePage.chip(busy: $0) } + [HardwarePage.chip(busy: nil)]
        let mems = ["normal", "warning", "critical"].map { HardwarePage.memory(pressure: $0) }
        let dialTemps = [HardwarePage.heat(chipC: 55, thermal: "nominal"), HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: 46),
                     HardwarePage.heat(chipC: 55, thermal: "nominal", driveC: 72)].compactMap { $0 }
        let chipLevels: [Int] = chips.map { $0.level }, chipWords: [String] = chips.map { $0.text }
        let memLevels: [Int] = mems.map { $0.level }, memWords: [String] = mems.map { $0.text }
        let needles: [Double?] = chips.map { $0.needle } + mems.map { $0.needle }
        let wantNeedles: [Double?] = [1.0 / 6, 1.0 / 6, 0.5, 0.5, 5.0 / 6, 5.0 / 6, nil, 1.0 / 6, 0.5, 5.0 / 6]
        let labels: [String] = ([chips[0], mems[0]] + dialTemps).map { $0.label }
        let dg1 = chipLevels == [0, 0, 1, 1, 2, 2, -1] && chipWords == ["Light", "Light", "Medium", "Medium", "Heavy", "Heavy", "…"]
        let dg2 = memLevels == [0, 1, 2] && memWords == ["OK", "Tight", "Full"] && needles == wantNeedles
        let dg3 = labels == ["Chip load", "Memory", "Chip temp", "Battery temp", "Drive temp"]
        review.append(("dial-steps", dg1 && dg2 && dg3, (chips + mems).map { "\($0.label) \($0.text) at \($0.needle.map { String(format: "%.2f", $0) } ?? "none")" }.joined(separator: ", ")))

        // chip load (ChipLoad): busy ticks over all ticks of the readings in about the last 30 seconds, so weighted by
        // time; a moment's spike doesn't move the dial, a sustained load does, a reading over a sliver of time counts for
        // that sliver only, a reading older than the window never stands for now, a reading after a longer gap is a new
        // baseline, and a 32-bit counter that wraps still gives its true count
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        // ticks as macOS gives them (user, system, idle, nice), advanced by `ticks` at `share` busy, wrapping as it does
        final class Ticks {
            var c: [UInt32]
            init(user: UInt32 = 0, idle: UInt32 = 0) { c = [user, 0, idle, 0] }
            func advance(_ ticks: UInt32, _ share: Double) -> [UInt32] {
                let busy = UInt32((Double(ticks) * share).rounded())
                c[0] = c[0] &+ busy; c[2] = c[2] &+ (ticks - busy); return c
            }
        }
        func feed(_ load: ChipLoad, _ k: Ticks, _ steps: [(at: Double, ticks: UInt32, share: Double)]) {
            for s in steps { load.add(ticks: k.advance(s.ticks, s.share), now: t0.addingTimeInterval(s.at)) }
        }
        let l1 = ChipLoad(), k1 = Ticks(), empty = l1.value(now: t0) == nil
        l1.add(ticks: k1.c, now: t0)
        let baselineOnly = l1.value(now: t0) == nil
        feed(l1, k1, (1...9).map { (Double($0) * 3, 300, 0.1) } + [(30, 300, 1.0)])
        let spike = HardwarePage.chip(busy: l1.value(now: t0.addingTimeInterval(30))).text
        let l2 = ChipLoad(), k2 = Ticks()
        l2.add(ticks: k2.c, now: t0)
        feed(l2, k2, (1...3).map { (Double($0) * 10, 1000, 0.9) })
        let sustained = HardwarePage.chip(busy: l2.value(now: t0.addingTimeInterval(30))).text
        let stale = l2.value(now: t0.addingTimeInterval(61)) == nil
        // a steady 45% over three 10-second readings, then a reading 10 ms later over one tick, all busy: still 45%
        let l3 = ChipLoad(), k3 = Ticks()
        l3.add(ticks: k3.c, now: t0)
        feed(l3, k3, (1...3).map { (Double($0) * 10, 1000, 0.45) } + [(30.01, 1, 1.0)])
        let sliver = l3.value(now: t0.addingTimeInterval(30.01)) ?? -1
        // an hour's gap: no reading for it, and the next counts from the new baseline
        let l4 = ChipLoad(), k4 = Ticks()
        l4.add(ticks: k4.c, now: t0)
        feed(l4, k4, [(3600, 360_000, 0.95)])
        let gapIgnored = l4.value(now: t0.addingTimeInterval(3600)) == nil
        feed(l4, k4, [(3610, 1000, 0.2)])
        let afterGap = l4.value(now: t0.addingTimeInterval(3610)) ?? -1
        // the user counter wraps past 2^32 between readings
        let l5 = ChipLoad(), k5 = Ticks(user: UInt32.max - 99, idle: 5000)
        l5.add(ticks: k5.c, now: t0)
        feed(l5, k5, [(10, 300, 2.0 / 3)])
        let wrapped = l5.value(now: t0.addingTimeInterval(10)) ?? -1
        let a1 = empty && baselineOnly && spike == "Light" && sustained == "Heavy" && stale && abs(sliver - 0.45) < 0.001
            && gapIgnored && abs(afterGap - 0.2) < 0.001 && abs(wrapped - 2.0 / 3) < 0.001
        review.append(("chip-load-reading", a1, "baseline only \(baselineOnly), spike \(spike), sustained \(sustained), stale \(stale), sliver \(String(format: "%.4f", sliver)), gap ignored \(gapIgnored), after gap \(String(format: "%.3f", afterGap)), wrapped \(String(format: "%.3f", wrapped))"))

        // the battery's or drive's own heat counts toward the snowflake, the title, and the menu bar icon, whatever the
        // chip says and whether or not its card is on the list; warmth while charging is expected; the battery on a tie
        let ph = [HardwarePage.partHeat(batteryC: 42, charging: false, driveC: nil), HardwarePage.partHeat(batteryC: 42, charging: true, driveC: nil),
                  HardwarePage.partHeat(batteryC: 46, charging: true, driveC: nil), HardwarePage.partHeat(batteryC: 31, charging: false, driveC: 72),
                  HardwarePage.partHeat(batteryC: 42, charging: false, driveC: 72), HardwarePage.partHeat(batteryC: nil, charging: false, driveC: nil)]
        let ph1 = ph.map { $0?.title ?? "none" } == ["Battery warm", "none", "Battery hot", "Drive warm", "Battery warm", "none"]
        var hotSigns = HardwarePage.Signs(); hotSigns.partHeat = ph[2]
        var warmSigns = HardwarePage.Signs(); warmSigns.partHeat = ph[0]
        var warmAndTight = HardwarePage.Signs(memoryTight: true); warmAndTight.partHeat = ph[0]
        let runs = [HardwarePage.running(thermal: "nominal", signs: hotSigns, fans: nil), HardwarePage.running(thermal: "nominal", signs: warmSigns, fans: nil),
                 HardwarePage.running(thermal: "critical", signs: hotSigns, fans: nil), HardwarePage.running(thermal: "nominal", signs: warmAndTight, fans: nil),
                 HardwarePage.running(thermal: "nominal", signs: HardwarePage.Signs(), fans: nil)]
        let hw = Watcher()
        let calmLevel = hw.level([], thermal: "nominal")
        hw.partHeat = ph[2]
        let hotLevel = hw.level([], thermal: "nominal")
        hw.partHeat = ph[3]
        let driveLevel = hw.level([], thermal: "nominal")
        let heatIcons: [Int] = runs.map { $0.icon }
        let ph2 = heatIcons == [2, 1, 2, 1, 0] && runs[0].meaning == "The battery is hot." && runs[1].meaning == "The battery is warm."
            && runs[2].meaning.hasPrefix("macOS is slowing your Mac a lot") && runs[3].meaning == "Your Mac is slower than it could be."
            && calmLevel == .good && hotLevel == .issue && driveLevel == .warning
        review.append(("part-heat-counts", ph1 && ph2, ph.map { $0?.title ?? "none" }.joined(separator: ", ") + "; icons \(heatIcons); levels \(calmLevel) \(hotLevel) \(driveLevel)"))

        // a card set aside at yellow comes back at red: a warm battery card waited on stays hidden while warm and shows the
        // moment it's hot; a hot battery card can't be set aside at all; the drive's warm card can
        let reports = Fixture.hardwareReports(now)
        func heatCard(_ name: String, _ id: String) -> LiveCard? { reports.first { $0.0 == name }?.1.cards(now: now).first { $0.id == id } }
        if let warmCard = heatCard("battery-warm", "hardware-battery-heat"), let hotCard = heatCard("battery-hot", "hardware-battery-heat") {
            let wait = Watcher()
            wait.snooze(warmCard, until: now.addingTimeInterval(3600))
            let hiddenWarm = wait.isWaitedOn(warmCard, now: now), shownHot = !wait.isWaitedOn(hotCard, now: now)
            let backLater = !wait.isWaitedOn(warmCard, now: now.addingTimeInterval(7200))
            wait.snooze(hotCard, until: now.addingTimeInterval(3600))                 // refused: still waiting at yellow only
            let refused = !wait.isWaitedOn(hotCard, now: now) && wait.snoozed[hotCard.cause]?.severity == 1
            let fresh = Watcher(); fresh.snooze(hotCard, until: now.addingTimeInterval(3600))
            let neverWaited = fresh.snoozed[hotCard.cause] == nil
            var drive = HardwareReport(); var d = DriveHealth(); d.temperatureC = 72; drive.drive = d
            let driveCard = drive.cards(now: now).first { $0.id == "hardware-drive-heat" }
            let wr1 = warmCard.severity == 1 && hotCard.severity == 2 && warmCard.cause == hotCard.cause && hiddenWarm && shownHot && backLater
                && refused && neverWaited && Watcher.canWait(warmCard) && !Watcher.canWait(hotCard)
                && driveCard.map { $0.safety && Watcher.canWait($0) } == true
            review.append(("heat-card-returns-at-red", wr1, "warm \(warmCard.severity), hot \(hotCard.severity); hidden warm \(hiddenWarm), shown hot \(shownHot), hot refused \(refused && neverWaited)"))
        } else {
            review.append(("heat-card-returns-at-red", false, "no battery heat card in the samples"))
        }
        // from the independent review (25 November 2026): the memory dial gives the memory card's verdict (heavy swapping
        // while macOS says normal is Tight, not OK) and "…" when pressure can't be read; the title takes the worse heat,
        // the chip on a tie; the battery's heat follows its live reading; VoiceOver hears the heat dial's step
        var swapping = MacState(); swapping.memoryPressure = "normal"; swapping.swappedOutMB = 2000
        var unread = MacState(); unread.memoryPressure = "unknown"
        var calmMac = MacState(); calmMac.memoryPressure = "normal"
        let reviewMem = [HardwarePage.memory(swapping).text, HardwarePage.memory(unread).text, HardwarePage.memory(calmMac).text]
        let hotPart = HardwarePage.PartHeat(part: "battery", level: 2), warmPart = HardwarePage.PartHeat(part: "battery", level: 1)
        let titles = [HardwarePage.heatTitle(thermal: "fair", partHeat: hotPart), HardwarePage.heatTitle(thermal: "serious", partHeat: hotPart),
                      HardwarePage.heatTitle(thermal: "nominal", partHeat: warmPart), HardwarePage.heatTitle(thermal: "fair", partHeat: warmPart),
                      HardwarePage.heatTitle(thermal: "fair", partHeat: nil), HardwarePage.heatTitle(thermal: "nominal", partHeat: nil)].map { $0 ?? "none" }
        var coolBattery = BatteryHealth(); coolBattery.temperatureC = 38
        var hotBattery = BatteryHealth(); hotBattery.temperatureC = 46
        var liveHot = MacState(); liveHot.batteryTempC = 46
        var liveCool = MacState(); liveCool.batteryTempC = 35
        let readCool = HardwareReport(battery: coolBattery), readHot = HardwareReport(battery: hotBattery)
        let followedUp = readCool.followingLive(liveHot), followedDown = readHot.followingLive(liveCool)
        let live1 = HardwarePage.partHeat(report: readCool, mac: liveHot)?.title == "Battery hot"
            && HardwarePage.partHeat(report: readHot, mac: MacState())?.title == "Battery hot"
            && followedUp?.cards(now: now).contains { $0.id == "hardware-battery-heat" && $0.serious } == true
            && followedDown.map { r in !r.cards(now: now).contains { $0.id == "hardware-battery-heat" } } == true
            && readCool.followingLive(liveCool) == nil && readCool.followingLive(MacState()) == nil
        let spoken = [HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: 46)?.spoken ?? "", HardwarePage.chip(busy: 0.9).spoken,
                      HardwarePage.chip(busy: nil).spoken]
        let rv = reviewMem == ["Tight", "…", "OK"]
            && titles == ["Battery hot", "Running hot", "Battery warm", "Running warm", "Running warm", "none"] && live1
            && spoken[0].hasPrefix("Battery temp ") && spoken[0].hasSuffix(", hot") && spoken[1] == "Chip load Heavy" && spoken[2] == "Chip load not read yet"
        review.append(("dials-review-fixes", rv, "memory \(reviewMem); titles \(titles); live \(live1); spoken \(spoken)"))

        // the heat dial: the part nearest its own limit, the chip on a tie; a battery warm while charging is expected
        let h = [HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: 31, driveC: 34),          // all calm: chip
                 HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: 46, driveC: 34),          // hot battery
                 HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: 42, charging: true),      // warm, charging: chip
                 HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: 42),                      // warm, not charging
                 HardwarePage.heat(chipC: 75, thermal: "fair", batteryC: 42),                         // a tie, both warm: chip
                 HardwarePage.heat(chipC: 55, thermal: "nominal", driveC: 72),                        // warm drive
                 HardwarePage.heat(chipC: nil, thermal: "nominal", batteryC: 31)]                     // no chip reading
        let h1 = h.map { $0?.name ?? "none" } == ["Chip temperature", "Battery temperature", "Chip temperature", "Battery temperature", "Chip temperature", "Drive temperature", "Battery temperature"]
            && h.map { $0?.level ?? -1 } == [0, 2, 0, 1, 1, 1, 0]
        review.append(("heat-ring-part", h1, h.map { "\($0?.name ?? "none") \($0?.text ?? "") level \($0?.level ?? -1)" }.joined(separator: ", ")))
        // one heat scale: the chip's dial and the panel's title take the same step from macOS's thermal state, so "Running
        // warm" never sits over a green dial (30 November 2026: fair read "Running warm" beside a green 163°F)
        let steps = ["nominal", "fair", "serious", "critical"]
        let dial = steps.map { HardwarePage.heat(chipC: 70, thermal: $0)?.level ?? -1 }
        let title = steps.map { ["Running warm": 1, "Running hot": 2][HardwarePage.heatTitle(thermal: $0, partHeat: nil) ?? ""] ?? 0 }
        review.append(("heat-dial-matches-title", dial == [0, 1, 2, 2] && dial == title, "dial \(dial), title \(title)"))
        // the Hardware page's tiles on the dial's scales: the chip by macOS's steps, the battery's warmth expected while
        // it charges, the drive warm from 70°C
        func tileLevels(_ thermal: String, battery: Double, charging: Bool, drive: Int) -> [Int] {
            var r = HardwarePage.sample(); r.chipC = 70; r.battery?.temperatureC = battery; r.battery?.charging = charging; r.drive?.temperatureC = drive
            return HardwarePage.parts(r, thermal: thermal).first { $0.kind == .temps }?.tiles.map(\.level) ?? []
        }
        let tileCases = [tileLevels("nominal", battery: 31, charging: false, drive: 34), tileLevels("fair", battery: 42, charging: true, drive: 34),
                         tileLevels("serious", battery: 42, charging: false, drive: 72), tileLevels("critical", battery: 46, charging: true, drive: 34)]
        let dialCases = [HardwarePage.heat(chipC: 70, thermal: "fair", batteryC: 42, charging: true)?.level, HardwarePage.heat(chipC: 70, thermal: "nominal", batteryC: 42, charging: true)?.level]
        review.append(("hardware-tiles-match-dial", tileCases == [[0, 0, 0], [1, 0, 0], [2, 1, 1], [2, 2, 0]] && dialCases == [1, 0], "tiles \(tileCases), dial \(dialCases)"))

        // warm with no card of its own: the card follows the chip's load, the dial's own number, from the same state as the
        // watcher passes it. No reading yet: no card, rather than guess light. Light: nothing works hard, calm, not a cause
        // of heat, so the title doesn't count it and the header doesn't say something adds heat. From Medium: many
        // programs together, a cause of heat. Never counted as a job.
        func state(_ load: Double?, ready: Double? = nil, cores: Int = 8, memory: String? = nil) -> MacState {
            var m = MacState(); m.thermal = "fair"; m.chipLoad = load; m.readyNow = ready; m.cores = cores; m.memoryPressure = memory ?? "normal"
            // a queue that has lasted a minute (QueueHold, checked on its own below), as the watcher sets it
            if let load, Watcher.queued(load: load, ready: ready, cores: cores) { m.heldQueue = ready }
            return m
        }
        let groups = [Watcher.BusyGroup(name: "Terminal", cores: 2.9, started: true), Watcher.BusyGroup(name: "nehelper", cores: 0.6, macOS: true)]
        let noReading = Watcher.warmLive(state(nil), together: groups, busiest: nil, now: now) == nil
        let warmCards = [0.0, 0.2, 0.49, 0.5, 0.86].compactMap { Watcher.warmLive(state($0), together: groups, busiest: nil, now: now) }
        let forms = warmCards.map { $0.card.headline.contains("many programs together") ? "together" : $0.card.headline.contains("nothing works hard") ? "calm" : "?" }
        let causes = warmCards.map(\.heatCause), macWide = warmCards.allSatisfy(\.aboutTheMac)
        let watcher = Watcher()
        let headers = [warmCards[1], warmCards[4]].map { HardwarePage.running(thermal: "fair", signs: watcher.signs([$0]), fans: nil) }
        let w1 = noReading && forms == ["calm", "calm", "calm", "together", "together"] && causes == [false, false, false, true, true] && macWide
            && headers[0].meaning == "Warm, but at full speed." && headers[0].icon == 0
            && headers[1].meaning == "Your Mac is warm, and something running is adding to the heat." && headers[1].icon == 1
            && warmCards[4].card.explanation.contains("Terminal, with the programs it started, uses about 3 cores, and nehelper, a part of macOS, uses about 60% of one core.")
        review.append(("warm-card-follows-load", w1, "no reading gives none \(noReading), forms \(forms), causes \(causes), headers \(headers.map { "\($0.icon) \($0.meaning)" })"))

        // programs waiting their turn: only with the dial at Heavy and at least twice as many tasks ready now as cores, all
        // from the state the watcher passes; then the card says everything is slower, gives the queue without repeating a
        // figure (a group using all 8 cores beside an 8-core chip), and recommends See what's busy, since nothing here can be slowed
        let queues = [(0.79, 65.7), (0.97, 65.7), (0.97, 15.9), (0.97, 16.0), (0.97, nil), (0.97, Double.infinity)].map { Watcher.queued(load: $0.0, ready: $0.1, cores: 8) }
        let filling = [Watcher.BusyGroup(name: "Claude", cores: 7.8, started: true), Watcher.BusyGroup(name: "Brave Browser", cores: 0.4, started: true)]
        let fullCard = Watcher.warmLive(state(0.97, ready: 65.7), together: filling, busiest: nil, now: now)
        let notQueued = Watcher.warmLive(state(0.97, ready: 12), together: filling, busiest: nil, now: now)?.card.headline.hasSuffix("This is normal.") ?? false
        let withMemory = Watcher.warmLive(state(0.97, ready: 65.7, memory: "warning"), together: filling, busiest: nil, now: now)
        let full = fullCard?.card
        let w2 = queues == [false, true, false, true, false, false] && !Watcher.queued(load: 0.97, ready: 65.7, cores: 0) && notQueued
            && full?.headline == "Your Mac is warm, and many programs together keep its chip fully busy. Everything on your Mac is slower."
            && (full?.explanation.contains("Claude, with the programs it started, uses about 8 cores, and Brave Browser, with the programs it started, uses about 40% of one core. About 66 tasks are ready to run, more than twice what the chip can run at once, so each waits its turn.") ?? false)
            && full?.fixes.first { $0.recommended }?.id == "busy" && (fullCard?.heatCause ?? false)
            && (withMemory?.card.explanation.contains("almost all of its memory") ?? false)
        review.append(("warm-card-queue", w2, "queued \(queues); \(full?.headline ?? "none") \(full?.explanation ?? "")"))

        // a sluggish Mac gets the card for its causes even when it isn't warm: a cool Mac whose programs queue gets the
        // queued card, worded for a cool Mac and not a cause of heat; a cool Mac that is busy without a queue, or not yet
        // read, gets none, since nothing is slower. A queue, warm or cool, is the snowflake's flames, as full memory is:
        // the title counts it, the top row says everything is slower (the cause too with a tool open), and a warm card
        // waited on while busy comes back once programs queue. The card is built whenever programs queue, warm or cool,
        // charging or not, but never while a program's own card explains the load
        func coolState(_ load: Double?, ready: Double? = nil, memory: String? = nil) -> MacState { var m = state(load, ready: ready, memory: memory); m.thermal = "nominal"; return m }
        let coolQueued = Watcher.warmLive(coolState(0.97, ready: 65.7), together: filling, busiest: nil, now: now)
        let coolNone = [coolState(0.97, ready: 12), coolState(0.66, ready: 65.7), coolState(nil, ready: 65.7)]
            .map { Watcher.warmLive($0, together: filling, busiest: nil, now: now) == nil }
        let warmBusy = Watcher.warmLive(state(0.66), together: groups, busiest: nil, now: now)
        let coolHeader = coolQueued.map { HardwarePage.running(thermal: "nominal", signs: watcher.signs([$0]), fans: nil) }
        let warmHeader = fullCard.map { HardwarePage.running(thermal: "fair", signs: watcher.signs([$0]), fans: nil) }
        var hiddenSigns = coolQueued.map { watcher.signs([$0]) } ?? HardwarePage.Signs(); hiddenSigns.cardsInView = false
        let hiddenHeader = HardwarePage.running(thermal: "nominal", signs: hiddenSigns, fans: nil)
        let back = Watcher()
        if let warmBusy { back.snooze(warmBusy, until: now.addingTimeInterval(3600)) }
        let comesBack = warmBusy.map { back.isWaitedOn($0, now: now) } == true && fullCard.map { !back.isWaitedOn($0, now: now) } == true
        // from the state, as the panel's gate reads it: warm, fast charging, queued, explained by a program's card
        func gateState(warm: Bool, charging: Bool, queued: Bool) -> MacState {
            var m = queued ? state(0.97, ready: 65.7) : state(0.5, ready: 4)
            if !warm { m.thermal = "nominal" }
            if charging { m.charging = true; m.batteryWatts = 30 }
            return m
        }
        let gates = [(true, false, false, false), (true, true, false, false), (false, false, false, false), (false, false, true, false),
                     (true, true, true, false), (false, true, true, false), (true, false, true, true), (false, false, true, true)]
            .map { Watcher.wantsWarmCard(gateState(warm: $0.0, charging: $0.1, queued: $0.2), explained: $0.3) }
        // what the Nerdy stuff says the card is about: slow, not warm; warm and slow beside charging; or warm alone
        let warmVerdicts = [coolState(0.97, ready: 65.7), gateState(warm: true, charging: true, queued: true), state(0.66)]
            .map { NerdyStuff.warm($0, card: Card(state: .working, headline: "", explanation: "", fixes: []), busiest: [], now: now).verdict.first ?? "" }
        let verdictsRight = warmVerdicts[0].hasPrefix("Slow, not warm: macOS says a normal temperature") && warmVerdicts[1].hasPrefix("Warm and slow: fast charging, on its own card")
            && warmVerdicts[2].hasPrefix("Warm with no single cause") && !warmVerdicts[0].contains("warm or hotter") && !warmVerdicts[1].contains("no fast charging")
        // a cool Mac with memory nearly full: the work it adds, never heat; warm, the heat too
        let coolMemory = Watcher.warmLive(coolState(0.97, ready: 65.7, memory: "warning"), together: filling, busiest: nil, now: now)?.card.explanation ?? ""
        let memoryRight = coolMemory.contains("moves data between memory and storage, which adds work.") && !coolMemory.contains("heat")
            && (withMemory?.card.explanation.contains("which adds work and some heat.") ?? false)
        // a queue never hides a stuck program or a hot part, whose cards ask for something the queue's doesn't
        var stuckQueued = S(stuck: 1); stuckQueued.chipQueued = true
        var hotQueued = S(); hotQueued.chipQueued = true; hotQueued.partHeat = HardwarePage.PartHeat(part: "battery", level: 2)
        let order = [stuckQueued, hotQueued].map { HardwarePage.running(thermal: "fair", signs: $0, fans: nil) }
        let orderRight = order.map(\.icon) == [2, 2] && order.map(\.meaning) == ["A program is not making progress.", "The battery is hot."]
        // to act on (Triage), so the title counts it and it shows above what's monitored: a queue, warm or cool,
        // by its verdict that everything is slower; a calm card isn't
        let calmCard = Watcher.warmLive(state(0.2), together: groups, busiest: nil, now: now)
        let titled = [coolQueued, fullCard, warmBusy, calmCard].map { $0.map { Triage.toActOn($0, cooled: false) } ?? false }
        // the hold, as the watcher's tick applies it: a queue not yet a minute old gets no queued card (none on a cool Mac,
        // the busy form on a warm one); held, the queued card stays while the load eases, with the last queued figure;
        // each tick's state goes through Watcher.holdQueue, from the tick's own queue test
        var young = coolState(0.97, ready: 65.7); young.heldQueue = nil
        var youngWarm = state(0.97, ready: 65.7); youngWarm.heldQueue = nil
        var eased = coolState(0.3, ready: 5); eased.heldQueue = 65.7
        let notYet = Watcher.warmLive(young, together: filling, busiest: nil, now: now) == nil && !Watcher.wantsWarmCard(young, explained: false)
            && Watcher.warmLive(youngWarm, together: filling, busiest: nil, now: now).map { !$0.slowsMac && $0.card.headline.hasSuffix("This is normal.") } == true
        let easedCard = Watcher.warmLive(eased, together: filling, busiest: nil, now: now)
        // and the Nerdy stuff gives the held figure beside this moment's reading, so the two never seem to disagree
        let easedNerdy = easedCard.map { NerdyStuff.warm(eased, card: $0.card, busiest: [], now: now).verdict } ?? []
        var noLoad = eased; noLoad.chipLoad = nil
        let stillHeld = Watcher.wantsWarmCard(eased, explained: false) && easedCard?.slowsMac == true
            && (easedCard?.card.explanation.contains("About 66 tasks are ready to run") ?? false)
            && easedNerdy.contains("Programs queued for at least a minute; at the last moment they did, 65.7 tasks were ready to run.")
            && easedNerdy.contains { $0.hasPrefix("Tasks ready to run in about the last 10 seconds: 5.0") }
            && !Watcher.wantsWarmCard(noLoad, explained: false)
        var tickHold = QueueHold(), ticked: [Double?] = []
        for (run, s) in [coolState(0.97, ready: 65.7), coolState(0.66, ready: 65.7)].enumerated() {
            var held: Double? = nil
            for i in 0...6 { held = Watcher.holdQueue(s, &tickHold, now: now.addingTimeInterval(Double(1000 * run + 10 * i))) }
            ticked.append(held)
        }
        let holdRight = notYet && stillHeld && ticked == [65.7, nil]
        let c1 = coolQueued?.card.headline == "Your Mac is cool, but many programs together keep its chip fully busy. Everything on your Mac is slower."
            && coolQueued?.heatCause == false && coolQueued?.slowsMac == true && coolQueued?.severity == 2 && coolQueued?.aboutTheMac == true
            && (coolQueued?.card.explanation.contains("About 66 tasks are ready to run, more than twice what the chip can run at once") ?? false)
            && coolQueued?.card.fixes.first { $0.recommended }?.id == "busy"
            && coolNone == [true, true, true]
            && fullCard?.slowsMac == true && fullCard?.severity == 2 && warmBusy?.slowsMac == false && warmBusy?.severity == 1
            && coolHeader?.icon == 2 && coolHeader?.meaning == "Everything on your Mac is slower."
            && warmHeader?.icon == 2 && warmHeader?.meaning == "Everything on your Mac is slower."
            && hiddenHeader.icon == 2 && hiddenHeader.meaning == "Many programs together keep your Mac's chip fully busy, so everything is slower."
            && comesBack && gates == [true, false, false, true, true, true, false, false]
            && verdictsRight && memoryRight && orderRight && titled == [true, true, true, false] && holdRight
        review.append(("sluggish-cool-mac-card", c1, "cool queued: \(coolQueued?.card.headline ?? "none") heat \(coolQueued?.heatCause ?? false) slows \(coolQueued?.slowsMac ?? false) severity \(coolQueued?.severity ?? -1); none \(coolNone); headers \(coolHeader?.icon ?? -1) \(coolHeader?.meaning ?? ""), \(warmHeader?.icon ?? -1) \(warmHeader?.meaning ?? ""), hidden \(hiddenHeader.icon) \(hiddenHeader.meaning); back \(comesBack); gates \(gates); verdicts \(warmVerdicts); cool memory \(coolMemory); order \(order.map(\.meaning)); titled \(titled); not yet \(notYet), eased but held \(stillHeld), ticked \(ticked)"))

        // one option per busy group, by its kind: an app's tools run cooler; the browser in use sleeps or saves tabs
        // (Chrome through the link, else its own setting; Safari has none); an app not in front, not playing sound or
        // downloading, quits normally (a browser's tabs close, so it says so); a part of macOS, the app in front, and a
        // program with no app get none. The busiest's is recommended when asked; tools already cooler aren't offered again
        func grp(_ name: String, _ pid: pid_t?, tools: Bool = false, front: Bool = false, browser: Bool = false, busy: Bool = false, macOS: Bool = false) -> Watcher.BusyGroup {
            var x = Watcher.BusyGroup(name: name, cores: 1, started: tools, macOS: macOS)
            if let pid { x.app = (pid, "/Applications/\(name).app") }
            x.tools = tools; x.front = front; x.browser = browser; x.busyWith = busy
            return x
        }
        func kindOf(_ f: Fix?) -> String {
            guard let f else { return "none" }
            switch f.kind {
            case .coolerGroup(let p, _): return "cooler \(p)"
            case .quitApp(let b): return "quit \((b as NSString).lastPathComponent)" + (f.cautionOverride == true ? " losing" : "")
            case .openPage(_, let page): return "page \(page)"
            default: return "other"
            }
        }
        let kinds = [grp("Claude", 1, tools: true), grp("Google Chrome", 2, front: true, browser: true), grp("Brave Browser", 3, front: true, browser: true),
                     grp("Microsoft Edge", 4, front: true, browser: true), grp("Safari", 5, front: true, browser: true), grp("Slack", 6),
                     grp("Slack", 7, front: true), grp("Slack", 8, busy: true), grp("Brave Browser", 9, browser: true), grp("nehelper", nil, macOS: true),
                     grp("train.py", nil)].map { kindOf($0.option()) }
        let opts = Watcher.BusyGroup.options([grp("nehelper", nil, macOS: true), grp("Claude", 1, tools: true), grp("Slack", 6)], recommendFirst: true)
        let skipped = Watcher.BusyGroup.options([grp("Claude", 1, tools: true), grp("Slack", 6)], recommendFirst: true, cooledApps: [1])
        let o1 = kinds == ["cooler 1", "page chrome://settings/performance", "page brave://settings/system", "page edge://settings/system", "none",
                           "quit Slack.app", "none", "none", "quit Brave Browser.app losing", "none", "none"]
            && opts.map(\.recommended) == [true, false] && kindOf(opts.first) == "cooler 1"
            && skipped.map(kindOf) == ["quit Slack.app"] && skipped.first?.recommended == true
            && Watcher.BusyGroup.leftAlone([grp("Claude", 1, tools: true), grp("nehelper", nil, macOS: true)]) == "nehelper is a part of macOS, so Cool Head leaves it alone."
            && Watcher.BusyGroup.leftAlone([grp("Claude", 1, tools: true), grp("Slack", 6), grp("nehelper", nil, macOS: true)]) == nil
        // the protected list: security software gets nothing; macOS's Terminal may have its tools slowed; a part of macOS
        // that's an app (the Dock) is never offered a quit, while an app of macOS's you open (Mail) is
        func at(_ name: String, _ bundle: String, tools: Bool = false) -> String {
            var x = Watcher.BusyGroup(name: name, cores: 1, started: tools); x.app = (77, bundle); x.tools = tools
            return kindOf(x.option())
        }
        let guarded = [at("Forcepoint", "/Applications/Forcepoint.app"), at("Forcepoint", "/Applications/Forcepoint.app", tools: true),
                       at("Terminal", "/System/Applications/Utilities/Terminal.app", tools: true), at("Dock", "/System/Library/CoreServices/Dock.app"),
                       at("Mail", "/System/Applications/Mail.app")]
        let o3 = guarded == ["none", "none", "cooler 77", "none", "quit Mail.app"]
        review.append(("busy-group-protected", o3, "\(guarded)"))
        review.append(("busy-group-options", o1, "kinds \(kinds); recommended \(opts.map(\.recommended)); cooled skipped \(skipped.map(kindOf))"))

        // "Run the busiest programs cooler", the queue card's one click: the busiest groups Cool Head may slow, together.
        // Each group of at least a quarter core; busiest first, three at most, from the whole list (not only the top
        // three); never the app in front, a part of macOS, something protected or not yours, a group in use (sound, a call,
        // a download), or one already slowed; shown only when they use a core between them. Recommended, first; the
        // groups' own options follow, none recommended, and a tools cooler for a group it slows is left out as a copy;
        // with neither, See what's busy stays the recommended option (Wait is never in the list: each card has a clock)
        // and the card says nothing here can be slowed
        func cg(_ name: String, _ key: pid_t, _ cores: Double, app: Bool = true, front: Bool = false, macOS: Bool = false, held: Bool = false,
                busy: Bool = false, tools: Bool = false) -> Watcher.BusyGroup {
            var x = Watcher.BusyGroup(name: name, cores: cores, started: tools, macOS: macOS)
            if app { x.app = (key, "/Applications/\(name).app") }
            x.members = [key + 1000, key + 2000]; x.front = front; x.held = held; x.busyWith = busy; x.tools = tools
            return x
        }
        func targets(_ f: Fix?) -> [Int32: [Int32]]? { if case .coolerBusiest(let t)? = f?.kind { return t }; return nil }
        let front = cg("Claude", 1, 2.5, front: true), mac = cg("StorageManagementService", 2, 0.55, app: false, macOS: true)
        let drive = cg("Google Drive", 3, 0.3, app: false), photos = cg("Photos", 4, 0.8), dropbox = cg("Dropbox", 5, 1.5)
        let sound = cg("Spotify", 6, 0.9, busy: true), prot = cg("Forcepoint", 7, 0.9, held: true), done = cg("Zoom", 8, 0.9)
        let q_mine = Watcher.BusyGroup.cooler([dropbox, photos, drive])
        let o4 = targets(q_mine) == [5: [1005, 2005], 4: [1004, 2004], 1003: [1003, 2003]] && q_mine?.recommended == true && q_mine?.title == "Run the busiest programs cooler"
            && q_mine?.consequence == "They finish later and make less heat. Nothing is closed or lost, and you can undo this."
            // the front app, macOS's own, protected, in use, and already slowed are skipped, and the next in line is taken
            && targets(Watcher.BusyGroup.cooler([front, mac, prot, sound, dropbox, photos], cooledApps: [])) == [5: [1005, 2005], 4: [1004, 2004]]
            && targets(Watcher.BusyGroup.cooler([dropbox, photos], cooledApps: [5])) == nil
            && targets(Watcher.BusyGroup.cooler([dropbox, photos, drive, done, cg("Mail", 9, 0.9)])).map { Set($0.keys) } == [5, 4, 1003]
            // from the whole list: the first three groups have none, the fourth has
            && targets(Watcher.BusyGroup.cooler([front, mac, prot, dropbox])) == [5: [1005, 2005]]
            && targets(Watcher.BusyGroup.cooler([front, mac, prot, sound, done, photos, dropbox])) != nil
            // the floor: 0.9 core between them is too little, a whole core is enough
            && Watcher.BusyGroup.cooler([cg("A", 10, 0.5), cg("B", 11, 0.4)]) == nil && Watcher.BusyGroup.cooler([cg("A", 10, 0.5), cg("B", 11, 0.5)]) != nil
        let withClick = Watcher.queueFixes([dropbox, photos, cg("Claude's tools", 12, 0.6, tools: true)], cooledApps: [], now: now)
        let ownAlone = Watcher.queueFixes([front, cg("Slack", 13, 0.5)], cooledApps: [], now: now)
        let nothing = Watcher.queueFixes([front, mac, drive], cooledApps: [], now: now)
        let twin = Watcher.queueFixes([cg("Terminal", 20, 1.2, tools: true)], cooledApps: [], now: now)
        func rec(_ f: [Fix]) -> [String] { f.filter(\.recommended).map(\.id) }
        let o5 = withClick.first?.id == "cooler-busiest" && rec(withClick) == ["cooler-busiest"] && withClick.map(\.id).suffix(2) == ["busy", "wait"]
            && withClick.contains { $0.id == "quit-4" } && rec(ownAlone) == ["quit-13"] && ownAlone.map(\.id) == ["quit-13", "busy", "wait"]
            && rec(nothing) == ["busy"] && nothing.map(\.id) == ["busy", "wait"]
            // a tools cooler for a group the click slows is a copy of it: left out
            && twin.map(\.id) == ["cooler-busiest", "busy", "wait"]
        let q_quiet = Watcher.warmCard(busiest: nil, memoryFull: false, together: [front, mac, drive], queue: (21, 8), now: now)
        let busyCard = Watcher.warmCard(busiest: nil, memoryFull: false, together: [dropbox, photos], queue: (21, 8), now: now)
        let o6 = q_quiet.explanation.hasSuffix("Cool Head has no program here that it may slow and that would help.")
            && !busyCard.explanation.contains("no program here that it may slow") && q_quiet.fixes.first { $0.recommended }?.id == "busy"
            && busyCard.fixes.first?.id == "cooler-busiest" && busyCard.fixes.filter(\.recommended).map(\.id) == ["cooler-busiest"]
        review.append(("queue-click-groups", o4, "click \(String(describing: targets(q_mine)))"))
        review.append(("queue-click-options", o5, "with \(withClick.map(\.id)) own \(ownAlone.map(\.id)) nothing \(nothing.map(\.id)) twin \(twin.map(\.id))"))
        review.append(("queue-click-card", o6, "\(q_quiet.fixes.map(\.id)) \(busyCard.fixes.map(\.id)) \(busyCard.explanation)"))

        // the app in front may have no regular app above it (a menu bar utility): it is the front, so never slowed; and
        // the card claims nothing can be slowed only when that is so, not when the group is slowed already
        let noApp = Watcher.busyGroups([Watcher.BusyProgram(pid: 500, name: "Launcher", cores: 1.5, app: nil), Watcher.BusyProgram(pid: 501, name: "Other", cores: 0.5, app: nil)], front: 500)
        let slowedAlready = Watcher.warmCard(busiest: nil, memoryFull: false, together: [cg("Xcode", 9, 1.2, tools: true)], queue: (21, 8), cooledApps: [9], now: now)
        let o8 = noApp.map(\.front) == [true, false] && Watcher.BusyGroup.cooler(noApp) == nil
            && !slowedAlready.explanation.contains("no program here that it may slow")
        review.append(("queue-click-front-and-claim", o8, "front \(noApp.map(\.front)) \(slowedAlready.explanation)"))

        // the record: the busiest programs are kept like an app's tools (released by Speed up, the app quitting, Cool Head
        // quitting), but under the group's own number, with only what was slowed; a program that becomes busy later is not
        // added; a record saved before the kind existed still reads
        let kept = ToolsCooler(defaults: nil), control = ToolsCooler(defaults: nil)
        let q_outer = Process(); q_outer.executableURL = URL(fileURLWithPath: "/bin/sh"); q_outer.arguments = ["-c", "/bin/sleep 30 & /bin/sleep 30 & wait"]
        try? q_outer.run()
        usleep(500_000)
        let kids = ToolsCooler.descendants(of: [q_outer.processIdentifier], parent: ToolsCooler.parents()).sorted()
        let app = q_outer.processIdentifier, away = "/nonexistent/Stand-in.app"
        var setCalls: [(pid_t, Bool)] = [], controlCalls: [(pid_t, Bool)] = []
        var o7 = kids.count == 2
        if kids.count == 2 {
            let slowed = kept.slowPrograms(key: app, name: "Stand-in", bundle: away, members: [kids[0], 999_999, getpid()]) { setCalls.append(($0, $1)); return true }
            _ = control.slow(app: app, name: "Stand-in", bundle: away, members: [kids[0]]) { controlCalls.append(($0, $1)); return true }
            let g = kept.all.first
            // a busy program under the app is slowed later in an app's tools record, and not in this one
            _ = control.keepUp(busy: [kids[1]], set: { controlCalls.append(($0, $1)); return true })
            let notes = kept.keepUp(busy: [kids[1]], set: { setCalls.append(($0, $1)); return true })
            let released = kept.release(app: app, set: { setCalls.append(($0, $1)); return true })
            let json = g.flatMap { try? JSONEncoder().encode([$0.app: $0]) }
            let back = json.flatMap { try? JSONDecoder().decode([Int32: ToolsCooler.Group].self, from: $0) }
            let old = #"{"app":5,"appStart":1.0,"name":"A","bundle":"/A.app","since":0,"slowed":[6,2.0]}"#.data(using: .utf8)
                .flatMap { try? JSONDecoder().decode(ToolsCooler.Group.self, from: $0) }
            o7 = slowed.slowed == 1 && slowed.of == 1 && g?.programs == true && g?.app == app && g?.slowed.keys.contains(kids[0]) == true
                && setCalls.filter { $0.1 }.map(\.0) == [kids[0]] && notes.isEmpty
                && controlCalls.filter { $0.1 }.map(\.0).contains(kids[1])
                && released?.back == 1 && kept.all.isEmpty && setCalls.contains { $0.0 == kids[0] && !$0.1 }
                && back?[app]?.programs == true && old?.programs == false && old?.slowed[6] == 2.0
        }
        // every slowed program gone while the app runs: the record goes, so the click can be offered again
        var emptied = false
        if kids.count == 2 {
            let again = ToolsCooler(defaults: nil)
            _ = again.slowPrograms(key: app, name: "Stand-in", bundle: away, members: [kids[1]]) { _, _ in true }
            let had = again.all.count
            kill(kids[1], SIGKILL); usleep(300_000)
            _ = again.keepUp(busy: [], set: { _, _ in true })
            emptied = had == 1 && again.all.isEmpty
        }
        review.append(("queue-click-record-emptied", emptied, "emptied \(emptied)"))
        q_outer.terminate()
        review.append(("queue-click-record", o7, "kids \(kids) calls \(setCalls) control \(controlCalls)"))

        // grouping by bundle: an app's own helpers (inside its bundle) are the app; what it started outside its bundle are
        // its tools, and most of its work being tools is what offers Run them cooler; the app in front and a browser by
        // name are marked; each group keeps its processes
        let bundled = [Watcher.BusyProgram(pid: 10, name: "Claude", cores: 0.2, app: (10, "Claude"), bundle: "/A/Claude.app", path: "/A/Claude.app/Contents/MacOS/Claude"),
                       Watcher.BusyProgram(pid: 11, name: "disclaimer", cores: 0.3, app: (10, "Claude"), bundle: "/A/Claude.app", path: "/A/Claude.app/Contents/Helpers/disclaimer"),
                       Watcher.BusyProgram(pid: 12, name: "swift-frontend", cores: 2.0, app: (10, "Claude"), bundle: "/A/Claude.app", path: "/usr/bin/swift-frontend"),
                       Watcher.BusyProgram(pid: 20, name: "Brave Browser", cores: 0.3, app: (20, "Brave Browser"), bundle: "/A/Brave Browser.app", path: "/A/Brave Browser.app/Contents/MacOS/Brave Browser"),
                       Watcher.BusyProgram(pid: 21, name: "Brave Browser Helper", cores: 0.9, app: (20, "Brave Browser"), bundle: "/A/Brave Browser.app", path: "/A/Brave Browser.app/Contents/Frameworks/Helper"),
                       Watcher.BusyProgram(pid: 30, name: "Xcode", cores: 1.0, app: (30, "Xcode"), bundle: "/A/Xcode.app", path: "/A/Xcode.app/Contents/MacOS/Xcode"),
                       Watcher.BusyProgram(pid: 31, name: "clang", cores: 0.9, app: (30, "Xcode"), bundle: "/A/Xcode.app", path: "/usr/bin/clang")]
        let bg = Watcher.busyGroups(bundled, front: 20)
        let byName = Dictionary(uniqueKeysWithValues: bg.map { ($0.name, $0) })
        let o2 = byName["Claude"].map { $0.tools && $0.started && $0.members == [10, 11, 12] && $0.app?.bundle == "/A/Claude.app" } == true
            && byName["Brave Browser"].map { !$0.tools && !$0.started && $0.front && $0.browser } == true
            && byName["Xcode"].map { !$0.tools && $0.started && !$0.front && !$0.browser } == true
        review.append(("busy-group-kinds", o2, bg.map { "\($0.name) tools \($0.tools) started \($0.started) front \($0.front) browser \($0.browser)" }.joined(separator: "; ")))

        // ToolsCooler, live, on this selftest's own processes: an outer shell stands for the app (its "bundle" a folder it
        // isn't in). It starts a busy tool (a shell that later starts a program of its own) and an idle one. Slowing the
        // busy one leaves the idle one and the stand-in app alone; what the busy one starts later inherits it; one on the
        // protected list is refused and counted; a program that becomes busy is slowed on the next sample; Speed up
        // sets back what was slowed and what it started, except one held by something else; the app quitting releases
        // the tools that outlive it; and a record saved before a crash is released at the next start.
        let dir = NSTemporaryDirectory() + "coolhead-test-tools-\(getpid())"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let go = dir + "/go"
        let outer = Process()
        outer.executableURL = URL(fileURLWithPath: "/bin/sh")
        outer.arguments = ["-c", "/bin/sh -c 'while [ ! -f \(go) ]; do /bin/sleep 0.1; done; /usr/bin/tail -f /dev/null & wait' & /usr/bin/tail -f /dev/null & /usr/bin/tail -f /dev/null & wait"]
        func pri(_ p: pid_t?) -> Int { p.flatMap(Proc.schedulingPriority) ?? -1 }
        // a stand-in's own children once each runs its program: `tails` tails and `shells` shells (its waiting loop's sleep
        // not counted). By program, not by count: a child just forked runs the shell until it becomes a tail, so a count
        // alone took it for the tool's shell. Waited for, never read after a fixed pause; what is there after 3 seconds
        // otherwise, so the check fails with what it found
        func kidsOnce(_ parent: pid_t, tails: Int, shells: Int) -> [pid_t] {
            let deadline = Date().addingTimeInterval(3)
            var kids: [pid_t] = []
            repeat {
                kids = Proc.children(of: parent).filter { Proc.path($0) != "/bin/sleep" }
                let t = kids.filter { Proc.path($0) == "/usr/bin/tail" }.count
                if t == tails && kids.count - t == shells { break }
                usleep(20_000)
            } while Date() < deadline
            return kids
        }
        // the tail a tool starts once told to go, waited for until it also reads at background priority. macOS shows the
        // program a slowed one starts by its own name before giving it the priority it inherits (a millisecond or two later,
        // up to over half a second on a very busy Mac), and a slowed tool on a very busy Mac can take more than 3 seconds to start
        // it at all; either failed these checks. A tail that never reads slowed is handed back after the 60 seconds, so the
        // check still fails
        func laterTail(of parent: pid_t?) -> pid_t? {
            guard let parent else { return nil }
            let deadline = Date().addingTimeInterval(60)
            var tail: pid_t?
            repeat {
                tail = Proc.children(of: parent).first { Proc.path($0) == "/usr/bin/tail" }
                if (0...4).contains(pri(tail)) { break }
                usleep(20_000)
            } while Date() < deadline
            return tail
        }
        var liveNote = "could not start the test shell", liveOK = false
        if Fixture.start(outer) {
            // the stand-in app and everything it started, the tools it outlives included, on every path
            defer { Fixture.end(outer) }
            let o = outer.processIdentifier
            let kids = kidsOnce(o, tails: 2, shells: 1)                                        // the inner shell and two tails
            let busyTool = kids.first { Proc.path($0) != "/usr/bin/tail" }          // the inner shell
            let tails = kids.filter { Proc.path($0) == "/usr/bin/tail" }
            let idle = tails.first, protectedTool = tails.dropFirst().first
            let store = ToolsCooler(defaults: nil)
            let wt = Watcher()
            wt.protects = { $0 == protectedTool ? .macOS : Protected.reason(pid: $0) }
            let set: (pid_t, Bool) -> Bool = { wt.setBackground($0, $1) }          // the watcher's own, with its refusals
            let r = store.slow(app: o, name: "Test", bundle: "/nonexistent.app", members: [busyTool, protectedTool, getpid()].compactMap { $0 }, set: set)   // the selftest itself isn't under the app
            FileManager.default.createFile(atPath: go, contents: nil)
            let laterChild = laterTail(of: busyTool)
            let slowedNow = (pri(busyTool), pri(laterChild), pri(idle), pri(protectedTool), pri(o))
            // a sample: the idle tail becomes busy, so it joins
            _ = store.keepUp(busy: [idle].compactMap { $0 }, set: set)
            let idleAfterSample = pri(idle)
            // Speed up, with the later child held by something else
            let back = store.release(app: o, set: set, heldElsewhere: Set([laterChild].compactMap { $0 }))
            usleep(200_000)
            let afterUndo = (pri(busyTool), pri(laterChild), pri(idle))
            // slowed again, then the app quits: its tools outlive it, and the next sample releases them
            _ = store.slow(app: o, name: "Test", bundle: "/nonexistent.app", members: [busyTool].compactMap { $0 }, set: set)
            let saved = store.all.count
            kill(o, SIGKILL); outer.waitUntilExit()
            usleep(200_000)
            let orphanedBefore = pri(busyTool)
            let notes = store.keepUp(busy: [], set: set)
            let orphanedAfter = pri(busyTool), orphanChildAfter = pri(laterChild)     // what it started is released too
            // a crash: a record saved in one store is released by a fresh one reading the same place
            let suite = "com.coolhead.selftest.tools.\(getpid())"
            let defaults = UserDefaults(suiteName: suite)
            let before = ToolsCooler(defaults: defaults)
            let self2 = Process(); self2.executableURL = URL(fileURLWithPath: "/bin/sh")
            self2.arguments = ["-c", "/usr/bin/tail -f /dev/null & wait"]
            var crashOK = false
            if Fixture.start(self2) {
                defer { Fixture.end(self2) }
                let t = kidsOnce(self2.processIdentifier, tails: 1, shells: 0).first
                _ = before.slow(app: self2.processIdentifier, name: "Crash", bundle: "/nonexistent.app", members: [t].compactMap { $0 }, set: set)
                let slowedBeforeCrash = pri(t)
                ToolsCooler(defaults: defaults).releaseAll(set: set)
                usleep(200_000)
                crashOK = slowedBeforeCrash <= 4 && pri(t) > 4 && ToolsCooler(defaults: defaults).all.isEmpty
            }
            defaults?.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(atPath: dir)
            liveOK = r.slowed == 1 && r.of == 2 && slowedNow.0 <= 4 && (0...4).contains(slowedNow.1) && slowedNow.2 > 4 && slowedNow.3 > 4 && slowedNow.4 > 4
                && idleAfterSample <= 4 && back?.back == 2 && back?.failed == 0 && afterUndo.0 > 4 && (0...4).contains(afterUndo.1) && afterUndo.2 > 4
                && saved == 1 && orphanedBefore <= 4 && orphanedAfter > 4 && orphanChildAfter > 4 && notes == ["Test quit, so the tools it started are back to full speed."]
                && store.all.isEmpty && crashOK
            liveNote = "slowed \(r.slowed) of \(r.of); busy \(slowedNow.0), its later child \(slowedNow.1), idle \(slowedNow.2), protected \(slowedNow.3), app \(slowedNow.4); idle after it turned busy \(idleAfterSample); Speed up set \(back.map { "\($0.back), \($0.failed) kept" } ?? "nil"): busy \(afterUndo.0), held child \(afterUndo.1), idle \(afterUndo.2); after the app quit \(orphanedBefore) then \(orphanedAfter), what it started \(orphanChildAfter) (\(notes)); after a crash \(crashOK)"
        }
        review.append(("tools-run-cooler-live", liveOK, liveNote))

        // ToolsCooler's edges, live: what a slowed tool started is recorded, so when that tool ends it isn't lost; a
        // release macOS refuses keeps the record for another try; a release in the middle of a sample leaves nothing
        // slowed unlisted; a refused tool isn't tried again each sample; a saved record that can't be read says so
        var edgeNote = "could not start the test shell", edgeOK = false
        let dir2 = NSTemporaryDirectory() + "coolhead-test-tools2-\(getpid())"
        try? FileManager.default.createDirectory(atPath: dir2, withIntermediateDirectories: true)
        let go3 = dir2 + "/go"
        let app2 = Process()
        app2.executableURL = URL(fileURLWithPath: "/bin/sh")
        app2.arguments = ["-c", "/bin/sh -c 'while [ ! -f \(go3) ]; do /bin/sleep 0.1; done; /usr/bin/tail -f /dev/null & wait' & /usr/bin/tail -f /dev/null & wait"]
        if Fixture.start(app2) {
            // the stand-in app and everything it started, its orphaned grandchild included, on every path
            defer { Fixture.end(app2) }
            let a = app2.processIdentifier
            let kids = kidsOnce(a, tails: 1, shells: 1)                                        // the inner shell and a tail
            let tool = kids.first { Proc.path($0) != "/usr/bin/tail" }, other = kids.first { Proc.path($0) == "/usr/bin/tail" }
            let w2 = Watcher()
            w2.protects = { $0 == other ? .macOS : Protected.reason(pid: $0) }
            var calls: [pid_t: Int] = [:]
            let set: (pid_t, Bool) -> Bool = { p, on in calls[p, default: 0] += 1; return w2.setBackground(p, on) }
            let s2 = ToolsCooler(defaults: nil)
            _ = s2.slow(app: a, name: "Edge", bundle: "/nonexistent.app", members: [tool, other].compactMap { $0 }, set: set)
            FileManager.default.createFile(atPath: go3, contents: nil)
            let grandchild = laterTail(of: tool)
            _ = s2.keepUp(busy: [other].compactMap { $0 }, set: set)                   // records the inherited grandchild
            _ = s2.keepUp(busy: [other].compactMap { $0 }, set: set)
            let refusedTries = other.map { calls[$0] ?? 0 } ?? -1                       // once, in slow; never again
            let recorded = grandchild.map { s2.all.first?.slowed[$0] != nil } ?? false
            if let tool { kill(tool, SIGKILL) }
            usleep(300_000)
            _ = s2.keepUp(busy: [], set: set)
            let keptAfterParentEnded = grandchild.map { s2.all.first?.slowed[$0] != nil } ?? false
            // a release macOS refuses keeps the record; a second, allowed, sets it back and the record goes
            let refusedRelease = s2.release(app: a, set: { _, _ in false })
            let stillListed = s2.all.count == 1
            let allowed = s2.release(app: a, set: set)
            let grandchildAfter = pri(grandchild)
            w2.protects = { Protected.reason(pid: $0) }
            _ = w2.setBackground(other ?? 0, false)
            var raceOK = false
            // a release macOS partly refuses: what it set back stays back (the next sample adds nothing, though that tool is
            // busy), the record says it's going back, and the next sample sets back the rest
            // (its own stand-in app, with two tools)
            var partlyOK = false
            let app4 = Process(); app4.executableURL = URL(fileURLWithPath: "/bin/sh")
            app4.arguments = ["-c", "/usr/bin/tail -f /dev/null & /usr/bin/tail -f /dev/null & wait"]
            if Fixture.start(app4) {
                defer { Fixture.end(app4) }
                let a4 = app4.processIdentifier, pair = kidsOnce(a4, tails: 2, shells: 0).sorted()
                let s4 = ToolsCooler(defaults: nil)
                let slowed4 = s4.slow(app: a4, name: "Partly", bundle: "/nonexistent.app", members: pair, set: set)
                let refuseFirst: (pid_t, Bool) -> Bool = { p, on in p == pair.first && !on ? false : set(p, on) }
                let partly = s4.release(app: a4, set: refuseFirst)
                let releasingNow = s4.all.first?.releasing == true
                let notes4 = s4.keepUp(busy: pair, set: refuseFirst)          // the second tool is busy, yet isn't slowed again
                let secondStaysBack = pri(pair.last) > 4, firstStillSlow = pri(pair.first) <= 4
                let notes4b = s4.keepUp(busy: pair, set: set)                  // now allowed: the rest goes back, the record goes
                // a release in the middle of a sample: the second tool, which that sample slows as it turns busy, goes
                // back at once, so nothing is left slowed unlisted
                let s5 = ToolsCooler(defaults: nil)
                let slowed5 = s5.slow(app: a4, name: "Race", bundle: "/nonexistent.app", members: Array(pair.prefix(1)), set: set)
                _ = s5.keepUp(busy: Array(pair.suffix(1)), set: set, heldElsewhere: [], beforeRelock: { _ = s5.release(app: a4, set: set) })
                raceOK = slowed5.slowed == 1 && pri(pair.first) > 4 && pri(pair.last) > 4 && s5.all.isEmpty
                partlyOK = pair.count == 2 && slowed4.slowed == 2 && partly?.back == 1 && partly?.failed == 1 && releasingNow
                    && secondStaysBack && firstStillSlow && pri(pair.first) > 4 && s4.all.isEmpty && notes4.isEmpty && notes4b.isEmpty
            }
            // a saved record that can't be read: dropped, and said why
            let suite2 = "com.coolhead.selftest.tools2.\(getpid())"
            let d2 = UserDefaults(suiteName: suite2)
            d2?.set(Data("not a record".utf8), forKey: ToolsCooler.key)
            let unreadable = ToolsCooler(defaults: d2).problem != nil
            d2?.removePersistentDomain(forName: suite2)
            try? FileManager.default.removeItem(atPath: dir2)
            // a record saved before `refused` and `releasing` existed still reads
            // (a dictionary keyed by number saves as a flat list of key, value, key, value)
            let old = #"[1,{"app":1,"appStart":5,"name":"Old","bundle":"/A.app","since":0,"slowed":[2,6]}]"#
            let oldReads = (try? JSONDecoder().decode([Int32: ToolsCooler.Group].self, from: Data(old.utf8)))?[1]?.slowed == [2: 6]
            edgeOK = partlyOK && oldReads && refusedTries == 1 && recorded && keptAfterParentEnded && refusedRelease?.failed ?? 0 >= 1 && stillListed
                && allowed?.failed == 0 && grandchildAfter > 4 && s2.all.isEmpty && raceOK && unreadable
            edgeNote = "refused tool tried \(refusedTries) time(s); inherited grandchild recorded \(recorded), kept after its parent ended \(keptAfterParentEnded), then \(grandchildAfter) after release; a refused release kept the record \(stillListed) (\(refusedRelease.map { "\($0.failed) kept" } ?? "nil")); release mid-sample left nothing slowed \(raceOK); unreadable record said so \(unreadable); a partly refused release not undone by the next sample \(partlyOK); an older record reads \(oldReads)"
        }
        review.append(("tools-run-cooler-edges", edgeOK, edgeNote))
        // what counts as part of the app: its bundle, or another copy of a bundle of the same name (Chrome's update copy)
        let inside = [ToolsCooler.isInside("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", bundle: "/Applications/Google Chrome.app"),
                      ToolsCooler.isInside("/private/var/folders/x/X/com.google.Chrome.code_sign_clone/code_sign_clone.abc/Google Chrome.app/Contents/MacOS/Google Chrome", bundle: "/Applications/Google Chrome.app"),
                      ToolsCooler.isInside("/usr/bin/clang", bundle: "/Applications/Xcode.app"), ToolsCooler.isInside(nil, bundle: "/Applications/Xcode.app")]
        // no quit for an app playing sound or downloading, through any of its programs, or when downloads couldn't be read
        let at = Date()
        func sample(_ b: [pid_t: Double]) -> BusyWith.Sample { BusyWith.Sample(at: at, bytesIn: b) }
        let quiet = sample([999: 50])
        let blocked = [Watcher.busyWith([1, 2], playing: [2], soundOpen: [], incoming: quiet), Watcher.busyWith([1, 2], playing: nil, soundOpen: [1], incoming: quiet),
                       Watcher.busyWith([1, 2], playing: [], soundOpen: [], incoming: sample([2: 200_000])),
                       Watcher.busyWith([1, 2], playing: [], soundOpen: [], incoming: BusyWith.Sample(at: at, bytesIn: [:], read: false)),
                       Watcher.busyWith([1, 2], playing: [], soundOpen: [], incoming: quiet), Watcher.busyWith([1, 2], playing: [], soundOpen: [], incoming: sample([:]))]
        review.append(("quit-held-back", blocked == [true, true, true, true, false, false], "\(blocked)"))
        review.append(("tools-inside-the-app", inside == [true, true, false, false], "\(inside)"))

        // tasks ready now, from macOS's one-minute average, which it updates every 5 seconds: steady work reads as itself,
        // a burst's height is gone within a tick of its end though the average still reads high, no figure on the first
        // reading or after a gap past a minute, and this Mac's own reading works
        func kernel(_ steps: [(seconds: Int, tasks: Double)]) -> [(at: Double, average: Double)] {
            var avg = 0.0, t = 0, out: [(Double, Double)] = []
            let f = exp(-5.0 / 60)
            for st in steps { for _ in 0..<(st.seconds / 5) { avg = avg * f + st.tasks * (1 - f); t += 5; out.append((Double(t), avg)) } }
            return out
        }
        let run = kernel([(120, 8), (60, 66), (60, 8)])
        let rq = ReadyQueue()
        var seen: [Double: Double] = [:]
        for (at, average) in run where Int(at) % 10 == 0 { if let n = rq.add(average: average, now: t0.addingTimeInterval(at)) { seen[at] = n } }
        let steady = seen[120] ?? -1, burst = seen[180] ?? -1, after = seen[200] ?? -1
        let averageAfter = run.first { $0.at == 200 }?.average ?? 0
        let rq2 = ReadyQueue()
        let first = rq2.add(average: 10, now: t0) == nil, gap = rq2.add(average: 10, now: t0.addingTimeInterval(3600)) == nil
        let thisMac = ReadyQueue(); _ = thisMac.sample(now: t0); let mine = thisMac.sample(now: t0.addingTimeInterval(10))
        let rq1 = abs(steady - 8) < 0.01 && abs(burst - 66) < 0.01 && abs(after - 8) < 0.01 && averageAfter >= 16 && first && gap && (mine.map { $0 >= 0 } ?? false)
        // the queue counts once it has lasted a minute, so a short burst doesn't set the snowflake on fire: ticks every 10
        // seconds, each queued (a number of tasks ready) or not (nil). Held from the 60th second, with the last queued
        // figure while it clears; cleared 30 seconds after the last queue; a quiet tick inside a run doesn't start it
        // over; a gap of 30 seconds or more (sleep) does; a failed reading counts as no queue
        func holdRun(_ ticks: [(Int, Double?)]) -> [Double?] {
            var h = QueueHold()
            return ticks.map { h.update(ready: $0.1, now: t0.addingTimeInterval(TimeInterval($0.0))) }
        }
        let minute = holdRun((0...6).map { ($0 * 10, 66.0) } + [(70, nil), (80, nil), (90, nil), (100, 70.0)])
        let burst40 = holdRun((0...4).map { ($0 * 10, 66.0) } + [(50, nil), (60, nil), (70, nil), (80, 66.0)])
        let quietInside = holdRun([(0, 66.0), (10, 66.0), (20, nil), (30, 66.0), (40, 66.0), (50, 66.0), (60, 66.0)])
        let longQuiet = holdRun([(0, 66.0), (10, 66.0), (20, nil), (30, nil)] + (4...10).map { ($0 * 10, 66.0) })
        let slept = holdRun((0...6).map { ($0 * 10, 66.0) } + [(3600, 66.0), (3610, 66.0)])
        // the clock set back while held: its times can't be measured, so the run starts over
        let setBack = holdRun((0...6).map { ($0 * 10, 66.0) } + [(-100, 66.0), (-90, 66.0)])
        // on and off at the line with no quiet stretch of 30 seconds: the Mac is that slow on and off, so it counts
        let onAndOff = holdRun([(0, 66.0), (10, nil), (20, 66.0), (30, nil), (40, 66.0), (50, nil), (60, 66.0)])
        let hold1 = minute == [nil, nil, nil, nil, nil, nil, 66, 66, 66, nil, nil]
            && burst40.allSatisfy { $0 == nil }
            && quietInside.last == 66 && quietInside.dropLast().allSatisfy { $0 == nil }
            && longQuiet == Array(repeating: nil, count: 10) + [66]
            && slept == [nil, nil, nil, nil, nil, nil, 66, nil, nil]
            && setBack == [nil, nil, nil, nil, nil, nil, 66, nil, nil] && onAndOff.last == 66 && onAndOff.dropLast().allSatisfy { $0 == nil }
        review.append(("queue-held-a-minute", hold1, "a minute \(minute), a 40-second burst \(burst40), a quiet tick inside \(quietInside), 30 seconds quiet \(longQuiet), after sleep \(slept), clock set back \(setBack), on and off \(onAndOff)"))
        review.append(("ready-now", rq1, "steady \(String(format: "%.2f", steady)), burst \(String(format: "%.2f", burst)), 20 s after it \(String(format: "%.2f", after)) while the average reads \(String(format: "%.1f", averageAfter)), first \(first), gap \(gap), this Mac \(mine.map { String(format: "%.1f", $0) } ?? "nil")"))

        // what's busy, by the app that started it: an app with its children summed and said to have started them, an app
        // on its own not, a program of macOS's named as such, under a quarter of a core left out, busiest first; the
        // card's sentence names one or two
        let progs = [Watcher.BusyProgram(pid: 10, name: "Claude", cores: 0.1, app: (10, "Claude")),
                     Watcher.BusyProgram(pid: 11, name: "bash", cores: 0.8, app: (10, "Claude")),
                     Watcher.BusyProgram(pid: 12, name: "swift-frontend", cores: 2.1, app: (10, "Claude")),
                     Watcher.BusyProgram(pid: 20, name: "Safari", cores: 0.4, app: (20, "Safari")),
                     Watcher.BusyProgram(pid: 30, name: "nehelper", cores: 0.6, macOS: true),
                     Watcher.BusyProgram(pid: 40, name: "train.py", cores: 0.3),
                     Watcher.BusyProgram(pid: 50, name: "mds", cores: 0.2, macOS: true)]
        let made = Watcher.busyGroups(progs)
        let lines = [Watcher.BusyGroup.sentence(Array(made.prefix(1))), Watcher.BusyGroup.sentence([made[2], made[3]]), Watcher.BusyGroup.sentence([])]
        let g1 = made.map(\.name) == ["Claude", "nehelper", "Safari", "train.py"] && abs(made[0].cores - 3.0) < 0.001 && made[0].started
            && !made[2].started && made[1].macOS && !made[3].macOS
            && lines == ["Claude, with the programs it started, uses about 3 cores.", "Safari uses about 40% of one core, and train.py uses about 30% of one core.", nil]
        // the live walk, on this selftest's own parent: one group, its cores, and named by the first app above it (said to
        // have started it) or by itself; a program that has exited is left out
        var live: [pid_t: Watcher.Track] = [getppid(): Watcher.Track(cpu: 0, written: 0, cores: 1.0)]
        live[pid_t(Int32.max - 7)] = Watcher.Track(cpu: 0, written: 0, cores: 2.0)
        let walked = Watcher.busyGroups(live, me: getpid())
        let ownName = Proc.path(getppid()).map { ($0 as NSString).lastPathComponent } ?? Proc.bsd(getppid())?.name
        let appNames = Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName))
        let g2 = walked.count == 1 && abs((walked.first?.cores ?? 0) - 1.0) < 0.001
            && (walked.first.map { $0.started ? appNames.contains($0.name) : $0.name == ownName } ?? false)
        review.append(("busy-groups", g1 && g2, made.map { "\($0.name) \($0.cores)" }.joined(separator: ", ") + " | " + lines.map { $0 ?? "nil" }.joined(separator: " | ") + " | live \(walked.map { "\($0.name) \($0.cores) started \($0.started)" })"))
        return review
    }

    /// The warm card in both forms, made up: nothing works hard (a light chip), and many programs together (a busy one).
    static func hardwarePageSamples(_ now: Date) -> [(String, Card)] { warmLiveSamples(now).map { ($0.0, $0.1.card) } }
    /// The same, as the panel shows them, so a screenshot's title and snowflake follow the card (see PanelView).
    static func warmLiveSamples(_ now: Date) -> [(String, LiveCard)] {
        func g(_ name: String, _ cores: Double, pid: pid_t? = nil, app: String? = nil, tools: Bool = false, front: Bool = false,
               browser: Bool = false, macOS: Bool = false) -> Watcher.BusyGroup {
            var x = Watcher.BusyGroup(name: name, cores: cores, started: pid != nil && tools, macOS: macOS)
            if let pid, let app { x.app = (pid, app) }
            x.tools = tools; x.front = front; x.browser = browser
            return x
        }
        let claude = g("Claude", 2.9, pid: 100, app: "/Applications/Claude.app", tools: true)
        let slack = g("Slack", 0.6, pid: 200, app: "/Applications/Slack.app")
        let nehelper = g("nehelper", 0.5, macOS: true)
        let together = [claude, slack, nehelper]
        let filling = [g("Claude", 6.2, pid: 100, app: "/Applications/Claude.app", tools: true),
                       g("Brave Browser", 1.2, pid: 300, app: "/Applications/Brave Browser.app", front: true, browser: true),
                       g("Slack", 0.5, pid: 200, app: "/Applications/Slack.app"), nehelper]
        let chrome = [g("Terminal", 4.1, pid: 400, app: "/System/Applications/Utilities/Terminal.app", tools: true),
                      g("Google Chrome", 2.4, pid: 500, app: "/Applications/Google Chrome.app", front: true, browser: true),
                      g("nehelper", 0.6, macOS: true)]
        var mac = MacState(); mac.thermal = "fair"; mac.memoryPressure = "normal"; mac.cores = 8
        let busiest = [("Terminal", 0.4), ("bash", 0.38), ("nehelper", 0.3), ("mds_stores", 0.2)]
        let forms: [(String, Double, [Watcher.BusyGroup], Double?)] = [("warm-calm", 0.18, together, nil), ("warm-together", 0.66, together, 6.0),
                                                                             ("warm-saturated", 0.97, filling, 65.7), ("warm-saturated-chrome", 0.95, chrome, 41.2)]
        // cool: only programs queued for the chip get the card (a sluggish Mac); busy without a queue gets none, which
        // the selftest's sluggish-cool-mac-card checks
        let cool: [(String, Double, [Watcher.BusyGroup], Double?)] = [("cool-saturated", 0.97, filling, 65.7)]
        return (forms + cool).compactMap { id, load, groups, ready in
            var m = mac; m.chipLoad = load; m.readyNow = ready
            if id.hasPrefix("cool") { m.thermal = "nominal" }
            // a queue that has lasted a minute, as the watcher sets it (QueueHold)
            if Watcher.queued(load: load, ready: ready, cores: m.cores) { m.heldQueue = ready }
            guard var lc = Watcher.warmLive(m, together: groups, busiest: busiest[0], now: now) else { return nil }
            lc.nerdy = NerdyStuff.warm(m, card: lc.card, busiest: busiest, now: now)
            return (id, lc)
        }
    }
}
