import Foundation

/// Finds the day, time, length and repeat in the title of a new task, and where in the title they are.
///
/// `SpokenTime` reads a whole request for the assistant, which shows what it understood before anything happens. This
/// one runs while someone types a title, so it only takes what is clear and leaves the rest alone. In English, and the usual words in Dutch.
public struct TypedDetails: Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable { case day, time, length, repeats }

    public struct Repeat: Hashable, Sendable {
        public let rule: RepeatRule
        /// See `DayKey.weekdayIndex`. Empty when no weekday was named.
        public let weekdays: [Int]
    }

    public private(set) var day: DayKey?
    /// Minutes after midnight.
    public private(set) var time: Int?
    /// In minutes.
    public private(set) var length: Int?
    public private(set) var repeats: Repeat?
    /// The words of each kind, in the order of the text. "2-4pm" is both a time and a length.
    private var words: [Kind: [Word]] = [:]
    /// Words that were moved out of the text, see `takeOut`. What they said still counts.
    private var taken: [Kind: [TakenWord]] = [:]
    /// The text without the words that were found.
    public private(set) var title = ""

    private struct Word: Hashable {
        let range: NSRange
        let text: String
    }

    private struct TakenWord: Hashable {
        let phrase: String
        /// As it was typed.
        let text: String
        /// Where it goes back in the title, in UTF-16.
        let position: Int
    }

    public init() {}

    /// - Parameters:
    ///   - ignoring: Phrases that belong to the title, as `phrases(of:)` gave them.
    ///   - minute: The time it is now, so "every Monday" doesn't start earlier today.
    ///   - needsDay: Whether a time without a day is for the first day that still has it.
    ///   - older: What was read before, for the words that were taken out since.
    public init(
        _ text: String, today: DayKey, minute now: Int = 0, ignoring: Set<String> = [], needsDay: Bool = false,
        after older: TypedDetails? = nil
    ) {
        var reader = Reader(text, ignoring: ignoring)
        readRepeat(&reader)
        let part = readDay(&reader, today: today) ?? reader.partOfRepeat
        readLength(&reader)
        readTime(&reader, part: part, in: text)
        // Someone who clears the title starts over.
        if let older, text.contains(where: { !$0.isWhitespace }) { inherit(from: older) }

        if day == nil, let repeats, !repeats.weekdays.isEmpty {
            day = (0...7).map { today.adding(days: $0) }.first {
                repeats.weekdays.contains($0.weekdayIndex) && ($0 != today || (time ?? now) >= now)
            }
        }
        if day == nil, needsDay, time != nil || repeats != nil {
            day = (time ?? now) >= now ? today : today.adding(days: 1)
        }
        title = Self.without(ranges, in: text)
    }

    /// Where the words are, in UTF-16, without doubles and in order.
    public var ranges: [NSRange] {
        Set(words.values.joined().map(\.range)).sorted { $0.location < $1.location }
    }

    public var isEmpty: Bool { words.isEmpty && taken.isEmpty }

    private mutating func inherit(from older: TypedDetails) {
        for (kind, left) in older.taken where words[kind] == nil {
            taken[kind] = left
            switch kind {
            case .day: day = older.day
            case .time: time = older.time
            case .length: length = older.length
            case .repeats: repeats = older.repeats
            }
        }
    }

    /// Moves the found words out of the text, and gives the text without them.
    ///
    /// Nil when there is nothing to move, or when no title would be left.
    public mutating func takeOut(of text: String) -> String? {
        guard !words.isEmpty, !title.isEmpty else { return nil }
        let whole = text as NSString
        let all = ranges
        for (kind, found) in words {
            taken[kind] = found.map { word in
                // Only the words before it that go too move it forward.
                let before = Self.without(all.filter { $0.location < word.range.location }, in: whole.substring(to: word.range.location))
                return TakenWord(phrase: word.text, text: whole.substring(with: word.range), position: (before as NSString).length)
            }
        }
        words = [:]
        return title
    }

    /// Whether the text ends in a number that can still go on, such as "at 1" on its way to "at 15:00".
    public static func isUnfinished(_ text: String) -> Bool {
        text.range(of: #"(?<![\d:.])\d{1,2}$"#, options: .regularExpression) != nil
    }

    /// Gives the text with the words of one kind back in it, when they were taken out.
    public mutating func putBack(_ kind: Kind, in text: String) -> String {
        guard let back = taken[kind] else { return text }
        // "2-4pm" is a time and a length, and goes back as a whole.
        taken = taken.filter { $0.value.allSatisfy { !back.contains($0) } }
        let result = NSMutableString(string: text)
        for word in back.sorted(by: { $0.position > $1.position }) {
            result.insert(" \(word.text) ", at: min(word.position, result.length))
        }
        return (result as String).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Whether the text names this, so not for a day that only follows from something else.
    public func names(_ kind: Kind) -> Bool { words[kind] != nil || taken[kind] != nil }

    /// What to ignore to keep these words in the title.
    public func phrases(of kind: Kind) -> Set<String> {
        Set((words[kind] ?? []).map(\.text) + (taken[kind] ?? []).map(\.phrase))
    }

    /// Everything to ignore to keep a whole title as it is.
    public static func allPhrases(in text: String, today: DayKey) -> Set<String> {
        var phrases: Set<String> = []
        while true {
            // Without the first words, others can turn up.
            let found = TypedDetails(text, today: today, ignoring: phrases).words.values.joined().map(\.text)
            if found.isEmpty { return phrases }
            phrases.formUnion(found)
        }
    }

    // MARK: Reading

    private mutating func readRepeat(_ reader: inout Reader) {
        let list = Self.weekday + #"s?(?:\s*(?:,\s*and\b|,|&|\band\b|\ben\b)\s*"# + Self.weekday + "s?)*"
        let units: [String: RepeatRule] = [
            "day": .daily, "morning": .daily, "afternoon": .daily, "evening": .daily, "night": .daily,
            "weekday": .weekdays, "workday": .weekdays, "week": .weekly, "month": .monthly, "year": .yearly,
            "dag": .daily, "ochtend": .daily, "middag": .daily, "avond": .daily, "werkdag": .weekdays, "maand": .monthly, "jaar": .yearly,
        ]
        let adverbs: [String: RepeatRule] = [
            "daily": .daily, "weekly": .weekly, "biweekly": .biweekly, "monthly": .monthly, "yearly": .yearly,
        ]
        let plural = "(?:mon|tues|wednes|thurs|fri|satur|sun)days"
        let patterns: [(String, (Groups) -> Repeat?)] = [
            (#"(?:every|each|elke|iedere)\s+(?:other|second|2|two|twee)\s+(?:(?:weeks?|weken)(?:\s+(?:(?:on|op)\s+)?("# + list + "))?|(" + list + "))", { match in
                Repeat(rule: .biweekly, weekdays: Self.weekdays(in: match[1] + " " + match[2]))
            }),
            (#"(?:every|each|elke|iedere)\s+(?:week\s+(?:(?:on|op)\s+)?)?("# + list + ")", { Repeat(rule: .weekly, weekdays: Self.weekdays(in: $0[1])) }),
            (#"(?:every|each|elke|iedere)\s+("# + units.keys.sorted().joined(separator: "|") + ")", { match in
                units[match[1]].map { Repeat(rule: $0, weekdays: []) }
            }),
            (#"(?:on\s+)?("# + plural + #"(?:\s*(?:,\s*and\b|,|&|\band\b)\s*"# + plural + ")*)", { match in
                Repeat(rule: .weekly, weekdays: Self.weekdays(in: match[1]))
            }),
            // "Weekly report" is a title. "Call mom weekly" repeats.
            (#"(?<=\S\s)("# + adverbs.keys.sorted().joined(separator: "|") + #")(?=\s*(?:$|[,.!?;]|at\s+\d|\d{1,2}(?::|\s*[ap]m)))"#, { match in
                adverbs[match[1]].map { Repeat(rule: $0, weekdays: []) }
            }),
        ]
        let hit = reader.takeFirst(patterns)
        guard let hit else { return }
        repeats = hit.value
        words[.repeats] = [hit.word]
        if let part = Self.parts.keys.first(where: { hit.word.text.hasSuffix(" " + $0) }) {
            reader.partOfRepeat = Part(name: part, word: hit.word)
        }
    }

    /// Also gives the part of the day that came along, such as in "tomorrow morning".
    private mutating func readDay(_ reader: inout Reader, today: DayKey) -> Part? {
        let month = "(jan(?:uary|uari)?|feb(?:ruary|ruari)?|mar(?:ch)?|maart|mrt|apr(?:il)?|may|mei|june?|juni|july?|juli|aug(?:ust|ustus)?|sept?(?:ember)?|o[ck]t(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
        // "Sat" and "sun" are words too, so those need something before or after them.
        let weekday = "(?:(?:on|op|next|this|aanstaande|komende)\\s+" + Self.weekday + "|" + Self.longWeekday
            + #"|(?:sat|sun)(?=\s+(?:at\s+\d|\d{1,2}(?::\d|\s*[ap]m))))"#
        let clock = #"(?=\s*(?:$|[,.!?;]|at\s|from\s|\d{1,2}(?::\d{2}|\s*[ap]m)))"#
        let patterns = [
            #"(?:the\s+)?day\s+after\s+tomorrow"#, #"tomorrow|tomorow|tommorow|tommorrow|tmrw|tmr"#, "today|tonight",
            "overmorgen", #"(?<!goede )(?<!goeden )morgen(?:ochtend|middag|avond)?"#, "vandaag|vanochtend|vanmiddag|vanavond",
            #"over\s+\d{1,2}\s+(?:dagen|weken)"#,
            #"this\s+(?:morning|afternoon|evening)"#,
            #"in\s+(?:\d{1,2}|a|one|two|three)\s+(?:days?|weeks?)"#, #"\d{4}-\d{2}-\d{2}"#,
            #"(?:(?:on|op)\s+)?(?:the\s+)?\d{1,2}(?:st|nd|rd|th)?\s+(?:of\s+)?"# + month + #"(?:,?\s+20\d{2})?"#,
            #"(?:on\s+)?"# + month + #"\s+(?:the\s+)?\d{1,2}(?:st|nd|rd|th)?(?![:.]\d|\s*[ap]m)(?:,?\s+20\d{2}(?!:))?"#,
            #"(?:on\s+)?the\s+\d{1,2}(?:st|nd|rd|th)"# + clock,
            weekday + #"\s+(?:next|volgende)\s+week"#, #"next\s+week\s+(?:on\s+)?"# + Self.longWeekday, weekday,
            #"(?:this|next)\s+weekend"#, #"next\s+week|volgende\s+week"#,
        ]
        var found: [(value: DayKey, word: Word)] = []
        for pattern in patterns {
            while let hit = reader.take(pattern, read: { Self.day($0[0], today: today) }) { found.append(hit) }
        }
        // "Before Friday" and "Tuesday to Thursday" say something else, and so do two days.
        guard found.count == 1, let hit = found.first, hit.value >= today, !reader.isLimited(hit.word) else { return nil }
        day = hit.value
        words[.day] = [hit.word]
        // "Morgenochtend" has the part of the day in the same word.
        for (ending, part) in ["ochtend": "morning", "middag": "afternoon", "avond": "evening"] where hit.word.text.hasSuffix(ending) {
            return Part(name: part, word: hit.word)
        }
        if hit.word.text == "tonight" { return Part(name: "night", word: hit.word) }
        if hit.word.text.hasPrefix("this "), let name = hit.word.text.split(separator: " ").last.map(String.init), Self.parts[name] != nil {
            return Part(name: name, word: hit.word)
        }
        return reader.take(#"(?<=\x{FFFC}\s)(morning|afternoon|evening|night)"#, read: { $0[1] }).map { Part(name: $0.value, word: $0.word) }
    }

    private mutating func readLength(_ reader: inout Reader) {
        let start = #"(?<!in )(?<!every )(?<!after )(?<!within )(?<!over )(?:for\s+)?"#
        let hour = #"(?:hours?|hrs?|h)"#, minute = #"(?:minutes?|mins?|m)"#
        let patterns: [(String, (Groups) -> Int?)] = [
            (start + #"(\d{1,2})\s*"# + hour + #"\s*(?:and\s+)?(\d{1,2})\s*"# + minute + "?", { match in
                guard let hours = Int(match[1]), let minutes = Int(match[2]) else { return nil }
                return hours * 60 + minutes
            }),
            (start + #"(\d{1,2}(?:\.\d{1,2})?)\s*"# + hour, { match in Double(match[1]).map { Int(($0 * 60).rounded()) } }),
            (start + #"(\d{1,3})\s*(?:minutes?|mins?|minuten|minuut)"#, { Int($0[1]) }),
            (#"(\d{1,2})\s*uur\s+lang"#, { match in Int(match[1]).map { $0 * 60 } }),
            (#"een\s+half\s+uur"#, { _ in 30 }),
            (#"for\s+(\d{1,3})\s*m"#, { Int($0[1]) }),
            (#"for\s+(?:half\s+an\s+hour|a\s+half\s+hour)"#, { _ in 30 }),
            (#"for\s+an\s+hour\s+and\s+a\s+half"#, { _ in 90 }),
            (#"for\s+(?:an|one)\s+hour"#, { _ in 60 }),
        ]
        let hit = reader.takeFirst(patterns)
        guard let hit, (1..<Timeline.minutesPerDay).contains(hit.value) else { return }
        length = hit.value
        words[.length] = [hit.word]
    }

    private mutating func readTime(_ reader: inout Reader, part: Part?, in text: String) {
        var part = part
        if part == nil {
            part = reader.take(#"(?:in\s+the\s+(morning|afternoon|evening)|at\s+(night))"#, read: { $0[1] + $0[2] })
                .map { Part(name: $0.value, word: $0.word) }
        }
        func minute(_ hour: String, _ minute: String, _ half: String) -> Int? {
            Self.minute(hour, minute, half, part: part?.name, in: text)
        }

        let clock = #"(\d{1,2})(?::(\d{2}))?\s*(am|pm|uur|u)?"#
        if let hit = reader.take(#"(?<![\d$€£.,:/-])(?:(?:at|from|om|van)\s+)?"# + clock + #"\s*(?:-|–|to|until|till|tot)\s*"# + clock + #"(?![:/.,-]?\d)"#, read: { match -> TimeSpan? in
            // "2-3" alone can be anything, so it needs a sign that it is about time.
            guard [2, 3, 5, 6].contains(where: { !match[$0].isEmpty }) else { return nil }
            guard var end = minute(match[4], match[5], match[6]) else { return nil }
            var start = minute(match[1], match[2], match[3].isEmpty ? match[6] : match[3])
            // "11-1pm" starts in the morning.
            if match[3].isEmpty, let late = start, late >= end { start = minute(match[1], match[2], "am") }
            guard let start else { return nil }
            if end <= start, match[6].isEmpty, end + 12 * 60 > start, end < 12 * 60 { end += 12 * 60 }
            return end > start ? TimeSpan(start: start, end: end) : nil
        }) {
            time = hit.value.start
            words[.time] = [hit.word]
            if length == nil {
                length = hit.value.end - hit.value.start
                words[.length] = [hit.word]
            }
            return
        }

        let at = #"(?<![\d$€£.,:/-])(?:(?:at|from|around|om|vanaf|rond|@)\s*)?"#
        let next = #"(?=\s*(?:$|[,.!?;\x{FFFC}](?!\d)|(?:with|for|on|and|in|met|voor|op|en)\b))"#
        var found: [(value: Int, word: Word)] = []
        let patterns: [(String, (Groups) -> Int?)] = [
            (at + #"(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm|uur|u)"#, { minute($0[1], $0[2], $0[3]) }),
            (at + #"(\d{1,2}):(\d{2})(?![:/.,-]?\d)"#, { minute($0[1], $0[2], "") }),
            // "At 15.00", as it is written in much of Europe.
            (#"(?:at|from|around|om|vanaf|rond|@)\s*(\d{1,2})\.([0-5]\d)"# + next, { minute($0[1], $0[2], "") }),
            (#"(?:at\s+)?(half|quarter)\s+(past|to)\s+(\d{1,2})"#, { match in
                guard match[1] == "quarter" || match[2] == "past", let hour = minute(match[3], "", "") else { return nil }
                return hour + (match[2] == "to" ? -15 : match[1] == "half" ? 30 : 15)
            }),
            // "At 5 Main Street" is no time, so what comes next has to fit.
            (#"(?:at|around|om|rond|@)\s*(\d{1,2})"# + next, { minute($0[1], "", "") }),
            (#"(?:at\s+)?(?:noon|midday)"#, { _ in 12 * 60 }),
        ]
        for (pattern, read) in patterns {
            while let hit = reader.take(pattern, read: read) { found.append(hit) }
        }
        if found.isEmpty, let part, let usual = Self.parts[part.name] {
            time = usual
            words[.time] = [part.word]
        } else if found.count == 1, let hit = found.first, !reader.isLimited(hit.word) {
            time = hit.value
            words[.time] = [hit.word] + (part.map { [$0.word] } ?? [])
        }
    }

    // MARK: Meanings

    private struct Part { let name: String, word: Word }

    /// When something starts if only the part of the day was named, the same as in `SpokenTime`.
    private static let parts = ["morning": 8 * 60, "afternoon": 13 * 60, "evening": 18 * 60, "night": 18 * 60]

    private static let longWeekday = "(?:mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|fri(?:day)?|saturday|sunday|maandag|dinsdag|woensdag|donderdag|vrijdag|zaterdag|zondag)"
    private static let weekday = "(?:mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?|maandag|dinsdag|woensdag|donderdag|vrijdag|zaterdag|zondag)"

    private static func weekdays(in text: String) -> [Int] {
        let names = [["mon", "maan"], ["tue", "din"], ["wed", "woe"], ["thu", "don"], ["fri", "vri"], ["sat", "zat"], ["sun", "zon"]]
        let found = text.split { !$0.isLetter }.compactMap { word in names.firstIndex { $0.contains { word.hasPrefix($0) } } }
        return Set(found).sorted()
    }

    private static func day(_ phrase: String, today: DayKey) -> DayKey? {
        // "Jan 5" is an English date with a number that must exist.
        let numbers = phrase.split { !$0.isNumber }.compactMap { Int($0) }
        if numbers.first == 0 { return nil }
        let long = weekdays(in: phrase).first.map { index in
            let names = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
            return (phrase.contains("next week") || phrase.contains("volgende week") ? "next week " : "") + names[index]
        }
        let counts = ["in a ": "in 1 ", "in one ": "in 1 ", "in two ": "in 2 ", "in three ": "in 3 "]
        var words = long ?? phrase
        for (word, number) in counts where words.hasPrefix(word) { words = number + words.dropFirst(word.count) }
        return SpokenTime(words, today: today).days.first
    }

    private static func minute(_ hourText: String, _ minuteText: String, _ half: String, part: String?, in text: String) -> Int? {
        guard var hour = Int(hourText), hour < 24, let minute = minuteText.isEmpty ? 0 : Int(minuteText), minute < 60 else { return nil }
        switch half {
        case "am", "pm":
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (half == "pm" ? 12 : 0)
        default:
            guard !hourText.hasPrefix("0"), hour < 12 else { break }
            switch part {
            case "morning": break
            case "afternoon": if hour < 7 { hour += 12 }
            case "evening", "night": if hour > 3 { hour += 12 }
            // Few people plan something at 3 at night, and those can type 03:00. Dinner at 7 is in the evening.
            default: if hour < 6 || (hour < 10 && isEvening(text)) { hour += 12 }
            }
        }
        return hour * 60 + minute
    }

    private static func isEvening(_ text: String) -> Bool {
        let evening: Set = ["dinner", "drinks", "movie", "cinema", "concert", "date night"]
        let text = text.lowercased()
        return evening.contains { text.contains($0) }
    }

    private static func without(_ ranges: [NSRange], in text: String) -> String {
        let left = NSMutableString(string: text)
        for range in ranges.reversed() { left.replaceCharacters(in: range, with: " ") }
        var title = (left as String).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !ranges.isEmpty else { return title }
        for mark in [",", ";", ".", "!", "?"] { title = title.replacingOccurrences(of: " " + mark, with: mark) }
        return title.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–"))
    }

    // MARK: Finding

    private typealias Groups = [String]

    private struct Reader {
        /// Found words turn into U+FFFC, so every later position stays the same.
        private var left: NSString
        private let ignoring: Set<String>
        var partOfRepeat: Part?

        init(_ text: String, ignoring: Set<String>) {
            left = text as NSString
            self.ignoring = ignoring
        }

        /// The first match that means something. Its words are not found again, also when they have to be ignored.
        mutating func take<Value>(_ pattern: String, read: (Groups) -> Value?) -> (value: Value, word: Word)? {
            guard let expression = Patterns.shared[#"(?<![\w'’])(?:"# + pattern + #")(?![\w'’])"#] else { return nil }
            let text = left as String
            for match in expression.matches(in: text, range: NSRange(location: 0, length: left.length)) {
                let groups = (0..<match.numberOfRanges).map { index -> String in
                    let range = match.range(at: index)
                    return range.location == NSNotFound ? "" : left.substring(with: range).lowercased()
                }
                guard let value = read(groups) else { continue }
                let phrase = groups[0].split(whereSeparator: \.isWhitespace).joined(separator: " ")
                left = left.replacingCharacters(in: match.range, with: String(repeating: "\u{FFFC}", count: match.range.length)) as NSString
                if !ignoring.contains(phrase) { return (value, Word(range: match.range, text: phrase)) }
            }
            return nil
        }

        mutating func takeFirst<Value>(_ patterns: [(String, (Groups) -> Value?)]) -> (value: Value, word: Word)? {
            for (pattern, read) in patterns {
                if let hit = take(pattern, read: read) { return hit }
            }
            return nil
        }

        /// Whether it is an end or a limit, as in "before Friday" or "until 5pm".
        func isLimited(_ word: Word) -> Bool {
            let limit = #"(?:\b(?:before|by|until|till|to|after|since|last|past|due|voor|tot|na|sinds|vorige|afgelopen)|[-–])\s*$"#
            return left.substring(to: word.range.location).range(of: limit, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }
}

/// Every pattern is used again at each letter someone types.
private final class Patterns: @unchecked Sendable {
    static let shared = Patterns()
    private let lock = NSLock()
    private var made: [String: NSRegularExpression] = [:]

    subscript(pattern: String) -> NSRegularExpression? {
        lock.withLock {
            if let expression = made[pattern] { return expression }
            let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            assert(expression != nil, "Not a valid pattern: \(pattern)")
            made[pattern] = expression
            return expression
        }
    }
}
