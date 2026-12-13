import Foundation

/// Checks for the memory signals beyond macOS's pressure level: memory moved to the disk, and free space on the
/// startup disk.
extension Fixture {
    static func memorySignalsChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        func mac(_ pressure: String, swappedMB: Double? = nil, freeGB: Double? = nil) -> MacState {
            var s = MacState(); s.memoryPressure = pressure; s.swapUsedMB = 2000; s.swapTotalMB = 3072
            s.swappedOutMB = swappedMB
            s.diskFreeBytes = freeGB.map { UInt64($0 * 1_000_000_000) }
            return s
        }
        // heavy swapping counts as tight memory even when macOS says normal; light swapping doesn't; macOS's own
        // warning and critical always count, and nothing is tight when memory is fine
        let levels = [mac("normal", swappedMB: 1400).memoryLevel, mac("normal", swappedMB: 600).memoryLevel, mac("normal").memoryLevel,
                      mac("warning").memoryLevel, mac("critical", swappedMB: 2000).memoryLevel, mac("unknown", swappedMB: 2000).memoryLevel]
        review.append(("memory-heavy-swap-counts", levels == ["warning", nil, nil, "warning", "critical", nil],
                       "normal with 1.4 GB moved, 600 MB, none; warning; critical; unknown: \(levels.map { $0 ?? "fine" })"))
        // the card says how much was moved to the disk, only when it's worth saying
        let slack = [MemGroup(key: "s", name: "Slack", kind: .app, bundle: "/Applications/Slack.app", bytes: 3_000_000_000, count: 5)]
        let moving = MemoryAdvice.card(slack, mac: mac("warning", swappedMB: 600), now: now)
        let quiet = MemoryAdvice.card(slack, mac: mac("warning", swappedMB: 40), now: now)
        review.append(("memory-says-what-moved", moving.explanation.contains("Your Mac moved 600 MB from memory to storage in the last 2 minutes")
                       && !quiet.explanation.contains("in the last 2 minutes"), moving.explanation))
        // the card says how much memory is in storage now: once in each wording, from the reading (2,000 MB here), never when
        // little is (a Mac with 40 MB there says neither); the free space is said once
        let there = Fmt.bytes(UInt64(2000.0 * 1_048_576))
        var idle = mac("warning", freeGB: 11); idle.swapUsedMB = 2000
        var little = mac("warning", freeGB: 11); little.swapUsedMB = 40
        let idleCard = MemoryAdvice.card(slack, mac: idle, now: now), littleCard = MemoryAdvice.card(slack, mac: little, now: now)
        let movedFull = MemoryAdvice.card(slack, mac: { var s = mac("warning", swappedMB: 600, freeGB: 11); s.swapUsedMB = 2000; return s }(), now: now)
        review.append(("memory-says-how-much-is-in-storage", moving.explanation.contains("which is slow, and \(there) is there now.")
                       && idleCard.explanation.contains("Your Mac uses \(there) of storage as extra memory, which is slow.")
                       && !littleCard.explanation.contains("of storage as extra memory") && !littleCard.explanation.contains("is there now")
                       && movedFull.explanation.components(separatedBy: "11 GB").count == 2, moving.explanation + " | " + idleCard.explanation))
        let disk = MemoryAdvice.card(slack, mac: mac("warning", freeGB: 12.4), now: now).fixes.first { $0.id == "disk" }
        review.append(("memory-storage-button-says-what-is-known", disk?.consequence == "This opens System Settings. Click General, then Storage, to see what uses the most space. While Storage is open, macOS measures what uses your storage. Close System Settings when you are done."
                       && disk?.consequence.contains("slow") == false, disk?.consequence ?? "no button"))
        // a nearly full startup disk is said, with Storage settings offered; a roomy one isn't, and nor is an unknown one
        let full = MemoryAdvice.card(slack, mac: mac("warning", freeGB: 12.4), now: now)
        let roomy = MemoryAdvice.card(slack, mac: mac("warning", freeGB: 45), now: now)
        let unknown = MemoryAdvice.card(slack, mac: mac("warning"), now: now)
        let noOne = MemoryAdvice.card([], mac: mac("critical", freeGB: 3), now: now)
        let offersDisk = { (c: Card) in c.fixes.contains { $0.id == "disk" && $0.doer == .you && !$0.recommended } }
        review.append(("memory-low-disk", full.explanation.contains("nearly full, with 12 GB free") && offersDisk(full)
                       && !roomy.explanation.contains("startup disk") && !offersDisk(roomy) && !offersDisk(unknown)
                       && noOne.explanation.contains("nearly full, with 3.0 GB free") && offersDisk(noOne),
                       full.explanation))
        // both are readable here without an administrator password
        let live = MacState.read()
        review.append(("memory-signals-readable", live.diskFreeBytes != nil && live.swapOutPages != nil,
                       "startup disk free \(live.diskFreeBytes.map { MemoryAdvice.diskGB($0) } ?? "unreadable"); swap-outs since startup \(live.swapOutPages.map(String.init) ?? "unreadable")"))
        return review
    }

    /// No sample cards of its own for `coolhead wording`.
    static func memorySignalsSamples(_ now: Date) -> [(String, Card)] { [] }
}
