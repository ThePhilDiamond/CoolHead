import CoolHeadCore
import SwiftUI

/// What a press on the tidy-up card did, kept for the panel session it was pressed in (Watcher.panelSession), so the
/// card stays to say so after its rules have gone, and is gone the next time the panel opens. Keyed "unused" for Tidy
/// and Keep them, and "limit|<rule>" for a limit's two buttons.
final class TidyNotes: ObservableObject {
    static let shared = TidyNotes()
    @Published private var notes: [String: String] = [:]
    private var session = -1
    func notes(in s: Int) -> [String: String] { session == s ? notes : [:] }
    func say(_ key: String, _ text: String, in s: Int) {
        if session != s { session = s; notes = [:] }
        notes[key] = text
    }
}

/// The monthly tidy-up (RuleTidy), as a calm card under the cards: the rules not needed in 30 days, with one button to
/// remove them all and one to keep them; a line for each CPU limit that held something back every day it ran, with
/// Lift the limit and Keep it; and See all rules, every rule with its dates. Never counted with the cards: nothing on
/// it is urgent.
struct RuleTidyCard: View {
    let watcher: Watcher
    let plan: RuleTidy.Plan
    let notes: [String: String]
    /// A made-up plan for a screenshot (COOLHEAD_SNAPSHOT_TIDY): its buttons change nothing.
    var madeUp = false
    @State private var allOpen = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_TIDY"] == "open"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let now = Date()
        VStack(alignment: .leading, spacing: 10) {
            if !plan.unused.isEmpty {
                unused(now)
            } else if let n = notes["unused"] {
                note(n)
            }
            ForEach(plan.limits) { limit($0, now) }
            ForEach(answeredLimits, id: \.self) { note(notes[$0] ?? "") }
            Disclosure(title: "See all rules", open: allOpen, about: "every Trusted and Always cooler rule, with its dates") {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { allOpen.toggle() }
            }
            if allOpen { all(now) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }

    /// Notes for limits answered this session, whose lines have gone from the plan.
    var answeredLimits: [String] {
        notes.keys.filter { k in k.hasPrefix("limit|") && !plan.limits.contains { "limit|" + $0.rule.key == k } }.sorted()
    }

    @ViewBuilder func unused(_ now: Date) -> some View {
        let rules = plan.unused
        Text(RuleTidy.headline(rules.count))
            .font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        Text(RuleTidy.why).font(.callout).fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(rules) { r in row(r, RuleTidy.detail(r, now: now)) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        Button {
            let names = madeUp ? rules.map(\.name) : watcher.tidy(rules)
            TidyNotes.shared.say("unused", names.isEmpty ? RuleTidy.nothingTidied : RuleTidy.tidied(names), in: watcher.panelSession)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").accessibilityHidden(true)
                Text(RuleTidy.button(rules.count)).fontWeight(.semibold)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(TidyButtonStyle())
        .accessibilityHint("Removes " + Fmt.list(rules.map(\.name)) + ". " + RuleTidy.putBack(rules))
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(RuleTidy.putBack(rules)).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Button("Keep them") {
                if !madeUp { watcher.keepRules() }
                TidyNotes.shared.say("unused", RuleTidy.kept, in: watcher.panelSession)
            }
            .panelButton().controlSize(.small)
            .accessibilityHint("Keeps every rule. Cool Head asks again in a month.")
        }
    }

    func limit(_ l: RuleTidy.DailyLimit, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(RuleTidy.limitLine(l, now: now)).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.warnText).accessibilityHidden(true)
            }
            .font(.callout)
            HStack(spacing: 8) {
                Button("Lift the limit") {
                    let done = madeUp || watcher.liftLimit(rule: l.rule.key, level: l.level)
                    TidyNotes.shared.say("limit|" + l.rule.key, done ? RuleTidy.lifted(l.rule.name) : RuleTidy.limitChangedSince(l.rule.name),
                                         in: watcher.panelSession)
                }
                .accessibilityLabel("Lift \(l.rule.name)'s limit")
                Button("Keep it") {
                    let done = madeUp || watcher.keepLimit(rule: l.rule.key, level: l.level)
                    TidyNotes.shared.say("limit|" + l.rule.key, done ? RuleTidy.limitKept(l.rule.name) : RuleTidy.limitChangedSince(l.rule.name),
                                         in: watcher.panelSession)
                }
                .accessibilityLabel("Keep \(l.rule.name)'s limit")
            }
            .panelButton().controlSize(.small)
            .padding(.leading, 26)
        }
    }

    func note(_ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark.circle").foregroundStyle(Ink.goodText).accessibilityHidden(true)
        }
        .font(.callout)
    }

    func all(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if plan.all.isEmpty {
                Text("You have no Trusted or Always cooler rules now.").font(.callout).foregroundStyle(Ink.muted)
            }
            ForEach(plan.all) { r in row(r, RuleTidy.dates(r, now: now), below: true) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
    }

    /// A rule, with the symbol its list has under Trusted, its name, and what's said about it: beside the name, or
    /// (`below`, for the longer line of dates) under it.
    func row(_ r: RuleTidy.Rule, _ about: String, below: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: r.list == .trusted ? "checkmark.shield" : "tortoise").imageScale(.small).foregroundStyle(Ink.muted)
                .frame(width: 22).accessibilityHidden(true)
            if below {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.name).font(.callout.weight(.medium)).lineLimit(1)
                    Text(about).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(r.name).font(.callout.weight(.medium)).lineLimit(1)
                Text(about).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The card's Tidy button: Cool Head's filled option tile, as the one click at the top of the panel is drawn.
struct TidyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        OptionStyle.OptionTile(configuration: configuration, recommended: true, yours: false)
    }
}
