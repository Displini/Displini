import Foundation

/// An email in someone's inbox that has not been read yet.
public struct MailReference: Equatable, Sendable {
    /// Goes up with every email, so that the last one read says where to continue.
    public let position: Int
    public let id: String
}

public struct ReceivedMessage: Sendable {
    public let received: Date
    public let content: MailMessage
    /// Only when the reference could not tell it, see `MailReference.position`.
    public var position: Int?
}

/// An inbox that can be read, whichever way its provider offers.
public protocol MailInbox: Sendable {
    /// Positions start over when this number changes.
    func validity() async throws -> Int
    /// Messages that arrived after `position` and not before `day`, oldest first.
    func references(after position: Int, since day: DayKey) async throws -> [MailReference]
    /// Returns nil when the message is gone.
    func message(_ reference: MailReference) async throws -> ReceivedMessage?
    func close() async
}

extension IMAPClient: MailInbox {
    public func validity() async throws -> Int { try await openInbox().validity }

    public func references(after position: Int, since day: DayKey) async throws -> [MailReference] {
        try await messageIDs(after: position, since: day).map { MailReference(position: $0, id: String($0)) }
    }

    public func message(_ reference: MailReference) async throws -> ReceivedMessage? {
        try await message(reference.position)
    }

    public func close() async { await signOut() }
}
