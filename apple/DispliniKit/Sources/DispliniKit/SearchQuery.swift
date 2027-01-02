import Foundation

/// What someone typed in Search. Every word has to be found, in any order, whatever the capitals and accents.
public struct SearchQuery: Equatable, Sendable {
    public let words: [String]

    public init(_ text: String) {
        words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    public var isEmpty: Bool { words.isEmpty }

    /// The words can be spread over the texts, such as one in the title and one in the notes.
    public func matches(_ texts: [String]) -> Bool {
        !isEmpty && words.allSatisfy { word in texts.contains { $0.localizedStandardContains(word) } }
    }

    /// For a few fixed names, where "ood" should not find "Food".
    public func startsWords(of text: String) -> Bool {
        guard !isEmpty else { return false }
        let known = text.split(whereSeparator: \.isWhitespace)
        return words.allSatisfy { word in
            known.contains { $0.range(of: word, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// The part of a text around the first word that is found in it, on one line. Nil when it has none of them.
    public func excerpt(of text: String, around: Int = 30) -> String? {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let match = words.lazy.compactMap({ line.localizedStandardRange(of: $0) }).first else { return nil }
        var start = line.index(match.lowerBound, offsetBy: -around, limitedBy: line.startIndex) ?? line.startIndex
        var end = line.index(match.upperBound, offsetBy: around, limitedBy: line.endIndex) ?? line.endIndex
        // Whole words only.
        if start > line.startIndex {
            start = line[start..<match.lowerBound].firstIndex(of: " ").map { line.index(after: $0) } ?? match.lowerBound
        }
        if end < line.endIndex {
            end = line[match.upperBound..<end].lastIndex(of: " ") ?? match.upperBound
        }
        return (start > line.startIndex ? "…" : "") + line[start..<end] + (end < line.endIndex ? "…" : "")
    }
}

extension PlannerTask {
    /// The day to show a task on: its own, or for a repeating one the next time. One that has ended shows its last time.
    public func searchDay(today: DayKey) -> DayKey? {
        guard repeatRule != nil, let schedule else { return day }
        let next = (0...366).lazy.map { today.adding(days: $0) }.first(where: schedule.occurs)
        if let next { return next }
        let last = min(schedule.end ?? today, today)
        return (0...366).lazy.map { last.adding(days: -$0) }.first(where: schedule.occurs) ?? day
    }
}
