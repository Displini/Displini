import Foundation

/// Finds an appointment in an ordinary email without a language model, for devices that have none.
///
/// It is careful: the email must be about an appointment or a booking, and give a day with a time.
enum AppointmentFinder {
    private static let subjects = [
        "afspraak", "afspraken", "appointment", "reservering", "reservation", "gereserveerd", "reserved", "boeking",
        "booking", "geboekt", "booked", "uitnodiging", "invitation", "invited", "uitgenodigd", "vergadering", "meeting",
        "interview", "sollicitatiegesprek", "gesprek", "bezichtiging", "viewing", "consult", "tickets?", "check-in",
    ]

    /// The first one that fits decides.
    private static let icons = [
        ("🦷", ["tandarts\\w*", "dentist", "dental", "mondhygi\\w*", "orthodont\\w*"]),
        ("🩺", ["huisarts\\w*", "arts", "doctor", "ziekenhuis", "hospital", "clinic", "kliniek", "fysio\\w*", "physio\\w*"]),
        ("💇", ["kapper\\w*", "hairdresser", "haircut", "barber\\w*", "salon"]),
        ("🍽️", ["restaurant", "tafel", "table for", "your table", "diner", "dinner", "lunch"]),
        ("🏨", ["hotel", "check-in"]),
        ("✈️", ["vlucht", "flight", "boarding"]),
        ("🎟️", ["tickets?", "concert", "voorstelling", "museum"]),
    ]

    static func event(in message: MailMessage, mentions: DateMentions) -> MailEvent? {
        let subject = message.subject.lowercased()
        let text = "\(subject)\n\(message.text.prefix(5000).lowercased())"
        let isAbout = contains(subject, subjects) || message.videoCall != nil
        // A newsletter says "book now" as well, so there the subject has to say it.
        guard isAbout || (!message.isBulk && contains(text, subjects)) else { return nil }
        guard let moment = mentions.moments().first(where: { $0.minute != nil }) else { return nil }

        let icon = icons.first { contains(text, $0.1) }?.0
        return MailEvent(
            title: title(of: message), emoji: icon ?? "📅", day: moment.day, startMinute: moment.minute,
            durationMinutes: moment.durationMinutes ?? MailEvent.defaultDuration
        )
    }

    private static func title(of message: MailMessage) -> String {
        var subject = message.subject
        while let prefix = subject.range(
            of: #"^\s*(re|fwd?|aw|antw|doorst|(updated )?invitation|(bijgewerkte )?uitnodiging)\s*:\s*"#,
            options: [.regularExpression, .caseInsensitive]
        ) { subject.removeSubrange(prefix) }
        // "Your appointment" says too little on a day. It needs who it is with.
        let isVague = subject.isBlankText || contains(subject.lowercased(), subjects)
        let isNamed = subject.localizedCaseInsensitiveContains(message.sender)
        guard isVague, !isNamed, message.videoCall == nil, !message.sender.contains("@") else { return subject }
        return subject.isBlankText ? message.sender : "\(message.sender): \(subject)"
    }

    private static func contains(_ text: String, _ words: [String]) -> Bool {
        text.range(of: #"\b("# + words.joined(separator: "|") + #")\b"#, options: .regularExpression) != nil
    }
}

extension MailMessage {
    /// Whether the subject says that something is off. The text of a normal confirmation mentions cancelling too.
    var isCancellation: Bool {
        subject.range(
            of: #"\b(cancel\w*|geannuleerd|annulering|afgezegd|vervallen)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    /// Whether it is worth searching the text of this email for an event.
    public func mayHoldEvent(_ mentions: DateMentions) -> Bool { !isCancellation && mentions.mayHoldEvent }

    /// What can be found in the text without a language model.
    public func likelyEvents(_ mentions: DateMentions) -> [MailEvent] {
        guard mayHoldEvent(mentions), let event = AppointmentFinder.event(in: self, mentions: mentions) else { return [] }
        return withCall([event])
    }

    /// Adds the meeting link in the email to the event it is about.
    public func withCall(_ events: [MailEvent]) -> [MailEvent] {
        guard events.count == 1, var event = events.first, event.call == nil, let videoCall else { return events }
        event.setCall(videoCall)
        return [event]
    }
}
