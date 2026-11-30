import Foundation

/// Checks for the lake at the top of the panel (LakeRule.swift; drawn by CoolHeadApp's Lake.swift): when it shows, its
/// words, and that the sun or moon stays above the horizon and the water reflects only what shows of it.
extension Fixture {
    static func lakeChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []

        // shown only while the setting is on, nothing needs a look, and no tool is open
        var cases: [String] = []
        for enabled in [true, false] { for calm in [true, false] { for tool in [true, false] {
            if LakeRule.shows(enabled: enabled, calm: calm, toolOpen: tool) { cases.append("on \(enabled) calm \(calm) tool \(tool)") }
        } } }
        review.append(("lake-shows", cases == ["on true calm true tool false"], cases.joined(separator: "; ")))

        // its words, and the top row's count
        let words = [LakeRule.caption(firstLook: true), LakeRule.caption(firstLook: false), LakeRule.needALook(1), LakeRule.needALook(3),
                     LakeRule.cardsNeedALook(1), LakeRule.cardsNeedALook(2), LakeRule.firstLookDetail(judging: 2),
                     LakeRule.count(stuck: 1, cards: 1), LakeRule.count(stuck: 2, cards: 2), LakeRule.count(stuck: 1, cards: 3), LakeRule.count(stuck: 0, cards: 2)].compactMap { $0 }
        review.append(("lake-words", words == ["Scanning your Mac…", "Monitoring your Mac", "1 needs a look", "3 need a look",
                                                "1 card needs a look", "2 cards need a look",
                                                "Checking 2 busy programs for up to a minute, so a short burst of work is not flagged.",
                                                "1 is probably stuck", "2 are probably stuck", "1 is probably stuck, 2 need a look", "2 need a look"]
                       && LakeRule.count(stuck: 0, cards: 0) == nil
                       && LakeRule.frameInterval(firstLook: true) < LakeRule.frameInterval(firstLook: false), words.joined(separator: " | ")))

        // the sun or moon shows above the horizon and never below the far waterline, at every width the panel can have
        var bad: [String] = []
        for width in [200.0, 408, 600] { for night in [false, true] {
            let s = LakeRule.Sky(width: width, height: 48, night: night)
            var shown = 0
            for x in stride(from: s.x - s.radius, through: s.x + s.radius, by: 0.25) {
                for y in stride(from: s.y - s.radius, through: s.y + s.radius, by: 0.25) where LakeRule.lit(x, y, s) {
                    shown += 1
                    if y >= LakeRule.horizon(x, shore: s.shore) || y >= s.shore { bad.append("\(Int(width)) \(night ? "moon" : "sun") lit below the horizon at \(x), \(y)") }
                }
            }
            if shown == 0 { bad.append("\(Int(width)) \(night ? "moon" : "sun") hidden") }
        } }
        review.append(("lake-sky-above-horizon", bad.isEmpty, bad.isEmpty ? "the sun and the moon show above the horizon at 200, 408, and 600 points" : bad.prefix(3).joined(separator: "; ")))

        // the reflection: below the waterline, each line's ends mirror points that show; the crescent reflects less than
        // the sun; what sets fully behind the hills reflects nothing
        var rbad: [String] = []
        var lengths: [Bool: Double] = [:]
        for night in [false, true] {
            let s = LakeRule.Sky(width: 408, height: 48, night: night)
            let spans = LakeRule.reflection(s)
            if spans.isEmpty { rbad.append("\(night ? "moon" : "sun"): no reflection") }
            for sp in spans {
                let source = 2 * s.shore - sp.y
                if sp.y <= s.shore { rbad.append("a line above the waterline at \(sp.y)") }
                if !LakeRule.lit(sp.x0, source, s) || !LakeRule.lit(max(sp.x0, sp.x1 - 0.25), source, s) { rbad.append("a line at \(sp.y) mirrors sky that does not show") }
            }
            lengths[night] = spans.reduce(0) { $0 + $1.x1 - $1.x0 }
        }
        let set = LakeRule.Sky(width: 408, height: 48, night: false, y: 40)
        if !LakeRule.reflection(set).isEmpty { rbad.append("a sun below the horizon is reflected") }
        if (lengths[true] ?? 0) >= (lengths[false] ?? 0) { rbad.append("the crescent reflects as much as the sun") }
        // a pine in front of the sun or moon hides it, and the water reflects nothing it hides
        var pbad: [String] = [], hidden = 0
        for width in [200.0, 300, 408, 550] { for night in [false, true] {
            let s = LakeRule.Sky(width: width, height: 48, night: night)
            for x in stride(from: s.x - s.radius, through: s.x + s.radius, by: 0.25) {
                for y in stride(from: s.y - s.radius, through: s.shore, by: 0.25) where LakeRule.behindPine(x, y, s) {
                    hidden += 1
                    if LakeRule.lit(x, y, s) { pbad.append("\(Int(width)) lit behind a pine at \(x), \(y)") }
                }
            }
            for sp in LakeRule.reflection(s) where LakeRule.behindPine(sp.x0, 2 * s.shore - sp.y, s) { pbad.append("\(Int(width)) reflects a pine at \(sp.x0), \(sp.y)") }
        } }
        if hidden == 0 { pbad.append("no pine stands in front of the sun or moon at any width checked") }
        review.append(("lake-pines", pbad.isEmpty, pbad.isEmpty ? "pines hide \(hidden) points of the sun or moon across 8 cases; none is lit or reflected" : pbad.prefix(3).joined(separator: "; ")))

        review.append(("lake-reflection", rbad.isEmpty, rbad.isEmpty ? String(format: "sun %.0f points of light reflected, moon %.0f; a set sun none", lengths[false] ?? 0, lengths[true] ?? 0) : rbad.prefix(3).joined(separator: "; ")))
        return review
    }

    static func lakeSamples(_ now: Date) -> [(String, Card)] { [] }
}
