import Foundation

/// Checks for a screenshot's named moment (SnapshotMoment.swift): a number of seconds in range is taken, and anything else
/// is refused with a reason to print, so a mistyped setting never draws the wrong moment without a word.
extension Fixture {
    static func snapshotMomentChecks(_ now: Date) -> [(String, Bool, String)] {
        var bad: [String] = []
        for (text, upTo, want) in [("0.6", nil, 0.6), (" 1.2 ", nil, 1.2), ("0", 3.4, 0), ("3.4", 3.4, 3.4)] as [(String, Double?, Double)] {
            let r = SnapshotMoment.parse(text, name: "T", upTo: upTo)
            if r.seconds != want || r.problem != nil { bad.append("\"\(text)\" read as \(String(describing: r.seconds))") }
        }
        for (text, upTo) in [("0.6s", nil), ("0,6", nil), ("", nil), ("nan", nil), ("inf", nil), ("-1", nil), ("5", 3.4)] as [(String, Double?)] {
            let r = SnapshotMoment.parse(text, name: "T", upTo: upTo)
            if r.seconds != nil || r.problem == nil { bad.append("\"\(text)\" taken without a word") }
        }
        let unset = SnapshotMoment.parse(nil, name: "T")
        if unset.seconds != nil || unset.problem != nil { bad.append("no setting gave a moment or a problem") }
        return [("snapshot-moment-strict", bad.isEmpty, bad.isEmpty ? "seconds in range are taken; 0.6s, 0,6, empty, nan, inf, -1, and past the end are refused and said" : bad.prefix(3).joined(separator: "; "))]
    }

    static func snapshotMomentSamples(_ now: Date) -> [(String, Card)] { [] }
}
