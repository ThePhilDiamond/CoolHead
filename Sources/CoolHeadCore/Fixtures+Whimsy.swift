import Foundation

/// Checks for Whimsy (Whimsy.swift; drawn by CoolHeadApp's WhimsyKit.swift): off to start, its line, the top dials'
/// plain pictures, and the confetti, which must fall back down and be gone in time.
extension Fixture {
    static func whimsyChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []

        // off until someone turns it on, and on once they do, in a defaults of its own so this Mac's setting is untouched
        let suite = "coolhead-selftest-whimsy-\(UUID().uuidString)"
        if let d = UserDefaults(suiteName: suite) {
            let fresh = Whimsy.isOn(d)
            d.set(true, forKey: Whimsy.key)
            let turned = Whimsy.isOn(d)
            d.removePersistentDomain(forName: suite)
            review.append(("whimsy-off-to-start", !fresh && turned, "fresh: \(fresh ? "on" : "off"); turned on: \(turned ? "on" : "off")"))
        } else {
            review.append(("whimsy-off-to-start", false, "could not make a defaults suite to check in"))
        }

        // asked once: never someone new (they choose in the welcome), and someone updating from before Whimsy until they
        // press Got it on its card, left off or turned on (flipping the switch and quitting asks again); a choice is kept
        var asked: [String] = []
        func trial(_ name: String, _ steps: (UserDefaults) -> Void) {
            let suite = "coolhead-selftest-whimsy-ask-\(UUID().uuidString)"
            guard let d = UserDefaults(suiteName: suite) else { return }
            steps(d)
            asked.append("\(name): \(Whimsy.asks(d) ? "asks" : "no card"), \(Whimsy.isOn(d) ? "on" : "off")")
            d.removePersistentDomain(forName: suite)
        }
        trial("new, before the welcome") { _ in }
        trial("new, welcome done") { d in Whimsy.markDecided(d); d.set(true, forKey: Whimsy.welcomedKey) }
        trial("updating") { d in d.set(true, forKey: Whimsy.welcomedKey) }
        trial("updating, card done") { d in d.set(true, forKey: Whimsy.welcomedKey); Whimsy.markDecided(d) }
        trial("updating, turned on, card done") { d in d.set(true, forKey: Whimsy.welcomedKey); d.set(true, forKey: Whimsy.key); Whimsy.markDecided(d) }
        trial("updating, turned on, quit before Got it") { d in d.set(true, forKey: Whimsy.welcomedKey); d.set(true, forKey: Whimsy.key) }
        review.append(("whimsy-asks-once", asked == ["new, before the welcome: no card, off", "new, welcome done: no card, off", "updating: asks, off",
                                                     "updating, card done: no card, off", "updating, turned on, card done: no card, on",
                                                     "updating, turned on, quit before Got it: asks, on"],
                       asked.joined(separator: "; ")))

        // the line under it: as chosen, one short line, and no exclamation mark (app copy has none)
        review.append(("whimsy-line", Whimsy.line == "Strictly optional. Mildly magical." && !Whimsy.line.contains("!") && Whimsy.line.count <= 45,
                       Whimsy.line))

        // the top dials with Whimsy off: three different pictures, a thermometer over the heat whichever part it is
        let chip = HardwarePage.chip(busy: 0.2), memory = HardwarePage.memory(pressure: "normal")
        let heats = [HardwarePage.heat(chipC: 55, thermal: "nominal", batteryC: nil, charging: false, driveC: nil),
                     HardwarePage.heat(chipC: 40, thermal: "nominal", batteryC: 44, charging: false, driveC: nil)].compactMap { $0 }
        let pictures = [chip, memory].map { Whimsy.plainSymbol($0) ?? "none" } + heats.map { Whimsy.plainSymbol($0) ?? "none" }
        review.append(("whimsy-plain-dials", heats.count == 2 && heats.allSatisfy { Whimsy.plainSymbol($0) == "thermometer.medium" }
                           && Set(pictures.prefix(3)).count == 3 && !pictures.contains("none"),
                       zip([chip.label, memory.label] + heats.map(\.label), pictures).map { "\($0): \($1)" }.joined(separator: "; ")))

        // the confetti: none before it starts or once it is over; every piece from the switch rises, then falls well past
        // where it peaked; every piece of the rain is in view and falling by the end; and all are fading by then. The
        // switch's pieces leave at once, so they are always the first `burst` pieces, in order.
        typealias C = Whimsy.Confetti
        let w = 400.0, h = 700.0
        var bad: [String] = []
        if !C.pieces(at: -0.01, width: w, height: h).isEmpty { bad.append("pieces before it starts") }
        if !C.pieces(at: C.length, width: w, height: h).isEmpty { bad.append("pieces once it is over") }
        let start = C.pieces(at: 0.01, width: w, height: h)
        if start.count != C.burst || !start.allSatisfy(\.fromSwitch) { bad.append("\(start.count) pieces at the start, not the \(C.burst) from the switch") }
        let tracks = stride(from: 0.02, to: C.length, by: 0.02).map { C.pieces(at: $0, width: w, height: h) }
        guard let last = tracks.last else { return review }
        if last.count != C.count { bad.append("\(last.count) of \(C.count) pieces showing near the end") }
        for i in 0..<C.burst {
            let ys = tracks.map { $0[i].y }
            guard let top = ys.min(), let first = ys.first, let end = ys.last else { continue }
            if !(top < first) { bad.append("switch piece \(i) never rises") }
            if !(end > top + 100) { bad.append(String(format: "switch piece %d ends only %.0f points under its peak", i, end - top)) }
        }
        let rain = last.filter { !$0.fromSwitch }
        if rain.contains(where: { $0.y < 0 }) { bad.append("a raindrop still above the top at the end") }
        if last.contains(where: { $0.opacity > 0.1 }) { bad.append("pieces still bright at the end") }
        review.append(("whimsy-confetti-falls", bad.isEmpty,
                       bad.isEmpty ? "\(C.burst) pieces burst up from the switch and fall, \(C.count - C.burst) rain from above; none before 0 or from \(C.length) seconds"
                                   : bad.prefix(3).joined(separator: "; ")))
        return review
    }

    static func whimsySamples(_ now: Date) -> [(String, Card)] { [] }
}
