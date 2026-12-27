import Foundation

/// A connection to a mail server that carries bytes both ways.
public protocol MailTransport: Sendable {
    func send(_ data: Data) async throws
    /// Waits for more bytes. Empty means that the server closed the connection.
    func receive() async throws -> Data
    func close()
}

/// Reads an inbox over IMAP. It opens the inbox read-only and never marks, moves or deletes anything.
public actor IMAPClient {
    public struct Message: Sendable {
        public let id: Int
        public let received: Date
        public let content: MailMessage
    }

    public struct Inbox: Sendable {
        /// Message ids start over when this changes.
        public let validity: Int
    }

    /// Enough for the text and an invitation, without downloading photos.
    private static let messageLimit = 300_000
    private static let answerLimit = 5_000_000

    private struct Answer {
        var line = ""
        var literals: [Data] = []
    }

    private let transport: any MailTransport
    private var buffer: [UInt8] = []
    private var position = 0
    private var commandCount = 0

    public init(transport: any MailTransport) {
        self.transport = transport
    }

    public func signIn(names: [String], password: String) async throws {
        let greeting = try await readAnswer()
        guard greeting.line.uppercased().hasPrefix("* OK") else { throw MailError.unreachable }
        for name in names {
            guard let user = Self.quote(name), let secret = Self.quote(password) else { continue }
            if try await run("LOGIN \(user) \(secret)") != nil { return }
        }
        throw MailError.signInRefused
    }

    public func openInbox() async throws -> Inbox {
        guard let answers = try await run("EXAMINE INBOX") else { throw MailError.unexpectedAnswer }
        let validity = answers.lazy.compactMap { Self.number(after: "UIDVALIDITY ", in: $0.line) }.first
        return Inbox(validity: validity ?? 0)
    }

    /// Ids of messages that arrived after `lastID` and not before `day`, oldest first.
    public func messageIDs(after lastID: Int, since day: DayKey) async throws -> [Int] {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let date = "\(day.day)-\(months[day.month - 1])-\(day.year)"
        guard let answers = try await run("UID SEARCH UID \(lastID + 1):* SINCE \(date)") else {
            throw MailError.unexpectedAnswer
        }
        return answers
            .filter { $0.line.uppercased().hasPrefix("* SEARCH") }
            .flatMap { $0.line.split(separator: " ").dropFirst(2).compactMap { Int($0) } }
            // The server always includes its newest message, even when that is an old one.
            .filter { $0 > lastID }
            .sorted()
    }

    /// Returns nil when the message is gone.
    public func message(_ id: Int) async throws -> Message? {
        let answers = try await run("UID FETCH \(id) (UID INTERNALDATE BODY.PEEK[]<0.\(Self.messageLimit)>)")
        guard let answer = answers?.first(where: { $0.line.contains("FETCH") && !$0.literals.isEmpty }),
              let raw = answer.literals.first
        else { return nil }
        return Message(id: id, received: Self.received(in: answer.line) ?? Date(), content: MailMessage(raw: raw))
    }

    public func signOut() async {
        _ = try? await run("LOGOUT")
        transport.close()
    }

    // MARK: Protocol

    /// Sends a command and collects what comes back, or returns nil when the server refuses it.
    private func run(_ command: String) async throws -> [Answer]? {
        commandCount += 1
        let tag = "A\(commandCount)"
        try await transport.send(Data("\(tag) \(command)\r\n".utf8))
        var answers: [Answer] = []
        while true {
            let answer = try await readAnswer()
            guard answer.line.hasPrefix("\(tag) ") else {
                answers.append(answer)
                continue
            }
            return answer.line.dropFirst(tag.count + 1).uppercased().hasPrefix("OK") ? answers : nil
        }
    }

    /// Reads one line, with the blocks of data announced in it as `{size}`.
    private func readAnswer() async throws -> Answer {
        var answer = Answer()
        while true {
            let line = try await readLine()
            answer.line += line
            guard line.hasSuffix("}"), let open = line.lastIndex(of: "{"),
                  let size = Int(line[line.index(after: open)...].dropLast())
            else { return answer }
            guard (0...Self.answerLimit).contains(size) else { throw MailError.unexpectedAnswer }
            while buffer.count - position < size { try await readMore() }
            answer.literals.append(Data(buffer[position..<(position + size)]))
            position += size
        }
    }

    private func readLine() async throws -> String {
        var searched = position
        while true {
            if let end = buffer[searched...].firstIndex(of: 10) {
                var line = buffer[position..<end]
                if line.last == 13 { line = line.dropLast() }
                position = end + 1
                return String(decoding: line, as: UTF8.self)
            }
            searched = buffer.count
            guard buffer.count - position <= Self.answerLimit else { throw MailError.unexpectedAnswer }
            let before = position
            try await readMore()
            searched -= before - position
        }
    }

    private func readMore() async throws {
        buffer.removeFirst(position)
        position = 0
        let data = try await transport.receive()
        guard !data.isEmpty else { throw MailError.unreachable }
        buffer.append(contentsOf: data)
    }

    /// Returns nil for text that could end the command early and start another.
    private static func quote(_ text: String) -> String? {
        guard !text.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { return nil }
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func number(after marker: String, in line: String) -> Int? {
        line.range(of: marker, options: .caseInsensitive).flatMap { found in
            Int(line[found.upperBound...].prefix(while: \.isNumber))
        }
    }

    /// Reads `INTERNALDATE "26-Dec-2026 18:55:26 +0000"`.
    private static func received(in line: String) -> Date? {
        guard let start = line.range(of: "INTERNALDATE \"", options: .caseInsensitive) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d-MMM-yyyy HH:mm:ss Z"
        let text = line[start.upperBound...].prefix { $0 != "\"" }
        return formatter.date(from: text.trimmingCharacters(in: .whitespaces))
    }
}
