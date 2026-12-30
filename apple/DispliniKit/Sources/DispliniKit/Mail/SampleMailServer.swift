#if DEBUG
import Foundation

/// A small mail server in memory, for the tests and for trying the app without an account.
///
/// It accepts one password and answers like a real server, so the real client is used.
public actor SampleMailServer: MailTransport {
    public static let address = "sample@example.com"
    public static let password = "sample"

    private let messages: [String]
    /// Answers go out in pieces of this size, as they do on a network.
    private let pieceSize: Int
    private var outgoing = Data("* OK Sample server ready\r\n".utf8)
    public private(set) var commands: [String] = []

    public init(messages: [String], pieceSize: Int = 1000) {
        self.messages = messages
        self.pieceSize = pieceSize
    }

    public func send(_ data: Data) {
        let command = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        commands.append(command)
        let words = command.split(separator: " ").map(String.init)
        guard words.count > 1 else { return }
        let tag = words[0]
        switch words[1] {
        case "LOGIN":
            answer(command.hasSuffix("\"\(Self.password)\"") ? "\(tag) OK Welcome" : "\(tag) NO Wrong password")
        case "EXAMINE":
            answer("* \(messages.count) EXISTS\r\n* OK [UIDVALIDITY 7] Valid\r\n\(tag) OK [READ-ONLY] Done")
        case "UID" where words[2] == "SEARCH":
            let first = Int(words[4].prefix(while: \.isNumber)) ?? 1
            var ids = messages.indices.map { $0 + 1 }.filter { $0 >= first }
            // Real servers do this too.
            if ids.isEmpty, !messages.isEmpty { ids = [messages.count] }
            answer("* SEARCH \(ids.map(String.init).joined(separator: " "))\r\n\(tag) OK Done")
        case "UID" where words[2] == "FETCH":
            if let id = Int(words[3]), messages.indices.contains(id - 1) {
                let message = messages[id - 1].replacingOccurrences(of: "\n", with: "\r\n")
                let date = Date().formatted(Date.VerbatimFormatStyle(
                    format: "\(day: .twoDigits)-\(month: .abbreviated)-\(year: .defaultDigits)",
                    locale: Locale(identifier: "en_US_POSIX"), timeZone: .gmt, calendar: .init(identifier: .gregorian)
                ))
                answer("* \(id) FETCH (UID \(id) INTERNALDATE \"\(date) 12:00:00 +0000\" BODY[]<0> "
                    + "{\(message.utf8.count)}\r\n\(message))")
            }
            answer("\(tag) OK Done")
        default:
            answer("\(tag) OK Done")
        }
    }

    public func receive() -> Data {
        let piece = outgoing.prefix(pieceSize)
        outgoing = Data(outgoing.dropFirst(piece.count))
        return Data(piece)
    }

    public nonisolated func close() {}

    private func answer(_ text: String) { outgoing.append(Data("\(text)\r\n".utf8)) }

    /// An invitation, a restaurant booking, a dentist's letter, a newsletter and a Teams call, all for the given day.
    public static func inbox(on day: DayKey) -> [String] {
        let compact = day.string.replacingOccurrences(of: "-", with: "")
        return [
            """
            From: "Sam de Vries" <sam@example.com>
            Subject: Invitation: Project kickoff
            Content-Type: multipart/mixed; boundary="abc"

            --abc
            Content-Type: text/plain; charset=utf-8

            See you there.
            --abc
            Content-Type: text/calendar; method=REQUEST; charset=utf-8

            BEGIN:VCALENDAR
            METHOD:REQUEST
            BEGIN:VEVENT
            UID:kickoff@example.com
            SUMMARY:Project kickoff
            LOCATION:Main street 1\\, Utrecht
            DTSTART:\(compact)T100000
            DTEND:\(compact)T113000
            END:VEVENT
            END:VCALENDAR
            --abc--
            """,
            """
            From: Bistro Example <hello@example.com>
            Subject: Your table is booked
            Content-Type: text/html; charset=utf-8

            <html><head><script type="application/ld+json">{"@context":"http://schema.org",
            "@type":"FoodEstablishmentReservation","reservationStatus":"http://schema.org/Confirmed",
            "startTime":"\(day.string)T19:30:00+01:00","reservationFor":{"@type":"FoodEstablishment",
            "name":"Bistro Example","address":{"streetAddress":"Canal 2","addressLocality":"Utrecht"}}}
            </script></head><body><p>See you soon!</p></body></html>
            """,
            """
            From: Tandartspraktijk Voorbeeld <praktijk@example.com>
            Subject: Bevestiging van uw afspraak
            Content-Type: text/plain; charset=utf-8

            Beste patiënt,

            Uw controle bij de tandarts is op \(day.day)-\(day.month)-\(day.year) om 14:20 uur.
            Adres: Kerkstraat 3, Utrecht. Tot dan!
            """,
            """
            From: Shop <news@example.com>
            Subject: 20% off everything
            Content-Type: text/plain; charset=utf-8

            Our winter sale has started. Take a look at the new collection.
            """,
            """
            From: "Noor Bakker" <noor@example.com>
            Subject: Weekly update
            Content-Type: multipart/alternative; boundary="teams"

            --teams
            Content-Type: text/plain; charset=utf-8

            Microsoft Teams meeting
            Join: https://teams.microsoft.com/meet/123456?p=abc
            --teams
            Content-Type: text/calendar; method=REQUEST; charset=utf-8

            BEGIN:VCALENDAR
            METHOD:REQUEST
            BEGIN:VEVENT
            UID:weekly@example.com
            SUMMARY:Weekly update
            LOCATION:Microsoft Teams Meeting
            DTSTART;TZID=W. Europe Standard Time:\(compact)T140000
            DTEND;TZID=W. Europe Standard Time:\(compact)T143000
            RRULE:FREQ=WEEKLY;INTERVAL=1
            END:VEVENT
            END:VCALENDAR
            --teams--
            """,
        ]
    }
}
#endif
