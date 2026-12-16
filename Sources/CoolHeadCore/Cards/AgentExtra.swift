import Foundation

/// Another app's background helper (see BackgroundAgents): stopping it doesn't last, since launchd starts it again, so
/// the card says how to turn it off too; never on macOS's own or security software, which never get here as agents.
enum AgentExtra: CardExtra {
    static let id = "agent"
    static let rule = "BackgroundAgents.swift: a helper launchd restarts is stopped each time, with the steps to turn it off"

    static func add(to c: Card, _ s: Situation) -> Card? {
        guard let a = s.agent, s.e.mine, c.state != .quiet, !c.fixes.contains(where: { $0.id == "agent" }) else { return nil }
        // not for one of macOS's own programs the helper started (a sync running /usr/bin/rsync): no card offers to stop those
        let stop = c.fixes.contains { $0.kind == .stop } || !Protected.offersActions(s.e) ? [] : [BackgroundAgents.stopNow]
        var out = c.adding(fixes: c.fixes.map {
            // the card's own Stop it doesn't last either, and still says what is lost
            guard $0.kind == .stop else { return $0 }
            return Fix(id: $0.id, title: $0.title, consequence: $0.own + " macOS may start it again.", kind: .stop, recommended: $0.recommended,
                       resultOverride: .eases, holdBack: $0.holdBack, cautionOverride: $0.cautionOverride)
        } + stop + [BackgroundAgents.steps(a)])
        out.optionFacts["agent"] = OptionFacts(helps: "keeps it from starting again by itself", cost: "what it does for its app, such as updates or syncing, stops too")
        return out
    }
}
