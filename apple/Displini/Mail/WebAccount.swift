import AuthenticationServices
import CryptoKit
import DispliniKit
import SwiftUI

/// Signs in on the page of a provider, and gets new keys later without asking again.
enum WebAccount {
    /// Opens the provider's page. Returns nil when the person closes it.
    @MainActor
    static func signIn(
        _ service: WebSignIn.Service, with session: WebAuthenticationSession
    ) async throws -> WebSignIn.Tokens? {
        let verifier = random()
        let signIn = WebSignIn(service: service, state: random(), verifier: verifier)
        let page = signIn.page(challenge: encode(Data(SHA256.hash(data: Data(verifier.utf8)))))
        let callback: URL
        do {
            callback = try await session.authenticate(using: page, callbackURLScheme: service.redirectScheme)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return nil
        }
        guard let request = try signIn.tokenRequest(after: callback) else { return nil }
        return try await tokens(request)
    }

    /// Uses the key from an earlier sign-in, and keeps the new one if the provider gives it.
    static func refresh(_ service: WebSignIn.Service, for account: UUID) async throws -> WebSignIn.Tokens {
        guard let key = MailPassword.read(for: account) else { throw MailError.signInExpired }
        let tokens = try await tokens(service.refreshRequest(token: key))
        if let refresh = tokens.refresh, refresh != key { _ = MailPassword.save(refresh, for: account) }
        return tokens
    }

    private static func tokens(_ request: URLRequest) async throws -> WebSignIn.Tokens {
        let (data, status) = try await fetch(request, limit: 1_000_000)
        return try WebSignIn.tokens(from: data, status: status)
    }

    /// Nothing of the mail is kept on disk.
    private static let web = URLSession(configuration: .ephemeral)

    /// Stops at the limit, so that an email with photos is not downloaded whole.
    static func fetch(_ request: URLRequest, limit: Int) async throws -> (Data, Int) {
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
