import Foundation

/// Reads a Gmail inbox after "Sign in with Google", without a password.
public struct GmailInbox: MailInbox {
    public static let host = "gmail.googleapis.com"
    public static let scope = "https://www.googleapis.com/auth/gmail.readonly"
    private static let base = "https://\(host)/gmail/v1/users/me/messages"
    private static let pageSize = 300
    /// Base64 takes four characters for three bytes, and the answer has a few other fields.
    private static let answerLimit = IMAPClient.messageLimit / 3 * 4 + 5000

    private let google: GoogleAccess

    public init(token: String, fetch: @escaping WebFetch) {
        google = GoogleAccess(token: token, fetch: fetch)
    }

    /// Another number than IMAP gives, so that an account that used a password before starts over.
    public func validity() -> Int { -1 }

    /// Google's list has no times, so the position is only known once a message has been read.
    public func references(after position: Int, since day: DayKey) async throws -> [MailReference] {
        struct Page: Decodable {
            struct Item: Decodable { let id: String }
            /// Left out when there are none.
            let messages: [Item]?
        }
        let start = max(position, Int(day.date().timeIntervalSince1970))
        let page = try await google.list(
            Page.self, "\(Self.base)?labelIds=INBOX&maxResults=\(Self.pageSize)&q=\("after:\(start)".formEscaped)"
        )
        // Google gives the newest first.
        return (page.messages ?? []).reversed().map { MailReference(position: position, id: $0.id) }
    }

    public func message(_ reference: MailReference) async throws -> ReceivedMessage? {
        let address = "\(Self.base)/\(reference.id.formEscaped)"
        let (data, status) = try await google.get(
            address + "?format=raw&fields=internalDate,raw", limit: Self.answerLimit
        )
        if status == 404 { return nil }
        // An email with photos is cut off, and is then no longer valid JSON.
        let answer = String(decoding: data, as: UTF8.self)
        guard status == 200, let raw = Self.value(of: "raw", in: answer), let content = Data(base64URL: raw) else {
            throw MailError.unexpectedAnswer
        }
        var time = Self.value(of: "internalDate", in: answer)
        if time == nil {
            let (data, _) = try await google.get(address + "?format=minimal&fields=internalDate", limit: 1000)
            time = Self.value(of: "internalDate", in: String(decoding: data, as: UTF8.self))
        }
        guard let seconds = time.flatMap({ Int($0) }).map({ $0 / 1000 }) else { throw MailError.unexpectedAnswer }
        return ReceivedMessage(
            received: Date(timeIntervalSince1970: Double(seconds)), content: MailMessage(raw: content), position: seconds
        )
    }

    public func close() {}

    /// Reads a field that has only letters, digits, dashes and underscores.
    private static func value(of field: String, in answer: String) -> String? {
        guard let start = answer.range(of: #""\#(field)"\s*:\s*""#, options: .regularExpression) else { return nil }
        let value = answer[start.upperBound...].utf8.prefix {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
        return String(value)
    }
}
