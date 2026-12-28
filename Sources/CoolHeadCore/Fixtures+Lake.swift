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

        // its words (the top row's count is Triage's, checked with it)
        let words = [LakeRule.caption(firstLook: true), LakeRule.caption(firstLook: false),
                     LakeRule.cardsNeedALook(1), LakeRule.cardsNeedALook(2), LakeRule.firstLookDetail(judging: 2)]
        review.append(("lake-words", words == ["Scanning your Mac…", "Monitoring your Mac", "1 card needs a look", "2 cards need a look",
                                                "Checking 2 busy programs for up to a minute, so a short burst of work is not flagged."], words.joined(separator: " | ")))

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

        // the water laps: over a throw, at every width, each stretch of the near edge runs all the way up the shore and
        // all the way back twice, stays between the far waterline and the scene's foot, and is out of step with the
        // stretch 20 points along; and the edge ends the throw where it began, so it does not jump as the throw repeats
        // (at the moments the layers are keyed at)
        let steps = stride(from: 0.0, to: LakeRule.period, by: LakeRule.period / Double(LakeRule.keys)).map { $0 }
        var lbad: [String] = [], stretches = 0, apart = 0
        for width in [200.0, 408, 600] {
            let w = LakeRule.Water(LakeRule.Sky(width: width, height: 48, night: false))
            for x in stride(from: w.left + 10, through: w.right - 30, by: 7) where w.depth(x) > 0.15 {
                stretches += 1
                let surges = steps.map { w.surge(x, $0) }
                if (surges.min() ?? 1) > 0.05 || (surges.max() ?? 0) < 0.95 { lbad.append("\(Int(width)) at \(Int(x)) runs only \(surges.min() ?? 0) to \(surges.max() ?? 0)") }
                // each time it runs past halfway up the shore, counted round the throw
                let laps = surges.indices.filter { surges[$0] >= 0.5 && surges[($0 + surges.count - 1) % surges.count] < 0.5 }.count
                if laps != 2 { lbad.append("\(Int(width)) at \(Int(x)) laps \(laps) times a throw") }
                for t in steps {
                    let y = w.near(x, at: t)
                    if y <= w.shore || y >= 48 { lbad.append("\(Int(width)) at \(Int(x)) the edge at \(y)") }
                    if abs(w.near(x, at: t + LakeRule.period) - y) > 1e-9 { lbad.append("\(Int(width)) at \(Int(x)) jumps at the loop") }
                }
                if steps.contains(where: { abs(w.surge(x, $0) - w.surge(x + 20, $0)) > 0.5 }) { apart += 1 }
            }
        }
        if apart < stretches * 3 / 4 { lbad.append("only \(apart) of \(stretches) stretches are out of step with their neighbors") }
        review.append(("lake-water-laps", lbad.isEmpty && stretches > 0, lbad.isEmpty ? "\(stretches) stretches at 200, 408, and 600 points each run fully up and back twice, inside the scene, \(apart) out of step with their neighbors" : lbad.prefix(3).joined(separator: "; ")))

        // foam shows only while the water runs in: wherever the water is plainly rising up the shore, `running` is
        // above 0, and wherever it is plainly drawing back, at or below
        var fbad: [String] = [], foamChecked = 0
        let fw = LakeRule.Water(LakeRule.Sky(width: 408, height: 48, night: false))
        for x in stride(from: fw.left + 2, to: fw.right - 2, by: 3) { for t in steps {
            let rise = fw.surge(x, t + 0.01) - fw.surge(x, t - 0.01)
            guard abs(rise) > 0.002 else { continue }
            foamChecked += 1
            if (rise > 0) != (fw.running(x, t) > 0) { fbad.append("at \(Int(x)), \(t) s: \(rise > 0 ? "rising" : "drawing back") with running \(fw.running(x, t))") }
        } }
        review.append(("lake-foam-runs-in", fbad.isEmpty && foamChecked > 0, fbad.isEmpty ? "\(foamChecked) moments: foam only while the water runs in" : fbad.prefix(3).joined(separator: "; ")))

        // things on the near shore stand beyond the water's reach and never below the foot, across the whole scene (the
        // grass and the reeds stand past the water's ends), at every width
        var sbad: [String] = []
        for width in [200.0, 408, 600] {
            let w = LakeRule.Water(LakeRule.Sky(width: width, height: 48, night: false)), foot = w.height - 0.5
            for x in stride(from: 0, through: width, by: 1) { for y in stride(from: 0.0, through: 60, by: 0.5) {
                let at = w.placedOnShore(x, y)
                if at < w.near(x, reach: 1) + 2 - 1e-9 && at < foot { sbad.append("\(Int(width)) at \(Int(x)), \(y) stands at \(at), in the water's reach") }
                if at > foot { sbad.append("\(Int(width)) at \(Int(x)), \(y) stands at \(at), below the foot") }
            } }
        }
        review.append(("lake-stands-ashore", sbad.isEmpty, sbad.isEmpty ? "grass and reeds stand beyond the water's reach and above the foot, across the scene at 200, 408, and 600 points" : sbad.prefix(3).joined(separator: "; ")))

        // the path of light: under the sun (within a point of its middle) or under the moon's disc (its crescent lies
        // to one side), narrow at the far shore and wider toward the viewer at every moment, swaying but never more than
        // 5 points off its middle; none when the sun has set
        var pathBad: [String] = []
        for width in [200.0, 408, 600] { for night in [false, true] {
            let s = LakeRule.Sky(width: width, height: 48, night: night), spans = LakeRule.reflection(s)
            guard let l = LakeRule.Light(spans, radius: s.radius) else { pathBad.append("\(Int(width)) \(night ? "moon" : "sun"): no path of light"); continue }
            if abs(l.centre - s.x) > (night ? s.radius : 1) { pathBad.append("\(Int(width)) \(night ? "moon" : "sun"): its middle \(l.centre) is not under it, at \(s.x)") }
            if l.shows <= 0 || l.shows > 1 { pathBad.append("shows \(l.shows)") }
            for t in steps {
                let b = LakeRule.bands(l, s, at: t)
                guard let far = b.first, let near = b.last else { pathBad.append("no rows"); break }
                if far.left + far.right >= near.left + near.right { pathBad.append("at \(t) s as wide at the far shore as near") }
                if b.contains(where: { abs($0.mid - l.centre) > 5 }) { pathBad.append("at \(t) s a row sways more than 5 points") }
                if b.contains(where: { $0.y <= s.shore || $0.y >= 48 }) { pathBad.append("at \(t) s a row off the water") }
            }
        } }
        if LakeRule.Light(LakeRule.reflection(set), radius: set.radius) != nil { pathBad.append("a set sun has a path of light") }
        review.append(("lake-path-of-light", pathBad.isEmpty, pathBad.isEmpty ? "sun and moon at 200, 408, and 600 points: under them, narrow far and wide near, swaying within 5 points; a set sun none" : pathBad.prefix(3).joined(separator: "; ")))
        return review
    }

    static func lakeSamples(_ now: Date) -> [(String, Card)] { [] }
}
