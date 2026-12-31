import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One sign-in on Microsoft's own page. The app never sees the password, and may only read mail.
public struct MicrosoftSignIn: Sendable {
    public struct Tokens: Equatable, Sendable {
        /// Opens the inbox for about an hour.
        public let access: String
        /// Gets new tokens later. Microsoft can replace it every time.
        public let refresh: String?
        public let address: String?
    }

    public static let redirectScheme = "msauth.com.displini.app"
    private static let redirect = "\(redirectScheme)://auth"
    private static let scope = "openid profile email offline_access https://graph.microsoft.com/Mail.Read"
    private static let base = "https://login.microsoftonline.com/common/oauth2/v2.0/"

    private let clientID: String
    /// Proves that the answer belongs to this sign-in.
    private let state: String
    /// Proves to Microsoft that the app that asks for the tokens is the one that started.
    private let verifier: String

    public init(clientID: String, state: String, verifier: String) {
        self.clientID = clientID
        self.state = state
        self.verifier = verifier
    }

    /// `challenge` is the SHA-256 of the verifier, in the base64 for addresses.
    public func page(challenge: String) -> URL {
        URL(string: Self.base + "authorize?" + Self.form([
            ("client_id", clientID), ("response_type", "code"), ("redirect_uri", Self.redirect),
            ("response_mode", "query"), ("scope", Self.scope), ("state", state), ("prompt", "select_account"),
            ("code_challenge", challenge), ("code_challenge_method", "S256"),
        ]))!
    }

    /// Reads the address that Microsoft's page ends on. Returns nil when the person said no there.
    public func tokenRequest(after callback: URL) throws -> URLRequest? {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw MailError.unexpectedAnswer }
        if value("error") == "access_denied" { return nil }
        guard let code = value("code"), !code.isEmpty else { throw MailError.unexpectedAnswer }
        return Self.post([
            ("client_id", clientID), ("grant_type", "authorization_code"), ("code", code),
            ("redirect_uri", Self.redirect), ("code_verifier", verifier), ("scope", Self.scope),
        ])
    }

    public static func refreshRequest(clientID: String, token: String) -> URLRequest {
        post([("client_id", clientID), ("grant_type", "refresh_token"), ("refresh_token", token), ("scope", scope)])
    }

    public static func tokens(from data: Data, status: Int) throws -> Tokens {
        struct Answer: Decodable {
            var access_token: String?
            var refresh_token: String?
            var id_token: String?
            var error: String?
        }
        guard status < 500, status != 429 else { throw MailError.unreachable }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw MailError.unexpectedAnswer }
        if ["invalid_grant", "interaction_required", "consent_required"].contains(answer.error) {
            throw MailError.signInExpired
        }
        guard status == 200, let access = answer.access_token else { throw MailError.unexpectedAnswer }
        return Tokens(access: access, refresh: answer.refresh_token, address: answer.id_token.flatMap(address))
    }

    /// The address is only shown, so the signature is not checked. It comes straight from Microsoft.
    private static func address(in token: String) -> String? {
        struct Claims: Decodable {
            var email: String?
            var preferred_username: String?
        }
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var text = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text), let claims = try? JSONDecoder().decode(Claims.self, from: data)
        else { return nil }
        return claims.email ?? claims.preferred_username
    }

    private static func post(_ fields: [(String, String)]) -> URLRequest {
        var request = URLRequest(url: URL(string: base + "token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form(fields).utf8)
        return request
    }

    private static func form(_ fields: [(String, String)]) -> String {
        fields.map { "\($0)=\(MicrosoftInbox.escape($1))" }.joined(separator: "&")
    }
}

/// Reads an Outlook inbox with Microsoft Graph. It only asks for mail, and has no permission to change any.
public struct MicrosoftInbox: MailInbox {
    /// Gets an answer of at most this many bytes, with its status.
    public typealias Fetch = @Sendable (URLRequest, _ limit: Int) async throws -> (Data, Int)

    public static let host = "graph.microsoft.com"
    private static let base = "https://\(host)/v1.0/me/"
    private static let listLimit = 5_000_000
    private static let pageSize = 300

    private let token: String
    private let fetch: Fetch

    public init(token: String, fetch: @escaping Fetch) {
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
            + "&$orderby=\(Self.escape("receivedDateTime desc"))&$top=\(Self.pageSize)&$filter=\(Self.escape(filter))")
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
        guard let url = URL(string: Self.base + "messages/\(Self.escape(reference.id))/$value") else { return nil }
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

    fileprivate static func escape(_ text: String) -> String {
        var allowed = CharacterSet(charactersIn: "a"..."z")
        allowed.insert(charactersIn: "A"..."Z")
        allowed.insert(charactersIn: "0"..."9")
        allowed.insert(charactersIn: "-._~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
