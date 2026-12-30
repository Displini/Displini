import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Reads an Outlook inbox with Microsoft Graph. It only asks for mail, and has no permission to change any.
public struct MicrosoftInbox: MailInbox {
    public static let host = "graph.microsoft.com"
    private static let base = "https://\(host)/v1.0/me/"
    private static let listLimit = 5_000_000
    private static let pageSize = 300

    private let token: String
    private let fetch: WebFetch

    public init(token: String, fetch: @escaping WebFetch) {
        self.token = token
        self.fetch = fetch
    }

    public func validity() -> Int { 1 }

    /// The position is the time it arrived, in seconds, because Microsoft's ids have no order.
    public func references(after position: Int, since day: DayKey) async throws -> [MailReference] {
        struct Page: Decodable {
            struct Item: Decodable {
                let id: String
                let receivedDateTime: String
            }
            let value: [Item]
            let next: String?

            enum CodingKeys: String, CodingKey {
                case value
                case next = "@odata.nextLink"
            }
        }
        let start = max(Self.date("\(day.string)T00:00:00Z") ?? .distantPast, Date(timeIntervalSince1970: Double(position)))
        let filter = "receivedDateTime ge \(start.formatted(.iso8601))"
        // Newest first, so that a full inbox gives the newest ones.
        var next: URL? = URL(string: Self.base + "mailFolders/inbox/messages?$select=id,receivedDateTime"
            + "&$orderby=\("receivedDateTime desc".formEscaped)&$top=\(Self.pageSize)&$filter=\(filter.formEscaped)")
        var found: [MailReference] = []
        while let url = next, found.count < Self.pageSize {
            let (data, status) = try await get(url, limit: Self.listLimit)
            guard status == 200, let page = try? JSONDecoder().decode(Page.self, from: data) else {
                throw MailError.unexpectedAnswer
            }
            for item in page.value {
                guard let received = Self.date(item.receivedDateTime) else { continue }
                let place = Int(received.timeIntervalSince1970)
                if place > position { found.append(MailReference(position: place, id: item.id)) }
            }
            // The token goes along, so never to another server.
            next = page.next.flatMap(URL.init).flatMap { $0.scheme == "https" && $0.host == Self.host ? $0 : nil }
        }
        return found.reversed()
    }

    public func message(_ reference: MailReference) async throws -> ReceivedMessage? {
        guard let url = URL(string: Self.base + "messages/\(reference.id.formEscaped)/$value") else { return nil }
        let (data, status) = try await get(url, limit: IMAPClient.messageLimit)
        if status == 404 { return nil }
        guard status == 200 else { throw MailError.unexpectedAnswer }
        return ReceivedMessage(
            received: Date(timeIntervalSince1970: Double(reference.position)), content: MailMessage(raw: data)
        )
    }

    public func close() {}

    private func get(_ url: URL, limit: Int) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, status) = try await fetch(request, limit)
        switch status {
        case 401: throw MailError.signInExpired
        // Too many questions, or a problem on their side. The next check goes on from here.
        case 429, 500...: throw MailError.unreachable
        default: return (data, status)
        }
    }

    private static func date(_ text: String) -> Date? {
        try? Date(String(text.prefix(19)) + "Z", strategy: .iso8601)
    }
}
