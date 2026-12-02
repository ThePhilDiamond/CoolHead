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

        // the clouds: each in the sky, its middle under the soft top and its underside above the ridge, wholly inside the
        // scene's width while it shows; gone (not showing) at the moment it starts over, so it never jumps; and the near
        // ones, which pass in front of the mountains, larger and faster than the far ones, which pass behind them
        var cloudy: [String] = []
        for w in [300.0, 383, 460] { for h in WindRule.checkedHeights {
            let ridgeTop = stride(from: 0.0, through: w, by: 2).map { WindRule.crest(.ridge, $0, width: w, height: h) }.min() ?? h
            for (i, cl) in WindRule.clouds.enumerated() {
                let half = cl.width * h / 2
                if cl.y * h < WindRule.fade * h { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i)'s middle in the faded top") }
                if cl.y * h + half * WindRule.cloudDepth > ridgeTop { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i) below the ridge") }
                for n in 0..<400 {
                    let t = Double(n) * cl.period / 400, at = WindRule.cloudCenter(cl, at: t, width: w, height: h)
                    if WindRule.cloudShows(cl, at: t) > 0.01 && (at.x + half < 0 || at.x - half > w) { cloudy.append("\(Int(w))x\(Int(h)) cloud \(i) shows out of the scene"); break }
                }
            }
        } }
        for (i, cl) in WindRule.clouds.enumerated() {
            // just before and just after it starts over, it isn't showing
            let wrap = (1 - cl.start) * cl.period
            if WindRule.cloudShows(cl, at: wrap - 1e-6) > 1e-4 || WindRule.cloudShows(cl, at: wrap + 1e-6) > 1e-4 { cloudy.append("cloud \(i) jumps while it shows") }
        }
        for n in WindRule.clouds where n.near { for f in WindRule.clouds where !f.near && (n.width <= f.width || n.speed <= f.speed) { cloudy.append("a near cloud no larger or faster than a far one") } }
        review.append(("wind-clouds-drift", cloudy.isEmpty, cloudy.isEmpty ? "four clouds in the sky, gathering, drifting, and melting away before they start over; the near ones larger and faster than the far ones" : Array(Set(cloudy)).sorted().prefix(3).joined(separator: "; ")))

        // everything that moves repeats every loop once the turbines turn: the blades (three alike, so a third of a
        // turn), the clouds, the curls, and the birds each on a period that divides it, so nothing ever jumps
        var loops: [String] = []
        func divides(_ p: Double, _ what: String) { let n = WindRule.loop / p; if abs(n - n.rounded()) > 1e-9 || n < 1 { loops.append("\(what) every \(p) s, not a divisor of \(WindRule.loop) s") } }
        divides(2 * .pi / 3 / WindRule.steady, "the blades' third of a turn")
        for (i, c) in WindRule.clouds.enumerated() { divides(c.period, "cloud \(i)") }
        for (i, c) in WindRule.curls.enumerated() { divides(c.period, "curl \(i)") }
        divides(WindRule.birdCross, "the birds crossing"); divides(WindRule.birdBob, "the birds bobbing"); divides(WindRule.birdFlap, "the birds flapping")
        for c in WindRule.curls where !c.across { if WindRule.fade(0) != 0 || WindRule.fade(1) != 0 { loops.append("a curl that stays shows as it starts over") } }
        review.append(("wind-repeats", loops.isEmpty, loops.isEmpty ? "blades, clouds, curls, and birds all repeat within \(Int(WindRule.loop)) seconds, so the scene never jumps" : loops.prefix(3).joined(separator: "; ")))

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
