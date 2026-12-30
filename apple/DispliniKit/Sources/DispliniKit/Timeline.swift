import Foundation

/// The part of a task or calendar event that decides where it goes on the timeline.
public struct TimelineItem: Hashable, Sendable {
    public let id: String
    /// Minutes after midnight.
    public let start: Int
    public let duration: Int
    /// Decides the order of tasks at the same time.
    public let createdAt: Date
    /// True for something other things can happen during, such as a work day.
    public let allowsOverlap: Bool
    /// True for something that belongs to the evening, also when that lasts past midnight.
    public let runsPastMidnight: Bool

    public init(
        id: String,
        start: Int,
        duration: Int,
        createdAt: Date = .distantPast,
        allowsOverlap: Bool = false,
        runsPastMidnight: Bool = false
    ) {
        self.id = id
        self.start = start
        self.duration = max(0, duration)
        self.createdAt = createdAt
        self.allowsOverlap = allowsOverlap
        self.runsPastMidnight = runsPastMidnight
    }

    /// A task stops at midnight. Only the way to bed goes on.
    public var end: Int {
        runsPastMidnight ? start + duration : min(start + duration, Timeline.minutesPerDay)
    }
}

public struct TimelineRow: Identifiable, Hashable, Sendable {
    public enum Content: Hashable, Sendable {
        case item(id: String, overlapsEarlier: Bool)
        /// Long enough to plan something in.
        case freeTime
        case shortBreak
        case wake
        case sleep
    }

    public let content: Content
    public let start: Int
    public let end: Int

    public var id: String {
        switch content {
        case .item(let id, _): id
        case .freeTime, .shortBreak: "gap-\(start)"
        case .wake: "wake"
        case .sleep: "sleep"
        }
    }
}

/// Where an item goes when several share the same time side by side.
public struct TimelineLane: Hashable, Sendable {
    public let index: Int
    /// How many lanes there are at that time.
    public let count: Int
}

/// What overlaps in time and shares one row of the timeline, side by side.
public struct TimelineGroup: Identifiable, Hashable, Sendable {
    /// The first of them, but until the last one ends.
    public let row: TimelineRow
    /// What starts first is on the left. Things in one column follow each other. Most rows have only one thing.
    public let columns: [[TimelineRow]]
    /// Short things during the rest, such as taking medication. They are a dot on the line instead of a column.
    public let marks: [TimelineRow]

    public var id: String { row.id }
    public var members: [TimelineRow] { columns.flatMap(\.self) }
    public var isShared: Bool { members.count > 1 }

    public init(row: TimelineRow, columns: [[TimelineRow]], marks: [TimelineRow] = []) {
        self.row = row
        self.columns = columns
        self.marks = marks
    }
}

public enum Timeline {
    public static let minutesPerDay = 24 * 60
    public static let minimumFreeTime = 60

    /// Orders a day and fills the time between its items, so the rows follow each other without holes.
    ///
    /// `sleep` is past `minutesPerDay` for someone who goes to bed after midnight.
    public static func rows(for items: [TimelineItem], wake: Int? = nil, sleep: Int? = nil) -> [TimelineRow] {
        let sorted = items.sorted {
            ($0.start, $0.createdAt, $0.id) < ($1.start, $1.createdAt, $1.id)
        }
        var rows: [TimelineRow] = []
        var busyUntil: Int?
        /// Like `busyUntil`, for items that can't share their time.
        var takenUntil = 0

        func fillGap(until minute: Int) {
            guard let from = busyUntil, minute > from else { return }
            let content: TimelineRow.Content = minute - from >= minimumFreeTime ? .freeTime : .shortBreak
            rows.append(TimelineRow(content: content, start: from, end: minute))
        }
        func mark(_ content: TimelineRow.Content, at minute: Int) {
            fillGap(until: minute)
            rows.append(TimelineRow(content: content, start: minute, end: minute))
            busyUntil = max(busyUntil ?? minute, minute)
        }

        var pendingWake = wake
        var pendingSleep = sleep
        for item in sorted {
            if let minute = pendingWake, minute <= item.start {
                mark(.wake, at: minute)
                pendingWake = nil
            }
            if let minute = pendingSleep, minute <= item.start {
                mark(.sleep, at: minute)
                pendingSleep = nil
            }
            fillGap(until: item.start)
            let overlaps = !item.allowsOverlap && item.start < takenUntil
            rows.append(TimelineRow(
                content: .item(id: item.id, overlapsEarlier: overlaps),
                start: item.start,
                end: item.end
            ))
            busyUntil = max(busyUntil ?? 0, item.end)
            if !item.allowsOverlap { takenUntil = max(takenUntil, item.end) }
        }
        if let minute = pendingWake { mark(.wake, at: minute) }
        if let minute = pendingSleep { mark(.sleep, at: minute) }
        return rows
    }

    /// Puts items whose times overlap in one row, also when only something between them overlaps both.
    ///
    /// `parent` tells what an item belongs to, such as the work day a break is in. They stay in one column. `isMark`
    /// tells what is too short for a column of its own next to something else.
    public static func groups(
        _ rows: [TimelineRow],
        parent: (String) -> String? = { _ in nil },
        isMark: (String) -> Bool = { _ in false }
    ) -> [TimelineGroup] {
        var clusters: [(rows: [TimelineRow], end: Int)] = []
        for row in rows {
            if case .item = row.content, let last = clusters.last, let first = last.rows.first, case .item = first.content,
               row.start < last.end || row.start == first.start {
                clusters[clusters.count - 1] = (last.rows + [row], max(last.end, row.end))
            } else {
                clusters.append(([row], row.end))
            }
        }
        return clusters.flatMap { group($0.rows, parent: parent, isMark: isMark) }
    }

    private static func group(
        _ rows: [TimelineRow], parent: (String) -> String?, isMark: (String) -> Bool
    ) -> [TimelineGroup] {
        let marks = rows.filter { isMark($0.id) }
        let others = rows.filter { !isMark($0.id) }
        guard let first = others.first else { return rows.map { TimelineGroup(row: $0, columns: [[$0]]) } }

        var columns = [[first]]
        for row in others.dropFirst() {
            var member = row
            // For the same start, sharing the row already says enough. Only something earlier still counts.
            if row.start == first.start, case .item(_, let overlaps) = first.content {
                member = TimelineRow(
                    content: .item(id: row.id, overlapsEarlier: overlaps), start: row.start, end: row.end
                )
            }
            columns = place(member, in: columns, under: parent(row.id))
        }
        if columns.count > 1 {
            let end = others.map(\.end).max() ?? first.end
            return [TimelineGroup(
                row: TimelineRow(content: first.content, start: first.start, end: end), columns: columns, marks: marks
            )]
        }
        // Nothing stands next to each other, so each keeps its own row, with what happens during it.
        return columns[0].enumerated().map { index, row in
            let next = index + 1 < columns[0].count ? columns[0][index + 1].start : Int.max
            return TimelineGroup(
                row: row, columns: [[row]],
                marks: marks.filter { (index == 0 || $0.start >= row.start) && $0.start < next }
            )
        }
    }

    /// Below what it belongs to, or else in the first column that is free by then.
    private static func place(
        _ row: TimelineRow, in columns: [[TimelineRow]], under parent: String?
    ) -> [[TimelineRow]] {
        let isFree = { (column: [TimelineRow]) in
            // Something without a length still takes its place.
            column.allSatisfy { max($0.end, $0.start + 1) <= row.start }
        }
        let home = parent.flatMap { parent in columns.firstIndex { $0.contains { $0.id == parent } } }
        guard let index = home ?? columns.firstIndex(where: isFree) else { return columns + [[row]] }
        var columns = columns
        columns[index].append(row)
        return columns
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

    /// Divides items that overlap over lanes, by id. Items that allow overlap lie behind the rest, so they get none.
    public static func lanes(for items: [TimelineItem]) -> [String: TimelineLane] {
        var lanes: [String: TimelineLane] = [:]
        // Items that overlap directly or through another item.
        var group: [(id: String, lane: Int)] = []
        var laneEnds: [Int] = []

        func closeGroup() {
            for member in group { lanes[member.id] = TimelineLane(index: member.lane, count: laneEnds.count) }
            group = []
            laneEnds = []
        }

        let sorted = items.filter { !$0.allowsOverlap }.sorted {
            ($0.start, $0.createdAt, $0.id) < ($1.start, $1.createdAt, $1.id)
        }
        for item in sorted {
            if laneEnds.allSatisfy({ $0 <= item.start }) { closeGroup() }
            let lane = laneEnds.firstIndex { $0 <= item.start } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(item.end) } else { laneEnds[lane] = item.end }
            group.append((item.id, lane))
        }
        closeGroup()
        return lanes
    }

    /// Dragging moves a task in steps of this many minutes.
    public static let dragStep = 15

    /// The start of a task that was dragged `minutes` later, or earlier when negative, on a quarter of an hour.
    ///
    /// Close to where it came from it keeps its old time, so a drag can be undone by going back.
    public static func draggedStart(from original: Int, movedBy minutes: Double) -> Int {
        guard abs(minutes) >= Double(dragStep) / 2 else { return original }
        let step = Int(((Double(original) + minutes) / Double(dragStep)).rounded())
        return min(max(0, step * dragStep), minutesPerDay - dragStep)
    }

    /// The next or previous quarter of an hour, for someone who can't drag.
    public static func stepped(_ start: Int, later: Bool) -> Int {
        let step = later ? start / dragStep + 1 : (start + dragStep - 1) / dragStep - 1
        return min(max(0, step * dragStep), minutesPerDay - dragStep)
    }

    /// Longer tasks look longer, up to a limit that keeps the day scannable.
    public static func height(forDuration minutes: Int) -> Double {
        min(200, max(76, 40 + Double(minutes) * 0.75))
    }

    /// Longer gaps look longer too, but take less room than tasks.
    public static func height(forGap minutes: Int) -> Double {
        min(120, max(28, Double(minutes) * 0.6))
    }

    /// How much of a row has passed, from 0 to 1.
    public static func progress(of row: TimelineRow, at minute: Int) -> Double {
        guard row.end > row.start else { return minute >= row.start ? 1 : 0 }
        let fraction = Double(minute - row.start) / Double(row.end - row.start)
        return min(1, max(0, fraction))
    }

    /// The time between the breaks of something that starts and ends at these minutes. Breaks outside it don't count.
    public static func parts(from start: Int, to end: Int, breaks: [TimeSpan]) -> [TimeSpan] {
        var parts: [TimeSpan] = []
        var from = start
        for pause in breaks.sorted(by: { $0.start < $1.start })
        where pause.end > pause.start && pause.start >= from && pause.end <= end {
            if pause.start > from { parts.append(TimeSpan(start: from, end: pause.start)) }
            from = pause.end
        }
        if end > from { parts.append(TimeSpan(start: from, end: end)) }
        return parts
    }

    /// How far the day's line has come at `minute`, for all rows together.
    ///
    /// Rows can overlap, so several can be going on at once. The line still has one end: everything above it is
    /// full and everything below it is empty.
    public static func line(through rows: [TimelineRow], at minute: Int) -> TimelineLine {
        let isMoving = rows.contains { $0.start <= minute && $0.end > minute }
        // Waking up and going to bed take no time, so the line can't end there while something is going on.
        let index = rows.lastIndex { $0.start <= minute && (!isMoving || $0.end > $0.start) }
        guard let index else { return TimelineLine(index: -1, progress: 0, isMoving: false) }
        return TimelineLine(index: index, progress: progress(of: rows[index], at: minute), isMoving: isMoving)
    }
}

/// Where the filled part of the day's line ends.
public struct TimelineLine: Hashable, Sendable {
    /// The row it ends in, or -1 before the first one.
    public let index: Int
    /// How much of that row it fills, from 0 to 1.
    public let progress: Double
    /// False when nothing is going on, such as at night.
    public let isMoving: Bool

    public init(index: Int, progress: Double, isMoving: Bool) {
        self.index = index
        self.progress = progress
        self.isMoving = isMoving
    }

    public func fill(ofRow row: Int) -> Double {
        row == index ? progress : row < index ? 1 : 0
    }

    /// The same, but empty where something was missed. The line never goes past the time now, also not for something
    /// later that is already done.
    public func fill(ofRow row: Int, isMissed: Bool) -> Double {
        isMissed ? 0 : fill(ofRow: row)
    }
}
