import Foundation

/// Finds days, times and lengths in what someone typed, in English and Dutch.
///
/// The assistant uses it without a language model, and to correct one, since small models often miscount days.
public struct SpokenTime: Hashable, Sendable {
    public var days: [DayKey] = []
    /// Minutes after midnight.
    public var times: [Int] = []
    /// In minutes.
    public var duration: Int?
    /// The text without the words above.
    public private(set) var rest = ""

    public init(_ text: String, today: DayKey) {
        var left = text
        readRange(&left)
        readDuration(&left)
        readTimes(&left)
        readDays(&left, today: today)
        rest = Self.tidy(left)
    }

    public func mentions(time: Int) -> Bool {
        times.contains { abs($0 - time) % (12 * 60) == 0 }
    }

    // MARK: Times

    private static let clock = #"(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm|uur|u|h|o'clock)?"#

    /// "14:00 - 16:00", "from 2pm to 4pm" or "van 14 tot 16 uur".
    private mutating func readRange(_ text: inout String) {
        let pattern = #"(?<![\d€$.,:-])(?:(from|van|between|tussen)\s+)?"# + Self.clock
            + #"\s*(-|–|to|till|until|tot|and|en)\s*"# + Self.clock + #"(?![\d:.,-]*\d)(?!\w)"#
        guard let match = text.firstMatch(pattern) else { return }
        // "2-3" alone can be anything, so it needs a sign that it is about time.
        let isTime = [1, 3, 4, 7, 8].contains { !match[$0].isEmpty }
        let joinsNumbers = ["and", "en"].contains(match[5].lowercased()) && match[1].isEmpty
        guard isTime, !joinsNumbers else { return }
        let firstHalf = match[4].isEmpty && ["am", "pm"].contains(match[8].lowercased()) ? match[8] : match[4]
        guard let start = Self.minute(match[2], match[3], firstHalf),
              var end = Self.minute(match[6], match[7], match[8]) else { return }
        if end <= start, end + 12 * 60 > start, end < 12 * 60 { end += 12 * 60 }
        guard end > start else { return }
        times = [start]
        duration = end - start
        text.replaceSubrange(match.range, with: " ")
    }

    private mutating func readDuration(_ text: inout String) {
        guard duration == nil else { return }
        let start = #"(?<![\w.,])(?:(?:for|voor|gedurende)\s+)?"#
        let words: [(String, (Match) -> Int?)] = [
            (#"(\d{1,2})\s*(?:hours?|hrs?|uur|h)\s*(?:and|en)?\s*(\d{1,2})\s*(?:minutes?|minuten|min|m)\b"#, { match in
                guard let hours = Int(match[1]), let minutes = Int(match[2]) else { return nil }
                return hours * 60 + minutes
            }),
            (#"(\d{1,3})\s*(?:minutes?|minuten|minuutjes|min)\b"#, { Int($0[1]) }),
            (#"(\d{1,2}(?:[.,]\d)?)\s*(?:hours?|hrs?)\b"#, Self.hours),
            // "3 uur" is mostly a time, so only the clear cases count as a length.
            (#"(\d{1,2}(?:[.,]\d)?)\s*(?:uur\s+lang|uurtjes?)\b"#, Self.hours),
            (#"(?:half an hour|een half uur|half uurtje|halfuur)\b"#, { _ in 30 }),
            (#"(?:an hour and a half|anderhalf uur)\b"#, { _ in 90 }),
            (#"(?:an hour|one hour|een uurtje|een uur)\b"#, { _ in 60 }),
        ]
        for (pattern, read) in words {
            guard let match = text.firstMatch(start + pattern), let minutes = read(match), minutes > 0 else { continue }
            duration = minutes
            text.replaceSubrange(match.range, with: " ")
            return
        }
    }

    private static func hours(_ match: Match) -> Int? {
        Double(match[1].replacingOccurrences(of: ",", with: ".")).map { Int($0 * 60) }
    }

    private mutating func readTimes(_ text: inout String) {
        let patterns = [
            #"(?<![\d€$.,:-])(?:(?:at|om|rond|around|vanaf|from|@)\s*)?"# + #"(\d{1,2})[:.](\d{2})\s*(am|pm|uur|u|h)?(?![\d.:-])(?!\w)"#,
            #"(?<![\d€$.,:-])(?:(?:at|om|rond|around|vanaf|from|@)\s*)?"# + #"(\d{1,2})()\s*(am|pm|uur|u|o'clock)(?!\w)"#,
            #"(?<!\w)(?:at|om|@)\s*"# + #"(\d{1,2})()()(?![\d.,:%/-]*\d)(?!\w)"#,
        ]
        for pattern in patterns {
            while let match = text.firstMatch(pattern) {
                if let minute = Self.minute(match[1], match[2], match[3]) { times.append(minute) }
                text.replaceSubrange(match.range, with: " ")
            }
        }
        let words = [
            (#"(?<!\w)(?:at\s+)?(?:noon|midday)\b"#, 12 * 60),
            (#"(?<!\w)(?:om\s+)?twaalf uur\b"#, 12 * 60),
        ]
        for (pattern, minute) in words {
            guard let match = text.firstMatch(pattern) else { continue }
            times.append(minute)
            text.replaceSubrange(match.range, with: " ")
        }
    }

    private static func minute(_ hourText: String, _ minuteText: String, _ half: String) -> Int? {
        guard var hour = Int(hourText), hour < 24 else { return nil }
        let minute = Int(minuteText) ?? 0
        guard minute < 60 else { return nil }
        switch half.lowercased() {
        case "am": if hour == 12 { hour = 0 }
        case "pm": if hour < 12 { hour += 12 }
        // Few people plan something at 3 at night, and those can type 03:00.
        default: if (1...5).contains(hour), !hourText.hasPrefix("0") { hour += 12 }
        }
        return hour * 60 + minute
    }

    // MARK: Days

    private static let weekdays = [
        ["monday", "maandag"], ["tuesday", "dinsdag"], ["wednesday", "woensdag"], ["thursday", "donderdag"],
        ["friday", "vrijdag"], ["saturday", "zaterdag"], ["sunday", "zondag"],
    ]
    private static let months = [
        ["january", "januari", "jan"], ["february", "februari", "feb"], ["march", "maart", "mar", "mrt"],
        ["april", "apr"], ["may", "mei"], ["june", "juni", "jun"], ["july", "juli", "jul"],
        ["august", "augustus", "aug"], ["september", "sept", "sep"], ["october", "oktober", "oct", "okt"],
        ["november", "nov"], ["december", "dec"],
    ]
    /// Part of a day, glued to a Dutch weekday or on its own.
    private static let part = #"(?:\s*(?:ochtend|morgen|middag|avond|nacht|morning|afternoon|evening|night))?"#

    private mutating func readDays(_ text: inout String, today: DayKey) {
        var found: [(position: Int, day: DayKey)] = []
        func take(_ pattern: String, _ read: (Match) -> DayKey?) {
            while let match = text.firstMatch(pattern) {
                let position = text.distance(from: text.startIndex, to: match.range.lowerBound)
                if let day = read(match) { found.append((position, day)) }
                // Keeps every later position the same.
                let length = text.distance(from: match.range.lowerBound, to: match.range.upperBound)
                text.replaceSubrange(match.range, with: String(repeating: " ", count: length))
            }
        }

        take(#"(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)"#) { DayKey("\($0[1])-\($0[2])-\($0[3])") }
        let names = Self.months.joined().sorted { $0.count > $1.count }.joined(separator: "|")
        func month(_ name: String) -> Int? {
            Self.months.firstIndex { $0.contains(name.lowercased()) }.map { $0 + 1 }
        }
        let on = #"(?<!\w)(?:(?:on|op)\s+)?"#
        take(on + #"(\d{1,2})(?:st|nd|rd|th|e)?\s+(?:of\s+)?("# + names + #")(?!\w)(?:\s+(\d{4}))?"#) {
            Self.next(day: Int($0[1]), month: month($0[2]), year: Int($0[3]), after: today)
        }
        take(on + "(" + names + #")\s+(\d{1,2})(?:st|nd|rd|th)?(?!\w)(?:,?\s+(\d{4}))?"#) {
            Self.next(day: Int($0[2]), month: month($0[1]), year: Int($0[3]), after: today)
        }
        take(#"(?<!\w)(?:the day after tomorrow|day after tomorrow|overmorgen)"# + Self.part + #"(?!\w)"#) { _ in
            today.adding(days: 2)
        }
        take(#"(?<!\w)(?<!goede )(?<!goeden )(?:tomorrow|morgen)"# + Self.part + #"(?!\w)"#) { _ in today.adding(days: 1) }
        take(#"(?<!\w)(?:yesterday|gisteren)"# + Self.part + #"(?!\w)"#) { _ in today.adding(days: -1) }
        take(#"(?<!\w)(?:today|tonight|vandaag|vanochtend|vanmorgen|vanmiddag|vanavond|this (?:morning|afternoon|evening))(?!\w)"#) { _ in
            today
        }
        take(#"(?<!\w)(?:in|over)\s+(\d{1,2})\s+(days?|dagen|weeks?|weken)(?!\w)"#) { match in
            Int(match[1]).map { today.adding(days: match[2].lowercased().hasPrefix("w") ? $0 * 7 : $0) }
        }
        for (index, names) in Self.weekdays.enumerated() {
            take(#"(?<!\w)(?:(?:on|op)\s+)?(?:(last|past|afgelopen|vorige|next|this|volgende|komende|deze|aanstaande)\s+)?(?:"#
                + names.joined(separator: "|") + ")" + Self.part + #"(?!\w)"#) { match in
                let ahead = (index - today.weekdayIndex + 6) % 7 + 1
                let isPast = ["last", "past", "afgelopen", "vorige"].contains(match[1].lowercased())
                return today.adding(days: isPast ? (ahead == 7 ? -7 : ahead - 7) : ahead)
            }
        }
        for item in found.sorted(by: { $0.position < $1.position }) where !days.contains(item.day) {
            days.append(item.day)
        }
    }

    private static func next(day: Int?, month: Int?, year: Int?, after today: DayKey) -> DayKey? {
        guard let day, let month, day >= 1 else { return nil }
        for year in year.map({ [$0] }) ?? [today.year, today.year + 1] where day <= DayKey.daysIn(month: month, year: year) {
            let key = DayKey(year: year, month: month, day: day)
            if key >= today || year != today.year { return key }
        }
        return year == nil ? nil : DayKey(year: year!, month: month, day: min(day, DayKey.daysIn(month: month, year: year!)))
    }

    // MARK: The rest

    private static let loose: Set<String> = ["at", "on", "om", "op", "from", "van", "to", "tot", "for", "voor", "in", "by", "@", "-", "–", ","]

    private static func tidy(_ text: String) -> String {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        while let last = words.last, loose.contains(last.lowercased()) { words.removeLast() }
        while let first = words.first, loose.contains(first.lowercased()) { words.removeFirst() }
        return words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–"))
    }
}

private struct Match {
    let range: Range<String.Index>
    let groups: [String]
    subscript(index: Int) -> String { groups.indices.contains(index) ? groups[index] : "" }
}

private extension String {
    func firstMatch(_ pattern: String) -> Match? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            assertionFailure("Not a valid pattern: \(pattern)")
            return nil
        }
        guard let result = expression.firstMatch(in: self, range: NSRange(startIndex..., in: self)),
              let range = Range(result.range, in: self) else { return nil }
        let groups = (0..<result.numberOfRanges).map { Range(result.range(at: $0), in: self).map { String(self[$0]) } ?? "" }
        return Match(range: range, groups: groups)
    }
}
