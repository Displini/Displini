import Foundation

/// Something with a time, for finding out what can't happen together.
public struct ClashItem: Hashable, Identifiable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Can be done during work.
        case task
        /// Needs the person somewhere else, such as a dentist.
        case appointment
        /// Work or school.
        case work
    }

    public let id: String
    public let title: String
    public let kind: Kind
    /// More than one for work with breaks. In order.
    public let spans: [TimeSpan]

    public init(id: String, title: String, kind: Kind, spans: [TimeSpan]) {
        self.id = id
        self.title = title
        self.kind = kind
        self.spans = spans
    }

    public var start: Int { spans.first?.start ?? 0 }
    public var end: Int { spans.last?.end ?? 0 }

    func overlaps(_ other: ClashItem) -> Bool {
        spans.contains { span in other.spans.contains { span.start < $0.end && $0.start < span.end } }
    }
}

/// Two things that can't both happen.
public struct Clash: Hashable, Identifiable, Sendable {
    /// The one that starts first.
    public let first: ClashItem
    public let second: ClashItem

    /// The same whichever one starts first, so a clash that was accepted stays accepted.
    public var id: String { [first.id, second.id].sorted().joined(separator: "|") }
}

public enum Clashes {
    /// In order of time. Leave out what is done.
    public static func find(in items: [ClashItem]) -> [Clash] {
        let ordered = items.filter { !$0.spans.isEmpty }.sorted { ($0.start, $0.end, $0.id) < ($1.start, $1.end, $1.id) }
        return ordered.indices.flatMap { index in
            ordered[(index + 1)...].compactMap { other in
                clash(ordered[index], other) ? Clash(first: ordered[index], second: other) : nil
            }
        }
    }

    private static func clash(_ one: ClashItem, _ other: ClashItem) -> Bool {
        guard one.overlaps(other) else { return false }
        switch (one.kind, other.kind) {
        case (.work, .work), (.work, .task), (.task, .work): return false
        case (.work, .appointment), (.appointment, .work): return true
        default:
            // The same thing in two calendars.
            return one.title.compare(other.title, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame
        }
    }

    /// Another start on the same day, without a clash. After its own time if there is room, or else before it.
    /// Nil when nothing between `earliest` and `latest` is free.
    public static func freeStart(
        for item: ClashItem, among items: [ClashItem], from earliest: Int, until latest: Int
    ) -> Int? {
        let length = item.end - item.start
        guard length > 0, earliest + length <= latest else { return nil }
        let others = items.filter { $0.id != item.id }
        func isFree(_ start: Int) -> Bool {
            let moved = ClashItem(
                id: item.id, title: item.title, kind: item.kind, spans: [TimeSpan(start: start, end: start + length)]
            )
            return !others.contains { clash(moved, $0) }
        }
        // On a quarter of an hour, like people plan.
        let starts = Array(stride(from: (earliest + 14) / 15 * 15, through: latest - length, by: 15))
        return starts.first { $0 > item.start && isFree($0) } ?? starts.last { $0 < item.start && isFree($0) }
    }

    private static let appointments = [
        "tandarts", "dentist", "mondhygi", "orthodont", "huisarts", "dokter", "doctor", "arts", "ziekenhuis", "hospital",
        "clinic", "kliniek", "fysio", "physio", "therap", "kapper", "hairdresser", "haircut", "barber", "afspraak",
        "appointment", "sollicitatie", "job interview", "bezichtiging", "vlucht", "flight", "begrafenis", "funeral",
        "bruiloft", "wedding", "garage", "gemeente",
    ]
    private static let work = [
        "werk", "work", "shift", "dienst", "kantoor", "office", "vergadering", "meeting", "standup", "stand-up", "school",
        "college", "lecture", "les", "class",
    ]

    /// Whether an event only says that the person is free, such as "Vrije dag".
    public static func isDayOff(title: String) -> Bool {
        starts(["vrije dag", "dag vrij", "day off", "vakantie", "holiday", "vacation"], in: title)
    }

    /// Whether a task needs the person somewhere else. Most tasks can be done at work.
    public static func isAppointment(title: String) -> Bool { starts(appointments, in: title) }

    /// Whether an event in a calendar belongs to work or school, so it doesn't clash with that.
    public static func isWork(title: String, calendar: String) -> Bool {
        !isAppointment(title: title) && (starts(work, in: title) || starts(work, in: calendar))
    }

    /// Whether a word begins like one of these. "les" and other short ones must be the whole word.
    private static func starts(_ beginnings: [String], in text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "-" }.map(String.init)
        let spaced = " " + words.joined(separator: " ") + " "
        return beginnings.contains { beginning in
            beginning.count < 5 && beginning != "werk" && beginning != "work"
                ? spaced.contains(" \(beginning) ") : spaced.contains(" \(beginning)")
        } || words.contains { word in beginnings.contains { $0 == "dienst" && word.hasSuffix($0) } }
    }
}
