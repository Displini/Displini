import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Gets an answer of at most this many bytes, with its status.
public typealias WebFetch = @Sendable (URLRequest, _ limit: Int) async throws -> (Data, Int)

/// One sign-in on the provider's own page (OAuth 2.0 with PKCE). The app never sees the password.
public struct WebSignIn: Sendable {
    /// A provider, with what the app asks it for.
    public struct Service: Sendable {
        fileprivate let clientID: String
        fileprivate let page: String
        fileprivate let tokenPage: String
        fileprivate let redirect: String
        fileprivate let scope: String
        fileprivate let prompt: String

        /// The page returns to the app with this, instead of https.
        public var redirectScheme: String { String(redirect.prefix { $0 != ":" }) }

        /// Outlook, Hotmail and Live. Asks only to read mail.
        public static func microsoft(clientID: String) -> Service {
            let base = "https://login.microsoftonline.com/common/oauth2/v2.0/"
            return Service(
                clientID: clientID, page: base + "authorize", tokenPage: base + "token",
                redirect: "msauth.com.displini.app://auth",
                scope: "openid profile email offline_access https://graph.microsoft.com/Mail.Read",
                prompt: "select_account"
            )
        }

        /// Asks only to read mail and calendars. The person can refuse either one.
        public static func google(clientID: String) -> Service {
            Service(
                clientID: clientID, page: "https://accounts.google.com/o/oauth2/v2/auth",
                tokenPage: "https://oauth2.googleapis.com/token",
                // Google wants the client id the other way around, such as com.googleusercontent.apps.123-abc.
                redirect: clientID.split(separator: ".").reversed().joined(separator: ".") + ":/oauth2redirect",
                scope: "openid email \(GmailInbox.scope) \(GoogleCalendar.scope)",
                // Without "consent", a box that was left empty the last time is not shown again.
                prompt: "select_account consent"
            )
        }

        public func refreshRequest(token: String) -> URLRequest {
            WebSignIn.post([
                ("client_id", clientID), ("grant_type", "refresh_token"), ("refresh_token", token),
            ], to: tokenPage)
        }
    }

    public struct Tokens: Equatable, Sendable {
        /// Opens the account for about an hour.
        public let access: String
        /// Gets new tokens later. The provider can replace it every time.
        public let refresh: String?
        public let address: String?
        /// What the person allowed.
        public let scopes: Set<String>
    }

    private let service: Service
    /// Proves that the answer belongs to this sign-in.
    private let state: String
    /// Proves to the provider that the app that asks for the tokens is the one that started.
    private let verifier: String

    public init(service: Service, state: String, verifier: String) {
        self.service = service
        self.state = state
        self.verifier = verifier
    }

    /// `challenge` is the SHA-256 of the verifier, in the base64 for addresses.
    public func page(challenge: String) -> URL {
        URL(string: service.page + "?" + Self.form([
            ("client_id", service.clientID), ("response_type", "code"), ("redirect_uri", service.redirect),
            ("response_mode", "query"), ("scope", service.scope), ("state", state), ("prompt", service.prompt),
            ("code_challenge", challenge), ("code_challenge_method", "S256"),
        ]))!
    }

    /// Reads the address that the provider's page ends on. Returns nil when the person said no there.
    public func tokenRequest(after callback: URL) throws -> URLRequest? {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw MailError.unexpectedAnswer }
        if value("error") == "access_denied" { return nil }
        guard let code = value("code"), !code.isEmpty else { throw MailError.unexpectedAnswer }
        return Self.post([
            ("client_id", service.clientID), ("grant_type", "authorization_code"), ("code", code),
            ("redirect_uri", service.redirect), ("code_verifier", verifier),
        ], to: service.tokenPage)
    }

    public static func tokens(from data: Data, status: Int) throws -> Tokens {
        struct Answer: Decodable {
            var access_token: String?
            var refresh_token: String?
            var id_token: String?
            var scope: String?
            var error: String?
        }
        guard status < 500, status != 429 else { throw MailError.unreachable }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw MailError.unexpectedAnswer }
        if ["invalid_grant", "interaction_required", "consent_required"].contains(answer.error) {
            throw MailError.signInExpired
        }
        guard status == 200, let access = answer.access_token else { throw MailError.unexpectedAnswer }
        return Tokens(
            access: access, refresh: answer.refresh_token, address: answer.id_token.flatMap(address),
            scopes: Set((answer.scope ?? "").split(separator: " ").map(String.init))
        )
    }

    /// The address is only shown, so the signature is not checked. It comes straight from the provider.
    private static func address(in token: String) -> String? {
        struct Claims: Decodable {
            var email: String?
            var preferred_username: String?
        }
        let parts = token.split(separator: ".")
        guard parts.count == 3, let data = Data(base64URL: String(parts[1])),
              let claims = try? JSONDecoder().decode(Claims.self, from: data)
        else { return nil }
        return claims.email ?? claims.preferred_username
    }

    fileprivate static func post(_ fields: [(String, String)], to page: String) -> URLRequest {
        var request = URLRequest(url: URL(string: page)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form(fields).utf8)
        return request
    }

    private static func form(_ fields: [(String, String)]) -> String {
        fields.map { "\($0)=\($1.formEscaped)" }.joined(separator: "&")
    }
}

extension WebSignIn {
    /// Ends what Google allowed this app, when the person disconnects.
    public static func googleRevocation(of token: String) -> URLRequest {
        post([("token", token)], to: "https://oauth2.googleapis.com/revoke")
    }
}

extension String {
    /// For in a web address or a form.
    var formEscaped: String {
        var allowed = CharacterSet(charactersIn: "a"..."z")
        allowed.insert(charactersIn: "A"..."Z")
        allowed.insert(charactersIn: "0"..."9")
        allowed.insert(charactersIn: "-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}

extension Data {
    /// Reads base64 as it is written in web addresses, also when its end is missing.
    init?(base64URL text: String) {
        var text = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text = String(text.prefix { $0 != "=" })
        // One character by itself holds less than a byte.
        if text.count % 4 == 1 { text.removeLast() }
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        self.init(base64Encoded: text)
    }
}
