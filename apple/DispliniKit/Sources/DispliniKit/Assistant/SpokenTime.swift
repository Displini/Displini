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
    /// A start and an end that were named together.
    public private(set) var range: TimeSpan?
    /// Minutes, for "an hour later". Negative for earlier.
    public private(set) var shift: Int?
    /// Days, for "a day later". Negative for earlier.
    public private(set) var dayShift: Int?
    public private(set) var repeats: RepeatRule?
    /// The morning, afternoon or evening, when no exact time was named.
    public private(set) var part: TimeSpan?
    /// The person named several days for the same thing, such as "Tuesday and Thursday".
    public private(set) var listsDays = false
    /// How many days of the week something should be on.
    public private(set) var perWeek: Int?
    /// "Before bed", so as late as possible.
    public private(set) var isBeforeBed = false
    /// A morning hour that can also be meant for the evening, such as "at 6".
    public private(set) var isVague = false
    /// The last day that is still in time, for "before 4 February" or "this week".
    public private(set) var deadline: DayKey?
    /// The last minute that is still in time, for "before 5pm".
    public private(set) var latest: Int?
    /// "When I get paid".
    public private(set) var isAfterPayday = false
    /// "Asap", so the first free moment.
    public private(set) var isSoon = false
    /// "Another day".
    public private(set) var wantsOther = false
    /// The text without the words above.
    public private(set) var rest = ""

    /// Where a day is in the text.
    private struct Span: Hashable { let position: Int, end: Int, day: DayKey }
    private var spans: [Span] = []

    private init() {}

    public init(_ text: String, today: DayKey) {
        var left = text
        readPart(&left)
        writeDays(&left)
        writeClock(&left)
        readShift(&left)
        readPerWeek(&left)
        readRepeats(&left)
        readPayday(&left)
        readDeadline(&left, today: today)
        readLatest(&left)
        readRange(&left)
        readDuration(&left)
        readTimes(&left)
        readDays(&left, today: today)
        // Nobody gets up at 7 in the evening, and what repeats has no "still today".
        if repeats != nil || text.firstMatch(#"(?<!\w)(?:breakfast|ontbijt\w*|wake|waking|get up|opstaan|sta op|wekker|alarm)(?!\w)"#) != nil { isVague = false }
        rest = Self.tidy(left)
    }

    public func mentions(time: Int) -> Bool {
        times.contains { abs($0 - time) % (12 * 60) == 0 }
    }

    // MARK: Limits

    private mutating func readPayday(_ text: inout String) {
        // "Loan" is what "loon", the Dutch word for salary, often becomes in English.
        let pay = "(?:paid|pay|salary|wages?|pay\\s?check|loan|loon|salaris|money|geld)"
        let patterns = [
            #"(?:when|once|after|as soon as|if)\s+(?:i|i['’]?m|i['’]?ve|i have|i am)\s+(?:(?:get|got|gotten|receive|received|been)\s+)?(?:my\s+|the\s+|a\s+)?"# + pay,
            #"(?:when|once|after|as soon as)\s+(?:my|the)\s+"# + pay + #"(?:\s+(?:comes in|is in|arrives|has arrived|came in))?"#,
            #"(?:after|on|na|op)\s+(?:my\s+|mijn\s+|the\s+|de\s+)?(?:pay\s?day|betaaldag|salarisdag)"#,
            #"(?:als|zodra|wanneer|nadat)\s+(?:ik\s+)?(?:(?:mijn|m['’]?n|het|de)\s+)?(?:loon|salaris|geld|uitbetaald|betaald)(?:\s+(?:krijg|heb|binnen is|binnen heb|gekregen heb|gestort is|word|ben|is))?"#,
            #"na\s+(?:mijn|m['’]?n|het)\s+(?:loon|salaris)"#,
        ]
        for pattern in patterns {
            guard let match = text.firstMatch(#"(?<!\w)"# + pattern + #"(?!\w)"#) else { continue }
            isAfterPayday = true
            text.replaceSubrange(match.range, with: " ")
            return
        }
    }

    private mutating func readDeadline(_ text: inout String, today: DayKey) {
        if let match = text.firstMatch(#"(?<!\w)(?:another|a different|some other|een andere?|andere?)\s+(?:day|time|moment|dag|tijd|keer)(?!\w)"#) {
            wantsOther = true
            text.replaceSubrange(match.range, with: " ")
        }
        if let match = text.firstMatch(#"(?<!\w)(?:asap|as soon as possible|right away|zo snel mogelijk|zsm|z\.s\.m\.)(?!\w)"#) {
            isSoon = true
            text.replaceSubrange(match.range, with: " ")
        }
        if let match = text.firstMatch(#"(?<!\w)(?:within|binnen)\s+(\d{1,2}|a|an|one|two|three|een|twee|drie)\s+(day|days|dag|dagen|week|weeks|weken|month|maand)(?!\w)"#) {
            let counts = ["two": 2, "twee": 2, "three": 3, "drie": 3]
            let count = Int(match[1]) ?? counts[match[1].lowercased()] ?? 1
            let unit = match[2].lowercased()
            deadline = today.adding(days: count * (unit.hasPrefix("w") ? 7 : unit.hasPrefix("m") ? 30 : 1))
            text.replaceSubrange(match.range, with: " ")
            return
        }
        let before = #"(?:before|vóór|voor|by|no later than|at the latest(?: on)?|due(?: on| by)?|deadline(?:\s*:| is| on| op)?|uiterlijk(?: op)?|niet later dan|tegen)\s+(?:on\s+|op\s+)?"#
        let monthEnd = DayKey(year: today.year, month: today.month, day: DayKey.daysIn(month: today.month, year: today.year))
        let sunday = today.adding(days: 6 - today.weekdayIndex)
        let friday = today.weekdayIndex <= 4 ? today.adding(days: 4 - today.weekdayIndex) : sunday
        let christmas = Self.next(day: 24, month: 12, year: nil, after: today) ?? today
        let phrases: [(String, DayKey)] = [
            (#"(?:the\s+|het\s+)?(?:end|eind|einde)\s+(?:of|van)\s+(?:the|this|de|deze)\s+(?:month|maand)"#, monthEnd),
            (#"(?:the\s+|het\s+)?(?:end|eind|einde)\s+(?:of|van)\s+(?:the|this|de|deze)\s+week"#, friday),
            (#"(?:the\s+|het\s+)?(?:end|eind|einde)\s+(?:of|van)\s+(?:the|this|het|dit)\s+(?:year|jaar)"#, DayKey(year: today.year, month: 12, day: 31)),
        ]
        for (pattern, day) in phrases {
            guard let match = text.firstMatch(#"(?<!\w)(?:"# + before + #"|(?:at|aan)\s+)?"# + pattern + #"(?!\w)"#) else { continue }
            deadline = day
            text.replaceSubrange(match.range, with: " ")
            return
        }
        for (pattern, day) in [("(?:the |het )?weekend", friday), ("christmas|kerst|kerstmis", christmas)] {
            guard let match = text.firstMatch(#"(?<!\w)(?:before|vóór|voor)\s+(?:"# + pattern + #")(?!\w)"#) else { continue }
            deadline = day
            text.replaceSubrange(match.range, with: " ")
            return
        }
        // "The evening before Saturday" is a day itself.
        if let match = text.firstMatch(#"(?<!\w)(?<!evening )(?<!night )(?<!day )(?<!avond )(?<!dag )"# + before) {
            // The day has to come right after it.
            var following = String(text[match.range.upperBound...])
            var probe = SpokenTime()
            let original = following
            probe.readDays(&following, today: today)
            if let span = probe.spans.first, original.prefix(span.position).allSatisfy(\.isWhitespace) {
                let end = original.index(original.startIndex, offsetBy: span.end)
                let word = match.text.lowercased().trimmingCharacters(in: .whitespaces)
                if !word.hasPrefix("voor") || Self.voorMeansBefore(text, day: String(original[..<end]), after: String(original[end...])) {
                    let isExclusive = ["before", "voor", "vóór"].contains { word.hasPrefix($0) }
                    deadline = max(isExclusive ? span.day.adding(days: -1) : span.day, today)
                    text = String(text[..<match.range.lowerBound]) + " " + original[end...]
                    return
                }
            }
        }
        for (pattern, day) in [("(?:this|deze) week", sunday), ("(?:this month|deze maand)", monthEnd)] {
            guard let match = text.firstMatch(#"(?<!\w)"# + pattern + #"(?!\w)"#) else { continue }
            deadline = day
            text.replaceSubrange(match.range, with: " ")
            return
        }
    }

    /// "Voor" is both "before" and "for": "Plan hardlopen voor zaterdag" is about Saturday itself.
    private static func voorMeansBefore(_ text: String, day: String, after: String) -> Bool {
        if after.firstMatch(#"^\s*(?:om\s+)?\d"#) != nil { return false }
        if day.firstMatch(#"\d"#) != nil { return true }
        return text.firstMatch(#"(?<!\w)(?:moet|moeten|af|klaar|nodig|hebben|ingeleverd|inleveren)(?!\w)"#) != nil
            && text.firstMatch(#"^\s*(?:plan|zet)(?!\w)"#) == nil
    }

    /// "Before 5pm" is any time until then.
    private mutating func readLatest(_ text: inout String) {
        let isClear = text.firstMatch(#"(?<!\w)(?:moet|moeten|uiterlijk)(?!\w)"#) != nil
        let words = isClear ? "before|by|no later than|vóór|voor|uiterlijk(?: om)?" : "before|by|no later than|vóór"
        let clock = #"(?:(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm|uur|u|o'clock)?|(noon|midday))(?![\d:.])(?!\w)"#
        guard let match = text.firstMatch(#"(?<!\w)(?:"# + words + #")\s+"# + clock),
              let minute = match[4].isEmpty ? minute(match[1], match[2], match[3]) : 12 * 60 else { return }
        latest = minute
        text.replaceSubrange(match.range, with: " ")
    }

    // MARK: Changes and repeats

    /// Dinner at 7 is in the evening.
    private var isEveningThing = false

    private mutating func readPart(_ text: inout String) {
        isEveningThing = text.firstMatch(
            #"(?<!\w)(?:dinner|diner|avondeten|uit eten|borrel|drinks|movie|film|bioscoop|cinema|concert|date night)(?!\w)"#
        ) != nil
        if let match = text.firstMatch(#"(?<!\w)(?:before (?:i go to )?(?:bed|bedtime|sleeping)|voor (?:het slapen\s*gaan|het slapen|bedtijd|ik ga slapen))(?!\w)"#) {
            isBeforeBed = true
            text.replaceSubrange(match.range, with: " ")
            return
        }
        // "'s Ochtends" says when, and doesn't belong in a title.
        if let match = text.firstMatch(#"(?<!\w)['’]s\s+(ochtend|morgen|middag|avond)s(?!\w)"#) {
            part = switch match[1].lowercased() {
            case "ochtend", "morgen": TimeSpan(start: 8 * 60, end: 12 * 60)
            case "middag": TimeSpan(start: 13 * 60, end: 18 * 60)
            default: TimeSpan(start: 18 * 60, end: 23 * 60)
            }
            text.replaceSubrange(match.range, with: " ")
            return
        }
        let moments: [(String, TimeSpan)] = [
            (#"(?<!\w)(?:early|vroeg)(?!\s+(?:evening|afternoon|in the|in de))(?!\w)"#, TimeSpan(start: 7 * 60, end: 9 * 60)),
            (#"(?<!\w)(?:after|na) (?:work|het werk|school)(?!\w)"#, TimeSpan(start: 17 * 60 + 30, end: 23 * 60)),
            (#"(?<!\w)(?:after|na) (?:my |the |de )?lunch(?!\w)"#, TimeSpan(start: 13 * 60, end: 18 * 60)),
            (#"(?<!\w)(?:after|na) (?:dinner|het eten|het avondeten)(?!\w)"#, TimeSpan(start: 19 * 60, end: 23 * 60)),
            (#"(?<!\w)(?:before|voor) (?:work|het werk)(?!\w)"#, TimeSpan(start: 6 * 60, end: 9 * 60)),
            (#"(?<!\w)(?:(?:during|in|tijdens) (?:my |the |mijn |de )?(?:lunch break|lunchpauze|lunch)|at lunchtime)(?!\w)"#, TimeSpan(start: 12 * 60, end: 14 * 60)),
        ]
        for (pattern, span) in moments {
            guard let match = text.firstMatch(pattern) else { continue }
            part = span
            text.replaceSubrange(match.range, with: " ")
            return
        }
        let parts: [(String, TimeSpan)] = [
            (#"(?:tonight|evening|vanavond|avond)(?!\w)"#, TimeSpan(start: 18 * 60, end: 23 * 60)),
            (#"(?:afternoon|middag)(?!\w)"#, TimeSpan(start: 13 * 60, end: 18 * 60)),
            (#"(?<!good )(?:morning|ochtend|vanmorgen|dagmorgen|morgenmorgen)(?!\w)"#, TimeSpan(start: 8 * 60, end: 12 * 60)),
        ]
        part = parts.first { text.firstMatch($0.0) != nil }?.1
    }

    private mutating func readShift(_ text: inout String) {
        // "Push that one back a week"
        if let match = text.firstMatch(#"(?<!\w)(?:push|move|put)\s.*?(back\s+(?:by\s+)?(a|one|\d{1,2}|two|three)\s+(day|days|week|weeks))(?!\w)"#) {
            let count = Int(match[2]) ?? ["two": 2, "three": 3][match[2].lowercased()] ?? 1
            dayShift = count * (match[3].lowercased().hasPrefix("w") ? 7 : 1)
            text = text.replacingOccurrences(of: match[1], with: " ")
            return
        }
        let direction = #"\s*(later|earlier|eerder|vroeger)(?!\w)"#
        if let match = text.firstMatch(#"(?<!\w)(a|one|een|\d{1,2}|two|twee|three|drie)\s+(day|days|dag|dagen|week|weeks|weken)"# + direction) {
            let counts = ["two": 2, "twee": 2, "three": 3, "drie": 3]
            let count = Int(match[1]) ?? counts[match[1].lowercased()] ?? 1
            let days = count * (match[2].lowercased().hasPrefix("w") ? 7 : 1)
            dayShift = match[3].lowercased() == "later" ? days : -days
            text.replaceSubrange(match.range, with: " ")
            return
        }
        let amounts: [(String, (Match) -> Int?)] = [
            (#"(?<!\w)(?:a bit|a little bit|a little|slightly|somewhat|iets|een beetje)()"#, { _ in 30 }),
            (#"(?<!\w)(?:half an hour|een half uur|halfuur|half uur)()"#, { _ in 30 }),
            (#"(?<!\w)(?:an hour|one hour|een uur|een uurtje)()"#, { _ in 60 }),
            (#"(?<!\w)(\d{1,2})\s*(?:hours?|uur)"#, { Int($0[1]).map { $0 * 60 } }),
            (#"(?<!\w)(\d{1,3})\s*(?:minutes?|minuten|min)"#, { Int($0[1]) }),
        ]
        for (pattern, read) in amounts {
            guard let match = text.firstMatch(pattern + direction), let minutes = read(match) else { continue }
            shift = match[2].lowercased() == "later" ? minutes : -minutes
            text.replaceSubrange(match.range, with: " ")
            return
        }
    }

    /// "3 times a week" repeats, and "in my week" is for the coming days.
    private mutating func readPerWeek(_ text: inout String) {
        let amounts = ["two": 2, "twee": 2, "three": 3, "drie": 3, "four": 4, "vier": 4, "five": 5, "vijf": 5]
        if let match = text.firstMatch(#"(?<!\w)(?:(\d|two|twee|three|drie|four|vier|five|vijf|a few|een paar)\s*(?:times|x|keer)|twice)\s+(a|per|this|deze|in de|the)\s+week(?!\w)"#) {
            let amount = match[1].lowercased()
            perWeek = min(max(amount.isEmpty ? 2 : Int(amount) ?? amounts[amount] ?? 3, 1), 7)
            if ["a", "per", "in de"].contains(match[2].lowercased()) { repeats = .weekly }
            text.replaceSubrange(match.range, with: " ")
        } else if let match = text.firstMatch(#"(?<!\w)(?:in(?:to)? my week|in mijn week)(?!\w)"#) {
            perWeek = 3
            text.replaceSubrange(match.range, with: " ")
        }
    }

    private mutating func readRepeats(_ text: inout String) {
        let every = #"(?<!\w)(?:every|each|elke|iedere)\s+"#
        let rules: [(String, RepeatRule)] = [
            (#"(?<!\w)(?:(?:every|each|elke|iedere|om de) (?:2|two|twee) (?:weeks|weken)|every other week|every second week|om de week|biweekly|tweewekelijks)(?!\w)"#, .biweekly),
            (every + #"(?:weekday|workday|werkdag|doordeweekse dag)(?!\w)"#, .weekdays),
            (every + #"(?:day|dag|morning|ochtend|evening|avond|night)(?!\w)"#, .daily),
            (#"(?<!\w)(?:daily|dagelijks)(?!\w)"#, .daily),
            (every + #"week(?!\w)"#, .weekly),
            (#"(?<!\w)(?:weekly|wekelijks)(?!\w)"#, .weekly),
            (every + #"(?:month|maand)(?!\w)|(?<!\w)(?:monthly|maandelijks)(?!\w)"#, .monthly),
            (every + #"(?:year|jaar)(?!\w)|(?<!\w)(?:yearly|jaarlijks)(?!\w)"#, .yearly),
        ]
        for (pattern, rule) in rules {
            guard let match = text.firstMatch(pattern) else { continue }
            repeats = rule
            text.replaceSubrange(match.range, with: " ")
            // "Every other week on Mondays" also names the day.
            if rule == .biweekly { break }
            return
        }
        let names = Self.weekdays.joined().joined(separator: "|")
        // "Mondays" is every Monday.
        while let match = text.firstMatch(#"(?<!\w)(?:['’]s\s+)?("# + names + #")s(?!\w)"#) {
            if repeats == nil { repeats = .weekly }
            text.replaceSubrange(match.range, with: match[1])
        }
        // "Every Monday" also names the day, so only the first word goes.
        if let match = text.firstMatch(every + "(?=" + names + ")") {
            repeats = .weekly
            text.replaceSubrange(match.range, with: " ")
        }
    }

    // MARK: Times

    private static let hourWords = [
        ["one", "een", "één"], ["two", "twee"], ["three", "drie"], ["four", "vier"], ["five", "vijf"], ["six", "zes"],
        ["seven", "zeven"], ["eight", "acht"], ["nine", "negen"], ["ten", "tien"], ["eleven", "elf"], ["twelve", "twaalf"],
    ]

    /// Writes "half 3", "kwart over 5" and "at five" with numbers, so everything after this can read them.
    private func writeClock(_ text: inout String) {
        let word = Self.hourWords.joined().joined(separator: "|")
        let hour = #"(\d{1,2}|"# + word + #")(?![\w:.]*\d)(?!\w)"#
        let few = #"(5|10|20|vijf|tien|twintig|five|ten|twenty)"#
        let notAnAmount = #"(?!\s*(?:lit|l\b|ml|kilo|kg|gram|min))"#
        func number(_ name: String) -> Int {
            let name = name.lowercased()
            if ["twintig", "twenty"].contains(name) { return 20 }
            return Int(name) ?? (Self.hourWords.firstIndex { $0.contains(name) }.map { $0 + 1 } ?? 0)
        }
        func replace(_ pattern: String, _ minute: (Match) -> Int) {
            while let match = text.firstMatch(pattern) {
                let total = (minute(match) + 12 * 60) % (12 * 60)
                let hour = total / 60 == 0 ? 12 : total / 60
                text.replaceSubrange(match.range, with: String(format: "%d:%02d", hour, total % 60))
            }
        }
        // In Dutch, half 3 is half an hour before 3.
        replace(#"(?<!\w)"# + few + #"\s+(voor|over)\s+half\s+"# + hour) {
            number($0[3]) * 60 - 30 + ($0[2].lowercased() == "voor" ? -1 : 1) * number($0[1])
        }
        replace(#"(?<!\w)half\s+"# + hour + notAnAmount) { number($0[1]) * 60 - 30 }
        replace(#"(?<!\w)half\s+past\s+"# + hour) { number($0[1]) * 60 + 30 }
        replace(#"(?<!\w)(?:a\s+)?(?:quarter|kwart)\s+(past|after|to|over|voor)\s+"# + hour) {
            number($0[2]) * 60 + (["to", "voor"].contains($0[1].lowercased()) ? -15 : 15)
        }
        replace(#"(?<=\b(?:at|om)\s)"# + few + #"\s+(past|to|over|voor)\s+"# + hour) {
            number($0[3]) * 60 + (["to", "voor"].contains($0[2].lowercased()) ? -1 : 1) * number($0[1])
        }
        // "8ish", "around 8" and "rond een uur of 8".
        while let match = text.firstMatch(#"(?<![\w:.])(?:(?:at|om|around|about|rond|tegen)\s+)?(\d{1,2})[-\s]?ish(?!\w)"#)
            ?? text.firstMatch(#"(?<!\w)(?:(?:om|rond|tegen)\s+)?een uur of (\d{1,2})(?![\w:.]*\d)(?!\w)"#)
            ?? text.firstMatch(#"(?<!\w)(?:around|rond|tegen)\s+(\d{1,2})(?=\s*(?:$|[,!?;]|\.(?!\d)))"#) {
            text.replaceSubrange(match.range, with: "at \(match[1])")
        }
        // "7 in the evening", and "move the gym to 7".
        if let match = text.firstMatch(#"(?<![\w:.])(?:(?:at|to|om|naar)\s+)?(\d{1,2})(?=\s+(?:in the (?:morning|afternoon|evening)|at night)(?!\w))"#)
            ?? text.firstMatch(#"(?<=\w\s)(?:to|naar)\s+(\d{1,2})(?=\s*(?:$|[!?]))"#),
           text.firstMatch(#"(?:in the|at night)|^(?:can you |could you |please |kun je )?(?:move|bring|push|change|swap|switch|reschedule|verplaats|verzet|wijzig|verander|schuif)(?!\w)"#) != nil {
            text.replaceSubrange(match.range, with: "at \(match[1])")
        }
        // "Two hours" is always a length, unlike "twee uur".
        while let match = text.firstMatch(#"(?<!\w)("# + word + #")(?=\s+(?:hours?|minutes?|minuten|uurtjes|uur lang)(?!\w))"#) {
            text.replaceSubrange(match.range, with: String(number(match[1])))
        }
        // "At one shop" is no time, so what comes next has to fit.
        let next = #"(?=\s*(?:$|[,.!?;]|(?:uur|o'clock|am|pm|on|op|tomorrow|today|tonight|morgen|vandaag|vanavond|for|voor|with|met)\b))"#
        replace(#"(?<=\b(?:at|om)\s)("# + word + ")" + next) { number($0[1]) * 60 }
    }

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
        guard let start = minute(match[2], match[3], firstHalf),
              var end = minute(match[6], match[7], match[8]) else { return }
        if end <= start, end + 12 * 60 > start, end < 12 * 60 { end += 12 * 60 }
        guard end > start else { return }
        times = [start]
        duration = end - start
        range = TimeSpan(start: start, end: end)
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
                if let minute = minute(match[1], match[2], match[3]) {
                    times.append(minute)
                    isVague = times.count == 1 && match[1].count == 1 && match[2].isEmpty && match[3].lowercased() != "am" && (6 * 60..<9 * 60).contains(minute)
                }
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

    private func minute(_ hourText: String, _ minuteText: String, _ half: String) -> Int? {
        guard var hour = Int(hourText), hour < 24 else { return nil }
        let minute = Int(minuteText) ?? 0
        guard minute < 60 else { return nil }
        switch half.lowercased() {
        case "am": if hour == 12 { hour = 0 }
        case "pm": if hour < 12 { hour += 12 }
        // Few people plan something at 3 at night, and those can type 03:00.
        default:
            guard !hourText.hasPrefix("0") else { break }
            let isEvening = part.map { $0.start >= 17 * 60 } ?? false
            let isMorning = part.map { $0.end <= 12 * 60 } ?? false
            if (1...5).contains(hour), !isMorning { hour += 12 }
            if (6...11).contains(hour), isEvening || isBeforeBed || (isEveningThing && hour < 10 && !isMorning) { hour += 12 }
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

    /// Writes short days in full, and gives the first day of "12 tot 19 april" its month, before a time is read in it.
    private func writeDays(_ text: inout String) {
        let short: [(String, String)] = [
            ("mon", "monday"), ("tues?", "tuesday"), ("wed", "wednesday"), ("thu(?:rs?)?", "thursday"), ("fri", "friday"),
        ]
        // "Sat" and "do" are words too, so those need a time after them.
        let doubtful: [(String, String)] = [
            ("sat", "saturday"), ("sun", "sunday"), ("ma", "maandag"), ("di", "dinsdag"), ("wo", "woensdag"), ("do", "donderdag"),
            ("vr", "vrijdag"), ("za", "zaterdag"), ("zo", "zondag"),
        ]
        let time = #"(?=\s+(?:(?:at|om)\s+\d|\d{1,2}(?:[:.]\d{2}|\s*(?:am|pm|uur|u)(?!\w))))"#
        for (pattern, name) in short.map({ ($0.0 + #"(?![\w'’])"#, $0.1) }) + doubtful.map({ ($0.0 + time, $0.1) }) {
            guard let match = text.firstMatch(#"(?<![\w'’])"# + pattern) else { continue }
            text.replaceSubrange(match.range, with: name)
        }
        let names = Self.months.joined().sorted { $0.count > $1.count }.joined(separator: "|")
        if let match = text.firstMatch(#"(?<![\d:.])(\d{1,2})\s*(-|–|to|till|until|tot|tot en met|t/m)\s*(\d{1,2})\s+("# + names + #")(?!\w)"#) {
            text.replaceSubrange(match.range, with: "\(match[1]) \(match[4]) \(match[2]) \(match[3]) \(match[4])")
        }
    }

    private mutating func readDays(_ text: inout String, today: DayKey) {
        var found: [(position: Int, end: Int, day: DayKey)] = []
        func take(_ pattern: String, _ read: (Match) -> DayKey?) {
            while let match = text.firstMatch(pattern) {
                let position = text.distance(from: text.startIndex, to: match.range.lowerBound)
                let length = text.distance(from: match.range.lowerBound, to: match.range.upperBound)
                if let day = read(match) { found.append((position, position + length, day)) }
                // Keeps every later position the same.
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
        // "The 20th" is the first one from today, but not in "the 20th floor".
        take(#"(?<!\w)(?:(?:on|op)\s+)?(?:the|de)\s+(\d{1,2})(?:st|nd|rd|th|ste|de|e)(?=\s*(?:$|[,.!?;]|(?:at|om|from|van|vanaf|for|voor|in the)(?!\w)))"#) { match in
            guard let number = Int(match[1]), (1...31).contains(number) else { return nil }
            return (0..<62).map { today.adding(days: $0) }.first { $0.day == number }
        }
        take(#"(?<!\w)(?:the day after tomorrow|day after tomorrow|overmorgen)"# + Self.part + #"(?!\w)"#) { _ in
            today.adding(days: 2)
        }
        take(#"(?<!\w)(?<!goede )(?<!goeden )(?:tomorrow|tomorow|tommorow|tommorrow|tmrw|tmr|morgen)"# + Self.part + #"(?!\w)"#) { _ in today.adding(days: 1) }
        take(#"(?<!\w)(?:yesterday|gisteren)"# + Self.part + #"(?!\w)"#) { _ in today.adding(days: -1) }
        take(#"(?<!\w)(?:today|tonight|vandaag|vanochtend|vanmorgen|vanmiddag|vanavond|this (?:morning|afternoon|evening))(?!\w)"#) { _ in
            today
        }
        take(#"(?<!\w)(?:in|over)\s+(\d{1,2})\s+(days?|dagen|weeks?|weken)(?!\w)"#) { match in
            Int(match[1]).map { today.adding(days: match[2].lowercased().hasPrefix("w") ? $0 * 7 : $0) }
        }
        // "The evening before Saturday" is on Friday.
        for (index, names) in Self.weekdays.enumerated() {
            take(#"(?<!\w)(?:(?:on|op)\s+)?(?:(?:the|de)\s+)?(?:day|evening|night|dag|avond)\s+(?:before|voor)\s+(?:"# + names.joined(separator: "|") + #")(?!\w)"#) { _ in
                today.adding(days: (index - today.weekdayIndex + 6) % 7)
            }
        }
        // "Tuesday next week" names one day, not two.
        for (index, names) in Self.weekdays.enumerated() {
            let name = "(?:" + names.joined(separator: "|") + ")" + Self.part
            let week = "(?:next week|volgende week)"
            take(#"(?<!\w)(?:(?:on|op)\s+)?(?:"# + week + #"\s+(?:on\s+|op\s+)?"# + name + "|" + name + #"\s+(?:in\s+)?"# + week + #")(?!\w)"#) { _ in
                today.adding(days: 7 - today.weekdayIndex + index)
            }
        }
        for (index, names) in Self.weekdays.enumerated() {
            take(#"(?<!\w)(?:(?:on|op)\s+)?(?:(last|past|afgelopen|vorige|next|this|volgende|komende|deze|aanstaande)\s+)?(?:"#
                + names.joined(separator: "|") + ")" + Self.part + #"(?!\w)"#) { match in
                let ahead = (index - today.weekdayIndex + 6) % 7 + 1
                let isPast = ["last", "past", "afgelopen", "vorige"].contains(match[1].lowercased())
                return today.adding(days: isPast ? (ahead == 7 ? -7 : ahead - 7) : ahead)
            }
        }
        take(#"(?<!\w)(?:this|dit|in het|at the|on the|next|volgend)\s+(?:weekend)(?!\w)"#) { match in
            let saturday = today.adding(days: (5 - today.weekdayIndex + 7) % 7)
            return match.isNext ? saturday.adding(days: 7) : saturday
        }
        take(#"(?<!\w)(?:next week|volgende week)(?!\w)"#) { _ in today.adding(days: 7 - today.weekdayIndex) }
        found.sort { $0.position < $1.position }
        for item in found where !days.contains(item.day) { days.append(item.day) }
        spans = found.map { Span(position: $0.position, end: $0.end, day: $0.day) }
        // Only "and" or a comma between them, so not "from Tuesday to Thursday".
        let characters = Array(text)
        let gaps = zip(found, found.dropFirst()).map { String(characters[min($0.end, $1.position)..<$1.position]) }
        listsDays = days.count > 1 && gaps.allSatisfy { $0.firstMatch(#"^\s*(?:,|&|\+|and|en|,\s*and)\s*$"#) != nil }
        if listsDays {
            for (item, gap) in zip(found, gaps).reversed() {
                let start = text.index(text.startIndex, offsetBy: item.end)
                let end = text.index(start, offsetBy: gap.count)
                text.replaceSubrange(start..<end, with: " ")
            }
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
    let text: String
    let groups: [String]
    var isNext: Bool { ["next", "volgend"].contains { text.lowercased().hasPrefix($0) } }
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
        return Match(range: range, text: String(self[range]), groups: groups)
    }
}

/// Reads how much someone drank, such as "two glasses" or "0.5 liter".
public enum SpokenWater {
    public static let glass = 250

    /// Nil when no amount was named.
    public static func milliliters(in text: String) -> Int? {
        let numbers = [
            "a": 1, "an": 1, "een": 1, "one": 1, "two": 2, "twee": 2, "three": 3, "drie": 3, "four": 4, "vier": 4,
            "five": 5, "vijf": 5, "half a": 0.5, "een halve": 0.5, "halve": 0.5,
        ]
        let words = numbers.keys.sorted { $0.count > $1.count }.joined(separator: "|")
        let units: [(String, Double)] = [
            ("glass(?:es)?|glazen|glas|glaasje|glaasjes|cups?|koppen|kop", Double(glass)),
            ("bottles?|fles|flessen|flesje|flesjes", 500), ("milliliters?|ml", 1), ("cl", 10),
            ("lit(?:er|re)s?|l", 1000), ("ounces?|oz", 29.5735),
        ]
        for (unit, size) in units {
            let pattern = #"(?<![\w.,])(\d+(?:[.,]\d+)?|"# + words + #")\s*(?:big |small |grote? |kleine? )?(?:"# + unit + #")(?!\w)"#
            guard let match = text.firstMatch(pattern) else { continue }
            let amount = numbers[match[1].lowercased()] ?? Double(match[1].replacingOccurrences(of: ",", with: "."))
            if let amount { return Int((amount * size).rounded()) }
        }
        return nil
    }
}
