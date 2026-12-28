import Foundation

/// Checks for the wind farm in the Power page's waiting box (WindRule.swift; drawn by CoolHeadApp's WindScene.swift): that
/// every turbine stands on its crest and fits under the soft top edge, that the sun or moon clears the mountains, and that
/// the blades start from rest and come up to a steady, slow turn. When it shows is Whimsical's (Whimsy on) and the Power
/// page's (while the power log is read), as for every scene.
extension Fixture {
    static func windChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []

        // every turbine's foot is on its own layer's crest, in front of everything behind it, and its blades at their
        // highest stay below the soft top edge, at every size the waiting box gives the scene: up to 180 tall, and shorter
        // when a kept box is short (a week of one or two programs)
        var bad: [String] = []
        for w in [300.0, 383, 460] { for h in WindRule.checkedHeights {
            for (i, t) in WindRule.turbines.enumerated() {
                let f = WindRule.foot(t, width: w, height: h), crest = WindRule.crest(t.layer, f.x, width: w, height: h)
                if abs(f.y - crest - 0.5) > 0.001 { bad.append("\(Int(w))x\(Int(h)) turbine \(i) foot off its crest by \(f.y - crest)") }
                let tip = f.y - t.height * h * (1 + WindRule.blade)
                if tip < WindRule.fade * h { bad.append("\(Int(w))x\(Int(h)) turbine \(i) reaches \(Int(tip)), into the faded top") }
                if f.x < 0 || f.x > w { bad.append("turbine \(i) outside the scene") }
                // a layer in front must not hide its foot
                let inFront: [WindRule.Layer] = t.layer == .ridge ? [.backHills, .frontHills] : t.layer == .backHills ? [.frontHills] : []
                for l in inFront where WindRule.crest(l, f.x, width: w, height: h) < f.y - 1 { bad.append("\(Int(w))x\(Int(h)) turbine \(i)'s foot hidden by \(l)") }
            }
        } }
        review.append(("wind-turbines-stand", bad.isEmpty, bad.isEmpty ? "six turbines on their crests, feet in view, blades under the soft top, at 300 to 460 by 40 to 180 points" : bad.prefix(3).joined(separator: "; ")))

        // the sun or moon sits wholly above the mountains, so it is never half hidden behind a peak
        var hidden: [String] = []
        for w in [300.0, 383, 460] { for h in WindRule.checkedHeights {
            let ridge = WindRule.mountains(width: w, height: h), sun = WindRule.sun(width: w, height: h), cx = sun.x, cy = sun.y, r = WindRule.sunRadius(height: h)
            let below = ridge.filter { abs($0.x - cx) <= r }.map(\.y).min() ?? h
            if cy + r >= below { hidden.append("\(Int(w))x\(Int(h)): its foot at \(Int(cy + r)), the mountains at \(Int(below))") }
            if cy - r < WindRule.fade * h * 0.5 { hidden.append("\(Int(w))x\(Int(h)): in the faded top") }
        } }
        review.append(("wind-sun-clear", hidden.isEmpty, hidden.isEmpty ? "the sun and the moon clear the mountains and the faded top" : hidden.prefix(3).joined(separator: "; ")))

        // the clouds: sound numbers (a period, speed, and size above 0, a start within its period); at least one near and
        // one far; each in the sky, its middle under the soft top and its underside above the ridge; wholly inside the
        // scene while fully shown; mostly seen, not hidden behind what it passes (the mountains for a far cloud, the ridge
        // for a near one), at least half of it over its period, weighted by how much it shows; gone at the moment it
        // starts over, so it never jumps; and the near ones larger and faster than the far ones
        var cloudy: [String] = []
        func isPositiveFinite(_ v: Double) -> Bool { v.isFinite && v > 0 }
        for (i, cl) in WindRule.clouds.enumerated() where !(isPositiveFinite(cl.period) && isPositiveFinite(cl.speed) && isPositiveFinite(cl.width) && isPositiveFinite(cl.y) && cl.start >= 0 && cl.start < 1) {
            cloudy.append("cloud \(i) has a period, speed, size, or start that is not sound")
        }
        let nears = WindRule.clouds.filter(\.near).count, fars = WindRule.clouds.count - nears
        if nears == 0 || fars == 0 { cloudy.append("\(nears) near and \(fars) far clouds; one of each at least") }
        func lineHeight(_ line: [WindRule.Point], _ x: Double) -> Double {
            guard let j = line.firstIndex(where: { $0.x >= x }) else { return line.last?.y ?? 0 }
            if j == 0 { return line[0].y }
            let a = line[j - 1], b = line[j]; return a.y + (b.y - a.y) * (x - a.x) / max(1e-9, b.x - a.x)
        }
        for w in [300.0, 383, 460] { for h in WindRule.checkedHeights {
            let ridgeTop = stride(from: 0.0, through: w, by: 2).map { WindRule.crest(.ridge, $0, width: w, height: h) }.min() ?? h
            let peaks = WindRule.mountains(width: w, height: h)
            for (i, cl) in WindRule.clouds.enumerated() where isPositiveFinite(cl.period) {
                let half = cl.width * h / 2, rise = half * WindRule.cloudDepth
                if !(cl.y * h >= WindRule.fade * h) { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i)'s middle in the faded top") }
                if !(cl.y * h + rise <= ridgeTop) { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i) below the ridge") }
                var seen = 0.0, weight = 0.0, cut = false
                for n in 0..<200 {
                    let t = Double(n) * cl.period / 200, at = WindRule.cloudCenter(cl, at: t, width: w, height: h), o = WindRule.cloudVisibility(cl, at: t)
                    if o >= 0.999 && !(at.x - half >= 0 && at.x + half <= w) { cut = true }
                    // the share of the cloud above what it passes behind, column by column
                    var above = 0.0
                    for m in 0...10 {
                        let x = at.x - half + Double(m) * half / 5, top = at.y - rise, foot = at.y + rise
                        let edge = cl.near ? WindRule.crest(.ridge, x, width: w, height: h) : lineHeight(peaks, x)
                        above += min(1, max(0, (edge - top) / (foot - top))) / 11
                    }
                    seen += o * above; weight += o
                }
                if cut { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i) cut by the scene's edge while fully shown") }
                if !(weight > 0 && seen / weight >= 0.5) { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i) mostly hidden (\(Int((weight > 0 ? seen / weight : 0) * 100))% seen)") }
            }
        } }
        for (i, cl) in WindRule.clouds.enumerated() where isPositiveFinite(cl.period) {
            // just before and just after it starts over, it isn't showing
            let wrap = (1 - cl.start) * cl.period
            if !(WindRule.cloudVisibility(cl, at: wrap - 1e-6) <= 1e-4 && WindRule.cloudVisibility(cl, at: wrap + 1e-6) <= 1e-4) { cloudy.append("cloud \(i) jumps while it shows") }
        }
        for (i, n) in WindRule.clouds.enumerated() where n.near { for (j, f) in WindRule.clouds.enumerated() where !f.near && !(n.width > f.width && n.speed > f.speed) { cloudy.append("near cloud \(i) no larger or faster than far cloud \(j)") } }
        review.append(("wind-clouds-drift", cloudy.isEmpty, cloudy.isEmpty ? "\(WindRule.clouds.count) clouds in the sky (\(nears) near, \(fars) far), each at least half seen, gathering, drifting, and melting away before they start over; the near ones larger and faster than the far ones" : "\(cloudy.count) problem\(cloudy.count == 1 ? "" : "s"): " + cloudy.prefix(3).joined(separator: "; ")))

        // everything that moves repeats every loop once the turbines turn: each period divides the loop (the blades' a
        // turn over the blade count, the clouds', the curls', and the birds'); each cloud and curl is where it was, and
        // showing as much, a loop later; every blade is on a blade's place a loop later; the fade is straight between
        // eighths, so the layers' keys at eighths give it exactly; and a curl that stays is gone when it starts over
        var loops: [String] = []
        func checkDividesLoop(_ p: Double, _ what: String) { let n = WindRule.loop / p; if !(p.isFinite && p > 0 && n >= 1 && abs(n - n.rounded()) <= 1e-9) { loops.append("\(what) every \(p) s, not a divisor of \(WindRule.loop) s") } }
        checkDividesLoop(2 * .pi / Double(WindRule.blades) / WindRule.steady, "the blades' turn to the next blade")
        for (i, c) in WindRule.clouds.enumerated() { checkDividesLoop(c.period, "cloud \(i)") }
        for (i, c) in WindRule.curls.enumerated() { checkDividesLoop(c.period, "curl \(i)") }
        checkDividesLoop(WindRule.birdCross, "the birds crossing"); checkDividesLoop(WindRule.birdBob, "the birds bobbing"); checkDividesLoop(WindRule.birdFlap, "the birds flapping")
        let turning = WindRule.spinUp + (WindRule.turbines.map(\.delay).max() ?? 0)
        for n in 0..<120 {
            let t = turning + Double(n) * 0.37
            // a loop later, and a loop earlier (a time before the scene's start counts back from it)
            for d in [WindRule.loop, -WindRule.loop] {
                for (i, c) in WindRule.clouds.enumerated() {
                    let a = WindRule.cloudCenter(c, at: t, width: 383, height: 150), b = WindRule.cloudCenter(c, at: t + d, width: 383, height: 150)
                    if !(abs(a.x - b.x) <= 1e-6 && abs(WindRule.cloudVisibility(c, at: t) - WindRule.cloudVisibility(c, at: t + d)) <= 1e-6) { loops.append("cloud \(i) not where it was \(d) s away at \(t) s") }
                }
                for (i, c) in WindRule.curls.enumerated() {
                    let u = WindRule.curlPhase(c, at: t), v = WindRule.curlPhase(c, at: t + d)
                    if !(min(abs(u - v), abs(abs(u - v) - 1)) <= 1e-6 && abs(WindRule.curlVisibility(c, at: t) - WindRule.curlVisibility(c, at: t + d)) <= 1e-6) { loops.append("curl \(i) not where it was \(d) s away at \(t) s") }
                }
            }
            for (i, tb) in WindRule.turbines.enumerated() {
                let turns = (WindRule.spin(t + WindRule.loop, delay: tb.delay) - WindRule.spin(t, delay: tb.delay)) / (2 * .pi / Double(WindRule.blades))
                if !(abs(turns - turns.rounded()) <= 1e-6) { loops.append("turbine \(i)'s blades not on a blade's place a loop later at \(t) s") }
            }
        }
        for k in 0..<8 {
            let a = WindRule.fadeInOut(Double(k) / 8), b = WindRule.fadeInOut(Double(k + 1) / 8)
            for q in [0.25, 0.5, 0.75] where !(abs(WindRule.fadeInOut((Double(k) + q) / 8) - (a + (b - a) * q)) <= 1e-12) { loops.append("the fade bends between eighths \(k) and \(k + 1), so keys at eighths miss it") }
        }
        let stays = WindRule.curls.filter { !$0.across }.count
        if stays == 0 || stays == WindRule.curls.count { loops.append("\(WindRule.curls.count - stays) crossing and \(stays) staying curls; one of each at least") }
        for (i, c) in WindRule.curls.enumerated() where !c.across && c.period.isFinite && c.period > 0 {
            let wrap = (1 - c.start) * c.period
            if !(WindRule.curlVisibility(c, at: wrap - 1e-6) <= 1e-4 && WindRule.curlVisibility(c, at: wrap + 1e-6) <= 1e-4) { loops.append("curl \(i) shows as it starts over") }
        }
        review.append(("wind-repeats", loops.isEmpty, loops.isEmpty ? "once the turbines are turning (\(turning) s), blades, clouds, curls, and birds all repeat every \(Int(WindRule.loop)) seconds, so the scene never jumps" : "\(Set(loops).count) problem\(Set(loops).count == 1 ? "" : "s"): " + Array(Set(loops)).sorted().prefix(3).joined(separator: "; ")))

        // each turbine is at rest until its delay, then turns ever forward, smoothly, easing up to the steady pace and never
        // past it; all are turning by the time the scene holds still for Reduce motion
        var spin: [String] = []
        for (i, t) in WindRule.turbines.enumerated() {
            let dt = 0.01
            if WindRule.spin(t.delay, delay: t.delay) != WindRule.spin(0, delay: t.delay) { spin.append("turbine \(i) moved before its delay") }
            var last = WindRule.spin(0, delay: t.delay), top = 0.0
            for k in 1...1200 {
                let s = WindRule.spin(Double(k) * dt, delay: t.delay), v = (s - last) / dt
                if v < -1e-9 { spin.append("turbine \(i) turned back at \(Double(k) * dt) s") }
                if v > WindRule.steady + 1e-6 { spin.append("turbine \(i) at \(v) rad/s, past the steady \(WindRule.steady)") }
                top = max(top, v); last = s
            }
            // it starts from rest: in its first tenth of a second it turns at under a fifth of its steady pace
            let first = (WindRule.spin(t.delay + 0.1, delay: t.delay) - WindRule.spin(t.delay, delay: t.delay)) / 0.1
            if first > 0.2 * WindRule.steady { spin.append("turbine \(i) starts at \(first) rad/s, not from rest") }
            if abs(top - WindRule.steady) > 0.01 { spin.append("turbine \(i) never reached its steady turn (\(top))") }
            if t.delay + WindRule.spinUp > WindRule.still { spin.append("turbine \(i) not turning steadily by the still moment") }
        }
        // the rotors' Core Animation keys put the blades where the rule does, at every moment, for every turbine: so the
        // turning scene and its still picture (a screenshot, Reduce motion) agree
        var keyed: [String] = []
        for (i, t) in WindRule.turbines.enumerated() {
            let k = WindRule.spinKeys(delay: t.delay)
            for n in 0...6000 {
                let s = Double(n) * 0.01, off = abs(WindRule.angle(k, at: s) - WindRule.spin(s, delay: t.delay))
                if off > 1e-6 { keyed.append("turbine \(i) at \(s) s off by \(off) rad"); break }
            }
        }
        review.append(("wind-keys-follow-spin", keyed.isEmpty, keyed.isEmpty ? "the turning layers' keys agree with the rule to a millionth of a radian over a minute, for all six turbines" : keyed.prefix(3).joined(separator: "; ")))
        review.append(("wind-spin-eases", spin.isEmpty, spin.isEmpty ? "from rest, ever forward and smooth, up to about one turn in 8 seconds and never faster" : spin.prefix(3).joined(separator: "; ")))
        return review
    }

    static func windSamples(_ now: Date) -> [(String, Card)] { [] }
}
