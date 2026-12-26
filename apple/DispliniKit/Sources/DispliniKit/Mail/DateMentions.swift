import Foundation

/// Checks what a language model says against the email itself, because a model can make dates up.
public struct DateMentions: Sendable {
    private let text: String
    private let sent: DayKey
    /// Month and weekday names, in English, Dutch and the device's language.
    private let monthNames: [[String]]
    private let weekdayNames: [[String]]

    public init(text: String, sent: DayKey, locale: Locale = .current) {
        self.text = text.lowercased()
        self.sent = sent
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
        let hasDate = matches(#"(?<!\d)(0?[1-9]|[12]\d|3[01])[-/.](0?[1-9]|[12]\d|3[01])(?!\d)|(?<!\d)20\d\d-\d\d-\d\d(?!\d)"#)
            || matches(#"(?<!\d)\d{1,2}(st|nd|rd|th|\.|e)?\s+(of\s+)?("# + alternatives(monthNames) + #")\b"#)
            || matches(#"\b("# + alternatives(monthNames) + #")\.?\s+\d{1,2}(?!\d)"#)
        let hasDayName = matches(#"\b("# + alternatives(weekdayNames) + "|tomorrow|morgen|tonight|vanavond" + #")\b"#)
        return hasDate || (hasDayName && hasTime)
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
        if distance == 0, matches(#"\b(today|tonight|vandaag|vanavond|vanmiddag)\b"#) { return true }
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
