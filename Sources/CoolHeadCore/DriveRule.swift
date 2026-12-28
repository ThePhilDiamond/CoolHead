import Foundation

/// The drive in the Cleaner page's waiting box while it looks (drawn by CoolHeadApp's DriveScene.swift; docs/ANIMATION.md):
/// a hard drive open on a lined notepad on a wooden desk, seen at a slight angle, its platter turning under the reading arm
/// while a brass magnifying glass drifts over it, the tracks larger in the lens; a mug of something warm steaming beside it
/// and a pencil on the pad. The label carries the startup volume's name and the size it was sold as, and a small display
/// its free space. Everything here is in the drawing's own points (`size`), scaled to the box; it repeats every `loop`
/// seconds exactly, so it never jumps.
public enum DriveRule {
    /// The drawing's own size, in points; the box shows it scaled to its width. A tenth wider than the 396 by 182 the
    /// scene was first drawn at, its proportions the same, so the scene shows a little smaller with room around it: for
    /// the mug to stand on the desk beside the pad, and for desk behind the pad.
    public static let size = (width: 440.0, height: 440.0 * 182 / 396)
    /// Every motion repeats within this many seconds: the platter's turn, the arm's sway, the lens's drift, and the steam.
    public static let loop = 8.0
    /// The moment a screenshot or Reduce motion shows, still: the lens off to one side and steam rising.
    public static let still = 2.6

    // The desk, seen turned a little (yaw) and tipped away (tilt), in perspective; the drive's top face lies in the same
    // plane, its middle at the origin.
    public static let yaw = -0.16, tilt = 0.80, focal = 480.0
    /// The drive lies a little askew on the pad, turned this far (radians) from the pad's edges, as one set down by hand.
    public static let askew = -0.12
    /// The drive's size against the pad's: a 3.5-inch drive is 5.75 inches wide and a letter pad 8.5, so about 0.68 of the
    /// pad's width (192 of 250 points, drawn at this scale, gives 0.69).
    public static let driveScale = 0.9
    /// An inch on the desk, in its points, at the drive's scale (the drive is 5.75 inches wide, 192 points before scaling).
    public static var inch: Double { 192 * driveScale / 5.75 }
    /// How an upright length shows, against the same length lying on the desk: the desk is tipped away (`tilt`), so a
    /// thing's height shows shorter than it is.
    public static var upright: Double { sin(tilt) }
    /// How deep the case shows, in points, below its top face: a 3.5-inch drive is an inch tall. Its shadow's length
    /// comes from this, as every shadow's comes from its thing's real height.
    public static var depth: Double { inch * upright }
    /// Where the top face's middle sits in the drawing.
    public static let middle = (x: size.width / 2 + 4, y: size.height / 2 - 15)

    /// A point on the desk's plane (the pad, the pencil, the desk's edge) as the drawing shows it.
    public static func deskPoint(_ x: Double, _ y: Double) -> (x: Double, y: Double) { view(x, y, yaw: yaw) }
    /// A point on the drive's top face as the drawing shows it: the face's own points, scaled (`driveScale`) and turned
    /// (`askew`) onto the desk's plane.
    public static func drivePoint(_ x: Double, _ y: Double) -> (x: Double, y: Double) { view(driveScale * x, driveScale * y, yaw: yaw + askew) }
    /// Where a point on the drive's face lies on the desk's plane, in the desk's points (for what the drive sits on).
    public static func driveOnDesk(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        (driveScale * (x * cos(askew) - y * sin(askew)), driveScale * (x * sin(askew) + y * cos(askew)))
    }
    static func view(_ x: Double, _ y: Double, yaw: Double) -> (x: Double, y: Double) {
        let rx = x * cos(yaw) - y * sin(yaw), ry = x * sin(yaw) + y * cos(yaw)
        let s = focal / (focal - ry * sin(tilt))
        return (middle.x + rx * s, middle.y + ry * cos(tilt) * s)
    }

    /// The same projection as a 2-D homography: (x, y, 1) times these rows gives (X·w, Y·w, w). Core Animation's layer
    /// transform takes it as m11, m12, m14 / m21, m22, m24 / m41, m42, m44, so a flat drawing on the drive's face can be
    /// shown, and turned, in perspective (DriveLayers).
    public static var homography: (m11: Double, m12: Double, m14: Double, m21: Double, m22: Double, m24: Double, m41: Double, m42: Double, m44: Double) {
        let q = sin(tilt) / focal, sx = middle.x, sy = middle.y, a = yaw + askew, d = driveScale
        return (m11: d * (cos(a) - sx * sin(a) * q), m12: d * (sin(a) * cos(tilt) - sy * sin(a) * q), m14: -d * sin(a) * q,
                m21: d * (-sin(a) - sx * cos(a) * q), m22: d * (cos(a) * cos(tilt) - sy * cos(a) * q), m24: -d * cos(a) * q,
                m41: sx, m42: sy, m44: 1)
    }

    /// The platter on the drive's face: its middle and radius.
    public static let platter = (x: -16.0, y: 0.0, r: 60.0)
    /// The platter turns once in this many seconds.
    public static let turn = 8.0
    /// How far the platter has turned at `t` seconds, in radians.
    public static func spin(_ t: Double) -> Double { t * 2 * .pi / turn }

    /// The reading arm: it turns about its pivot, swaying a little either side as it reads, once every `armSway` seconds.
    public static let armPivot = (x: 68.0, y: 38.0), armLength = 66.0, armSway = 4.0
    /// The arm's angle on the drive's face at `t` seconds.
    public static func armAngle(_ t: Double) -> Double { -2.2 + 0.12 * sin(t * 2 * .pi / armSway) }
    /// The arm's tip on the drive's face.
    public static func armTip(_ t: Double) -> (x: Double, y: Double) {
        (armPivot.x + armLength * cos(armAngle(t)), armPivot.y + armLength * sin(armAngle(t)))
    }
    /// How far the arm, as drawn, turns from its angle at 0 seconds about its pivot as drawn, and how much longer or
    /// shorter it shows (the perspective draws it a little shorter as it swings away): the drawing turns and stretches
    /// the arm drawn once, so both the still picture and the layers move it by these, and its tip lands where it reads.
    public static func armTurn(_ t: Double) -> (angle: Double, stretch: Double) {
        let p = drivePoint(armPivot.x, armPivot.y), a = drivePoint(armTip(0).x, armTip(0).y), b = drivePoint(armTip(t).x, armTip(t).y)
        return (atan2(b.y - p.y, b.x - p.x) - atan2(a.y - p.y, a.x - p.x), hypot(b.x - p.x, b.y - p.y) / hypot(a.x - p.x, a.y - p.y))
    }

    /// Where the magnifying glass looks at `t` seconds: a point on the platter, drifting over it on periods that divide
    /// the loop (8, 8/3, and 4 seconds).
    public static func lensGround(_ t: Double) -> (x: Double, y: Double) {
        let w = 2 * Double.pi / loop
        return (platter.x + 32 * sin(t * w) + 8 * sin(t * w * 3), platter.y + 22 * sin(t * w * 2 + 1))
    }
    /// The lens's middle as drawn: held above the point it looks at.
    public static let lensLift = (x: -4.0, y: -18.0)
    /// The lens's radius and how much larger it shows the platter.
    public static let lensRadius = 25.0, zoom = 1.9
    /// The middle of the lens's shadow at `t` seconds: the light casts it from the lens, held `lensLift` above the point
    /// it looks at, to the right of that point and toward the front, as it casts every shadow in the scene.
    public static func lensShadow(_ t: Double) -> (x: Double, y: Double) {
        let g = lensGround(t), p = drivePoint(g.x, g.y), s = shadow(height: -lensLift.y)
        return (p.x + s.x, p.y + s.y)
    }
    /// The lens's middle as drawn, at `t` seconds.
    public static func lens(_ t: Double) -> (x: Double, y: Double) {
        let g = lensGround(t), p = drivePoint(g.x, g.y)
        return (p.x + lensLift.x, p.y + lensLift.y)
    }

    /// The notepad under the drive, on the desk's plane: a US letter pad, 8.5 wide to 11 long, glued at its far end, the
    /// drive on it at about its real size against it (`driveScale`); its far left corner, its width, and its depth. It runs
    /// on past the front of the picture.
    public static let pad = (x: -125.0, y: -92.0, width: 250.0, depth: 250.0 * 11 / 8.5)
    /// The desk's back edge, on the same plane, against the wall: far enough behind the pad that desk shows between them.
    public static let deskBack = -120.0

    /// The light comes from the upper left, so every shadow falls to the right and toward the front, the same way: this
    /// far, in the drawing's points, for each point of the thing's height as it shows (its real height times `upright`): the
    /// drive (an inch, 22 points) casts a medium one, the mug (58) the longest, the pencil (its width, 6) a narrow one,
    /// and the pad a thin edge. The light is low enough that each shadow reads clearly.
    public static let light = (x: 0.55, y: 0.36)
    /// How far the shadow of a thing `height` points tall falls from its foot.
    public static func shadow(height: Double) -> (x: Double, y: Double) { (light.x * height, light.y * height) }

    /// The mug, at the back left on its coaster, in the drawing's points: its middle, the foot of its body, its opening's
    /// half width and half depth, and its height.
    public static let mug = (x: 44.0, base: 116.0, rx: 34.0, ry: 20.0, height: 58.0)
    /// The cork coaster the mug stands on, on the desk left of the pad: its middle (under the mug's foot), its half width
    /// and half depth, and how thick it is.
    public static var coaster: (x: Double, y: Double, rx: Double, ry: Double, thick: Double) { (mug.x, mug.base - 1, 40, 23, 3) }
    /// The steam's strands: three, each rising once every `steamPeriod` seconds, a third of a period apart.
    public static let strands = 3, steamPeriod = 4.0
    /// How many points each strand is drawn through.
    public static let steamPoints = 10
    /// Strand `j` at `t` seconds: how much it shows (0 to 1, none as it starts and as it ends) and the points it rises
    /// through, from its foot in the front half of the drink, spaced evenly either side of the drink's middle, swaying
    /// more as it rises (none at its foot) so it stays centred on the drink.
    public static func steam(_ j: Int, at t: Double) -> (shows: Double, points: [(x: Double, y: Double)]) {
        let u = (t / steamPeriod + Double(j) / Double(strands)).truncatingRemainder(dividingBy: 1)
        let x0 = mug.x + Double(j - 1) * 8, top = mug.base - mug.height
        let pts = (0..<steamPoints).map { n -> (x: Double, y: Double) in
            let v = Double(n) / Double(steamPoints - 1)
            return (x0 + 4 * v * sin(v * 4.5 + u * 2 * .pi + Double(j) * 2), top + 9 - v * 24 - u * 6)
        }
        return (sin(.pi * u), pts)
    }
    /// The steam's foot and the top it fades out by, so no strand meets the picture's edge.
    public static var steamFoot: Double { mug.base - mug.height + 9 }
    public static var steamFadeTop: Double { mug.base - mug.height - 23 }

    /// The sizes Apple has sold Macs' own drives in since 2018 (macOS 14's oldest Macs), in gigabytes (1000 to a
    /// terabyte, as they're sold); Fusion Drives came in 1, 2, and 3 TB. Every drive is said at one of these when it is
    /// close to it, so the label reads as the box did.
    public static let appleSizes: [Double] = [128, 256, 512, 1000, 2000, 3000, 4000, 8000]
    /// The size the label gives a drive: the size Apple sold it as when it reports between 94% and 107% of one (formatted,
    /// 256 GB reports 245 GB and 1 TB 995 GB; a Fusion Drive a little more, 1 TB as 1.03 TB), any drive alike; one
    /// between Apple's sizes (750 GB, 1.5 TB) has none to give, so the size macOS reports, as Finder gives it. Nil without
    /// a size to say.
    public static func driveSize(bytes: Int64?) -> String? {
        guard let bytes, bytes > 0 else { return nil }
        let gb = Double(bytes) / 1e9
        if let sold = appleSizes.first(where: { gb >= 0.94 * $0 && gb <= 1.07 * $0 }) { return words(gb: sold) }
        return words(gb: gb)
    }
    /// A size in words: whole gigabytes under a terabyte, terabytes with their tenth from 1 to 10, whole terabytes past 10.
    static func words(gb: Double) -> String {
        let g = gb.rounded()
        if g < 1000 { return "\(Int(g)) GB" }
        let tb = (gb / 100).rounded() / 10
        if tb >= 10 { return "\(Int(tb.rounded())) TB" }
        return tb == tb.rounded() ? "\(Int(tb)) TB" : String(format: "%.1f TB", tb)
    }
    /// The free space as the display shows it, in seven-segment characters: "24 GB FREE", "1.2 TB FREE", under a gigabyte
    /// with its tenth ("0.4 GB FREE") and "0 GB FREE" at none, so a nearly full drive shows what is left. Every reading
    /// fits the display's 11 characters (a full stop takes a narrow place of its own). Nil without a reading.
    public static func freeWords(bytes: Int64?) -> String? {
        guard let bytes else { return nil }
        let gb = Double(max(0, bytes)) / 1e9
        if gb < 0.05 { return "0 GB FREE" }
        if gb < 0.95 { return String(format: "%.1f GB FREE", gb) }
        if gb.rounded() < 1000 { return "\(Int(gb.rounded())) GB FREE" }
        let tb = (gb / 100).rounded() / 10
        return tb >= 10 ? "\(Int(tb.rounded())) TB FREE" : String(format: "%.1f TB FREE", tb)
    }
    /// What the label and the display say, from what macOS reports of the startup volume; each part nil when macOS didn't
    /// say it, so the label leaves it off rather than say something made up.
    public static func label(name: String?, totalBytes: Int64?, freeBytes: Int64?) -> DriveLabel {
        DriveLabel(name: (name?.isEmpty ?? true) ? nil : name, size: driveSize(bytes: totalBytes), free: freeWords(bytes: freeBytes))
    }
}

/// What the drive's label says: the volume's name and size in pen on the tape, and its free space on the display. A part
/// that is nil is left off the tape; the display without a reading shows dashes, as a display does, never blank.
public struct DriveLabel: Equatable, Sendable {
    public let name: String?, size: String?, free: String?
    public init(name: String?, size: String?, free: String?) { self.name = name; self.size = size; self.free = free }
    /// Made up, for screenshots, so none shows this Mac's own.
    public static let sample = DriveLabel(name: "Macintosh HD", size: "256 GB", free: "24 GB FREE")
    /// Nothing read: a blank tape and dashes on the display.
    public static let unread = DriveLabel(name: nil, size: nil, free: nil)
    /// What the display shows: the free space, or dashes without a reading.
    public var display: String { free ?? "-- GB FREE" }
}

/// The Cleaner's waiting scenes: one shows while the Cleaner looks, chosen by the calendar week from this list, so a
/// different one can come round each week once there are several, with nothing stored to keep track of. One for now, the
/// drive; the broom, the window, and the kitten wait in the notes until each is finished.
public enum CleanerScene: String, CaseIterable, Sendable {
    case drive
    /// The scene for the week `date` falls in: the same all that week, and the next in the list the week after.
    public static func sceneOfWeek(_ date: Date, calendar: Calendar = .current) -> CleanerScene {
        allCases[index(ofWeek: date, count: allCases.count, calendar: calendar)]
    }
    /// Which of `count` scenes shows in the week `date` falls in: weeks counted from Monday 5 January 2026 in the
    /// person's own days, so every week from Monday to Sunday has one, wherever they are, and the next week the next,
    /// across the turn of a year too.
    public static func index(ofWeek date: Date, count: Int, calendar: Calendar = .current) -> Int {
        guard count > 1, let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5)) else { return 0 }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: date)).day ?? 0
        let week = Int((Double(days) / 7).rounded(.down))
        return ((week % count) + count) % count
    }
}
