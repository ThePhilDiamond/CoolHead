import Foundation

/// The Power page's week of energy use (drawn by CoolHeadApp's EnergyWeek.swift): what it shows while macOS's power log is
/// read and after, and how much room the wait takes, kept here so the selftest can check them (Fixtures+PowerHistory.swift).
///
/// Reading the log takes a moment the first time in a while. Until then a pulsing box stands in the place of the three
/// that used the most, at their box's size, so the page doesn't grow when the week arrives.
public enum EnergyWeekRule {
    public enum Shows: Equatable { case week, reading, nothing }

    /// The week, once read and with something in it; the reading box until the log has been read; after that, with nothing
    /// to show, the same box, still, saying so.
    public static func shows(history: PowerHistory?, read: Bool) -> Shows {
        if let h = history, !h.energySplit().all.isEmpty { return .week }
        return read ? .nothing : .reading
    }

    /// The least time the waiting box stays up once the log has not shown at once, in seconds from when the box
    /// appeared (a short animation with Whimsy on, the plain pulsing box with it off): a read that takes longer shows
    /// the week as soon as it is read.
    public static let minimumShow = 2.0
    /// A read this quick (seconds) shows the week at once, without waiting: it was never really waiting.
    public static let immediate = 0.25

    /// Seconds still to hold the week back after a read that `took` this long since the waiting box appeared: none with
    /// Reduce motion on (nothing moves to wait for), none when this kind of waiting box was already seen for its
    /// minimum earlier in this run (a reopen is never delayed), none for a read that showed at once, and none for one
    /// that already took `minimumShow`; otherwise what is left of it. The week is read meanwhile; only showing it waits.
    public static func holdTime(took: Double, reduceMotion: Bool, seen: Bool) -> Double {
        guard !reduceMotion, !seen, took > immediate else { return 0 }
        return max(0, minimumShow - took)
    }

    /// Whether a waiting box that was up `took` seconds counts as seen for its minimum, so later opens are not held:
    /// only with motion on, and only once it has been up the whole minimum.
    public static func seen(took: Double, reduceMotion: Bool) -> Bool { !reduceMotion && took >= minimumShow }

    public static let readingWords = "Reading macOS's power log…"
    public static let nothingWords = "No energy history to show: this Mac's power log could not be read."

    /// The setting that keeps the box's height, in points, for the next wait.
    public static let heightKey = "energyBoxHeight"
    /// The heights a kept one may have: a box of three is never near either end, so anything outside is not a real one.
    public static let heights = 1.0...600.0

    /// Whether the box's height is kept for the next wait: only this Mac's own week (never a screenshot's made-up one),
    /// with its rest closed, since the wait shows the closed box.
    public static func keeps(height: Double, open: Bool, own: Bool) -> Bool { own && !open && heights.contains(height) }

    /// The wait's height: the one kept the last time the week loaded on this Mac; nil, for the made-up week's box, before
    /// the first load, in a screenshot (which shows the same on every Mac), or when the kept one is not a real height.
    public static func waitHeight(kept: Double?, screenshot: Bool) -> Double? {
        guard !screenshot, let kept, heights.contains(kept) else { return nil }
        return kept
    }
}
