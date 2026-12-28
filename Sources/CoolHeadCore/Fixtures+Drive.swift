import Foundation

/// Checks for the drive in the Cleaner page's waiting box (DriveRule.swift; drawn by CoolHeadApp's DriveScene.swift): that
/// it repeats exactly, that the perspective Core Animation is given is the drawing's own, that the lens stays over the
/// platter and in the picture, that the arm turned as drawn keeps its tip where it reads, that the mug stands on the desk
/// with desk behind the pad, that one light casts every shadow, that the steam rises from the
/// drink's middle and fades before the edge, that the label says the size a drive was sold as, and that the scene is
/// chosen by the week. When it shows is Whimsical's (Whimsy on) and the Cleaner's (while it looks).
extension Fixture {
    static func driveChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let W = DriveRule.size.width, H = DriveRule.size.height
        let moments = stride(from: 0.0, to: DriveRule.loop, by: 0.05).map { $0 }

        // every motion is the same `loop` seconds later: the platter (a whole number of turns), the arm, the lens, and
        // each strand of steam, so the scene never jumps where it starts over
        var loops: [String] = []
        for t in moments {
            let later = t + DriveRule.loop
            let turned = (DriveRule.spin(later) - DriveRule.spin(t)) / (2 * .pi)
            if abs(turned - turned.rounded()) > 1e-9 { loops.append("the platter is part way round at \(t) s") }
            if abs(DriveRule.armAngle(later) - DriveRule.armAngle(t)) > 1e-9 { loops.append("the arm at \(t) s") }
            let a = DriveRule.lensGround(t), b = DriveRule.lensGround(later)
            if hypot(a.x - b.x, a.y - b.y) > 1e-9 { loops.append("the lens at \(t) s") }
            for j in 0..<DriveRule.strands {
                let s = DriveRule.steam(j, at: t), s2 = DriveRule.steam(j, at: later)
                if abs(s.shows - s2.shows) > 1e-9 || zip(s.points, s2.points).contains(where: { hypot($0.x - $1.x, $0.y - $1.y) > 1e-9 }) { loops.append("steam strand \(j) at \(t) s") }
            }
        }
        review.append(("drive-repeats", loops.isEmpty, loops.isEmpty ? "the platter, arm, lens, and steam all repeat every \(Int(DriveRule.loop)) seconds" : loops.prefix(3).joined(separator: "; ")))

        // the perspective handed to Core Animation (a homography) puts every point of the drive's face where the drawing
        // puts it, so the turning platter in the layers lines up with the still picture
        var off = 0.0
        let m = DriveRule.homography
        for x in stride(from: -140.0, through: 160, by: 20) { for y in stride(from: -100.0, through: 140, by: 20) {
            let w = x * m.m14 + y * m.m24 + m.m44, X = (x * m.m11 + y * m.m21 + m.m41) / w, Y = (x * m.m12 + y * m.m22 + m.m42) / w
            let p = DriveRule.drivePoint(x, y)
            off = max(off, hypot(X - p.x, Y - p.y))
        } }
        review.append(("drive-homography", off < 1e-6, "the perspective given to the layers matches the drawing's to \(String(format: "%.1e", off)) points"))

        // the lens always looks at the platter, well inside its edge, and is wholly in the picture with its handle's
        // start; and it moves smoothly (at its fastest about 2.2 points in a twentieth of a second, so never a step past 3)
        var lens: [String] = []
        var last: (x: Double, y: Double)? = nil
        for t in moments {
            let g = DriveRule.lensGround(t), r = hypot(g.x - DriveRule.platter.x, g.y - DriveRule.platter.y)
            if r > DriveRule.platter.r - 8 { lens.append("at \(t) s it looks \(Int(r)) from the platter's middle, near its edge") }
            let c = DriveRule.lens(t), R = DriveRule.lensRadius + 3
            if c.x - R < 0 || c.x + R > W || c.y - R < 0 || c.y + R > H { lens.append("at \(t) s it leaves the picture") }
            if let l = last, hypot(c.x - l.x, c.y - l.y) > 3 { lens.append("at \(t) s it jumps") }
            last = c
        }
        review.append(("drive-lens-on-platter", lens.isEmpty, lens.isEmpty ? "the lens looks at the platter, stays in the picture, and drifts smoothly" : lens.prefix(3).joined(separator: "; ")))

        // the arm is drawn once and turned and stretched about its pivot as drawn; its tip then lands where the drawing's
        // own perspective puts it, so the arm still reads the platter
        var worst = 0.0
        let pivot = DriveRule.drivePoint(DriveRule.armPivot.x, DriveRule.armPivot.y), tip0 = DriveRule.drivePoint(DriveRule.armTip(0).x, DriveRule.armTip(0).y)
        for t in moments {
            let m = DriveRule.armTurn(t), a = m.angle, dx = (tip0.x - pivot.x) * m.stretch, dy = (tip0.y - pivot.y) * m.stretch
            let turned = (pivot.x + dx * cos(a) - dy * sin(a), pivot.y + dx * sin(a) + dy * cos(a)), truth = DriveRule.drivePoint(DriveRule.armTip(t).x, DriveRule.armTip(t).y)
            worst = max(worst, hypot(turned.0 - truth.x, turned.1 - truth.y))
        }
        review.append(("drive-arm-turns", worst < 0.01, "the arm turned and stretched as drawn keeps its tip within \(String(format: "%.3f", worst)) points of where it reads"))

        // the steam: each strand starts in the front half of the drink's opening, the strands' feet are spaced evenly
        // either side of the drink's middle, each sways only as it rises, none rises past where it has faded out, and
        // each shows not at all as it starts over
        var steam: [String] = []
        let mug = DriveRule.mug, opening = mug.base - mug.height
        var feet: [Double] = []
        for j in 0..<DriveRule.strands {
            let start = DriveRule.steam(j, at: 0)
            feet.append(start.points[0].x)
            for t in moments {
                let s = DriveRule.steam(j, at: t), foot = s.points[0]
                let ex = (foot.x - mug.x) / mug.rx, ey = (foot.y - opening) / mug.ry
                if ex * ex + ey * ey > 0.85 || foot.y < opening - 2 { steam.append("strand \(j) starts outside the front of the drink at \(t) s") }
                if abs(foot.x - feet[j]) > 1e-9 { steam.append("strand \(j)'s foot sways at \(t) s") }
                if s.points.contains(where: { $0.y < DriveRule.steamFadeTop }) { steam.append("strand \(j) rises past its fade at \(t) s") }
            }
            let ends = DriveRule.steam(j, at: (1 - Double(j) / Double(DriveRule.strands)) * DriveRule.steamPeriod)
            if ends.shows > 1e-9 { steam.append("strand \(j) shows as it starts over") }
        }
        let middle = feet.reduce(0, +) / Double(feet.count)
        if abs(middle - mug.x) > 1e-9 { steam.append("the strands' feet are \(middle - mug.x) points off the drink's middle") }
        if DriveRule.steamFadeTop < 4 { steam.append("the steam fades only at the picture's edge") }
        review.append(("drive-steam-centred", steam.isEmpty, steam.isEmpty ? "three strands rise from the front of the drink, centred on it, and fade before the edge" : steam.prefix(3).joined(separator: "; ")))

        // the mug stands on the desk, not part on the pad: its coaster, with its edge and thin shadow, lies wholly left of
        // the pad's left edge and wholly in the picture; and desk shows behind the pad's far end, all along it
        var standing: [String] = []
        let pad = DriveRule.pad, co = DriveRule.coaster, cs = DriveRule.shadow(height: co.thick)
        let near = DriveRule.deskPoint(pad.x, pad.y + pad.depth), farLeft = DriveRule.deskPoint(pad.x, pad.y)
        func padLeftEdge(atY y: Double) -> Double { farLeft.x + (near.x - farLeft.x) * (y - farLeft.y) / (near.y - farLeft.y) }
        for i in 0..<72 {
            let a = Double(i) * .pi / 36, x = co.x + co.rx * cos(a), y = co.y + co.ry * sin(a)
            for (dx, dy) in [(0.0, 0.0), (0.0, co.thick), (cs.x, co.thick + cs.y)] {
                if x + dx > padLeftEdge(atY: y + dy) - 2 { standing.append("the coaster reaches the pad at (\(Int(x + dx)), \(Int(y + dy)))"); break }
                if x + dx < 2 || x + dx > W - 2 || y + dy < 2 || y + dy > H - 2 { standing.append("the coaster leaves the picture at (\(Int(x + dx)), \(Int(y + dy)))"); break }
            }
        }
        let backL = DriveRule.deskPoint(-420, DriveRule.deskBack), backR = DriveRule.deskPoint(420, DriveRule.deskBack)
        for x in stride(from: pad.x, through: pad.x + pad.width, by: 10) {
            let p = DriveRule.deskPoint(x, pad.y), edge = backL.y + (backR.y - backL.y) * (p.x - backL.x) / (backR.x - backL.x)
            if p.y - edge < 10 { standing.append("only \(String(format: "%.1f", p.y - edge)) points of desk behind the pad at x \(Int(p.x))") }
        }
        // the pad is a US letter pad's shape, 8.5 wide to 11 long; the drive, askew, sits wholly on it with a margin; and it
        // is about its real size against the pad (a 3.5-inch drive is 5.75 inches wide, 0.68 of a letter pad's 8.5)
        if abs(pad.width / pad.depth - 8.5 / 11) > 1e-9 { standing.append("the pad is \(String(format: "%.3f", pad.width / pad.depth)) wide to its length, not US letter's \(String(format: "%.3f", 8.5 / 11))") }
        for (x, y) in [(-96.0, -66.0), (96, -66), (-96, 66), (96, 66)] {
            let d = DriveRule.driveOnDesk(x, y)
            if d.x < pad.x + 8 || d.x > pad.x + pad.width - 8 || d.y < pad.y + 8 || d.y > pad.y + pad.depth - 8 { standing.append("the drive's corner (\(Int(x)), \(Int(y))) is not on the pad"); break }
        }
        let ratio = 192 * DriveRule.driveScale / pad.width
        if abs(ratio - 5.75 / 8.5) > 0.03 { standing.append("the drive is \(String(format: "%.2f", ratio)) of the pad's width, not about 0.68") }
        if abs(DriveRule.askew) < 0.05 { standing.append("the drive lies square on the pad") }
        review.append(("drive-mug-on-desk", standing.isEmpty, standing.isEmpty ? "the mug's coaster lies on the desk clear of the pad and in the picture, desk shows behind the pad all along it, and the pad is US letter with the drive on it, askew and about its real size against it" : standing.prefix(3).joined(separator: "; ")))

        // one light casts every shadow the same way, by height; the lens's shadow, cast from the lens above the point it
        // looks at, stays over the platter as it drifts
        var lit: [String] = []
        let ring = (0..<72).map { i -> (x: Double, y: Double) in let a = Double(i) * .pi / 36; return DriveRule.drivePoint(DriveRule.platter.x + (DriveRule.platter.r - 4) * cos(a), DriveRule.platter.y + (DriveRule.platter.r - 4) * sin(a)) }
        func onPlatter(_ p: (x: Double, y: Double)) -> Bool {
            var inside = false, j = ring.count - 1
            for i in 0..<ring.count { let a = ring[i], b = ring[j]; if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }; j = i }
            return inside
        }
        for t in moments where !onPlatter(DriveRule.lensShadow(t)) { lit.append("at \(t) s the lens's shadow is off the platter") }
        // each thing's height is its real one, so the shadows' lengths agree: the drive an inch, the mug two to four
        let inches = (drive: DriveRule.depth / DriveRule.upright / DriveRule.inch, mug: DriveRule.mug.height / DriveRule.upright / DriveRule.inch)
        if abs(inches.drive - 1) > 0.05 { lit.append("the drive shows \(String(format: "%.2f", inches.drive)) inches tall, not 1") }
        if inches.mug < 2 || inches.mug > 4 { lit.append("the mug shows \(String(format: "%.1f", inches.mug)) inches tall") }
        let one = DriveRule.shadow(height: 1), tall = DriveRule.shadow(height: DriveRule.mug.height)
        if one.x <= 0 || one.y <= 0 { lit.append("the light does not cast shadows right and toward the front") }
        if abs(tall.x - one.x * DriveRule.mug.height) > 1e-9 || abs(tall.y - one.y * DriveRule.mug.height) > 1e-9 { lit.append("a shadow's length is not in step with its height") }
        review.append(("drive-one-light", lit.isEmpty, lit.isEmpty ? "every shadow falls right and toward the front, its length by the real height of what casts it (the drive an inch, the mug \(String(format: "%.1f", DriveRule.mug.height / DriveRule.upright / DriveRule.inch))), and the lens's stays over the platter" : lit.prefix(3).joined(separator: "; ")))

        // the label says a drive at the size Apple sold it as when it is close to one, any drive alike, else the size macOS
        // reports; the free space in words that fit the display, a value even under a gigabyte, dashes without a reading;
        // and leaves off the tape whatever macOS didn't say rather than make it up
        var label: [String] = []
        let sizes: [(Int64?, String?)] = [(245_107_195_904, "256 GB"), (494_384_795_648, "512 GB"), (994_662_584_320, "1 TB"), (1_995_218_165_760, "2 TB"),
                                          (121_000_000_000, "128 GB"), (1_030_000_000_000, "1 TB"), (2_120_000_000_000, "2 TB"), (3_120_000_000_000, "3 TB"),
                                          (499_900_000_000, "512 GB"), (240_000_000_000, "240 GB"), (750_000_000_000, "750 GB"), (1_500_000_000_000, "1.5 TB"),
                                          (12_400_000_000_000, "12 TB"), (0, nil), (nil, nil)]
        for (bytes, want) in sizes where DriveRule.driveSize(bytes: bytes) != want {
            label.append("\(bytes.map(String.init) ?? "no size") bytes said as \(DriveRule.driveSize(bytes: bytes) ?? "nothing")")
        }
        let frees: [(Int64?, String?)] = [(24_400_000_000, "24 GB FREE"), (1_234_000_000_000, "1.2 TB FREE"), (999_600_000_000, "1.0 TB FREE"),
                                          (400_000_000, "0.4 GB FREE"), (40_000_000, "0 GB FREE"), (0, "0 GB FREE"), (-5, "0 GB FREE"),
                                          (9_960_000_000_000, "10 TB FREE"), (nil, nil)]
        for (bytes, want) in frees where DriveRule.freeWords(bytes: bytes) != want {
            label.append("\(bytes.map(String.init) ?? "no reading") bytes free said as \(DriveRule.freeWords(bytes: bytes) ?? "nothing")")
        }
        // every reading from nothing to 20 TB fits the display's 11 characters (a full stop sits between two)
        var b: Int64 = 0
        while b < 20_000_000_000_000 {
            if let w = DriveRule.freeWords(bytes: b), w.filter({ $0 != "." }).count > 11 { label.append("\(w) is too long for the display"); break }
            b = b < 2_000_000_000 ? b + 10_000_000 : Int64(Double(b) * 1.0007)
        }
        let unread = DriveRule.label(name: "", totalBytes: nil, freeBytes: nil)
        if unread != .unread { label.append("a label with nothing read says something on its tape") }
        if unread.display != "-- GB FREE" { label.append("the display without a reading shows \(unread.display), not dashes") }
        if DriveRule.label(name: "Macintosh HD", totalBytes: 245_107_195_904, freeBytes: 400_000_000).display != "0.4 GB FREE" { label.append("a nearly full drive's reading is not shown") }
        review.append(("drive-label-sizes", label.isEmpty, label.isEmpty ? "a drive at Apple's size when close to one (245 GB reads 256 GB, a 1.03 TB Fusion Drive 1 TB), between them at its own (240 GB, 750 GB), free space within the display's 11 characters (999.6 GB reads 1.0 TB FREE, 0.4 GB as itself, none as 0 GB), dashes without a reading, and nothing made up" : label.prefix(3).joined(separator: "; ")))

        // the scene is chosen by the week, Monday to Sunday: the same every day of a week, the next the week after, across
        // the turn of a year, wherever the person is; checked with three stand-in scenes, as one can't show it
        var weekly: [String] = []
        for zone in ["UTC", "America/New_York", "Pacific/Auckland"] {
            for first in [1, 2] {   // a calendar whose weeks start on Sunday, as in the US, and one on Monday
                var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: zone) ?? .current; cal.firstWeekday = first
                // just after midnight, so a week counted by time rather than by days slips an hour at a change of clocks
                guard let start = cal.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 0, minute: 30)) else { weekly.append("no date in \(zone)"); continue }
                var last = CleanerScene.index(ofWeek: start, count: 3, calendar: cal) - 1
                for w in 0..<160 {   // three years, through two turns of a year (one of 53 weeks in its calendar, 2026)
                    let monday = cal.date(byAdding: .day, value: 7 * w, to: start) ?? start
                    let n = CleanerScene.index(ofWeek: monday, count: 3, calendar: cal)
                    if n != (last + 1) % 3 { weekly.append("week \(w) in \(zone) skips or repeats a scene"); break }
                    last = n
                    for d in 0..<7 {   // each day at 12:30am and 11:30pm
                        let day = cal.date(byAdding: .day, value: d, to: monday) ?? monday
                        let late = cal.date(bySettingHour: 23, minute: 30, second: 0, of: day) ?? day   // by the clock: 23 hours on is the next day after clocks go forward
                        if CleanerScene.index(ofWeek: day, count: 3, calendar: cal) != n || CleanerScene.index(ofWeek: late, count: 3, calendar: cal) != n {
                            weekly.append("day \(d) of week \(w) in \(zone) shows another scene"); break
                        }
                    }
                }
            }
        }
        if CleanerScene.allCases.count == 1, CleanerScene.sceneOfWeek(now) != .drive { weekly.append("the one scene is not the drive") }
        review.append(("cleaner-scene-weekly", weekly.isEmpty, weekly.isEmpty ? "one scene a week, Monday to Sunday, the next the week after, across years and time zones (\(CleanerScene.allCases.map(\.rawValue).joined(separator: ", ")) now)" : weekly.prefix(3).joined(separator: "; ")))

        return review
    }

    static func driveSamples(_ now: Date) -> [(String, Card)] { [] }
}
