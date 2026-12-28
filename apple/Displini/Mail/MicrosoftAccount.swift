import AuthenticationServices
import CryptoKit
import DispliniKit
import Foundation

/// Signs in at Microsoft for Outlook, Hotmail and Live, and keeps that going without asking again.
enum MicrosoftAccount {
    /// The app's registration at Microsoft, from entra.microsoft.com. It is public, not a secret.
    private static let clientID = ""

    /// Without a registration, Microsoft refuses every sign-in.
    static var isReady: Bool { !clientID.isEmpty }

    /// Opens Microsoft's page. Returns nil when the person closes it.
    @MainActor
    static func signIn(with session: WebAuthenticationSession) async throws -> MicrosoftSignIn.Tokens? {
        let verifier = random()
        let signIn = MicrosoftSignIn(clientID: clientID, state: random(), verifier: verifier)
        let page = signIn.page(challenge: encode(Data(SHA256.hash(data: Data(verifier.utf8)))))
        let callback: URL
        do {
            callback = try await session.authenticate(using: page, callbackURLScheme: MicrosoftSignIn.redirectScheme)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return nil
        }
        guard let request = try signIn.tokenRequest(after: callback) else { return nil }
        return try await tokens(request)
    }

    /// Opens the inbox with the key from an earlier sign-in, and keeps the new key that Microsoft gives.
    static func inbox(for account: UUID) async throws -> MicrosoftInbox {
        guard let key = MailPassword.read(for: account) else { throw MailError.signInExpired }
        let tokens = try await tokens(MicrosoftSignIn.refreshRequest(clientID: clientID, token: key))
        if let refresh = tokens.refresh, refresh != key { _ = MailPassword.save(refresh, for: account) }
        return MicrosoftInbox(token: tokens.access) { try await fetch($0, limit: $1) }
    }

    private static func tokens(_ request: URLRequest) async throws -> MicrosoftSignIn.Tokens {
        let (data, status) = try await fetch(request, limit: 1_000_000)
        return try MicrosoftSignIn.tokens(from: data, status: status)
    }

    /// Nothing of the mail is kept on disk.
    private static let web = URLSession(configuration: .ephemeral)

    /// Stops at the limit, so that an email with photos is not downloaded whole.
    private static func fetch(_ request: URLRequest, limit: Int) async throws -> (Data, Int) {
        do {
            let (bytes, response) = try await web.bytes(for: request)
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count >= limit { break }
            }
            bytes.task.cancel()
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw MailError.unreachable
        }
    }

    private static func random() -> String { encode(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }

    private static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
