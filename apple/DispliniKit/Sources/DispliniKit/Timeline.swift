import Foundation

/// The part of a task that decides where it goes on the timeline.
public struct TimelineItem: Hashable, Sendable {
    public let id: UUID
    /// Minutes after midnight.
    public let start: Int
    public let duration: Int
    /// Decides the order of tasks at the same time.
    public let createdAt: Date

    public init(id: UUID, start: Int, duration: Int, createdAt: Date = .distantPast) {
        self.id = id
        self.start = start
        self.duration = max(0, duration)
        self.createdAt = createdAt
    }

    /// A task stops at midnight, because a day's timeline does.
    public var end: Int { min(start + duration, Timeline.minutesPerDay) }
}

public struct TimelineRow: Identifiable, Hashable, Sendable {
    public enum Content: Hashable, Sendable {
        case task(id: UUID, overlapsEarlier: Bool)
        case freeTime
    }

    public let content: Content
    public let start: Int
    public let end: Int

    public var id: String {
        switch content {
        case .task(let id, _): id.uuidString
        case .freeTime: "free-\(start)"
        }
    }
}

public enum Timeline {
    public static let minutesPerDay = 24 * 60
    /// Shorter gaps are left out, so the day does not fill up with small breaks.
    public static let minimumFreeTime = 60

    /// Orders a day's tasks and puts the free time between them.
    public static func rows(for items: [TimelineItem]) -> [TimelineRow] {
        let sorted = items.sorted {
            ($0.start, $0.createdAt, $0.id.uuidString) < ($1.start, $1.createdAt, $1.id.uuidString)
        }
        var rows: [TimelineRow] = []
        var busyUntil: Int?

        for item in sorted {
            if let busyUntil, item.start - busyUntil >= minimumFreeTime {
                rows.append(TimelineRow(content: .freeTime, start: busyUntil, end: item.start))
            }
            let overlaps = busyUntil.map { item.start < $0 } ?? false
            rows.append(TimelineRow(
                content: .task(id: item.id, overlapsEarlier: overlaps),
                start: item.start,
                end: item.end
            ))
            busyUntil = max(busyUntil ?? 0, item.end)
        }
        return rows
    }

    /// The first start at or after `earliest` that leaves room for a task.
    ///
    /// Returns `earliest` when the rest of the day is full.
    public static func firstFreeStart(from earliest: Int, duration: Int, among items: [TimelineItem]) -> Int {
        var candidate = earliest
        for item in items.sorted(by: { $0.start < $1.start }) where item.end > candidate {
            if item.start >= candidate + duration { break }
            candidate = item.end
        }
        return candidate + duration <= minutesPerDay ? candidate : earliest
    }

    /// Longer tasks look longer, up to a limit that keeps the day scannable.
    public static func height(forDuration minutes: Int) -> Double {
        switch minutes {
        case ...60: 72
        case ...120: 104
        case ...180: 136
        default: 168
        }
    }

    /// How much of a row has passed, from 0 to 1.
    public static func progress(of row: TimelineRow, at minute: Int) -> Double {
        guard row.end > row.start else { return minute >= row.start ? 1 : 0 }
        let fraction = Double(minute - row.start) / Double(row.end - row.start)
        return min(1, max(0, fraction))
    }
}
