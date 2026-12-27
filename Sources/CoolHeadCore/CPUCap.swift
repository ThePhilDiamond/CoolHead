import AppKit

/// The slider's stops for something running cooler (notes/cpu-cap.md): Cooler, which is Run it cooler, and Full speed,
/// which is neither. Another build's unit can add CPU limits before them (`EditionUnit.limits`): stops that hold an app
/// or job to a fixed amount of CPU time while you aren't using it, with a limiter to do it (`EditionUnit.makeLimiter`).
/// The free build adds none, so its slider has the two stops.
///
/// A level is kept by its stored name alone (on a rule, and on a line carried across a restart), so a name this build
/// doesn't know stays stored and means only running cooler here, and a build that knows it finds it again.
public enum CPUCap {
    /// A stop on the slider, by its stored name. Cooler and Full speed are here; any other is a unit's (`Limit`).
    public struct Level: Hashable, Sendable, CustomStringConvertible {
        public let rawValue: String
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let cooler = Level("cooler"), full = Level("full")

        /// A level as stored, if this build knows it: Cooler, Full speed, or a unit's limit by its name or one it once
        /// stored (`Limit.stored`).
        public init?(stored: String) {
            if stored == Level.cooler.rawValue || stored == Level.full.rawValue { self.init(stored); return }
            guard let l = CPUCap.limits.first(where: { $0.level.rawValue == stored || $0.stored.contains(stored) }) else { return nil }
            self = l.level
        }

        /// The unit's limit this stands for; nil for Cooler, Full speed, and a name this build doesn't know.
        public var limit: Limit? { CPUCap.limits.first { $0.level == self } }

        public var name: String {
            switch self {
            case .cooler: return "Cooler"
            case .full: return "Full speed"
            default: return limit?.name ?? rawValue
            }
        }

        /// How many cores' worth of CPU time it may use, as Activity Monitor counts it (1 is 100%); nil for no limit.
        public var cores: Double? { limit?.cores }

        /// What this level does, under the gauge. `now` is what it uses now, before any limit, when that's known (on a
        /// card offering a limit), so a limit's words can compare; nil says only what the level allows.
        public func line(now: Double?, app: Bool) -> String { name + ": " + effect(now: now, app: app) }

        /// The same without its name.
        public func effect(now: Double?, app: Bool) -> String {
            switch self {
            case .cooler: return "no limit; it runs on the efficiency cores, a little slower and cooler."
            case .full: return "back to normal, with nothing slowing it."
            default: return limit?.effect(now, app) ?? "no limit; it runs on the efficiency cores, a little slower and cooler."
            }
        }

        public var description: String { rawValue }
    }

    /// A CPU limit a unit adds to the slider: its stop, and its words.
    public struct Limit {
        public let level: Level
        /// Its name under the slider: "Slow and steady".
        public let name: String
        /// The CPU time it allows, in cores (1 is 100% in Activity Monitor).
        public let cores: Double
        /// The end of a sentence: "is running slow and steady".
        public let phrase: String
        /// The amount, for a sentence about what a rule held: "half of one core".
        public let amount: String
        /// Names an earlier version stored for the same limit.
        public let stored: [String]
        /// What it does, under the gauge, from what it uses now (when known) and whether it is an app.
        public let effect: (Double?, Bool) -> String

        public init(level: Level, name: String, cores: Double, phrase: String, amount: String, stored: [String] = [],
                    effect: @escaping (Double?, Bool) -> String) {
            self.level = level; self.name = name; self.cores = cores; self.phrase = phrase; self.amount = amount
            self.stored = stored; self.effect = effect
        }
    }

    /// The units' limits, slowest first: none in the free build.
    public static var limits: [Limit] { Units.limits }

    /// The stops on every slider, slowest first, the same for everything, so each sits in the same place on a card and on
    /// a Managed line: the units' limits, then Cooler and Full speed.
    public static var levels: [Level] { limits.map(\.level) + [.cooler, .full] }

    /// The slider over the levels: macOS's own, not continuous, so it reports once, where it's let go, and never the
    /// stops a drag passes (25 November 2026: a drag from Slow and steady to Full speed applied each stop it passed, and
    /// passing Cooler cleared a rule's level). A click reports where it lands; a key or VoiceOver step reports at once.
    /// Not SwiftUI's Slider: during a drag macOS doesn't let SwiftUI redraw, and says the drag ended before its last
    /// move, so a drag back to where it started could still apply a stop it passed (an independent review's replay).
    public final class Slider: NSSlider {
        /// True while the mouse is down on it, so a redraw doesn't move the thumb back under the pointer.
        public private(set) var tracking = false
        /// The stop under the thumb as the mouse went down: a release there didn't move it, so it isn't a change.
        public private(set) var grabbed: Int?
        /// The level it stands for, from the page: where the thumb rests whenever it isn't held.
        public private(set) var level = 0
        public static func make(levels: Int, at stop: Int) -> Slider {
            let s = Slider(value: Double(stop), minValue: 0, maxValue: Double(max(levels - 1, 1)), target: nil, action: nil)
            s.numberOfTickMarks = levels
            s.allowsTickMarkValuesOnly = true
            s.isContinuous = false
            return s
        }
        /// The stop it reports, from where it was let go.
        public var stop: Int { min(max(Int(doubleValue.rounded()), 0), numberOfTickMarks - 1) }
        /// The page's level: the thumb goes there at once unless it's held (then it stays under the pointer).
        public func show(_ stop: Int) {
            level = stop
            if !tracking, self.stop != stop { doubleValue = Double(stop) }
        }
        /// After each release, the thumb goes back to the page's level on the next turn of the main queue: where a pick
        /// took, the page has moved the level there by then; where it didn't (an app that quit, a failure, or a release
        /// that applies nothing), the thumb doesn't stay on a stop that isn't so, whether or not the page redraws
        /// (an independent review: the same message twice didn't redraw, and left it there).
        public func settle() { DispatchQueue.main.async { [weak self] in self?.putBack() } }
        public func putBack() { show(level) }
        /// What to apply from the action it just sent, or nil: nothing where it's let go on its level or where it was
        /// grabbed (a release that didn't move it, even if the level changed meanwhile).
        public var toApply: Int? { Slider.apply(released: stop, grabbed: grabbed, level: level) }
        public static func apply(released: Int, grabbed: Int?, level: Int) -> Int? {
            released == level || released == grabbed ? nil : released
        }
        override public func mouseDown(with event: NSEvent) {
            grabbed = stop
            tracking = true
            defer { tracking = false; grabbed = nil }
            super.mouseDown(with: event)  // macOS tracks the drag here, then sends the action once
        }
    }

    /// What the gauge on a card shows: the levels, where it is now, and the one recommended.
    public struct Offer: Equatable {
        public var levels: [Level]
        public var current: Level
        public var suggested: Level
        /// Cores it uses now, before any limit, for the words; nil once limited or where it isn't known.
        public var now: Double?
        public var app: Bool
        public init(levels: [Level] = CPUCap.levels, current: Level, suggested: Level, now: Double?, app: Bool) {
            self.levels = levels; self.current = current; self.suggested = suggested; self.now = now; self.app = app
        }
    }

    /// A level as the end of a sentence: "Huddle is running cooler".
    public static func phrase(_ l: Level) -> String {
        switch l {
        case .cooler: return "is running cooler"
        case .full: return "is at full speed"
        default: return l.limit?.phrase ?? "is running cooler"
        }
    }
}

extension Card {
    /// This card for something Run it cooler is already slowing, without a rule: as a unit leaves it (one with CPU
    /// limits offers one here), else as it is.
    public func runningCooler(_ about: RunningCooler) -> Card { Units.runningCooler(self, about) ?? self }
}

/// Something Run it cooler is already slowing, without a rule, as its card is made (see `Card.runningCooler`).
public struct RunningCooler {
    public let subject: String
    public let app: Bool
    /// When it started running cooler.
    public let since: Date
    /// The limit on it, if any.
    public let level: CPUCap.Level?
    /// What it uses now, in cores.
    public let cores: Double
    public let now: Date
    /// Its program, its Trust key, and whether it is a virtual machine, for a unit that leaves some alone.
    public let path: String?
    public let trustKey: String?
    public let virtualMachine: Bool

    public init(subject: String, app: Bool, since: Date, level: CPUCap.Level?, cores: Double, now: Date,
                path: String? = nil, trustKey: String? = nil, virtualMachine: Bool = false) {
        self.subject = subject; self.app = app; self.since = since; self.level = level; self.cores = cores; self.now = now
        self.path = path; self.trustKey = trustKey; self.virtualMachine = virtualMachine
    }
}
