import Foundation

/// Something in an email that could go on a day. It is only a proposal until the person adds it.
public struct MailEvent: Hashable, Sendable {
    public static let defaultDuration = 60

    public var title: String
    public var emoji: String
    public var day: DayKey
    /// Minutes after midnight, or nil for all day.
    public var startMinute: Int?
    public var durationMinutes: Int
    public var location: String
    /// The invitation's own id, which stays the same when the sender moves the event.
    public var invitationID: String
    public private(set) var call: VideoCall?
    public var repeatRule: RepeatRule?
    /// The last day of a repeating event, or nil for no end.
    public var repeatEnd: DayKey?

    public init(
        title: String, emoji: String, day: DayKey, startMinute: Int?,
        durationMinutes: Int = defaultDuration, location: String = "", invitationID: String = ""
    ) {
        self.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        self.emoji = emoji
        self.day = day
        self.startMinute = startMinute
        self.durationMinutes = min(max(durationMinutes, 5), Timeline.minutesPerDay)
        self.location = String(location.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        self.invitationID = invitationID
    }

    mutating func setCall(_ call: VideoCall) {
        self.call = call
        if emoji == "📅" { emoji = "🎥" }
        // Teams writes "Microsoft Teams Meeting" there, and Zoom its link.
        if location.contains("://") || location.localizedCaseInsensitiveContains(call.name) { location = "" }
    }

    /// The event on its first day from `today` on, or nil when it is over.
    public func upcoming(from today: DayKey) -> MailEvent? {
        guard day < today else { return self }
        guard let repeatRule else { return nil }
        let schedule = Schedule(start: day, rule: repeatRule, end: repeatEnd)
        guard let next = (0...366).lazy.map({ today.adding(days: $0) }).first(where: schedule.occurs) else { return nil }
        var event = self
        event.day = next
        return event
    }
}

extension MailMessage {
    /// Events the sender described in a form made for computers. These need no language model.
    public func statedEvents(timeZone: TimeZone = .current) -> [MailEvent] {
        let invited = invitations.flatMap { Invitation.events(in: $0, timeZone: timeZone) }
        let booked = HTMLText.structuredData(in: html).flatMap { Booking.events(in: $0, timeZone: timeZone) }
        var seen = Set<MailEvent>()
        return withCall(invited.isEmpty ? booked : invited).filter { !$0.title.isEmpty && seen.insert($0).inserted }
    }
}

/// A time as written in an email.
struct StatedTime {
    let day: DayKey
    let minute: Int?
    let instant: Date?

    /// A time on the device's clock.
    init(instant: Date, timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let time = calendar.dateComponents([.hour, .minute], from: instant)
        day = DayKey(instant, calendar: calendar)
        minute = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        self.instant = instant
    }

    /// The clock time as written, wherever that is.
    init?(year: Int, month: Int, day: Int, hour: Int?, minute: Int?, writtenIn timeZone: TimeZone) {
        guard (2000...2100).contains(year), (1...12).contains(month),
              (1...DayKey.daysIn(month: month, year: year)).contains(day),
              (0...23).contains(hour ?? 0), (0...59).contains(minute ?? 0)
        else { return nil }
        self.day = DayKey(year: year, month: month, day: day)
        self.minute = hour.map { $0 * 60 + (minute ?? 0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        instant = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour ?? 0, minute: minute ?? 0
        ))
    }

    func minutes(until end: StatedTime?) -> Int? {
        guard let instant, let end = end?.instant, end > instant else { return nil }
        return Int(end.timeIntervalSince(instant) / 60)
    }
}

/// Reads iCalendar files, the format of meeting invitations.
enum Invitation {
    private struct Property {
        let parameters: [String: String]
        let value: String
    }

    static func events(in file: String, timeZone: TimeZone) -> [MailEvent] {
        let unfolded = file.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")
        var events: [MailEvent] = []
        var properties: [String: Property] = [:]
        var nesting: [String] = []
        for line in unfolded.split(separator: "\n") {
            guard let (name, property) = read(line) else { continue }
            switch name {
            case "BEGIN":
                nesting.append(property.value.uppercased())
                if nesting.last == "VEVENT" { properties = [:] }
            case "END":
                if nesting.last == "VEVENT", let event = event(properties, timeZone: timeZone) { events.append(event) }
                _ = nesting.popLast()
            case "METHOD":
                // A cancellation, or someone else's answer to an invitation.
                guard ["REQUEST", "PUBLISH", "ADD"].contains(property.value.uppercased()) else { return [] }
            default:
                // Alarms inside an event have properties with the same names.
                if nesting.last == "VEVENT", properties[name] == nil { properties[name] = property }
            }
        }
        return events
    }

    private static func event(_ properties: [String: Property], timeZone: TimeZone) -> MailEvent? {
        guard properties["STATUS"]?.value.uppercased() != "CANCELLED",
              let start = properties["DTSTART"].flatMap({ time($0, timeZone: timeZone) })
        else { return nil }
        let end = properties["DTEND"].flatMap { time($0, timeZone: timeZone) }
        let length = properties["DURATION"].flatMap { minutes(inDuration: $0.value) }
        var event = MailEvent(
            title: unescape(properties["SUMMARY"]?.value ?? ""),
            emoji: "📅",
            day: start.day,
            startMinute: start.minute,
            durationMinutes: start.minutes(until: end) ?? length ?? MailEvent.defaultDuration,
            location: unescape(properties["LOCATION"]?.value ?? ""),
            // One moved day of a series is an event of its own.
            invitationID: (properties["UID"]?.value ?? "") + (properties["RECURRENCE-ID"].map { "/\($0.value)" } ?? "")
        )
        let links = ["X-GOOGLE-CONFERENCE", "X-MICROSOFT-SKYPETEAMSMEETINGURL", "LOCATION", "URL", "DESCRIPTION"]
        if let call = links.lazy.compactMap({ properties[$0] }).compactMap({
            VideoCall.first(in: unescape($0.value))
        }).first { event.setCall(call) }
        if let rule = properties["RRULE"] {
            (event.repeatRule, event.repeatEnd) = repetition(rule.value, from: event.day, timeZone: timeZone)
        }
        return event
    }

    /// Reads `FREQ=WEEKLY;BYDAY=MO`. A pattern that a task can't have gives nil, and then only the first day counts.
    private static func repetition(_ text: String, from start: DayKey, timeZone: TimeZone) -> (RepeatRule?, DayKey?) {
        var fields: [String: String] = [:]
        for field in text.uppercased().split(separator: ";") {
            let pair = field.split(separator: "=", maxSplits: 1)
            if pair.count == 2 { fields[String(pair[0])] = String(pair[1]) }
        }
        let days = Set((fields["BYDAY"] ?? "").split(separator: ",").map(String.init))
        let workdays: Set = ["MO", "TU", "WE", "TH", "FR"]
        let interval = fields["INTERVAL"] ?? "1"
        guard interval == "1" || (interval == "2" && fields["FREQ"] == "WEEKLY"), fields["BYSETPOS"] == nil else {
            return (nil, nil)
        }
        let rule: RepeatRule? = switch fields["FREQ"] {
        case "DAILY": days.isEmpty ? .daily : (days == workdays ? .weekdays : nil)
        case "WEEKLY" where interval == "2": days.count <= 1 ? .biweekly : nil
        case "WEEKLY": days.count <= 1 ? .weekly : (days == workdays ? .weekdays : nil)
        case "MONTHLY": days.isEmpty ? .monthly : nil
        case "YEARLY": days.isEmpty ? .yearly : nil
        default: nil
        }
        guard let rule else { return (nil, nil) }
        if let until = fields["UNTIL"] {
            return (rule, time(Property(parameters: [:], value: until), timeZone: timeZone)?.day)
        }
        if let count = fields["COUNT"].flatMap({ Int($0) }), count > 0 {
            let schedule = Schedule(start: start, rule: rule)
            let days = (0...3660).lazy.map { start.adding(days: $0) }.filter(schedule.occurs)
            return (rule, days.prefix(count).reduce(start) { max($0, $1) })
        }
        return (rule, nil)
    }

    /// Reads `NAME;KEY=value:text`, where a quoted value may hold a colon.
    private static func read(_ line: Substring) -> (String, Property)? {
        var isQuoted = false
        guard let colon = line.firstIndex(where: { character in
            if character == "\"" { isQuoted.toggle() }
            return character == ":" && !isQuoted
        }) else { return nil }
        let pieces = line[..<colon].split(separator: ";")
        guard let name = pieces.first else { return nil }
        var parameters: [String: String] = [:]
        for piece in pieces.dropFirst() {
            let pair = piece.split(separator: "=", maxSplits: 1)
            if pair.count == 2 {
                parameters[pair[0].uppercased()] = pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return (name.uppercased(), Property(parameters: parameters, value: value))
    }

    private static func time(_ property: Property, timeZone: TimeZone) -> StatedTime? {
        let digits = property.value.filter(\.isNumber).compactMap(\.wholeNumberValue)
        guard digits.count >= 8 else { return nil }
        func number(_ range: Range<Int>) -> Int { digits[range].reduce(0) { $0 * 10 + $1 } }
        let hasTime = digits.count >= 12
        let zone: TimeZone = property.value.hasSuffix("Z")
            ? .gmt
            : property.parameters["TZID"].flatMap(Self.zone) ?? timeZone
        let written = StatedTime(
            year: number(0..<4), month: number(4..<6), day: number(6..<8),
            hour: hasTime ? number(8..<10) : nil, minute: hasTime ? number(10..<12) : nil, writtenIn: zone
        )
        guard hasTime, let instant = written?.instant else { return written }
        return StatedTime(instant: instant, timeZone: timeZone)
    }

    /// Outlook names zones in its own way.
    private static let windowsZones = [
        "W. Europe Standard Time": "Europe/Berlin", "Romance Standard Time": "Europe/Paris",
        "Central Europe Standard Time": "Europe/Budapest", "Central European Standard Time": "Europe/Warsaw",
        "GMT Standard Time": "Europe/London", "Greenwich Standard Time": "Atlantic/Reykjavik",
        "GTB Standard Time": "Europe/Bucharest", "FLE Standard Time": "Europe/Kiev",
        "Turkey Standard Time": "Europe/Istanbul", "Morocco Standard Time": "Africa/Casablanca",
        "Eastern Standard Time": "America/New_York", "Central Standard Time": "America/Chicago",
        "Mountain Standard Time": "America/Denver", "Pacific Standard Time": "America/Los_Angeles",
        "India Standard Time": "Asia/Kolkata", "China Standard Time": "Asia/Shanghai",
        "Tokyo Standard Time": "Asia/Tokyo", "AUS Eastern Standard Time": "Australia/Sydney", "UTC": "GMT",
    ]

    private static func zone(_ name: String) -> TimeZone? {
        TimeZone(identifier: windowsZones[name] ?? name)
    }

    /// Reads a length such as `PT1H30M` or `P1D`.
    private static func minutes(inDuration text: String) -> Int? {
        var total = 0, number = 0
        for character in text {
            if let digit = character.wholeNumberValue {
                number = min(number * 10 + digit, 100_000)
                continue
            }
            switch character {
            case "W": total += number * 7 * 1440
            case "D": total += number * 1440
            case "H": total += number * 60
            case "M": total += number
            default: break
            }
            number = 0
        }
        return total > 0 ? total : nil
    }

    private static func unescape(_ text: String) -> String {
        var result = ""
        var isEscaped = false
        for character in text {
            if isEscaped {
                result.append(character == "n" || character == "N" ? " " : character)
                isEscaped = false
            } else if character == "\\" {
                isEscaped = true
            } else {
                result.append(character)
            }
        }
        return result
    }
}

/// Reads schema.org reservations, which airlines, hotels and ticket shops put in their emails.
enum Booking {
    static func events(in json: String, timeZone: TimeZone) -> [MailEvent] {
        guard let root = try? JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed) else {
            return []
        }
        return objects(in: root).compactMap { event($0, timeZone: timeZone) }
    }

    private static func objects(in value: Any) -> [[String: Any]] {
        if let list = value as? [Any] { return list.flatMap(objects) }
        guard let object = value as? [String: Any] else { return [] }
        return object["@graph"].map(objects) ?? [object]
    }

    private static func event(_ object: [String: Any], timeZone: TimeZone) -> MailEvent? {
        guard !text(object["reservationStatus"]).contains("Cancel") else { return nil }
        let what = first(object["reservationFor"])
        func make(
            _ emoji: String, _ title: String, start: Any?, end: Any? = nil, place: Any?, usesLength: Bool = true
        ) -> MailEvent? {
            guard let start = time(start, timeZone: timeZone) else { return nil }
            let length = usesLength ? start.minutes(until: time(end, timeZone: timeZone)) : nil
            return MailEvent(
                title: title, emoji: emoji, day: start.day, startMinute: start.minute,
                durationMinutes: length ?? MailEvent.defaultDuration, location: location(place)
            )
        }
        func route(_ from: String, _ to: String) -> String {
            [name(what[from]), name(what[to])].filter { !$0.isEmpty }.joined(separator: " → ")
        }

        switch text(object["@type"]).split(separator: "/").last {
        case "FlightReservation":
            let airline = first(what["airline"] ?? what["provider"])
            let number = text(what["flightNumber"])
            let code = text(airline["iataCode"])
            let flight = number.hasPrefix(code) ? number : code + number
            return make(
                "✈️", "\(flight) \(route("departureAirport", "arrivalAirport"))",
                start: what["departureTime"], end: what["arrivalTime"], place: what["departureAirport"]
            )
        case "TrainReservation":
            return make(
                "🚆", route("departureStation", "arrivalStation"),
                start: what["departureTime"], end: what["arrivalTime"], place: what["departureStation"]
            )
        case "BusReservation":
            return make(
                "🚌", route("departureBusStop", "arrivalBusStop"),
                start: what["departureTime"], end: what["arrivalTime"], place: what["departureBusStop"]
            )
        case "LodgingReservation":
            // Only the arrival takes time on the day, not the whole stay.
            return make(
                "🏨", name(what), start: object["checkinTime"] ?? object["checkinDate"], place: what, usesLength: false
            )
        case "FoodEstablishmentReservation":
            return make("🍽️", name(what), start: object["startTime"], end: object["endTime"], place: what)
        case "EventReservation":
            return make("🎟️", name(what), start: what["startDate"], end: what["endDate"], place: what["location"])
        case "RentalCarReservation":
            let pickup = object["pickupLocation"]
            return make("🚗", name(what), start: object["pickupTime"], place: pickup, usesLength: false)
        default:
            return nil
        }
    }

    private static func first(_ value: Any?) -> [String: Any] {
        (value as? [String: Any]) ?? (value as? [Any])?.first as? [String: Any] ?? [:]
    }

    private static func text(_ value: Any?) -> String {
        if let list = value as? [Any] { return text(list.first) }
        if let number = value as? NSNumber { return number.stringValue }
        return HTMLText.decodeEntities(value as? String ?? "")
    }

    /// Airports are known by their code.
    private static func name(_ value: Any?) -> String {
        let object = first(value)
        let code = text(object["iataCode"])
        return code.isEmpty ? text(object["name"]) : code
    }

    private static func location(_ value: Any?) -> String {
        let place = first(value)
        let address = first(place["address"])
        let parts = address.isEmpty
            ? [text(place["address"])]
            : ["streetAddress", "postalCode", "addressLocality"].map { text(address[$0]) }
        return ([text(place["name"])] + parts).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Reads `2027-01-05T09:30:00+01:00`. A booking shows the time at its own place, so the offset only
    /// matters for the length.
    private static func time(_ value: Any?, timeZone: TimeZone) -> StatedTime? {
        let text = text(value)
        let halves = text.split(whereSeparator: { $0 == "T" || $0 == " " })
        guard let date = halves.first else { return nil }
        let days = date.split(separator: "-").compactMap { Int($0) }
        guard days.count == 3 else { return nil }
        guard halves.count > 1 else {
            return StatedTime(year: days[0], month: days[1], day: days[2], hour: nil, minute: nil, writtenIn: timeZone)
        }
        let digits = halves[1].prefix { $0.isNumber || $0 == ":" || $0 == "." }
        let clock = digits.split(separator: ":").compactMap { Int($0) }
        guard clock.count >= 2 else { return nil }
        let suffix = halves[1].dropFirst(digits.count)
        let written = StatedTime(
            year: days[0], month: days[1], day: days[2], hour: clock[0], minute: clock[1],
            writtenIn: offset(suffix) ?? timeZone
        )
        guard suffix == "Z", let instant = written?.instant else { return written }
        return StatedTime(instant: instant, timeZone: timeZone)
    }

    private static func offset(_ text: Substring) -> TimeZone? {
        if text == "Z" { return .gmt }
        let digits = text.dropFirst().filter(\.isNumber)
        guard let sign = text.first, "+-".contains(sign), digits.count == 4, let value = Int(digits) else { return nil }
        return TimeZone(secondsFromGMT: (value / 100 * 60 + value % 100) * (sign == "-" ? -60 : 60))
    }
}
