import Foundation
import SwiftData

// Every property has a default and nothing is marked unique, because iCloud
// sync requires both.

/// An inbox that is searched for events. Its password is in the device's keychain, never here.
@Model
public final class MailAccount {
    public var id: UUID = UUID()
    public var address: String = ""
    public var host: String = ""
    /// Everything up to this message has been read.
    public var lastMessageID: Int = 0
    /// See `IMAPClient.Inbox.validity`.
    public var inboxValidity: Int = 0
    public var lastChecked: Date?
    /// Whether the language model was there to read along. If not, recent mail is read again once it is.
    public var usedModel: Bool = false
    public var createdAt: Date = Date()

    public init(address: String, host: String) {
        self.address = address
        self.host = host
    }
}

/// An event found in an email, kept after the person's choice so that it is not suggested twice.
@Model
public final class EventSuggestion {
    public enum State: String, Sendable {
        case waiting, added, dismissed
    }

    public var id: UUID = UUID()
    public var accountID: UUID = UUID()
    public var title: String = ""
    public var emoji: String = "📅"
    /// See `DayKey.string`.
    public var dayString: String = ""
    /// Minutes after midnight, or nil for all day.
    public var startMinute: Int?
    public var durationMinutes: Int = 60
    public var location: String = ""
    public var invitationID: String = ""
    /// See `VideoCall`, or empty when it is not an online meeting.
    public var callLink: String = ""
    /// A `RepeatRule`, or nil for an event that happens once.
    public var repeatRaw: String?
    /// The last day of a repeating event, or empty for no end.
    public var repeatEndString: String = ""
    public var sender: String = ""
    public var subject: String = ""
    public var stateRaw: String = "waiting"
    public var createdAt: Date = Date()

    public init(_ event: MailEvent, accountID: UUID, sender: String, subject: String) {
        self.accountID = accountID
        self.sender = sender
        self.subject = subject
        apply(event)
    }

    public var state: State {
        get { State(rawValue: stateRaw) ?? .waiting }
        set { stateRaw = newValue.rawValue }
    }

    public var day: DayKey? { DayKey(dayString) }
    public var call: VideoCall? { VideoCall(link: callLink) }
    public var repeatRule: RepeatRule? { repeatRaw.flatMap(RepeatRule.init) }

    public func apply(_ event: MailEvent) {
        title = event.title
        emoji = event.emoji
        dayString = event.day.string
        startMinute = event.startMinute
        durationMinutes = event.durationMinutes
        location = event.location
        invitationID = event.invitationID
        callLink = event.call?.link ?? ""
        repeatRaw = event.repeatRule?.rawValue
        repeatEndString = event.repeatEnd?.string ?? ""
    }

    /// Whether this is the same plan. A confirmation is often followed by a reminder with another title.
    public func matches(_ event: MailEvent, sender: String) -> Bool {
        // The next day of a series depends on when the email was read.
        if repeatRaw != nil, repeatRaw == event.repeatRule?.rawValue, startMinute == event.startMinute,
           !invitationID.isEmpty, invitationID == event.invitationID { return true }
        return dayString == event.day.string && startMinute == event.startMinute
            && (self.sender == sender || title.localizedCaseInsensitiveCompare(event.title) == .orderedSame
                || (!invitationID.isEmpty && invitationID == event.invitationID))
    }
}
