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
    /// True for something that can't wait and takes no time, such as medication. It goes above what starts at the same
    /// time, and what is going on stops for it.
    public let isMoment: Bool

    public init(
        id: String,
        start: Int,
        duration: Int,
        createdAt: Date = .distantPast,
        allowsOverlap: Bool = false,
        runsPastMidnight: Bool = false,
        isMoment: Bool = false
    ) {
        self.id = id
        self.start = start
        self.duration = max(0, duration)
        self.createdAt = createdAt
        self.allowsOverlap = allowsOverlap
        self.runsPastMidnight = runsPastMidnight
        self.isMoment = isMoment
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
    /// More than 0 for what goes on after a moment that split it.
    public let piece: Int

    public init(content: Content, start: Int, end: Int, piece: Int = 0) {
        self.content = content
        self.start = start
        self.end = end
        self.piece = piece
    }

    /// The item it shows. Pieces of the same item share it.
    public var itemID: String? {
        if case .item(let id, _) = content { id } else { nil }
    }

    public var id: String {
        switch content {
        case .item(let id, _): piece == 0 ? id : "\(id)#\(piece)"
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

/// The place of a card in a row that it shares.
public struct CardSpot: Hashable, Sendable {
    public let top: Double
    public let height: Double
}

/// What overlaps in time and shares one row of the timeline, side by side.
public struct TimelineGroup: Identifiable, Hashable, Sendable {
    /// The first of them, but until the last one ends.
    public let row: TimelineRow
    /// What starts first is on the left. Things in one column follow each other. Most rows have only one thing.
    public let columns: [[TimelineRow]]

    public var id: String { row.id }
    public var members: [TimelineRow] { columns.flatMap(\.self) }
    public var isShared: Bool { members.count > 1 }

    public init(row: TimelineRow, columns: [[TimelineRow]]) {
        self.row = row
        self.columns = columns
    }
}

public enum Timeline {
    public static let minutesPerDay = 24 * 60
    public static let minimumFreeTime = 60

    /// Orders a day and fills the time between its items, so the rows follow each other without holes.
    ///
    /// `sleep` is past `minutesPerDay` for someone who goes to bed after midnight.
    public static func rows(for items: [TimelineItem], wake: Int? = nil, sleep: Int? = nil) -> [TimelineRow] {
        let sorted = pieces(of: items)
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
        for piece in sorted {
            let item = piece.item
            if let minute = pendingWake, minute <= piece.start {
                mark(.wake, at: minute)
                pendingWake = nil
            }
            // Medication at bedtime comes before going to sleep.
            if let minute = pendingSleep, minute < piece.start || (minute == piece.start && !item.isMoment) {
                mark(.sleep, at: minute)
                pendingSleep = nil
            }
            fillGap(until: piece.start)
            let overlaps = !item.allowsOverlap && !item.isMoment && piece.start < takenUntil
            rows.append(TimelineRow(
                content: .item(id: item.id, overlapsEarlier: overlaps),
                start: piece.start,
                end: piece.end,
                piece: piece.number
            ))
            busyUntil = max(busyUntil ?? 0, piece.end)
            if !item.allowsOverlap, !item.isMoment { takenUntil = max(takenUntil, piece.end) }
        }
        if let minute = pendingWake { mark(.wake, at: minute) }
        if let minute = pendingSleep { mark(.sleep, at: minute) }
        return rows
    }

    /// In the order of the day, with everything split at the moments it goes through.
    private static func pieces(of items: [TimelineItem]) -> [(item: TimelineItem, start: Int, end: Int, number: Int)] {
        let moments = Set(items.filter(\.isMoment).map(\.start)).sorted()
        return items.flatMap { item in
            if item.isMoment { return [(item: item, start: item.start, end: item.start, number: 0)] }
            let cuts = [item.start] + moments.filter { $0 > item.start && $0 < item.end } + [item.end]
            return (0..<cuts.count - 1).map { (item: item, start: cuts[$0], end: cuts[$0 + 1], number: $0) }
        }
        .sorted { a, b in
            if a.start != b.start { return a.start < b.start }
            if a.item.isMoment != b.item.isMoment { return a.item.isMoment }
            // What was going on already stays on the left.
            return (a.item.start, a.item.createdAt, a.item.id) < (b.item.start, b.item.createdAt, b.item.id)
        }
    }

    /// Puts items whose times overlap in one row, also when only something between them overlaps both.
    ///
    /// `parent` tells what an item belongs to, such as the work day a break is in. They stay in one column. `isMoment`
    /// tells what always has a row of its own.
    public static func groups(
        _ rows: [TimelineRow],
        parent: (String) -> String? = { _ in nil },
        isMoment: (String) -> Bool = { _ in false }
    ) -> [TimelineGroup] {
        func isAlone(_ row: TimelineRow) -> Bool { row.itemID.map { isMoment($0) } ?? true }
        var clusters: [(rows: [TimelineRow], end: Int)] = []
        for row in rows {
            if !isAlone(row), let last = clusters.last, let first = last.rows.first, !isAlone(first),
               row.start < last.end || row.start == first.start {
                clusters[clusters.count - 1] = (last.rows + [row], max(last.end, row.end))
            } else {
                clusters.append(([row], row.end))
            }
        }
        return clusters.flatMap { group($0.rows, parent: parent) }
    }

    private static func group(_ rows: [TimelineRow], parent: (String) -> String?) -> [TimelineGroup] {
        guard let first = rows.first else { return [] }

        var columns = [[first]]
        for row in rows.dropFirst() {
            var member = row
            // For the same start, sharing the row already says enough. Only something earlier still counts.
            if row.start == first.start, case .item(_, let overlaps) = first.content, let id = row.itemID {
                member = TimelineRow(
                    content: .item(id: id, overlapsEarlier: overlaps), start: row.start, end: row.end, piece: row.piece
                )
            }
            columns = place(member, in: columns, under: row.itemID.flatMap(parent))
        }
        if columns.count > 1 {
            let end = rows.map(\.end).max() ?? first.end
            return [TimelineGroup(
                row: TimelineRow(content: first.content, start: first.start, end: end, piece: first.piece),
                columns: columns
            )]
        }
        // Nothing stands next to each other, so each keeps its own row.
        return columns[0].map { TimelineGroup(row: $0, columns: [[$0]]) }
    }

    /// Below what it belongs to, or else in the first column that is free by then.
    private static func place(
        _ row: TimelineRow, in columns: [[TimelineRow]], under parent: String?
    ) -> [[TimelineRow]] {
        let isFree = { (column: [TimelineRow]) in
            // Something without a length still takes its place.
            column.allSatisfy { max($0.end, $0.start + 1) <= row.start }
        }
        let home = parent.flatMap { parent in columns.firstIndex { $0.contains { $0.itemID == parent } } }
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

    /// Where cards that share a row go, so each starts at its own time and ends when it ends. The same time is at the
    /// same height in every column.
    ///
    /// `heights` is the least each card needs for its texts. The row grows where a short one needs more room. Each card
    /// leaves `spacing` free below it.
    public static func spots(
        for columns: [[TimelineRow]], heights: [[Double]], minHeight: Double = 0, spacing: Double = 0
    ) -> [[CardSpot]] {
        let spans = columns.map { column in
            var free = Int.min
            return column.indices.map { index in
                let start = max(column[index].start, free)
                // Something without a length still takes its place.
                var end = max(column[index].end, start + 1)
                if index + 1 < column.count { end = min(end, max(column[index + 1].start, start + 1)) }
                free = end
                return (start: start, end: end)
            }
        }
        let minutes = Set(spans.joined().flatMap { [$0.start, $0.end] }).sorted()
        var tops: [Int: Double] = [:]
        for (index, minute) in minutes.enumerated() {
            var top = 0.0
            if index > 0 {
                let earlier = minutes[index - 1]
                top = tops[earlier, default: 0] + min(120, Double(minute - earlier) * 0.6)
            }
            for (column, spans) in spans.enumerated() {
                for (row, span) in spans.enumerated() where span.end == minute {
                    let least = max(heights[column][row], height(forDuration: span.end - span.start) - spacing)
                    top = max(top, tops[span.start, default: 0] + least + spacing)
                }
            }
            if index == minutes.count - 1 { top = max(top, minHeight + spacing) }
            tops[minute] = top
        }
        return spans.map { column in
            column.map { span in
                let top = tops[span.start, default: 0]
                return CardSpot(top: top, height: tops[span.end, default: 0] - top - spacing)
            }
        }
    }

    /// The height of a time between known ones, such as the time now next to cards that share a row.
    public static func height(at minute: Int, between marks: [Int: Double]) -> Double {
        let known = marks.sorted { $0.key < $1.key }
        guard let next = known.first(where: { $0.key >= minute }) else { return known.last?.value ?? 0 }
        guard let last = known.last(where: { $0.key <= minute }), last.key < next.key else { return next.value }
        return last.value + (next.value - last.value) * Double(minute - last.key) / Double(next.key - last.key)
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
