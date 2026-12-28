import Foundation

/// Checks for the copy flash (see CopyFlash): the border's peak, the length of its fade, the return to rest, the Reduce Motion
/// variant, a second click restarting it, the dark underlay on a light card, and that it shows on each card in light and dark.
extension Fixture {
    static func copyFlashSamples(_ now: Date) -> [(String, Card)] { [] }

    static func copyFlashChecks(_ now: Date) -> [(String, Bool, String)] {
        var out: [(String, Bool, String)] = []
        func twoDecimals(_ x: Double) -> String { String(format: "%.2f", x) }

        // the flash: at the click the border is at full strength and thicker than at rest
        let s0 = CopyFlash.strength(elapsed: 0, reduceMotion: false)
        out.append(("copy-flash-peak",
                    s0 == 1 && CopyFlash.borderOpacity(strength: s0) == 1 && CopyFlash.borderOpacity(strength: s0) > CopyFlash.restingOpacity * 4
                        && CopyFlash.borderWidth(strength: s0) == 2 && CopyFlash.glow(strength: s0, reduceMotion: false) > 0,
                    "strength \(twoDecimals(s0)), opacity \(twoDecimals(CopyFlash.borderOpacity(strength: s0))), width \(CopyFlash.borderWidth(strength: s0))"))

        // the fade is longer than a blink (a blink is about 0.3 to 0.4 s), still visible just before its end, gone at its end, and
        // falls without going back up
        var times = [Double](); var t = 0.0
        while t <= 1.6 { times.append(t); t += 0.05 }
        let curve = times.map { CopyFlash.strength(elapsed: $0, reduceMotion: false) }
        let falling = zip(curve, curve.dropFirst()).allSatisfy { $0 >= $1 }
        let mid = CopyFlash.strength(elapsed: 0.5, reduceMotion: false)
        out.append(("copy-flash-fade-length",
                    CopyFlash.fadeSeconds >= 1.4 && CopyFlash.fadeSeconds <= 1.6 && CopyFlash.strength(elapsed: 1.0, reduceMotion: false) > 0
                        && CopyFlash.strength(elapsed: 1.4, reduceMotion: false) > 0 && CopyFlash.strength(elapsed: 1.5, reduceMotion: false) == 0
                        && falling && mid > 0.3 && mid < 0.6,
                    "fade \(CopyFlash.fadeSeconds) s; at 0.5 s \(twoDecimals(mid)); at 1.4 s \(twoDecimals(CopyFlash.strength(elapsed: 1.4, reduceMotion: false)))"))

        // back at rest when it is over, for good: the resting border, width, no glow, no underlay; also before any click and for a
        // time before the click (a clock that stepped back)
        var rest = true
        for e in [1.5, 1.6, 10, 3600] {
            let s = CopyFlash.strength(elapsed: e, reduceMotion: false)
            rest = rest && s == 0 && CopyFlash.borderOpacity(strength: s) == CopyFlash.restingOpacity && CopyFlash.borderWidth(strength: s) == CopyFlash.restingWidth
                && CopyFlash.glow(strength: s, reduceMotion: false) == 0 && CopyFlash.underlayOpacity(strength: s, lightCard: true) == 0
        }
        let never = CopyFlash.State()
        rest = rest && never.strength(now: 100, reduceMotion: false) == 0 && !never.isFlashing(now: 100, reduceMotion: false)
            && CopyFlash.strength(elapsed: -1, reduceMotion: false) == 0
        var one = CopyFlash.State(); one.click(at: 10)
        rest = rest && one.isFlashing(now: 11, reduceMotion: false) && !one.isFlashing(now: 11.5, reduceMotion: false)
            && one.isFlashing(now: 10.3, reduceMotion: true) && !one.isFlashing(now: 10.5, reduceMotion: true) && CopyFlash.restingOpacity == 0.22
        out.append(("copy-flash-returns-to-rest", rest, "rest opacity \(CopyFlash.restingOpacity), width \(CopyFlash.restingWidth)"))

        // Reduce Motion: no fade (full for its whole short time, then none), no glow, a hard-edged underlay, 0.5 s
        let rm = [0.0, 0.2, 0.49].map { CopyFlash.strength(elapsed: $0, reduceMotion: true) }
        out.append(("copy-flash-reduce-motion",
                    rm == [1, 1, 1] && CopyFlash.strength(elapsed: 0.5, reduceMotion: true) == 0 && CopyFlash.duration(reduceMotion: true) == 0.5
                        && CopyFlash.glow(strength: 1, reduceMotion: true) == 0 && CopyFlash.glow(strength: 1, reduceMotion: false) > 0
                        && CopyFlash.underlayBlurRadius(reduceMotion: true) == 0 && CopyFlash.underlayBlurRadius(reduceMotion: false) > 0
                        && CopyFlash.duration(reduceMotion: false) > CopyFlash.duration(reduceMotion: true),
                    "strengths \(rm), then \(CopyFlash.strength(elapsed: 0.5, reduceMotion: true))"))

        // a second click restarts it: 1 s into the first flash it is faint, and a click then brings it back to full, ending 1.5 s
        // after the second click, not the first; rapid clicks never stack above the peak
        var st = CopyFlash.State(); st.click(at: 0)
        let before = st.strength(now: 1.0, reduceMotion: false)
        st.click(at: 1.0)
        let right = st.strength(now: 1.0, reduceMotion: false)
        let later = st.strength(now: 1.5, reduceMotion: false)
        let afterFirstEnd = st.strength(now: 1.6, reduceMotion: false)
        let endsLate = st.strength(now: 2.4, reduceMotion: false) > 0 && st.strength(now: 2.5, reduceMotion: false) == 0
        var burst = CopyFlash.State()
        for i in 0..<20 { burst.click(at: Double(i) * 0.05) }
        let top = burst.strength(now: burst.lastClick ?? -1, reduceMotion: false)
        out.append(("copy-flash-second-click-restarts",
                    before < 0.2 && right == 1 && later > 0.3 && afterFirstEnd > 0.3 && endsLate && top == 1 && st.lastClick == 1.0,
                    "faint \(twoDecimals(before)), restarted \(twoDecimals(right)), 0.5 s later \(twoDecimals(later)), at 1.6 s \(twoDecimals(afterFirstEnd))"))

        // the dark underlay: only on a light card, strongest at the peak, gone at rest
        out.append(("copy-flash-light-underlay",
                    CopyFlash.underlayOpacity(strength: 1, lightCard: true) == CopyFlash.lightUnderlayOpacity && CopyFlash.lightUnderlayOpacity >= 0.4
                        && CopyFlash.underlayOpacity(strength: 1, lightCard: false) == 0
                        && CopyFlash.underlayOpacity(strength: 0.5, lightCard: true) < CopyFlash.underlayOpacity(strength: 1, lightCard: true)
                        && CopyFlash.underlayOpacity(strength: 0, lightCard: true) == 0,
                    "peak on light \(CopyFlash.underlayOpacity(strength: 1, lightCard: true)), on dark \(CopyFlash.underlayOpacity(strength: 1, lightCard: false))"))

        // it shows: the peak green (#73F28F) against the pane's own near-black screen (#09110B) and against the dark card (#303030) at
        // 7:1 or more; on the light card (#F6F6F6) the green alone is 1.3:1, so what shows is the dark underlay: blurred, it is about
        // 0.7 of its opacity at the pane's edge (measured on the blur used, 4 pt, behind a shape 2 pt wider than the pane), so the
        // black at 0.7 of its peak opacity over the card, against the card, at 2.5:1 or more
        let green: UInt32 = 0x73F28F, screen: UInt32 = 0x09110B
        let atEdge = 0.7 * CopyFlash.lightUnderlayOpacity
        let underlaid = UInt32((246.0 * (1 - atEdge)).rounded())
        let under = underlaid << 16 | underlaid << 8 | underlaid
        let vsScreen = IconInk.contrast(green, screen), vsDark = IconInk.contrast(green, 0x303030)
        let vsLight = IconInk.contrast(under, 0xF6F6F6), greenOnLight = IconInk.contrast(green, 0xF6F6F6)
        out.append(("copy-flash-readable",
                    vsScreen >= 7 && vsDark >= 7 && vsLight >= 2.5 && greenOnLight < 2,
                    "green on screen \(twoDecimals(vsScreen)):1, on dark card \(twoDecimals(vsDark)):1; underlay at the pane edge on the light card \(twoDecimals(vsLight)):1 (green alone \(twoDecimals(greenOnLight)):1)"))
        return out
    }
}
