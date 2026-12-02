import Foundation

/// Checks for IconInk: on every light background, each badge's edge, the flame's edge, and the drops reach the 3:1 an
/// icon needs, and each edge is a darker shade of its own badge (so the color still says the level).
extension Fixture {
    static func iconInkSamples(_ now: Date) -> [(String, Card)] { [] }

    static func iconInkChecks(_ now: Date) -> [(String, Bool, String)] {
        let levels: [(Watcher.Level, String)] = [(.good, "green"), (.warning, "yellow"), (.issue, "red")]
        var parts: [(String, UInt32)] = levels.map { ("\($0.1) edge", IconInk.edgeOnLight($0.0)) }
        parts += [("flame edge", IconInk.flameEdgeOnLight), ("drops", IconInk.iceOnLight)]
        var low: [String] = [], least = Double.infinity
        for (name, ink) in parts {
            for bg in IconInk.lightBackgrounds {
                let r = IconInk.contrast(ink, bg)
                least = min(least, r)
                if r < 3 { low.append("\(name) \(String(format: "%.2f", r)):1 on \(String(bg, radix: 16))") }
            }
        }
        // an edge darker than its fill and of the same hue family: its red, green, and blue keep the fill's order
        func order(_ c: UInt32) -> [Int] { [Int(c >> 16 & 255), Int(c >> 8 & 255), Int(c & 255)].enumerated().sorted { $0.1 > $1.1 }.map(\.0) }
        let shades = levels.filter { l in
            let e = IconInk.edgeOnLight(l.0), f = IconInk.fill(l.0)
            return IconInk.contrast(e, 0xFFFFFF) > IconInk.contrast(f, 0xFFFFFF) && order(e).first == order(f).first
        }.count
        let ok = low.isEmpty && shades == levels.count
        let detail = ok ? "every edge and the drops 3:1 or more on light (least \(String(format: "%.2f", least)):1); each edge a darker shade of its badge"
            : "under 3:1: \(low.joined(separator: ", ")); edges that are their badge's shade: \(shades) of \(levels.count)"
        return [("icon-ink-on-light", ok, detail)]
    }
}
