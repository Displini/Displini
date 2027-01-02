import Foundation

/// Something saved with the Share button of another app, on its way to the planner.
public struct SharedItem: Codable, Hashable, Identifiable, Sendable {
    /// Also the id of the task it becomes, so that it can't be added twice.
    public let id: UUID
    public let createdAt: Date
    public let title: String
    public let notes: String
    /// See `PlannerTask.dayString`.
    public let day: String

    public init(id: UUID = UUID(), createdAt: Date = Date(), title: String, notes: String, day: DayKey?) {
        self.id = id
        self.createdAt = createdAt
        self.title = title
        self.notes = notes
        self.day = day?.string ?? ""
    }

    /// A task for a whole day, or a reminder when no day was chosen.
    public var task: PlannerTask {
        let task = PlannerTask(title: title, day: DayKey(day))
        task.id = id
        task.createdAt = createdAt
        task.notes = notes
        return task
    }
}

/// What to fill in for something that another app shares.
public struct SharedDraft: Hashable, Sendable {
    private static let longestTitle = 120
    private static let longestNotes = 4000

    public var title: String
    public var notes: String

    /// `text` is a selection, a message, or the title of a web page. `link` is the page itself.
    public init(text: String, link: URL?) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Many apps put the link in the text.
        let address = link?.absoluteString ?? WebLink.first(in: text)?.absoluteString
        var words = text
        if let address { words = words.replacingOccurrences(of: address, with: "") }
        words = words.trimmingCharacters(in: .whitespacesAndNewlines)

        let firstLine = words.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        title = firstLine
        if firstLine.count > Self.longestTitle {
            let start = firstLine.prefix(Self.longestTitle)
            title = (start.lastIndex(of: " ").map { String(start[..<$0]) } ?? String(start)) + "…"
        }
        if title.isEmpty, let address { title = WebLink.name(of: address) }
        // The title already says it all when there is one short line.
        let rest = words == title ? "" : String(words.prefix(Self.longestNotes))
        notes = [rest, address ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

public enum WebLink {
    /// The first web address in a text.
    public static func first(in text: String) -> URL? {
        guard let found = text.range(of: #"https?://[^\s<>"]+"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        // The end of a sentence is not part of the address.
        var address = String(text[found])
        while let last = address.last, ".,;:!?'”’".contains(last) || (last == ")" && !address.contains("(")) { address.removeLast() }
        return URL(string: address)
    }

    /// "example.com" for "https://www.example.com/page".
    public static func name(of address: String) -> String {
        guard let host = URLComponents(string: address)?.host else { return address }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
