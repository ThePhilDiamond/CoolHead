import Foundation

/// Checks for the sky in the Network page's advice box while a test runs (PlaneRule.swift; drawn by CoolHeadApp's
/// PlaneScene.swift): that the loop starts over without a jump, that the plane comes and goes out of sight and points
/// along its path, and that no flyer runs into it. When it shows is Whimsical's (Whimsy on) and the Network page's (a test
/// running, with no earlier advice in the box).
extension Fixture {
    static func planeChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let widths: [Double] = [300, 384, 396, 460], P = PlaneRule.period
        let sizes: [(Double, Double)] = widths.map { ($0, 34) } + widths.map { ($0, 48) }
        func far(_ a: PlaneRule.Point, _ b: PlaneRule.Point) -> Double { hypot(a.x - b.x, a.y - b.y) }
        let moments = (0..<Int(P * 60)).map { Double($0) / 60 }

        // the loop: from one moment to the next, across the turn too, everything in sight moves a little or not at all
        var jumps: [String] = []
        for (w, h) in sizes { for t in moments {
            let u = t + 1.0 / 60
            func step(_ name: String, _ a: PlaneRule.Point, _ b: PlaneRule.Point, most: Double, seen: Double = 1) {
                let hidden = seen < 0.02 || max(a.x, b.x) > w + 20 && min(a.x, b.x) < -20
                if !hidden, far(a, b) > most { jumps.append("\(name) moves \(Int(far(a, b))) points at \(t) s") }
            }
            step("the plane", PlaneRule.plane(at: t, width: w, height: h), PlaneRule.plane(at: u, width: w, height: h), most: 1)
            step("the bee", PlaneRule.bee(at: t, width: w, height: h), PlaneRule.bee(at: u, width: w, height: h), most: 1.5)
            step("the dragonfly", PlaneRule.dragonfly(at: t, width: w, height: h), PlaneRule.dragonfly(at: u, width: w, height: h), most: 18)
            for c in PlaneRule.clouds { step("a cloud", PlaneRule.cloud(c, at: t, width: w, height: h), PlaneRule.cloud(c, at: u, width: w, height: h), most: 0.5, seen: PlaneRule.shows(c.phase, at: t)) }
            for c in PlaneRule.curls { step("a curl", PlaneRule.curl(c, at: t, width: w, height: h), PlaneRule.curl(c, at: u, width: w, height: h), most: 1, seen: PlaneRule.curlShows(c, at: t)) }
        } }
        // and what twinkles, glows, or breathes is as bright, as long, and in the same place when the loop starts over
        func noise(_ i: Int, _ seed: Int) -> Double { Double((i * 37 + seed) % 100) / 100 }
        let last = P - 0.0001
        for i in 0..<18 where abs(PlaneRule.twinkle(i, at: last) - PlaneRule.twinkle(i, at: 0)) > 0.01 { jumps.append("star \(i) jumps as the loop starts over") }
        for i in 0..<10 where abs(PlaneRule.ray(i, at: last) - PlaneRule.ray(i, at: 0)) > 0.01 { jumps.append("ray \(i) jumps as the loop starts over") }
        for i in 0..<PlaneRule.fireflies {
            let a = PlaneRule.firefly(i, at: last, width: 384, height: 34, noise: noise), b = PlaneRule.firefly(i, at: 0, width: 384, height: 34, noise: noise)
            if far(a.at, b.at) > 0.1 || abs(a.glow - b.glow) > 0.01 { jumps.append("firefly \(i) jumps as the loop starts over") }
        }
        review.append(("plane-no-jumps", jumps.isEmpty, jumps.isEmpty ? "nothing in sight jumps through the \(Int(P)) seconds or as they start over" : jumps.prefix(3).joined(separator: "; ")))

        // the plane enters and leaves out of sight, stays inside the box, and points where it is going
        var off: [String] = []
        for (w, h) in sizes {
            let a = PlaneRule.plane(at: 0, width: w, height: h), z = PlaneRule.plane(at: P - 0.001, width: w, height: h)
            if a.x > -PlaneRule.planeHalf.x - 3 || z.x < w + PlaneRule.planeHalf.x + 3 { off.append("starts or ends in sight at \(Int(w)) wide") }
            for t in moments.dropLast() {
                let p = PlaneRule.plane(at: t, width: w, height: h), q = PlaneRule.plane(at: t + 1.0 / 60, width: w, height: h)
                if p.y < PlaneRule.planeHalf.y + 3 || p.y > h - PlaneRule.planeHalf.y - 3 { off.append("at \(Int(p.y)) of \(Int(h)) tall") }
                if abs(atan2(q.y - p.y, q.x - p.x) - PlaneRule.heading(at: t, width: w, height: h)) > 0.01 { off.append("points off its path at \(t) s") }
            }
        }
        review.append(("plane-flies-true", off.isEmpty, off.isEmpty ? "it comes and goes out of sight, stays in the box, and points along its path" : off.prefix(3).joined(separator: "; ")))

        // the flyers keep clear of the plane, with air between them, and inside the box
        var close: [String] = []
        for (w, h) in sizes { for t in moments {
            let p = PlaneRule.plane(at: t, width: w, height: h)
            for (name, at, half) in [("the bee", PlaneRule.bee(at: t, width: w, height: h), PlaneRule.beeHalf), ("the dragonfly", PlaneRule.dragonfly(at: t, width: w, height: h), PlaneRule.dragonflyHalf)] {
                let air = max(abs(at.x - p.x) - half.x - PlaneRule.planeHalf.x, abs(at.y - p.y) - half.y - PlaneRule.planeHalf.y)
                if air < 1.5 { close.append("\(name) within \((air * 10).rounded() / 10) points of the plane at \((t * 10).rounded() / 10) s, \(Int(w)) by \(Int(h))") }
                if at.x < half.x || at.x > w - half.x || at.y < half.y || at.y > h - half.y { close.append("\(name) cut off at \(t) s, \(Int(w)) by \(Int(h))") }
            }
        } }
        review.append(("plane-keeps-clear", close.isEmpty, close.isEmpty ? "the flyers pass the plane with at least 1.5 points of air, and none is cut off" : close.prefix(3).joined(separator: "; ")))

        // the two wind curls are never tangled: the one that stays has all but gone while the other goes by
        var tangled: [String] = []
        for (w, h) in sizes { for t in moments {
            let a = PlaneRule.curls[0], b = PlaneRule.curls[1], apart = PlaneRule.curl(a, at: t, width: w, height: h).x - PlaneRule.curl(b, at: t, width: w, height: h).x
            let seen = PlaneRule.curlShows(b, at: t)
            if abs(apart) < 18, seen > 0.3 { tangled.append("\(Int(abs(apart))) points apart at \((t * 10).rounded() / 10) s, \(Int(w)) wide, with \(Int(seen * 100))% showing") }
        } }
        review.append(("plane-curls-apart", tangled.isEmpty, tangled.isEmpty ? "one curl has all but gone while the other goes by" : tangled.prefix(3).joined(separator: "; ")))

        // the trail is behind it only, and gone before its end; what comes and goes is gone as it starts over
        let trail: [Double] = (0...90).map { PlaneRule.trailShows(Double($0)) }
        let ahead = trail[0] == 0 && PlaneRule.trailShows(-5) == 0, ended = trail[84] < 0.001 && trail[90] == 0
        let falls = (5...89).allSatisfy { trail[$0] >= trail[$0 + 1] } && trail[5] > 0.8
        let phases: [Double] = PlaneRule.clouds.map(\.phase) + PlaneRule.curls.filter { !$0.across }.map(\.phase)
        let gone = phases.allSatisfy { PlaneRule.shows($0, at: (1 - $0) * P) < 0.001 }
        let fades = ahead && ended && falls && gone
        review.append(("plane-trail-fades", fades, fades ? "the trail shows behind the plane and fades away; clouds and curls are gone as they start over" : "the trail or a cloud ends or starts in full view"))
        return review
    }

    static func planeSamples(_ now: Date) -> [(String, Card)] { [] }
}
