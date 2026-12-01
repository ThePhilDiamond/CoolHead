import AppKit
import Foundation

/// Checks for the Hardware tool's page (see HardwarePage.swift): the verdict puts the worst finding first and never
/// mentions the battery (it has its own page), how it's running follows the same level as the menu bar icon and names its worst cause, the figures
/// cover each part that can be read, one crash restart is explained in plain words with what to do, and the status line
/// gives the time of the last crash restart this week, or the drive's wear when there was none.
extension Fixture {
    static func hardwarePageChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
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
        p1 = p1 && calm[0].value == "Healthy" && calm[0].lines.isEmpty && calm[0].backup == "Time Machine is set up to back it up."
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
        p1 = p1 && issue[1].lines[2] == "A one-off crash like this is not a concern. If it happens again in the next week, Cool Head will show you what to try."
        p1 = p1 && ported[2].value == "2 errors" && ported[2].lines == ["The MagSafe port: a device asked for too much power twice."] && ported[2].level == 1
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

        // warm with no card of its own: the card follows the chip's load, the dial's own reading. Light (or not read yet):
        // nothing works hard, calm, not a cause of heat, so the title doesn't count it and the header doesn't say
        // something adds heat. From Medium: many programs together, a cause of heat. Never counted as a job.
        let groups = [Watcher.BusyGroup(name: "Terminal", cores: 2.9, started: true), Watcher.BusyGroup(name: "nehelper", cores: 0.6, macOS: true)]
        let loads = [0.0, 0.2, 0.49, 0.5, 0.86]
        let warmCards = loads.map { Watcher.warmLive(load: $0, together: groups, busiest: nil, memoryFull: false, now: now) }
        let forms = warmCards.map { $0.card.headline.contains("many programs together") ? "together" : $0.card.headline.contains("nothing works hard") ? "calm" : "?" }
        let causes = warmCards.map(\.heatCause), macWide = warmCards.allSatisfy(\.aboutTheMac)
        let watcher = Watcher()
        let headers = [warmCards[1], warmCards[4]].map { HardwarePage.running(thermal: "fair", signs: watcher.signs([$0]), fans: nil) }
        let w1 = forms == ["calm", "calm", "calm", "together", "together"] && causes == [false, false, false, true, true] && macWide
            && headers[0].meaning == "Warm, but at full speed." && headers[0].icon == 0
            && headers[1].meaning == "Your Mac is warm, and something running is adding to the heat." && headers[1].icon == 1
            && warmCards[4].card.explanation.contains("Terminal, with the programs it started, uses about 3 cores, and nehelper, a part of macOS, uses about 60% of one core.")
        review.append(("warm-card-follows-load", w1, "forms \(forms), causes \(causes), headers \(headers.map { "\($0.icon) \($0.meaning)" })"))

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
        let together = [Watcher.BusyGroup(name: "Terminal", cores: 2.9, started: true), Watcher.BusyGroup(name: "nehelper", cores: 0.6, macOS: true),
                        Watcher.BusyGroup(name: "Google Chrome", cores: 0.4, started: true)]
        var mac = MacState(); mac.thermal = "fair"; mac.memoryPressure = "normal"
        let busiest = [("Terminal", 0.4), ("bash", 0.38), ("nehelper", 0.3), ("mds_stores", 0.2)]
        return [("warm-calm", 0.18), ("warm-together", 0.86)].map { id, load in
            var lc = Watcher.warmLive(load: load, together: together, busiest: busiest[0], memoryFull: false, now: now)
            lc.nerdy = NerdyStuff.warm(mac, card: lc.card, busiest: busiest, load: load, now: now)
            return (id, lc)
        }
    }
}
