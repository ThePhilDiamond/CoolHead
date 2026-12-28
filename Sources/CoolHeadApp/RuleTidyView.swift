import CoolHeadCore
import SwiftUI

/// What a press on the tidy-up card did, kept for the panel session it was pressed in (Watcher.panelSession), so the
/// card stays to say so after its rules have gone, and is gone the next time the panel opens. Keyed "unused" for Tidy
/// and Keep them, and "limit|<rule>" for a limit's two buttons. Each is also said by VoiceOver as it appears, since the
/// button pressed goes with what it replaced.
final class TidyNotes: ObservableObject {
    struct Note: Equatable {
        let text: String
        /// Whether the press did what it says; false when nothing changed (the rules or the limit had changed since).
        var done = true
    }
    static let shared = TidyNotes()
    @Published private var notes: [String: Note] = [:]
    private var session = -1
    func notes(in s: Int) -> [String: Note] { session == s ? notes : [:] }
    func addNote(_ key: String, _ text: String, done: Bool = true, in s: Int) {
        if session != s { session = s; notes = [:] }
        notes[key] = Note(text: text, done: done)
        var said = AttributedString(text)
        said.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(said).post()
    }
}

/// The monthly tidy-up (RuleTidy), as a calm card under the cards: the rules not needed in 30 days, with one button to
/// remove them all and one to keep them; a line for each CPU limit that held something back every day it ran, with
/// Lift the limit and Keep it; and See all rules, every rule with its dates. Never counted with the cards: nothing on
/// it is urgent.
struct RuleTidyCard: View {
    let watcher: Watcher
    let plan: RuleTidy.Plan
    let notes: [String: TidyNotes.Note]
    /// A made-up plan for a screenshot (COOLHEAD_SNAPSHOT_TIDY): its buttons change nothing.
    var madeUp = false
    @State private var allOpen = ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT_TIDY"] == "open"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let now = Date()
        VStack(alignment: .leading, spacing: 10) {
            // what a press did, above anything still offered (a rule needed again since the card was drawn stays)
            if let n = notes["unused"] { note(n) }
            if !plan.unused.isEmpty { unused(now) }
            ForEach(plan.limits) { limit($0, now) }
            ForEach(answeredLimits, id: \.self) { k in if let n = notes[k] { note(n) } }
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
            TidyNotes.shared.addNote("unused", names.isEmpty ? RuleTidy.nothingTidied : RuleTidy.removedMessage(names), done: !names.isEmpty,
                                 in: watcher.panelSession)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").accessibilityHidden(true)
                Text(RuleTidy.button(rules.count)).fontWeight(.semibold)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(TidyButtonStyle())
        .accessibilityHint("Removes " + Fmt.list(rules.map(\.name)) + ". " + RuleTidy.putBackHint(rules))
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(RuleTidy.putBackHint(rules)).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Button("Keep them") {
                if !madeUp { watcher.keepRules() }
                TidyNotes.shared.addNote("unused", RuleTidy.kept, in: watcher.panelSession)
            }
            .panelButton().controlSize(.small)
            .accessibilityLabel("Keep them: " + Fmt.list(rules.map(\.name)))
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
            // the triangle says it's a warning on screen; VoiceOver hears it in words
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Warning: " + RuleTidy.limitLine(l, now: now))
            HStack(spacing: 8) {
                Button("Lift the limit") {
                    let done = madeUp || watcher.liftLimit(rule: l.rule.key, level: l.level)
                    TidyNotes.shared.addNote("limit|" + l.rule.key, done ? RuleTidy.limitLiftedMessage(l.rule.name) : RuleTidy.nothingChangedMessage(l.rule.name),
                                         done: done, in: watcher.panelSession)
                }
                // the words on the button first, so Voice Control's "Click Lift the limit" finds it
                .accessibilityLabel("Lift the limit on \(l.rule.name)")
                Button("Keep it") {
                    let done = madeUp || watcher.keepLimit(rule: l.rule.key, level: l.level)
                    TidyNotes.shared.addNote("limit|" + l.rule.key, done ? RuleTidy.limitKeptMessage(l.rule.name) : RuleTidy.nothingChangedMessage(l.rule.name),
                                         done: done, in: watcher.panelSession)
                }
                .accessibilityLabel("Keep it: \(l.rule.name)'s limit")
            }
            .panelButton().controlSize(.small)
            .padding(.leading, 26)
        }
    }

    /// What a press did: a check when it was done, an i when nothing changed.
    func note(_ n: TidyNotes.Note) -> some View {
        Label {
            Text(n.text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: n.done ? "checkmark.circle" : "info.circle").foregroundStyle(n.done ? Ink.goodText : Ink.muted)
                .accessibilityHidden(true)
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
                    Text(r.name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    Text(about).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(r.name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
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
