import Foundation

/// Web pages shown by another app (Mail, or an app with a web view): WebKit's processes do the work for it, and
/// quitting that app is the advice (see Served.swift).
enum WebPageInAppCard: ProcessCard {
    static let name = "a web page in an app"
    static let id = "web-page-in-app"
    static let kind = CardKind.explanation
    static let rule = "Research rule 4: WebKit's work is credited to the app whose pages it shows"
    static func confidence(_ s: Situation) -> Confidence { .named("macOS says which app is showing this web page") }
    static let samples = ["web-page-in-app"]

    static func card(_ s: Situation) -> Card? {
        guard var c = baseCard(s) else { return nil }
        if let b = s.e.servedBy {
            let app = Served.name(b)
            c.diagnosis = Diagnosis(saw: "the busy web page is one \(app) is showing")
            let sync = SyncApps.app(bundle: b) != nil
            let words = sync ? "nothing syncs until you open \(app) again" : MemoryAdvice.quitCost(app)
            c.optionFacts["quit"] = OptionFacts(helps: "closes the page along with \(app)", cost: words,
                                                stakes: words == nil ? .protected("\(app) asks about anything unsaved first") : nil)
        }
        return c
    }

    static func baseCard(_ s: Situation) -> Card? {
        let e = s.e
        guard s.webkit, let b = e.servedBy, !Served.isSafari(b), s.active else { return nil }
        let app = Served.name(b)
        return Card(state: s.busyFor > 20 * 60 ? .unknown : .working,
                    CardTemplate("a web page in \(app)", s.reading, .moreThanUsual,
                                 evidence: ["macOS \(s.webkitGPU ? "draws" : "runs") \(app)'s web pages in a separate program.",
                                            s.webkitGPU ? "It draws video or animation." : nil, s.gpuLed ? nil : s.graphics].compactMap { $0 },
                                 effect: [CardTemplate.joinEffects([s.warm && s.heating ? "adds heat" : nil])].compactMap { $0 }),
                    fixes: [Served.quitFix(b), Card.lookUp(e.name, recommended: false), Card.wait(until: nil, now: s.now, recommended: false)])
    }
}
