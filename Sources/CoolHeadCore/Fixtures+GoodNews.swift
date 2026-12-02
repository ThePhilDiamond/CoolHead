import Foundation

/// Checks for the good news drawn in Test my network's box (GoodNewsRule.swift): it draws once, the ring before the check,
/// and ends still, as the plain seal, with no sparkle left.
extension Fixture {
    static func goodNewsChecks(_ now: Date) -> [(String, Bool, String)] {
        var bad: [String] = []
        var last = GoodNewsRule.strokes(at: 0)
        if last.ring != 0 || last.check != 0 || last.sparkle != 0 { bad.append("something drawn before it starts") }
        for k in 1...300 {
            let t = Double(k) * 0.01, s = GoodNewsRule.strokes(at: t)
            if s.ring < last.ring || s.check < last.check { bad.append("a stroke undrawn at \(t) s") }
            if s.check > 0 && s.ring < 0.5 { bad.append("the check starts before the ring is half round, at \(t) s") }
            if abs(s.ring - last.ring) > 0.05 || abs(s.check - last.check) > 0.06 || abs(s.sparkle - last.sparkle) > 0.1 { bad.append("a jump at \(t) s") }
            last = s
        }
        let end = GoodNewsRule.strokes(at: GoodNewsRule.duration), after = GoodNewsRule.strokes(at: 60)
        if end.ring != 1 || end.check != 1 || end.sparkle > 1e-9 { bad.append("not finished at its end: \(end)") }
        if after.ring != end.ring || after.check != end.check || after.sparkle != end.sparkle { bad.append("still changing after its end") }
        return [("good-news-draws-once", bad.isEmpty, bad.isEmpty ? "the ring, then the check, then a sparkle that fades, all in \(GoodNewsRule.duration) s, then still" : bad.prefix(3).joined(separator: "; "))]
    }

    static func goodNewsSamples(_ now: Date) -> [(String, Card)] { [] }
}
