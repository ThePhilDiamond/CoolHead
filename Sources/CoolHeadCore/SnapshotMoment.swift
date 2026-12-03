import Foundation

/// A moment named for a screenshot (COOLHEAD_SNAPSHOT_SCENE_T, COOLHEAD_SNAPSHOT_LAKE_T): seconds, read strictly, so a
/// mistyped value is said and ignored rather than quietly drawing the wrong moment, or nothing.
public enum SnapshotMoment {
    /// The seconds in `text`, from 0 up to `upTo` if given; or, for text that isn't such a number, nil and what's wrong
    /// with it, to print. No text: nil and nothing to say.
    public static func parse(_ text: String?, name: String, upTo: Double? = nil) -> (seconds: Double?, problem: String?) {
        guard let text else { return (nil, nil) }
        let range = upTo.map { "from 0 to \(String(format: "%g", $0))" } ?? "of 0 or more"
        guard let s = Double(text.trimmingCharacters(in: .whitespaces)), s.isFinite, s >= 0, s <= (upTo ?? .infinity) else {
            return (nil, "\(name)=\(text) is not a number of seconds \(range), so it is ignored")
        }
        return (s, nil)
    }
}
