import CoolHeadCore

/// Cool Head's card about itself, when it is past one of its own limits with its own tasks set aside (see
/// Overhead.SelfCheck). The Watcher reads Cool Head's figures with every other program's, every 10 seconds, so this
/// source reads nothing and starts no timer of its own: it only shows the Watcher's card.
@MainActor
final class SelfWatch {
    static let shared = SelfWatch()
}

extension SelfWatch: CardSource {
    func start(_ watcher: Watcher) {}
    func panelOpened() {}
    func cards(for watcher: Watcher) -> [LiveCard] {
        // the Watcher sets the card aside while one of its own tasks runs; checked here too, for the 10 seconds until it does
        guard let c = watcher.selfCard, !watcher.isWaitedOn(c), Overhead.Tasks.shared.busy == nil else { return [] }
        return [c]
    }
}
