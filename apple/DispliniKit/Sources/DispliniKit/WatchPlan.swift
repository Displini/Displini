import Foundation

/// What the iPhone tells the Apple Watch: the coming days, ready to show.
///
/// The iPhone keeps the only store. The watch sends back `WatchTick`s, and the iPhone applies them.
public struct WatchPlan: Codable, Hashable, Sendable {
    public struct Item: Codable, Hashable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let emoji: String
        public let colorHex: String
        /// Minutes after midnight, or nil for the whole day.
        public let start: Int?
        public let duration: Int
        public let isImportant: Bool
        /// False for something that only takes place, such as a calendar event or school.
        public let isCheckable: Bool
        public let isDone: Bool

        public init(
            id: String, title: String, emoji: String, colorHex: String, start: Int?, duration: Int,
            isImportant: Bool = false, isCheckable: Bool = true, isDone: Bool = false
        ) {
            self.id = id
            // Long enough for a watch, and it keeps the whole plan small enough to send.
            self.title = String(title.prefix(80))
            self.emoji = emoji
            self.colorHex = colorHex
            self.start = start
            self.duration = duration
            self.isImportant = isImportant
            self.isCheckable = isCheckable
            self.isDone = isDone
        }

        public func isGoingOn(at minute: Int) -> Bool {
            start.map { minute >= $0 && minute < $0 + duration } ?? false
        }
    }

    public struct Day: Codable, Hashable, Sendable {
        /// See `DayKey.string`.
        public let key: String
        public let items: [Item]

        /// Puts the items in the order of the day, with those without a time last.
        public init(_ day: DayKey, items: [Item]) {
            key = day.string
            self.items = items.enumerated().sorted {
                ($0.element.start ?? .max, $0.offset) < ($1.element.start ?? .max, $1.offset)
            }.map(\.element)
        }
    }

    public static let dayCount = 7
    /// Watch Connectivity refuses a message that is larger than 65,536 bytes.
    public static let maximumBytes = 60_000

    public var createdAt: Date
    public var days: [Day]
    /// The accent colour, for a black background.
    public var accentHex: String
    public var usesHaptics: Bool
    /// The newest ticks the iPhone has dealt with, so the watch can forget them.
    public var handledTicks: [UUID]

    public init(createdAt: Date, days: [Day], accentHex: String, usesHaptics: Bool, handledTicks: [UUID]) {
        self.createdAt = createdAt
        self.days = days
        self.accentHex = accentHex
        self.usesHaptics = usesHaptics
        self.handledTicks = handledTicks
    }

    public func items(on day: DayKey) -> [Item]? {
        days.first { $0.key == day.string }?.items
    }

    /// Whether the watch would show the same, whenever each was made.
    public func hasSameContent(as other: WatchPlan) -> Bool {
        var copy = other
        copy.createdAt = createdAt
        return copy == self
    }

    /// Leaves out the last days when the plan would be too large to send.
    public func encoded(maximumBytes: Int = WatchPlan.maximumBytes) throws -> Data {
        var plan = self
        var data = try JSONEncoder().encode(plan)
        while data.count > maximumBytes, plan.days.count > 1 {
            plan.days.removeLast()
            data = try JSONEncoder().encode(plan)
        }
        return data
    }
}

/// Something that was ticked off, or not after all, on the watch.
public struct WatchTick: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let itemID: String
    /// See `DayKey.string`.
    public let day: String
    public let isDone: Bool
    public let date: Date

    public init(id: UUID = UUID(), itemID: String, day: DayKey, isDone: Bool, date: Date) {
        self.id = id
        self.itemID = itemID
        self.day = day.string
        self.isDone = isDone
        self.date = date
    }
}

/// What the watch remembers: the last plan, and its own ticks that are not in a plan yet.
public struct WatchState: Codable, Hashable, Sendable {
    public private(set) var plan: WatchPlan?
    public private(set) var waiting: [WatchTick] = []

    public init(plan: WatchPlan? = nil) { self.plan = plan }

    public func isDone(_ item: WatchPlan.Item, on day: DayKey) -> Bool {
        waiting.last { $0.itemID == item.id && $0.day == day.string }?.isDone ?? item.isDone
    }

    /// Returns the tick to send. A newer one for the same thing takes the place of the one before.
    public mutating func setDone(_ done: Bool, _ item: WatchPlan.Item, on day: DayKey, at date: Date) -> WatchTick {
        let tick = WatchTick(itemID: item.id, day: day, isDone: done, date: date)
        waiting.removeAll { $0.itemID == tick.itemID && $0.day == tick.day }
        waiting.append(tick)
        return tick
    }

    /// Ignores a plan that was overtaken by a newer one on the way.
    public mutating func receive(_ new: WatchPlan) {
        if let plan, new.createdAt < plan.createdAt { return }
        plan = new
        waiting.removeAll { new.handledTicks.contains($0.id) }
    }
}

/// What the iPhone remembers about ticks. They can arrive twice, or after a newer one for the same thing.
public struct TickLedger: Codable, Hashable, Sendable {
    private static let limit = 200
    /// Oldest first.
    private var ticks: [WatchTick] = []

    public init() {}

    public var handled: [UUID] { ticks.map(\.id) }

    /// True when the tick still has to be applied.
    public mutating func accept(_ tick: WatchTick) -> Bool {
        guard !ticks.contains(where: { $0.id == tick.id }) else { return false }
        let isOvertaken = ticks.contains {
            $0.itemID == tick.itemID && $0.day == tick.day && $0.date > tick.date
        }
        ticks.append(tick)
        ticks.removeFirst(max(0, ticks.count - Self.limit))
        return !isOvertaken
    }
}

/// How plans and ticks are packed for Watch Connectivity.
public enum WatchMessage {
    public static let plan = "plan"
    public static let ticks = "ticks"

    public static func plan(in message: [String: Any]) -> WatchPlan? {
        (message[plan] as? Data).flatMap { try? JSONDecoder().decode(WatchPlan.self, from: $0) }
    }

    public static func ticks(in message: [String: Any]) -> [WatchTick] {
        (message[ticks] as? Data).flatMap { try? JSONDecoder().decode([WatchTick].self, from: $0) } ?? []
    }

    public static func message(with waiting: [WatchTick]) -> [String: Any] {
        (try? JSONEncoder().encode(waiting)).map { [ticks: $0] } ?? [:]
    }
}
