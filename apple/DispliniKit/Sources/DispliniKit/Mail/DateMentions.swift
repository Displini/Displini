import Foundation

/// Checks what a language model says against the email itself, because a model can make dates up.
public struct DateMentions: Sendable {
    private let text: String
    private let sent: DayKey
    /// Month and weekday names, in English, Dutch and the device's language.
    private let monthNames: [[String]]
    private let weekdayNames: [[String]]
    /// Whether 1/5 means January 5 here.
    private let startsWithMonth: Bool

    public init(text: String, sent: DayKey, locale: Locale = .current) {
        self.text = text.lowercased()
        self.sent = sent
        startsWithMonth = locale.region == .unitedStates
        let calendars = [Locale(identifier: "en"), Locale(identifier: "nl"), locale].map { locale in
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = locale
            return calendar
        }
        func names(_ count: Int, _ lists: [[String]]) -> [[String]] {
            (0..<count).map { index in
                Array(Set(lists.map { $0[index].lowercased().replacingOccurrences(of: ".", with: "") }))
            }
        }
        monthNames = names(12, calendars.flatMap { [$0.monthSymbols, $0.shortMonthSymbols] })
        weekdayNames = names(7, calendars.flatMap { [$0.weekdaySymbols, $0.shortWeekdaySymbols] })
    }

    /// Whether the email could be about a planned moment at all. This saves asking the model about every newsletter.
    public var mayHoldEvent: Bool {
        let hasTime = matches(#"(?<![\d.,])([01]?\d|2[0-3])[:.h][0-5]\d(?![\d.,]\d)|(?<!\d)\d{1,2}\s?([ap]\.?m\b|uur\b|u\b)"#)
        let hasDayName = matches(#"\b("# + alternatives(weekdayNames) + "|" + Self.today + "|tomorrow|morgen" + #")\b"#)
        return hasDate || (hasDayName && hasTime)
    }

    private static let today = "today|tonight|vandaag|vanavond|vanmiddag"

    private var hasDate: Bool {
        matches(#"(?<!\d)(0?[1-9]|[12]\d|3[01])[-/.](0?[1-9]|[12]\d|3[01])(?!\d)|(?<!\d)20\d\d-\d\d-\d\d(?!\d)"#)
            || matches(#"(?<!\d)\d{1,2}(st|nd|rd|th|\.|e)?\s+(of\s+)?("# + alternatives(monthNames) + #")\b"#)
            || matches(#"\b("# + alternatives(monthNames) + #")\.?\s+\d{1,2}(?!\d)"#)
    }

    public func mentions(_ day: DayKey) -> Bool {
        let month = alternatives([monthNames[day.month - 1]])
        let number = "0?\(day.day)"
        if matches(#"(?<!\d)"# + number + #"(st|nd|rd|th|\.|e)?\s+(of\s+)?("# + month + #")\b"#)
            || matches(#"\b("# + month + #")\.?\s+"# + number + #"(?!\d)"#)
            // Both orders, because 5/1 is January in Europe and May in America.
            || matches(#"(?<!\d)"# + number + "[-/.]0?\(day.month)" + #"(?!\d)"#)
            || matches(#"(?<!\d)0?\#(day.month)[-/.]"# + number + #"(?!\d)"#) {
            return true
        }
        let distance = day.ordinal - sent.ordinal
        if distance == 0, matches(#"\b("# + Self.today + #")\b"#) { return true }
        if distance == 1, matches(#"\b(tomorrow|morgen|morgenavond|morgenmiddag)\b"#) { return true }
        // Calendar lists weekdays from Sunday.
        let weekday = alternatives([weekdayNames[(day.weekdayIndex + 1) % 7]])
        return (0...13).contains(distance) && matches(#"\b("# + weekday + #")\b"#)
    }

    public func mentions(minute: Int) -> Bool {
        let hour = minute / 60, rest = minute % 60
        let hour12 = hour % 12 == 0 ? 12 : hour % 12
        let half = hour < 12 ? "a" : "p"
        let written = String(format: "%02d", rest)
        // "2:20 pm" is not 2:20 at night.
        let otherHalf = hour <= 12 ? #"(?!\s?\#(hour < 12 ? "p" : "a")\.?m\b)"# : ""
        if matches(#"(?<!\d)0?\#(hour)\s?[:.h]\s?\#(written)(?!\d)\#(otherHalf)"#) { return true }
        let minutes = rest == 0 ? #"([:.]00)?"# : #"[:.]\#(written)"#
        if matches(#"(?<!\d)0?\#(hour12)"# + minutes + #"\s?\#(half)\.?m\b"#) { return true }
        guard rest == 0 else { return false }
        return matches(#"(?<!\d)(\#(hour)|\#(hour12))\s?(uur|u|o'clock|o’clock|h)\b"#)
    }

    struct Moment: Equatable {
        let day: DayKey
        var minute: Int?
        var durationMinutes: Int?
    }

    /// Every date written in the email that is still to come, in order, with the time next to it.
    func moments() -> [Moment] {
        let month = "(" + alternatives(monthNames) + ")"
        var found: [(place: NSRange, day: DayKey)] = []
        func search(_ pattern: String, read: ([String]) -> DayKey?) {
            for (range, groups) in groups(of: pattern, in: NSRange(location: 0, length: (text as NSString).length)) {
                if let day = read(groups), day >= sent { found.append((range, day)) }
            }
        }
        search(#"(?<!\d)(20\d\d)-(\d\d)-(\d\d)(?!\d)"#) { day(year: $0[1], month: Int($0[2]), day: $0[3]) }
        // The year is required, because 12.50 is a price.
        search(#"(?<![\d./-])(\d{1,2})([-/.])(\d{1,2})\2(20\d\d|\d\d)(?!\d)"#) { groups in
            guard let first = Int(groups[1]), let second = Int(groups[3]) else { return nil }
            let monthFirst = second > 12 || (startsWithMonth && groups[2] == "/" && first <= 12)
            let year = groups[4].count == 2 ? "20\(groups[4])" : groups[4]
            return day(year: year, month: monthFirst ? first : second, day: monthFirst ? groups[3] : groups[1])
        }
        search(#"(?<!\d)(\d{1,2})(?:st|nd|rd|th|\.|e)?\s+(?:of\s+)?"# + month + #"\b\.?(?:,?\s+(20\d\d)\b)?"#) {
            day(year: $0[3], month: monthNumber($0[2]), day: $0[1])
        }
        search(#"\b"# + month + #"\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?!\d|[:.]\d)(?:,?\s+(20\d\d)\b)?"#) {
            day(year: $0[3], month: monthNumber($0[1]), day: $0[2])
        }
        search(#"\b(tomorrow|morgen)\b"#) { _ in sent.adding(days: 1) }
        // Next to a written date, a weekday only repeats it, and that date may be over.
        if found.isEmpty, !hasDate {
            search(#"\b("# + Self.today + #")\b"#) { _ in sent }
            for (index, names) in weekdayNames.enumerated() {
                // Short names are ordinary words too, such as "sun" and "do". "Next Friday" can mean two days.
                let full = names.filter { $0.count > 4 }
                guard !full.isEmpty else { continue }
                search(#"(?<!\b(?:last|next|past|vorige|volgende|afgelopen|week)\s)\b("# + alternatives([full]) + #")\b"#) { _ in
                    (1...7).map { sent.adding(days: $0) }.first { ($0.weekdayIndex + 1) % 7 == index }
                }
            }
        }

        return found.sorted { $0.place.location < $1.place.location }.map { place, day in
            var moment = Moment(day: day)
            if let time = time(near: place) {
                moment.minute = time.start
                moment.durationMinutes = time.end.flatMap { $0 > time.start ? $0 - time.start : nil }
            }
            return moment
        }
    }

    private func day(year: String, month: Int?, day: String) -> DayKey? {
        guard let month, (1...12).contains(month), let day = Int(day) else { return nil }
        // Most emails leave the year out, and then the date is the next one after the email.
        let years = Int(year).map { [$0] } ?? [sent.year, sent.year + 1]
        return years
            .filter { (1...DayKey.daysIn(month: month, year: $0)).contains(day) }
            .map { DayKey(year: $0, month: month, day: day) }
            .first { $0 >= sent }
    }

    private func monthNumber(_ name: String) -> Int? {
        monthNames.firstIndex { $0.contains(name) }.map { $0 + 1 }
    }

    /// The time right after a date, or else right before it.
    private func time(near date: NSRange) -> (start: Int, end: Int?)? {
        // 14.20 is a time in Dutch, but only with "om" or "uur" around it. Otherwise it may be a price.
        let dot = #"(?:(?<=\bom \d\d)\.|\.(?=[0-5]\d\s?(?:uur|u\b|[ap]\.?m)))"#
        let clock = #"(?<![\d.,:€$])([01]?\d|2[0-3])(?:(?::|"# + dot + #")([0-5]\d))?(?!\d)\s?(a\.?m\b|p\.?m\b|uur\b|u\b|h\b)?"#
        func read(_ groups: ArraySlice<String>) -> Int? {
            let groups = Array(groups)
            // A bare number is not a time.
            guard let hour = Int(groups[0]), !groups[1].isEmpty || !groups[2].isEmpty else { return nil }
            let isAfternoon = groups[2].hasPrefix("p"), isMorning = groups[2].hasPrefix("a")
            guard !(isAfternoon || isMorning) || (1...12).contains(hour) else { return nil }
            let hours = isAfternoon ? hour % 12 + 12 : isMorning ? hour % 12 : hour
            return hours * 60 + (Int(groups[1]) ?? 0)
        }
        let length = (text as NSString).length
        let after = NSRange(location: NSMaxRange(date), length: min(60, length - NSMaxRange(date)))
        let start = max(0, date.location - 40)
        let before = NSRange(location: start, length: date.location - start)
        for area in [after, before] {
            let span = clock + #"(?:\s*(?:-|–|tot|to|until)\s*"# + clock + ")?"
            for (_, groups) in groups(of: span, in: area) {
                let end = groups[4].isEmpty ? nil : read(groups[4...6])
                if let start = read(groups[1...3]) { return (start, end) }
            }
        }
        return nil
    }

    /// Every match, with its groups. A group that is not there is empty.
    private func groups(of pattern: String, in range: NSRange) -> [(NSRange, [String])] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let text = text as NSString
        return expression.matches(in: text as String, range: range).map { match in
            (match.range, (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : text.substring(with: range)
            })
        }
    }

    /// Turns the date a model read into one the email supports, or nil when the email doesn't.
    ///
    /// The time is dropped when only that part is not in the email.
    public func confirmed(year: Int, month: Int, day: Int, minute: Int?) -> (day: DayKey, minute: Int?)? {
        guard (1...12).contains(month) else { return nil }
        // Most emails leave the year out, and then the date is the next one after the email.
        let years = text.contains(String(year)) ? [year] : [sent.year, sent.year + 1]
        let days = years
            .filter { (1...DayKey.daysIn(month: month, year: $0)).contains(day) }
            .map { DayKey(year: $0, month: month, day: day) }
        guard let found = days.first(where: { $0 >= sent }), mentions(found) else { return nil }
        return (found, minute.flatMap { (0..<Timeline.minutesPerDay).contains($0) && mentions(minute: $0) ? $0 : nil })
    }

    private func alternatives(_ names: [[String]]) -> String {
        names.joined().map(NSRegularExpression.escapedPattern).joined(separator: "|")
    }

    private func matches(_ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
