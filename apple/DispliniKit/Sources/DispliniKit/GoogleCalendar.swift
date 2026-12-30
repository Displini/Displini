import Foundation

/// A calendar in someone's Google account, with its events.
public struct GoogleCalendar: Codable, Equatable, Identifiable, Sendable {
    public struct Event: Codable, Equatable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let start: Date
        /// For a whole day, midnight after the last day.
        public let end: Date
        public let isAllDay: Bool
        /// Whether it has a link for a video call.
        public let isOnline: Bool
        /// Where to change it.
        public let link: String
    }

    public static let scope = "https://www.googleapis.com/auth/calendar.readonly"

    public let id: String
    public let name: String
    /// Six hexadecimal digits.
    public let colorHex: String
    public var events: [Event]
}

/// Reads calendars after "Sign in with Google". It can't change any.
public struct GoogleCalendarReader: Sendable {
    private static let base = "https://www.googleapis.com/calendar/v3/"

    private let google: GoogleAccess
    private let calendar: Calendar

    public init(token: String, timeZone: TimeZone = .current, fetch: @escaping WebFetch) {
        google = GoogleAccess(token: token, fetch: fetch)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    /// The calendars that are ticked in Google Calendar, with their events between two days.
    public func calendars(from first: DayKey, to last: DayKey) async throws -> [GoogleCalendar] {
        struct Page: Decodable {
            struct Item: Decodable {
                let id: String
                let summary: String?
                let summaryOverride: String?
                let backgroundColor: String?
                let selected: Bool?
                let primary: Bool?
            }
            let items: [Item]?
            let nextPageToken: String?
        }
        var found: [GoogleCalendar] = []
        var next: String? = ""
        while let page = next {
            let answer = try await google.list(Page.self, Self.base + "users/me/calendarList?maxResults=250" + Self.query(page))
            for item in answer.items ?? [] where item.selected == true || item.primary == true {
                found.append(GoogleCalendar(
                    id: item.id, name: item.summaryOverride ?? item.summary ?? item.id,
                    colorHex: String((item.backgroundColor ?? "#888888").dropFirst()).uppercased(),
                    events: try await events(of: item.id, from: first, to: last)
                ))
            }
            next = answer.nextPageToken
        }
        return found
    }

    private func events(of id: String, from first: DayKey, to last: DayKey) async throws -> [GoogleCalendar.Event] {
        struct Page: Decodable {
            struct Time: Decodable {
                let date: String?
                let dateTime: String?
            }
            struct Guest: Decodable {
                let me: Bool?
                let responseStatus: String?

                enum CodingKeys: String, CodingKey {
                    case me = "self"
                    case responseStatus
                }
            }
            struct Item: Decodable {
                let id: String
                let summary: String?
                let start: Time?
                let end: Time?
                let htmlLink: String?
                let hangoutLink: String?
                let location: String?
                let description: String?
                let attendees: [Guest]?
            }
            let items: [Item]?
            let nextPageToken: String?
        }
        // One entry for every day of a repeating event.
        let address = Self.base + "calendars/\(id.formEscaped)/events?singleEvents=true&orderBy=startTime"
            + "&maxResults=2500&maxAttendees=1&timeZone=UTC&timeMin=\(first.string)T00:00:00Z&timeMax=\(last.string)T00:00:00Z"
        var found: [GoogleCalendar.Event] = []
        var next: String? = ""
        while let page = next {
            let answer = try await google.list(Page.self, address + Self.query(page))
            for item in answer.items ?? [] {
                // An invitation the person said no to.
                if item.attendees?.contains(where: { $0.me == true && $0.responseStatus == "declined" }) == true { continue }
                let isAllDay = item.start?.date != nil
                guard let start = date(item.start?.date, item.start?.dateTime),
                      let end = date(item.end?.date, item.end?.dateTime)
                else { continue }
                found.append(GoogleCalendar.Event(
                    id: item.id, title: item.summary ?? "", start: start, end: max(start, end), isAllDay: isAllDay,
                    isOnline: !isAllDay && (item.hangoutLink != nil
                        || VideoCall.first(in: "\(item.location ?? "") \(item.description ?? "")") != nil),
                    link: item.htmlLink ?? ""
                ))
            }
            next = answer.nextPageToken
        }
        return found
    }

    /// Reads `2027-01-05`, or `2027-01-05T09:30:00Z` with any offset.
    private func date(_ day: String?, _ time: String?) -> Date? {
        if let day { return DayKey(day).map { $0.date(calendar: calendar) }.map(calendar.startOfDay) }
        guard let time, let clock = try? Date(String(time.prefix(19)) + "Z", strategy: .iso8601) else { return nil }
        let offset = time.dropFirst(19).drop { $0 == "." || $0.isNumber }
        let parts = offset.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return clock }
        let seconds = Double(parts[0] * 3600 + parts[1] * 60)
        return clock.addingTimeInterval(offset.first == "-" ? seconds : -seconds)
    }

    private static func query(_ page: String) -> String { page.isEmpty ? "" : "&pageToken=\(page.formEscaped)" }
}
