import Foundation

/// Checks for the sky in the Network page's advice box while a test runs (PlaneRule.swift; drawn by CoolHeadApp's
/// PlaneScene.swift): that nothing jumps, through the loop or as it starts over, that the plane comes and goes out of
/// sight with its trail and points along its path, that the bee and the dragonfly keep clear of it and face the way they
/// fly, and that the still moment shows it all. When it shows is Whimsical's (Whimsy on) and the Network page's (a test
/// running, with no earlier advice in the box). The layers PlaneScene builds from these rules aren't checked here.
extension Fixture {
    static func planeChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let widths: [Double] = [300, 384, 396, 460], P = PlaneRule.period
        let sizes: [(Double, Double)] = widths.map { ($0, 34) } + widths.map { ($0, 48) }
        func distance(_ a: PlaneRule.Point, _ b: PlaneRule.Point) -> Double { hypot(a.x - b.x, a.y - b.y) }
        func oneDecimal(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        let step = 1.0 / 60, moments = (0..<Int(P * 60)).map { Double($0) / 60 }

        // from one moment to the next, across the loop's start too, everything in sight moves a little or not at all; the
        // dragonfly far only while it darts
        var jumps: [String] = []
        for (w, h) in sizes { for t in moments {
            let u = t + step
            func checkMovement(_ name: String, _ a: PlaneRule.Point, _ b: PlaneRule.Point, most: Double, seen: Double = 1) {
                let hidden = seen < 0.02 || max(a.x, b.x) > w + 20 && min(a.x, b.x) < -20
                if !hidden, distance(a, b) > most { jumps.append("\(name) moves \(oneDecimal(distance(a, b))) points at \(oneDecimal(t)) s") }
            }
            let darts = PlaneRule.hover(at: t).dart > 0 || PlaneRule.hover(at: u).dart > 0
            checkMovement("the plane", PlaneRule.plane(at: t, width: w, height: h), PlaneRule.plane(at: u, width: w, height: h), most: 1)
            checkMovement("the bee", PlaneRule.bee(at: t, width: w, height: h), PlaneRule.bee(at: u, width: w, height: h), most: 0.8 * h / 34)
            checkMovement("the dragonfly", PlaneRule.dragonfly(at: t, width: w, height: h), PlaneRule.dragonfly(at: u, width: w, height: h), most: darts ? 14 : 0.3)
            for c in PlaneRule.clouds { checkMovement("a cloud", PlaneRule.cloud(c, at: t, width: w, height: h), PlaneRule.cloud(c, at: u, width: w, height: h), most: 0.5, seen: PlaneRule.visibility(c.phase, at: t)) }
            for c in PlaneRule.curls { checkMovement("a curl", PlaneRule.curl(c, at: t, width: w, height: h), PlaneRule.curl(c, at: u, width: w, height: h), most: 1, seen: PlaneRule.curlVisibility(c, at: t)) }
        } }
        // and nothing that twinkles, glows, or breathes does it suddenly (the fireflies' places come from the drawing's own
        // noise, so any will do here)
        func noise(_ i: Int, _ seed: Int) -> Double { Double((i * 37 + seed) % 100) / 100 }
        for t in moments {
            let u = t + step
            for i in 0..<18 where abs(PlaneRule.twinkle(i, at: u) - PlaneRule.twinkle(i, at: t)) > 0.03 { jumps.append("star \(i) flashes at \(oneDecimal(t)) s") }
            for i in 0..<10 where abs(PlaneRule.ray(i, at: u) - PlaneRule.ray(i, at: t)) > 0.01 { jumps.append("ray \(i) jumps at \(oneDecimal(t)) s") }
            for i in 0..<PlaneRule.fireflies {
                let a = PlaneRule.firefly(i, at: t, width: 384, height: 34, noise: noise), b = PlaneRule.firefly(i, at: u, width: 384, height: 34, noise: noise)
                if distance(a.at, b.at) > 0.5 || abs(a.glow - b.glow) > 0.05 { jumps.append("firefly \(i) jumps at \(oneDecimal(t)) s") }
            }
        }
        review.append(("plane-no-jumps", jumps.isEmpty, jumps.isEmpty ? "nothing in sight jumps through the \(Int(P)) seconds or as they start over" : jumps.prefix(3).joined(separator: "; ")))

        // the plane enters and leaves out of sight, stays inside the box, and points where it is going
        var off: [String] = []
        for (w, h) in sizes {
            let a = PlaneRule.plane(at: 0, width: w, height: h), z = PlaneRule.plane(at: P - 0.001, width: w, height: h), reach = PlaneRule.planeReach
            if a.x > -reach.ahead - 3 || z.x < w + reach.behind + 3 { off.append("starts or ends in sight at \(Int(w)) wide") }
            for t in moments.dropLast() {
                let p = PlaneRule.plane(at: t, width: w, height: h), q = PlaneRule.plane(at: t + step, width: w, height: h)
                if p.y < reach.up + 3 || p.y > h - reach.down - 3 { off.append("at \(Int(p.y)) of \(Int(h)) tall") }
                if abs(atan2(q.y - p.y, q.x - p.x) - PlaneRule.heading(at: t, width: w, height: h)) > 0.01 { off.append("points off its path at \(oneDecimal(t)) s") }
            }
        }
        review.append(("plane-flies-true", off.isEmpty, off.isEmpty ? "it comes and goes out of sight, stays in the box, and points along its path" : off.prefix(3).joined(separator: "; ")))

        // the bee and the dragonfly, as far as each is drawn to reach, keep clear of the plane and inside the box
        var close: [String] = []
        for (w, h) in sizes { for t in moments {
            let p = PlaneRule.plane(at: t, width: w, height: h), plane = PlaneRule.planeReach
            for (name, at, reach) in [("the bee", PlaneRule.bee(at: t, width: w, height: h), PlaneRule.beeReach), ("the dragonfly", PlaneRule.dragonfly(at: t, width: w, height: h), PlaneRule.dragonflyReach)] {
                let beside = at.x > p.x ? at.x - p.x - reach.side - plane.ahead : p.x - at.x - reach.side - plane.behind, above = (p.y - plane.up) - (at.y + reach.down), below = (at.y - reach.up) - (p.y + plane.down)
                let air = max(beside, above, below)
                if air < 1 { close.append("\(name) within \(oneDecimal(air)) points of the plane at \(oneDecimal(t)) s, \(Int(w)) by \(Int(h))") }
                if at.x < reach.side || at.x > w - reach.side || at.y < reach.up || at.y > h - reach.down { close.append("\(name) cut off at \(oneDecimal(t)) s, \(Int(w)) by \(Int(h))") }
            }
        } }
        review.append(("plane-keeps-clear", close.isEmpty, close.isEmpty ? "the bee and the dragonfly pass the plane with at least a point of air, and neither is cut off" : close.prefix(3).joined(separator: "; ")))

        // they fly forward: each faces the way it goes; and the dragonfly hovers most of the time
        var backward: [String] = [], hovering = 0
        for t in moments {
            let u = t + step, bee = PlaneRule.bee(at: u, width: 384, height: 34).x - PlaneRule.bee(at: t, width: 384, height: 34).x
            if abs(bee) > 0.02, bee * PlaneRule.beeFaces(at: t) < 0 { backward.append("the bee at \(oneDecimal(t)) s") }
            let fly = PlaneRule.dragonfly(at: u, width: 384, height: 34).x - PlaneRule.dragonfly(at: t, width: 384, height: 34).x
            if abs(fly) > 1, fly * PlaneRule.dragonflyFaces(at: t) < 0 { backward.append("the dragonfly at \(oneDecimal(t)) s") }
            if PlaneRule.hover(at: t).dart == 0 { hovering += 1 }
        }
        let share = Double(hovering) / Double(moments.count)
        if share < 0.6 || share > 0.95 { backward.append("the dragonfly hovers \(Int(share * 100))% of the time") }
        review.append(("plane-flyers-face-forward", backward.isEmpty, backward.isEmpty ? "the bee and the dragonfly face the way they fly, and the dragonfly hovers \(Int(share * 100))% of the time" : backward.prefix(3).joined(separator: "; ")))

        // the two wind curls are never tangled: the one that stays has all but gone while the other goes by
        var tangled: [String] = []
        for (w, h) in sizes { for t in moments {
            let a = PlaneRule.curls[0], b = PlaneRule.curls[1], apart = PlaneRule.curl(a, at: t, width: w, height: h).x - PlaneRule.curl(b, at: t, width: w, height: h).x
            let seen = PlaneRule.curlVisibility(b, at: t)
            if abs(apart) < 18, seen > 0.3 { tangled.append("\(Int(abs(apart))) points apart at \(oneDecimal(t)) s, \(Int(w)) wide, with \(Int(seen * 100))% showing") }
        } }
        review.append(("plane-curls-apart", tangled.isEmpty, tangled.isEmpty ? "one curl has all but gone while the other goes by" : tangled.prefix(3).joined(separator: "; ")))

        // the trail is behind the plane only, short dashes that fade away, and has left the box before the loop starts over;
        // what comes and goes is gone as it starts over
        var trail: [String] = []
        let shown: [Double] = (0...90).map { PlaneRule.trailStrength(Double($0)) }
        if PlaneRule.trailStrength(-5) != 0 || shown[0] != 0 || shown[3] != 0 { trail.append("over the plane") }
        if shown[5] < 0.8 || shown[42] > 0.4 || shown[84] > 0.001 || !(5...89).allSatisfy({ shown[$0] >= shown[$0 + 1] }) { trail.append("never fades away") }
        for w in widths {
            let end = PlaneRule.plane(at: P - 0.001, width: w, height: 34).x
            if PlaneRule.trailStrength(end - w) > 0.005 { trail.append("still \(Int(PlaneRule.trailStrength(end - w) * 100))% there as the loop starts over, \(Int(w)) wide") }
            let one = (w + PlaneRule.before + PlaneRule.after) / Double(PlaneRule.dashes), long = one * PlaneRule.dash
            if long < 1 || long > 3 || one - long < 1 || one - long > 3 { trail.append("dashes of \(oneDecimal(long)) points, \(oneDecimal(one - long)) apart, \(Int(w)) wide") }
        }
        let phases: [Double] = PlaneRule.clouds.map(\.phase) + PlaneRule.curls.filter { !$0.across }.map(\.phase)
        if !phases.allSatisfy({ PlaneRule.visibility($0, at: (1 - $0) * P) < 0.001 }) { trail.append("a cloud or curl starts over in sight") }
        review.append(("plane-trail-fades", trail.isEmpty, trail.isEmpty ? "the trail fades behind the plane and leaves with it; clouds and curls are gone as they start over" : trail.prefix(3).joined(separator: "; ")))

        // the still moment, for Reduce motion: the plane well in sight, and the dragonfly hovering
        let s = PlaneRule.still, at = PlaneRule.plane(at: s, width: 384, height: 34).x / 384
        let good = at > 0.3 && at < 0.75 && PlaneRule.hover(at: s).dart == 0
        review.append(("plane-still-moment", good, "at \(s) s the plane is \(Int(at * 100))% of the way along the box, the dragonfly \(PlaneRule.hover(at: s).dart == 0 ? "hovering" : "darting")"))
        return review
    }

    static func planeSamples(_ now: Date) -> [(String, Card)] { [] }
}
