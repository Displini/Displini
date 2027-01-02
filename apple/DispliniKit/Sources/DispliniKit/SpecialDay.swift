import Foundation

/// Birthdays and holidays in the person's own calendars, recognized by the names in them.
public enum SpecialDay: Equatable, Sendable {
    case birthday, holiday

    /// - Parameters:
    ///   - isFromContacts: Whether the device made the event from a birthday in Contacts.
    ///   - calendar: The name of the calendar, such as "Birthdays" or "Nederlandse feestdagen".
    public init?(title: String, calendar: String, isAllDay: Bool, isFromContacts: Bool = false) {
        if isFromContacts {
            self = .birthday
            return
        }
        // Dinner on somebody's birthday stays an ordinary event.
        guard isAllDay else { return nil }
        let calendar = Self.plain(calendar), title = Self.plain(title)
        if Self.birthdayCalendars.contains(where: calendar.contains) {
            self = .birthday
        } else if Self.holidayCalendars.contains(where: calendar.contains) {
            self = .holiday
        } else if title.hasSuffix(" birthday ") || title.hasPrefix(" verjaardag ") || title.hasSuffix(" jarig ") {
            // Google puts birthdays in the main calendar too.
            self = .birthday
        } else {
            return nil
        }
    }

    public func emoji(title: String) -> String {
        switch self {
        case .birthday: "🎂"
        case .holiday: Self.holidayEmoji(title)
        }
    }

    // MARK: Words

    private static let birthdayCalendars = [
        " birthday", " verjaardag", " geburtstag", " anniversaires ", " cumpleanos ", " compleanni ",
    ]
    private static let holidayCalendars = [
        " holidays ", " feestdagen ", " feiertage ", " jours feries ", " dias festivos ", " festivos ",
        " festivita ", " feriados ",
    ]

    /// Each word also finds longer ones that start with it. The first line that fits counts.
    private static let holidays: [(emoji: String, words: [String])] = [
        ("🧧", ["chinese new year", "lunar new year", "chinees nieuwjaar", "spring festival"]),
        ("🎆", ["new year's eve", "oudjaar", "oudejaar", "oud en nieuw", "silvester"]),
        ("🎉", ["new year", "nieuwjaar", "neujahr"]),
        ("👑", ["epiphany", "three kings", "driekoningen", "king's day", "king's birthday", "koningsdag", "prinsjesdag"]),
        ("💝", ["valentine", "valentijn"]),
        ("🎭", ["carnival", "carnaval", "mardi gras", "karneval"]),
        ("☘️", ["st. patrick", "st patrick", "saint patrick"]),
        ("✝️", ["good friday", "goede vrijdag", "karfreitag", "ash wednesday", "aswoensdag", "palm sunday", "palmpasen",
                "palmzondag", "maundy thursday", "witte donderdag"]),
        ("🐣", ["easter", "pasen", "paas", "ostern", "ostersonntag", "ostermontag"]),
        ("🕯️", ["remembrance", "dodenherdenking", "memorial day", "all souls", "allerzielen"]),
        ("🕊️", ["liberation day", "bevrijdingsdag", "pentecost", "whit ", "whitsun", "pinkster", "pfingst",
                "keti koti", "ketikoti", "martin luther king"]),
        ("☁️", ["ascension", "hemelvaart", "christi himmelfahrt"]),
        ("💐", ["mother's day", "mothering sunday", "moederdag", "muttertag"]),
        ("👔", ["father's day", "vaderdag", "vatertag"]),
        ("🛠️", ["labour day", "labor day", "dag van de arbeid", "may day", "tag der arbeit"]),
        ("💜", ["international women's day", "women's day", "vrouwendag"]),
        ("🐾", ["animal day", "world animal day", "dierendag"]),
        ("🌙", ["ramadan", "eid ", "suikerfeest", "offerfeest", "id al", "laylat"]),
        ("🪔", ["diwali", "deepavali", "divali"]),
        ("🕎", ["hanukkah", "chanukah", "chanoeka"]),
        ("🍎", ["rosh hashana"]),
        ("🎨", ["holi "]),
        ("🎃", ["halloween"]),
        ("🏮", ["sint-maarten", "sint maarten", "st. martin", "st martin"]),
        ("🎁", ["sinterklaas", "saint nicholas", "st. nicholas", "st nicholas", "pakjesavond", "boxing day"]),
        ("🦃", ["thanksgiving"]),
        ("🎇", ["independence day", "guy fawkes", "bonfire night"]),
        ("🎄", ["christmas", "kerst", "weihnacht"]),
        ("⏰", ["daylight saving", "summer time", "zomertijd", "wintertijd", "clocks "]),
        ("🏖️", ["zomervakantie", "meivakantie", "summer holiday", "school holiday", "schoolvakantie"]),
        ("🎒", ["herfstvakantie", "voorjaarsvakantie", "krokusvakantie", "autumn half", "half term"]),
    ]

    private static func holidayEmoji(_ title: String) -> String {
        let title = plain(title)
        return holidays.first { $0.words.contains { title.contains(" " + $0) } }?.emoji ?? "🗓️"
    }

    /// Without capitals, accents and curly quotes, and with a space on both sides, so that words can be found whole.
    private static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "’", with: "'")
        let words = folded.split { !$0.isLetter && !$0.isNumber && !"'-.".contains($0) }
        return " " + words.joined(separator: " ") + " "
    }
}
