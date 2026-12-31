import DispliniKit
import Foundation

/// Gmail and Google Calendar, with "Sign in with Google".
enum GoogleAccount {
    /// The app's registration at Google, from console.cloud.google.com. It is public, not a secret.
    private static let clientID = ""

    /// Without a registration, Google refuses every sign-in.
    static var isReady: Bool { !clientID.isEmpty }
    static var service: WebSignIn.Service { .google(clientID: clientID) }

    /// Returns nil when the person only allowed the calendar.
    static func inbox(for account: UUID) async throws -> GmailInbox? {
        let tokens = try await WebAccount.refresh(service, for: account)
        guard tokens.scopes.contains(GmailInbox.scope) else { return nil }
        return GmailInbox(token: tokens.access) { try await WebAccount.fetch($0, limit: $1) }
    }

    /// Returns nil when the person only allowed Gmail.
    static func calendars(for account: UUID, from first: DayKey, to last: DayKey) async throws -> [GoogleCalendar]? {
        let tokens = try await WebAccount.refresh(service, for: account)
        guard tokens.scopes.contains(GoogleCalendar.scope) else { return nil }
        let reader = GoogleCalendarReader(token: tokens.access) { try await WebAccount.fetch($0, limit: $1) }
        return try await reader.calendars(from: first, to: last)
    }

    /// Takes the permission back at Google too. Without a connection, the person can still do that at Google.
    static func revoke(for account: UUID) {
        guard let key = MailPassword.read(for: account) else { return }
        Task { _ = try? await WebAccount.fetch(WebSignIn.googleRevocation(of: key), limit: 1000) }
    }
}
