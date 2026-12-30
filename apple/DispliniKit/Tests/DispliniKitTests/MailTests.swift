import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DispliniKit

private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
private let day = DayKey(year: 2027, month: 1, day: 5)

private func message(_ raw: String) -> MailMessage { MailMessage(raw: Data(raw.utf8)) }

private func invitation(_ lines: String, header: String = "") -> [MailEvent] {
    Invitation.events(
        in: "BEGIN:VCALENDAR\r\n\(header)BEGIN:VEVENT\r\n\(lines)\r\nEND:VEVENT\r\nEND:VCALENDAR", timeZone: amsterdam
    )
}

struct MailMessageTests {
    @Test func decodesHeaders() {
        let mail = message("""
        From: =?UTF-8?Q?Caf=C3=A9_Zo?= <cafe@example.com>
        Subject: =?utf-8?B?QWZzcHJhYWs=?= =?utf-8?Q?_bij_ons?=
         morgen

        Hoi
        """)
        #expect(mail.sender == "Café Zo")
        #expect(mail.subject == "Afspraak bij ons morgen")
        #expect(mail.text == "Hoi")
    }

    @Test func usesTheAddressWhenThereIsNoName() {
        #expect(message("From: <a@example.com>\n\nHi").sender == "a@example.com")
        #expect(message("From: a@example.com\n\nHi").sender == "a@example.com")
    }

    @Test func readsNestedPartsAndSkipsAttachments() {
        let mail = message("""
        Content-Type: multipart/mixed; boundary=outer

        --outer
        Content-Type: multipart/alternative; boundary="inner"

        --inner
        Content-Type: text/plain; charset=iso-8859-1
        Content-Transfer-Encoding: quoted-printable

        Uw afspraak is om 14:20 bij caf=E9 =
        Zo
        --inner
        Content-Type: text/html

        <p>Uw afspraak</p>
        --inner--
        --outer
        Content-Type: text/plain
        Content-Disposition: attachment; filename="log.txt"

        secret
        --outer
        Content-Type: application/octet-stream; name="Invite.ICS"
        Content-Transfer-Encoding: base64

        QkVHSU46VkNBTEVOREFS
        --outer--
        """)
        #expect(mail.text.contains("bij café Zo"))
        #expect(!mail.text.contains("secret"))
        #expect(mail.invitations == ["BEGIN:VCALENDAR"])
    }

    @Test func survivesMessagesThatWereCutOff() {
        let whole = SampleMailServer.inbox(on: day)[0]
        for length in stride(from: 0, to: whole.utf8.count, by: 7) {
            _ = MailMessage(raw: Data(whole.utf8.prefix(length))).statedEvents()
        }
        #expect(message("Content-Type: multipart/mixed; boundary=a\n\n--a\nContent-Type: text/plain\n\nHal").text == "Hal")
    }

    @Test func turnsMarkupIntoLines() {
        let html = "<head><style>p{}</style></head><!-- <p>no</p> --><P>Tom &amp; Jan</P><td>14:20</td><td>uur</td>"
            + "<script>bad()</script><br/>&#8364;5 &unknown; 3 < 4"
        #expect(HTMLText.plain(html) == "Tom & Jan\n14:20 uur\n€5 &unknown; 3")
        #expect(HTMLText.plain("<p>a\n b") == "a b")
    }
}

struct InvitationTests {
    @Test func convertsToTheDevicesClock() {
        let utc = invitation("UID:1\r\nSUMMARY:Call\r\nDTSTART:20270105T090000Z\r\nDTEND:20270105T094500Z")
        #expect(utc.first?.startMinute == 600)
        #expect(utc.first?.durationMinutes == 45)
        let outlook = invitation("SUMMARY:Call\r\nDTSTART;TZID=\"GMT Standard Time\":20270105T233000\r\nDURATION:PT1H30M")
        #expect(outlook.first?.day == day.adding(days: 1))
        #expect(outlook.first?.startMinute == 30)
        #expect(outlook.first?.durationMinutes == 90)
    }

    @Test func readsAllDayAndFoldedText() {
        let event = invitation("SUMMARY:Long \r\n name\\, yes\r\nDTSTART;VALUE=DATE:20270105").first
        #expect(event == MailEvent(title: "Long name, yes", emoji: "📅", day: day, startMinute: nil))
    }

    @Test func ignoresCancellationsAnswersAndAlarms() {
        let start = "SUMMARY:Call\r\nDTSTART:20270105T090000"
        #expect(invitation(start, header: "METHOD:CANCEL\r\n").isEmpty)
        #expect(invitation(start, header: "METHOD:REPLY\r\n").isEmpty)
        #expect(invitation(start + "\r\nSTATUS:CANCELLED").isEmpty)
        #expect(invitation("DTSTART:20271305T090000\r\nSUMMARY:x").isEmpty)
        let alarm = invitation(start + "\r\nBEGIN:VALARM\r\nDURATION:PT5M\r\nEND:VALARM")
        #expect(alarm.first?.durationMinutes == 60)
    }
}

struct BookingTests {
    @Test func readsAFlightInLocalTimes() {
        let events = Booking.events(in: """
        [{"@type":"FlightReservation","reservationFor":{"flightNumber":"1001","airline":{"iataCode":"KL"},
        "departureAirport":{"iataCode":"AMS","name":"Schiphol"},"arrivalAirport":{"iataCode":"LHR"},
        "departureTime":"2027-01-05T09:30:00+01:00","arrivalTime":"2027-01-05T09:50:00+00:00"}}]
        """, timeZone: TimeZone(identifier: "America/New_York")!)
        #expect(events.first?.title == "KL1001 AMS → LHR")
        #expect(events.first?.startMinute == 9 * 60 + 30)
        #expect(events.first?.durationMinutes == 80)
        #expect(events.first?.location == "Schiphol")
    }

    @Test func readsAHotelAndSkipsCancelledOnes() {
        func hotel(_ status: String) -> [MailEvent] {
            Booking.events(in: """
            {"@graph":[{"@type":"http://schema.org/LodgingReservation","reservationStatus":"\(status)",
            "checkinDate":"2027-01-05","checkoutDate":"2027-01-08","reservationFor":{"name":"Hotel &amp; Spa"}}]}
            """, timeZone: amsterdam)
        }
        #expect(hotel("Confirmed").first?.title == "Hotel & Spa")
        #expect(hotel("Confirmed").first?.startMinute == nil)
        #expect(hotel("http://schema.org/ReservationCancelled").isEmpty)
        #expect(Booking.events(in: "not json", timeZone: amsterdam).isEmpty)
        #expect(Booking.events(in: #"{"@type":"Event","name":"Ad","startDate":"2027-01-05"}"#, timeZone: amsterdam).isEmpty)
    }
}

struct DateMentionsTests {
    private func mentions(_ text: String) -> DateMentions {
        DateMentions(text: text, sent: DayKey(year: 2026, month: 12, day: 31), locale: Locale(identifier: "nl_NL"))
    }

    @Test(arguments: [
        "op dinsdag 5 januari 2027", "on January 5th", "op 05-01-2027", "on 1/5/2027", "the 5th of January",
        "2027-01-05", "komende dinsdag om 14:20", "Jan. 5", "5 jan",
    ])
    func findsTheDay(text: String) {
        #expect(mentions(text).mentions(day))
        #expect(mentions(text).mayHoldEvent)
    }

    @Test(arguments: ["op 15 januari", "op 5 februari", "order 5", "05-02-2027", "op woensdag om 14:20", "January 50"])
    func rejectsAnotherDay(text: String) {
        #expect(!mentions(text).mentions(day))
    }

    @Test func readsRelativeDays() {
        #expect(mentions("Tot morgen om 9:00!").mentions(DayKey(year: 2027, month: 1, day: 1)))
        #expect(!mentions("Tot morgen om 9:00!").mentions(day))
    }

    @Test func skipsTextWithoutAPlannedMoment() {
        #expect(!mentions("Korting van 20% op alles, vanaf 9.99").mayHoldEvent)
        #expect(!mentions("Goedemorgen! Fijn weekend").mayHoldEvent)
    }

    @Test func findsTheTime() {
        #expect(mentions("om 14:20 uur").mentions(minute: 860))
        #expect(mentions("om 14.20").mentions(minute: 860))
        #expect(mentions("at 2:20 PM").mentions(minute: 860))
        #expect(mentions("at 2pm").mentions(minute: 840))
        #expect(mentions("om 9 uur").mentions(minute: 540))
        #expect(!mentions("om 14:20").mentions(minute: 840))
        #expect(!mentions("at 2:20 pm").mentions(minute: 140))
    }

    @Test func correctsWhatAModelRead() {
        let text = mentions("Uw afspraak: dinsdag 5 januari om 14:20 uur")
        // The model often assumes the year of the email.
        #expect(text.confirmed(year: 2026, month: 1, day: 5, minute: 860)?.day == day)
        #expect(text.confirmed(year: 2027, month: 1, day: 5, minute: 860)?.minute == 860)
        #expect(text.confirmed(year: 2027, month: 1, day: 5, minute: 900)?.minute == nil)
        #expect(text.confirmed(year: 2027, month: 1, day: 6, minute: 860) == nil)
        #expect(text.confirmed(year: 2027, month: 13, day: 5, minute: nil) == nil)
        #expect(mentions("5 januari 2026").confirmed(year: 2026, month: 1, day: 5, minute: nil) == nil)
    }
}

struct MailServerTests {
    @Test func findsTheServer() {
        #expect(MailServer(address: "me@icloud.com")?.userNames == ["me", "me@icloud.com"])
        #expect(MailServer(address: " Me@Gmail.com ")?.hosts == ["imap.gmail.com"])
        #expect(MailServer(address: "me@hotmail.nl")?.provider == .microsoft)
        #expect(MailServer(address: "me@example.nl")?.hosts == ["imap.example.nl"])
        #expect(MailServer(address: "me@yahoo.co.uk")?.provider == .yahoo)
        #expect(MailServer(address: "me@xs4all.nl")?.hosts == ["imap.mailencloud.kpn.com", "imap.kpnmail.nl"])
        // An own domain that Google runs, and an address that shows it is not from the chosen provider.
        #expect(MailServer(address: "me@example.nl", chosen: .gmail)?.hosts == ["imap.gmail.com"])
        #expect(MailServer(address: "me@hotmail.com", chosen: .gmail)?.provider == .microsoft)
        #expect(MailServer(address: "me@example.nl", chosen: .iCloud)?.userNames == ["me@example.nl"])
        for wrong in ["me", "me@", "@a.nl", "me@a", "a b@c.nl", "a@b@c.nl", "me@a."] {
            #expect(MailServer(address: wrong) == nil)
        }
        #expect(MailServer(address: "me@gmail.com")?.cleaned(password: "ab cd") == "abcd")
        #expect(MailServer(address: "me@example.nl")?.cleaned(password: "ab cd") == "ab cd")
    }
}

struct IMAPClientTests {
    @Test(arguments: [1, 7, 100_000])
    func readsTheInbox(pieceSize: Int) async throws {
        let server = SampleMailServer(messages: SampleMailServer.inbox(on: day), pieceSize: pieceSize)
        let client = IMAPClient(transport: server)
        try await client.signIn(names: ["sample"], password: SampleMailServer.password)
        #expect(try await client.openInbox().validity == 7)
        let ids = try await client.messageIDs(after: 0, since: day)
        #expect(ids == [1, 2, 3, 4, 5])

        var events: [MailEvent] = []
        for id in ids {
            let mail = try #require(try await client.message(id))
            #expect(abs(mail.received.timeIntervalSinceNow) < 2 * 86_400)
            events += mail.content.statedEvents(timeZone: amsterdam)
        }
        #expect(events.map(\.title) == ["Project kickoff", "Bistro Example", "Weekly update"])
        #expect(events.map(\.startMinute) == [600, 1170, 840])
        #expect(events.first?.location == "Main street 1, Utrecht")
        #expect(try await client.message(99) == nil)
        #expect(try await client.messageIDs(after: 5, since: day).isEmpty)
        await client.signOut()
    }

    @Test func triesEveryNameAndReportsARefusal() async {
        let server = SampleMailServer(messages: [])
        await #expect(throws: MailError.signInRefused) {
            try await IMAPClient(transport: server).signIn(names: ["me", "me@icloud.com"], password: "wrong \"one\"")
        }
        let commands = await server.commands
        #expect(commands == [#"A1 LOGIN "me" "wrong \"one\"""#, #"A2 LOGIN "me@icloud.com" "wrong \"one\"""#])
    }

    @Test func neverSendsAPasswordThatHoldsACommand() async {
        let server = SampleMailServer(messages: [])
        await #expect(throws: MailError.signInRefused) {
            try await IMAPClient(transport: server).signIn(names: ["me"], password: "x\"\r\nA2 DELETE INBOX")
        }
        #expect(await server.commands.isEmpty)
    }

    @Test func reportsAClosedConnection() async {
        struct Closed: MailTransport {
            func send(_ data: Data) {}
            func receive() -> Data { Data() }
            func close() {}
        }
        await #expect(throws: MailError.unreachable) {
            try await IMAPClient(transport: Closed()).signIn(names: ["me"], password: "x")
        }
    }

    @Test func dentistLetterPassesTheChecks() {
        let letter = message(SampleMailServer.inbox(on: day)[2])
        let mentions = DateMentions(text: letter.text, sent: day.adding(days: -7))
        #expect(letter.statedEvents().isEmpty)
        #expect(mentions.mayHoldEvent && mentions.mentions(day) && mentions.mentions(minute: 860))
        let news = message(SampleMailServer.inbox(on: day)[3])
        #expect(!DateMentions(text: news.text, sent: day).mayHoldEvent)
    }
}

struct VideoCallTests {
    @Test(arguments: [
        ("https://teams.microsoft.com/l/meetup-join/19%3ameeting_a%40thread.v2/0?context=%7b%7d", "Microsoft Teams"),
        ("https://teams.live.com/meet/9312345?p=abc", "Microsoft Teams"),
        ("https://us02web.zoom.us/j/8812345678?pwd=x.1", "Zoom"),
        ("https://meet.google.com/abc-defg-hij", "Google Meet"),
        ("https://firma.webex.com/firma/j.php?MTID=m1", "Webex"),
    ])
    func findsTheMeeting(link: String, name: String) {
        #expect(VideoCall.first(in: "Join here: \(link).\nBye")?.link == link)
        #expect(VideoCall.first(in: "<a href=\"\(link)\">Join</a>")?.name == name)
    }

    @Test func readsWrappedLinks() {
        let wrapped = "https://eur03.safelinks.protection.outlook.com/?url=https%3A%2F%2Fteams.microsoft.com%2Fmeet%2F12&amp;data=05"
        #expect(VideoCall.first(in: "<\(wrapped)>")?.link == "https://teams.microsoft.com/meet/12")
    }

    @Test(arguments: [
        "https://support.zoom.us/hc/en", "https://meet.google.com/tel/abc-defg-hij", "http://zoom.us/j/1",
        "https://zoom.us.example.com/j/1", "https://notzoom.us/j/1", "https://aka.ms/JoinTeamsMeeting",
    ])
    func ignoresOtherLinks(link: String) {
        #expect(VideoCall.first(in: link) == nil)
    }

    @Test func putsTheCallOnTheInvitation() {
        let teams = message(SampleMailServer.inbox(on: day)[4]).statedEvents(timeZone: amsterdam)
        #expect(teams.count == 1)
        #expect(teams.first?.call?.name == "Microsoft Teams")
        #expect(teams.first?.location == "")
        #expect(teams.first?.emoji == "🎥")
        #expect(teams.first?.startMinute == 840)
        #expect(teams.first?.durationMinutes == 30)
        let meet = invitation("SUMMARY:Call\r\nDTSTART:20270105T090000Z\r\nX-GOOGLE-CONFERENCE:https://meet.google.com/abc-defg-hij")
        #expect(meet.first?.call?.name == "Google Meet")
    }
}

struct RepeatingInvitationTests {
    private func event(_ rule: String) -> MailEvent? {
        invitation("UID:1\r\nSUMMARY:Call\r\nDTSTART:20270105T090000\r\nRRULE:\(rule)").first
    }

    @Test func readsPatternsATaskCanHave() {
        #expect(event("FREQ=WEEKLY;BYDAY=TU")?.repeatRule == .weekly)
        #expect(event("FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;UNTIL=20270131T080000Z")?.repeatRule == .weekdays)
        #expect(event("FREQ=WEEKLY;UNTIL=20270131T080000Z")?.repeatEnd == DayKey(year: 2027, month: 1, day: 31))
        #expect(event("FREQ=WEEKLY;COUNT=3")?.repeatEnd == DayKey(year: 2027, month: 1, day: 19))
        #expect(event("FREQ=WEEKLY;INTERVAL=2;BYDAY=TU")?.repeatRule == .biweekly)
        #expect(event("FREQ=WEEKLY;INTERVAL=2;COUNT=3")?.repeatEnd == DayKey(year: 2027, month: 2, day: 2))
        #expect(event("FREQ=WEEKLY;INTERVAL=3")?.repeatRule == nil)
        #expect(event("FREQ=DAILY;INTERVAL=2")?.repeatRule == nil)
        #expect(event("FREQ=WEEKLY;BYDAY=MO,WE")?.repeatRule == nil)
        #expect(event("FREQ=MONTHLY;BYDAY=1TU")?.repeatRule == nil)
    }

    @Test func movesOnToTheNextDay() {
        let later = DayKey(year: 2027, month: 1, day: 14)
        #expect(event("FREQ=WEEKLY")?.upcoming(from: later)?.day == DayKey(year: 2027, month: 1, day: 19))
        #expect(event("FREQ=WEEKLY;COUNT=2")?.upcoming(from: later) == nil)
        #expect(event("FREQ=WEEKLY;INTERVAL=3")?.upcoming(from: later) == nil)
        #expect(event("FREQ=WEEKLY")?.upcoming(from: day)?.day == day)
    }
}

struct AppointmentFinderTests {
    private let sent = DayKey(year: 2026, month: 12, day: 28)

    private func find(_ subject: String, _ text: String, headers: String = "", region: String = "nl_NL") -> MailEvent? {
        let mail = message("From: Praktijk Zon <a@example.com>\nSubject: \(subject)\n\(headers)\n\(text)")
        let mentions = DateMentions(text: "\(subject)\n\(mail.text)", sent: sent, locale: Locale(identifier: region))
        return mail.likelyEvents(mentions).first
    }

    @Test func findsADayGivenOnlyByName() {
        // The email is from a Monday.
        let friday = find("Afspraak tandarts", "Je afspraak is vrijdag om 15:00 uur.")
        #expect(friday?.day == DayKey(year: 2027, month: 1, day: 1))
        #expect(friday?.startMinute == 15 * 60)
        #expect(find("Meeting", "See you Monday at 3 pm.")?.day == sent.adding(days: 7))
        #expect(find("Your dentist appointment", "It is today at 16:00.")?.day == sent)
        // The date that belongs to the weekday is over, or it is not clear which week is meant.
        #expect(find("Meeting", "Notes of Tuesday 22 December 2026 at 15:00.") == nil)
        #expect(find("Meeting", "Can we meet next Friday at 15:00?") == nil)
        #expect(find("Meeting", "Thanks for last Friday at 15:00.") == nil)
        #expect(find("Meeting", "The sun is out at 15:00.") == nil)
    }

    @Test func findsADentistsAppointment() {
        let event = find("Bevestiging van uw afspraak", "Uw controle bij de tandarts is op dinsdag 5 januari 2027 om 14:20 uur.")
        #expect(event?.title == "Praktijk Zon: Bevestiging van uw afspraak")
        #expect(event?.emoji == "🦷")
        #expect(event?.day == day)
        #expect(event?.startMinute == 860)
    }

    @Test(arguments: [
        "Afspraak: 05-01-2027, 14.20 uur", "5 januari om 14.20", "Om 14:20 op 5 jan verwachten we u", "Tuesday, January 5th at 2:20 PM",
        "Wanneer: 5 jan. 2027 14:20 - 15:00", "Date: 2027-01-05 Time: 14:20",
    ])
    func readsManyWaysToWriteIt(text: String) {
        let event = find("Je afspraak", text)
        #expect(event?.day == day)
        #expect(event?.startMinute == 860)
        #expect(event?.durationMinutes == (text.contains("15:00") ? 40 : 60))
    }

    @Test func readsAZoomInvitationInAmericanStyle() {
        let event = find(
            "Fwd: Sales sync", "Topic: Sales sync\nTime: 1/5/2027 02:00 PM\nhttps://us02web.zoom.us/j/88?pwd=1", region: "en_US"
        )
        #expect(event?.title == "Sales sync")
        #expect(event?.day == day)
        #expect(event?.startMinute == 840)
        #expect(event?.call?.name == "Zoom")
    }

    @Test func leavesOtherMailAlone() {
        let when = "op 5 januari 2027 om 14:20"
        #expect(find("Je bestelling", "Je pakket is verzonden \(when)") == nil)
        #expect(find("Afspraak geannuleerd", "Uw afspraak \(when) gaat niet door") == nil)
        #expect(find("Winterdeals", "Maak een afspraak \(when)", headers: "List-Unsubscribe: <x>\n") == nil)
        #expect(find("Je afspraak", "Uw afspraak was op 5 december 2026 om 14:20") == nil)
        #expect(find("Je afspraak", "Uw afspraak kost 12.50, betaal voor 5 januari") == nil)
        #expect(find("Je afspraak", "Bel ons om een afspraak te maken") == nil)
    }
}

struct MicrosoftMailTests {
    private let signIn = WebSignIn(service: .microsoft(clientID: "app id"), state: "s1", verifier: "v1")

    private func body(_ request: URLRequest?) -> String { String(decoding: request?.httpBody ?? Data(), as: UTF8.self) }

    @Test func asksOnlyToReadMail() {
        let page = signIn.page(challenge: "c1").absoluteString
        #expect(page.hasPrefix("https://login.microsoftonline.com/common/oauth2/v2.0/authorize?client_id=app%20id&"))
        #expect(page.contains("graph.microsoft.com%2FMail.Read&"))
        #expect(page.contains("redirect_uri=msauth.com.displini.app%3A%2F%2Fauth&"))
        #expect(page.contains("code_challenge=c1&code_challenge_method=S256"))
        #expect(!page.contains("v1&"))
    }

    @Test func acceptsOnlyTheAnswerToThisSignIn() throws {
        func answer(_ query: String) throws -> URLRequest? {
            try signIn.tokenRequest(after: URL(string: "msauth.com.displini.app://auth?\(query)")!)
        }
        let request = try answer("code=a%2Fb&state=s1")
        #expect(body(request).contains("code=a%2Fb&"))
        #expect(body(request).contains("code_verifier=v1"))
        #expect(try answer("error=access_denied&state=s1") == nil)
        #expect(throws: MailError.unexpectedAnswer) { try answer("code=a&state=other") }
        #expect(throws: MailError.unexpectedAnswer) { try answer("error=server_error&state=s1") }
    }

    @Test func readsTokens() throws {
        let claims = Data(#"{"preferred_username":"sam@outlook.com"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        let json = #"{"access_token":"a","refresh_token":"r","id_token":"x.\#(claims).y"}"#
        let tokens = try WebSignIn.tokens(from: Data(json.utf8), status: 200)
        #expect(tokens == .init(access: "a", refresh: "r", address: "sam@outlook.com", scopes: []))
        #expect(throws: MailError.signInExpired) {
            try WebSignIn.tokens(from: Data(#"{"error":"invalid_grant"}"#.utf8), status: 400)
        }
        #expect(throws: MailError.unreachable) { try WebSignIn.tokens(from: Data(), status: 503) }
        #expect(body(WebSignIn.Service.microsoft(clientID: "app").refreshRequest(token: "r+1")).contains("refresh_token=r%2B1"))
    }

    @Test func readsTheInbox() async throws {
        let mails = SampleMailServer.inbox(on: day)
        let inbox = MicrosoftInbox(token: "t") { request, _ in
            let url = request.url!
            #expect(request.httpMethod ?? "GET" == "GET")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t")
            #expect(url.host == "graph.microsoft.com")
            if url.path.hasSuffix("$value") {
                return url.absoluteString.contains("/messages/id%2F1%3D/") ? (Data(mails[0].utf8), 200) : (Data(), 404)
            }
            if url.query?.contains("page=2") == true {
                return (Data(#"{"value":[{"id":"id/1=","receivedDateTime":"2027-01-01T10:00:00Z"}],"@odata.nextLink":"https://example.com/x"}"#.utf8), 200)
            }
            #expect(url.absoluteString.contains("ge%202027-01-01T09%3A00%3A00Z"))
            return (Data(#"""
                {"value":[{"id":"new","receivedDateTime":"2027-01-01T11:00:00Z"}],
                "@odata.nextLink":"https://graph.microsoft.com/v1.0/me/messages?page=2"}
                """#.utf8), 200)
        }
        // January 1, 2027 at 9:00 in London.
        let start = 1_798_794_000
        let found = try await inbox.references(after: start, since: DayKey(year: 2026, month: 12, day: 1))
        #expect(found == [.init(position: start + 3600, id: "id/1="), .init(position: start + 7200, id: "new")])
        #expect(try await inbox.message(found[0])?.content.statedEvents().first?.title == "Project kickoff")
        #expect(try await inbox.message(found[1]) == nil)
    }

    @Test func saysWhenToSignInAgain() async {
        let expired = MicrosoftInbox(token: "t") { _, _ in (Data(), 401) }
        await #expect(throws: MailError.signInExpired) { try await expired.references(after: 0, since: day) }
        let busy = MicrosoftInbox(token: "t") { _, _ in (Data(), 429) }
        await #expect(throws: MailError.unreachable) { try await busy.references(after: 0, since: day) }
    }
}

struct GoogleTests {
    private let service = WebSignIn.Service.google(clientID: "123-abc.apps.googleusercontent.com")

    @Test func signsInWithTheAddressGoogleExpects() throws {
        #expect(service.redirectScheme == "com.googleusercontent.apps.123-abc")
        let signIn = WebSignIn(service: service, state: "s", verifier: "v")
        let page = signIn.page(challenge: "c").absoluteString
        #expect(page.hasPrefix("https://accounts.google.com/o/oauth2/v2/auth?client_id=123-abc.apps.googleusercontent.com&"))
        #expect(page.contains("redirect_uri=com.googleusercontent.apps.123-abc%3A%2Foauth2redirect&"))
        #expect(page.contains("gmail.readonly%20https"))
        #expect(page.contains("calendar.readonly&"))
        let callback = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=s&code=4%2F0A&scope=email")!
        let request = try signIn.tokenRequest(after: callback)
        #expect(request?.url?.absoluteString == "https://oauth2.googleapis.com/token")
        let body = String(decoding: request?.httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains("code=4%2F0A&"))
    }

    @Test func knowsWhatThePersonAllowed() throws {
        let json = #"{"access_token":"a","scope":"openid \#(GmailInbox.scope)"}"#
        let scopes = try WebSignIn.tokens(from: Data(json.utf8), status: 200).scopes
        #expect(scopes.contains(GmailInbox.scope))
        #expect(!scopes.contains(GoogleCalendar.scope))
    }

    @Test(arguments: [false, true])
    func readsGmail(isCutOff: Bool) async throws {
        let mail = SampleMailServer.inbox(on: day)[0] + (isCutOff ? String(repeating: "x", count: 500_000) : "")
        let raw = Data(mail.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        let inbox = GmailInbox(token: "t") { request, limit in
            let address = request.url!.absoluteString
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t")
            #expect(address.hasPrefix("https://gmail.googleapis.com/gmail/v1/users/me/messages"))
            if address.contains("messages?") {
                #expect(address.contains("labelIds=INBOX&"))
                #expect(address.contains("q=after%3A1798794000"))
                return (Data(#"{"messages":[{"id":"new","threadId":"x"},{"id":"old"}]}"#.utf8), 200)
            }
            if address.contains("messages/gone") { return (Data(), 404) }
            let time = #""internalDate": "1798797600123""#
            if address.contains("format=minimal") { return (Data("{\(time)}".utf8), 200) }
            return (Data(#"{"raw": "\#(raw)", \#(time)}"#.utf8.prefix(limit)), 200)
        }
        let found = try await inbox.references(after: 1_798_794_000, since: DayKey(year: 2026, month: 12, day: 1))
        #expect(found.map(\.id) == ["old", "new"])
        let message = try await inbox.message(found[0])
        #expect(message?.position == 1_798_797_600)
        #expect(message?.content.statedEvents().first?.title == "Project kickoff")
        #expect(try await inbox.message(MailReference(position: 0, id: "gone")) == nil)
    }

    @Test func readsAnEmptyGmail() async throws {
        let inbox = GmailInbox(token: "t") { _, _ in (Data(#"{"resultSizeEstimate":0}"#.utf8), 200) }
        #expect(try await inbox.references(after: 0, since: day).isEmpty)
    }

    @Test func tellsARefusalFromABusyServer() async {
        func inbox(_ body: String) -> GmailInbox { GmailInbox(token: "t") { _, _ in (Data(body.utf8), 403) } }
        await #expect(throws: MailError.notPermitted) {
            try await inbox(#"{"error":{"status":"PERMISSION_DENIED"}}"#).references(after: 0, since: day)
        }
        await #expect(throws: MailError.unreachable) {
            try await inbox(#"{"error":{"errors":[{"reason":"userRateLimitExceeded"}]}}"#).references(after: 0, since: day)
        }
    }

    @Test func readsTheCalendar() async throws {
        let reader = GoogleCalendarReader(token: "t", timeZone: amsterdam) { request, _ in
            let address = request.url!.absoluteString
            #expect(address.hasPrefix("https://www.googleapis.com/calendar/v3/"))
            if address.contains("calendarList") {
                return (Data(#"""
                    {"items":[{"id":"me@gmail.com","summary":"me@gmail.com","summaryOverride":"Mine","backgroundColor":"#9fe1e7",
                    "primary":true},{"id":"off","summary":"Off"}]}
                    """#.utf8), 200)
            }
            #expect(address.contains("calendars/me%40gmail.com/events?singleEvents=true&"))
            #expect(address.contains("timeMin=2027-01-01T00:00:00Z&timeMax=2027-02-01T00:00:00Z"))
            if address.contains("pageToken=p2") {
                return (Data(#"{"items":[{"id":"c","start":{"date":"2027-01-05"},"end":{"date":"2027-01-06"}}]}"#.utf8), 200)
            }
            return (Data(#"""
                {"nextPageToken":"p2","items":[
                {"id":"a","summary":"Dentist","description":"<a href=\"https://teams.microsoft.com/meet/1?p=a\">Join</a>","htmlLink":"https://calendar.google.com/x",
                "start":{"dateTime":"2027-01-05T13:20:00Z"},"end":{"dateTime":"2027-01-05T14:50:00+01:00"}},
                {"id":"b","summary":"No thanks","start":{"dateTime":"2027-01-05T13:20:00Z"},
                "end":{"dateTime":"2027-01-05T14:20:00Z"},"attendees":[{"self":true,"responseStatus":"declined"}]}]}
                """#.utf8), 200)
        }
        let found = try await reader.calendars(
            from: DayKey(year: 2027, month: 1, day: 1), to: DayKey(year: 2027, month: 2, day: 1)
        )
        #expect(found.map(\.name) == ["Mine"])
        #expect(found.first?.colorHex == "9FE1E7")
        let events = try #require(found.first?.events)
        #expect(events.map(\.id) == ["a", "c"])
        #expect(events[0].end.timeIntervalSince(events[0].start) == 1800)
        // Midnight in Amsterdam.
        #expect(events[1].start == ISO8601DateFormatter().date(from: "2027-01-04T23:00:00Z"))
        #expect(events[1].isAllDay)
        #expect(events.map(\.isOnline) == [true, false])
    }
}
