import DispliniKit
import Foundation

/// Outlook, Hotmail and Live.
enum MicrosoftAccount {
    /// The app's registration at Microsoft, from entra.microsoft.com. It is public, not a secret.
    private static let clientID = ""

    /// Without a registration, Microsoft refuses every sign-in.
    static var isReady: Bool { !clientID.isEmpty }
    static var service: WebSignIn.Service { .microsoft(clientID: clientID) }

    static func inbox(for account: UUID) async throws -> MicrosoftInbox {
        let tokens = try await WebAccount.refresh(service, for: account)
        return MicrosoftInbox(token: tokens.access) { try await WebAccount.fetch($0, limit: $1) }
    }
}
