import Foundation

/// Answers that need counting, not a language model: exact, at once and on every device.
public struct ReadyAnswers {
    let now: WallTime
    let isDutch: Bool
    /// Writes a time in the person's own 12 or 24 hour style.
    let clock: (Int) -> String

    public init(now: WallTime, isDutch: Bool, clock: @escaping (Int) -> String) {
        self.now = now
        self.isDutch = isDutch
        self.clock = clock
    }

    // MARK: Days

    /// What is on some days, or when there is time. `length` is what should fit, in minutes, and `part` the only part
    /// of the days that matters.
    public func overview(_ days: [PlannerSnapshot.Day], showsFreeTime: Bool, length: Int?, part: TimeSpan? = nil) -> String {
        days.map { whole in
            var lines: [String] = []
            let day = part.map(whole.only) ?? whole
            let between = part.map { isDutch ? " tussen \(clock($0.start)) en \(clock($0.end))" : " between \(clock($0.start)) and \(clock($0.end))" }
            let name = name(day.day) + (between ?? "")
            if showsFreeTime {
                let free = day.freeTime(now: now, minimum: max(length ?? 30, 5))
                let isWholeDay = day.entries.isEmpty
                if free.isEmpty {
                    lines.append(isDutch ? "\(name) heb je daar geen ruimte meer voor." : "\(name) has no room left for that.")
                } else if isWholeDay {
                    lines.append(isDutch ? "Ja, \(inSentence(name)) is helemaal vrij." : "Yes, \(inSentence(name)) is completely free.")
                } else {
                    lines.append(isDutch ? "\(name) heb je tijd:" : "\(name), you have time:")
                    lines += free.map { "• \(clock($0.start)) – \(clock($0.end))" }
                }
                if !isWholeDay { lines.append(isDutch ? "Dit staat er al:" : "Already planned:") }
            } else if day.entries.isEmpty {
                lines.append(isDutch ? "\(name) heb je niets gepland." : "\(name), you have nothing planned.")
            } else {
                lines.append(isDutch ? "\(name) heb je:" : "\(name), you have:")
            }
            lines += day.entries.map(line)
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    /// A day at the start of a sentence.
    func name(_ day: DayKey) -> String {
        if day == now.day { return isDutch ? "Vandaag" : "Today" }
        if day == now.day.adding(days: 1) { return isDutch ? "Morgen" : "Tomorrow" }
        let weekdays = isDutch
            ? ["Maandag", "Dinsdag", "Woensdag", "Donderdag", "Vrijdag", "Zaterdag", "Zondag"]
            : ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let months = isDutch
            ? ["januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november", "december"]
            : ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        return "\(weekdays[day.weekdayIndex]) \(day.day) \(months[day.month - 1])"
    }

    func inSentence(_ name: String) -> String {
        isDutch || ["Today", "Tomorrow"].contains(where: name.hasPrefix) ? name.prefix(1).lowercased() + name.dropFirst() : name
    }

    /// The day with the least or the most planned, by hours.
    public func compare(_ days: [PlannerSnapshot.Day], quietest: Bool) -> String {
        let ahead = days.filter { $0.day >= now.day }.prefix(7)
        guard let wanted = (quietest ? ahead.map(\.plannedMinutes).min() : ahead.map(\.plannedMinutes).max()) else {
            return isDutch ? "Er staat nog niets gepland." : "Nothing is planned yet."
        }
        let chosen = ahead.filter { $0.plannedMinutes == wanted }
        if wanted == 0 {
            guard chosen.count < ahead.count else { return isDutch ? "De komende 7 dagen zijn nog helemaal leeg." : "The next 7 days are still empty." }
            let title = isDutch ? "Op deze dagen heb je nog niets gepland:" : "You have nothing planned yet on:"
            return ([title] + chosen.map { "• \(name($0.day))" }).joined(separator: "\n")
        }
        guard let day = chosen.first else { return "" }
        let title = isDutch
            ? "\(name(day.day)) is de \(quietest ? "rustigste" : "drukste") van de komende 7 dagen:"
            : "\(name(day.day)) is the \(quietest ? "quietest" : "busiest") of the next 7 days:"
        return ([title] + day.entries.map(line)).joined(separator: "\n")
    }

    private func line(_ entry: PlannerSnapshot.Entry) -> String {
        "• \(entry.start.map { "\(clock($0))  " } ?? "")\(entry.title)\(entry.isDone ? " ✓" : "")"
    }

    /// How many tasks are still open on a day, and which.
    public func left(on day: PlannerSnapshot.Day) -> String {
        let open = day.entries.filter { $0.taskID != nil && !$0.isDone }
        let when = inSentence(name(day.day))
        guard !open.isEmpty else {
            return isDutch ? "Je hebt \(when) geen open taken meer." : "You have no open tasks left \(on(day.day))."
        }
        let title = isDutch
            ? "Je hebt \(when) nog \(open.count) \(open.count == 1 ? "taak" : "taken") open:"
            : "You have \(open.count) \(open.count == 1 ? "task" : "tasks") left \(on(day.day)):"
        return ([title] + open.map(line)).joined(separator: "\n")
    }

    /// A short answer to a greeting or thanks, or nil when it is something else.
    public static func smallTalk(_ text: String) -> String? {
        switch ProposalMaker.plain(text) {
        case "ok", "okay": "Okay!"
        case "oke": "Oké!"
        case "thanks", "thank you", "thanks a lot", "thank you so much", "thx": "You're welcome!"
        case "bedankt", "dank je", "dankjewel", "dank je wel", "dankje", "bedankt he": "Graag gedaan!"
        case "good night", "goodnight": "Good night, sleep well!"
        case "welterusten", "goedenacht", "slaap lekker", "goede nacht": "Welterusten, slaap lekker!"
        case "good morning": "Good morning! What do you want to do today?"
        case "goedemorgen", "goede morgen": "Goedemorgen! Wat wil je vandaag doen?"
        default: nil
        }
    }

    /// What is going on now or comes first after it.
    public func next(in snapshot: PlannerSnapshot) -> String {
        for day in snapshot.days where day.day >= now.day {
            let ahead = day.entries.filter { entry in
                !entry.isDone && entry.source != .tracker && (entry.span.map { day.day > now.day || $0.end > now.minute } ?? false)
            }
            guard let first = ahead.first else { continue }
            return "\(name(day.day)):\n" + ahead.filter { $0.start == first.start }.map(line).joined(separator: "\n")
        }
        return isDutch ? "Er staat de komende dagen niets gepland." : "Nothing is planned for the coming days."
    }

    /// Why this day, for something with a deadline or after payday. Nil when there is nothing to tell.
    public func reason(for proposal: AssistantProposal) -> String? {
        guard let day = proposal.day, proposal.deadline != nil || proposal.payday != nil else { return nil }
        var text = isDutch ? "\(name(day)) heb je er tijd voor" : "\(name(day)) you have time for it"
        if let payday = proposal.payday, payday <= day { text += isDutch ? ", na je salaris op \(inSentence(name(payday)))" : ", after you get paid \(on(payday))" }
        if let deadline = proposal.deadline {
            let left = deadline.ordinal - day.ordinal
            if left > 0 {
                text += isDutch ? ". Dan heb je nog \(left) \(left == 1 ? "dag" : "dagen") over" : ". That leaves \(left) \(left == 1 ? "day" : "days") to spare"
            } else {
                text += isDutch ? ". Dat is wel de laatste dag dat het kan" : ". That is the last day that is in time"
            }
        }
        return text + "."
    }

    /// What makes a day full, and what can best go to another day.
    public func makeRoom(on day: PlannerSnapshot.Day, proposals: [AssistantProposal]) -> String {
        let when = inSentence(name(day.day))
        let open = day.entries.filter { entry in
            !entry.isDone && entry.source != .tracker && (day.day > now.day || entry.span.map { $0.end > now.minute } ?? true)
        }
        guard !open.isEmpty else {
            return isDutch ? "Er staat \(when) niets meer op je planning, dus je hoeft niets te verzetten." : "Nothing is left \(on(day.day)), so there is nothing to move."
        }
        let minutes = open.compactMap(\.span).reduce(0) { $0 + $1.end - $1.start }
        let count = isDutch
            ? "Je hebt \(when) nog \(open.count) \(open.count == 1 ? "ding" : "dingen"), samen \(length(minutes))."
            : "You have \(open.count) \(open.count == 1 ? "thing" : "things") left \(on(day.day)), \(length(minutes)) in total."
        guard !proposals.isEmpty else {
            let fixed = isDutch
                ? "Alles wat er staat herhaalt zich of komt uit een gekoppelde agenda. Dat kan ik niet voor je verzetten."
                : "All of it repeats or comes from a connected calendar, so I can't move it for you."
            return count + "\n" + fixed
        }
        let moved = Set(proposals.compactMap(\.taskID))
        let isImportant = open.contains { $0.isImportant && $0.taskID.map(moved.contains) ?? false }
        let advice = isImportant
            ? (isDutch ? "Alles is belangrijk. Als er toch iets weg moet, zou ik dit verzetten:" : "Everything is important. If something has to go, I would move this:")
            : (isDutch ? "Dit kan het best wachten. Zal ik het verzetten?" : "This can best wait. Shall I move it?")
        let important = open.filter { $0.isImportant && !($0.taskID.map(moved.contains) ?? false) }.prefix(2).map { "\u{201C}\($0.title)\u{201D}" }
        let stays = important.isEmpty ? nil : isDutch
            ? "\(important.joined(separator: " en ")) zou ik laten staan, want dat is belangrijk."
            : "I would keep \(important.joined(separator: " and ")), because that is important."
        return [count, stays, advice].compactMap { $0 }.joined(separator: "\n")
    }

    private func length(_ minutes: Int) -> String {
        let (hours, rest) = (minutes / 60, minutes % 60)
        let parts = [hours > 0 ? "\(hours) \(isDutch ? "uur" : hours == 1 ? "hour" : "hours")" : nil, rest > 0 || hours == 0 ? "\(rest) min" : nil]
        return parts.compactMap { $0 }.joined(separator: " ")
    }

    /// What was not finished on earlier days.
    public func missed(in snapshot: PlannerSnapshot) -> String {
        guard !snapshot.missed.isEmpty else {
            return isDutch ? "Je bent bij. Er is niets blijven liggen." : "You're up to date. Nothing is left from earlier days."
        }
        let title = isDutch ? "Dit is blijven liggen:" : "This is left from earlier days:"
        return ([title] + snapshot.missed.prefix(8).map { entry in
            "• \(entry.title)" + (entry.day.map { " (\(name($0)))" } ?? "")
        }).joined(separator: "\n")
    }

    private func on(_ day: DayKey) -> String {
        let name = inSentence(name(day))
        return ["today", "tomorrow"].contains(name) ? name : "on \(name)"
    }

    /// Whether the tasks that the question names are done, or nil when it names none.
    public func wasDone(_ question: String, in snapshot: PlannerSnapshot) -> String? {
        let asked = SpokenTime(question, today: now.day).days
        let days = snapshot.days.filter { asked.isEmpty ? $0.day == now.day : asked.contains($0.day) }.flatMap(\.entries)
        let named = (days + snapshot.missed + snapshot.reminders).filter { $0.source != .event && ProposalMaker.names([$0.title], in: question) }
        guard !named.isEmpty else { return nil }
        return named.prefix(5).map { entry in
            if entry.isDone { return isDutch ? "Ja, \u{201C}\(entry.title)\u{201D} is afgevinkt." : "Yes, \u{201C}\(entry.title)\u{201D} is ticked off." }
            return isDutch ? "Nog niet, \u{201C}\(entry.title)\u{201D} staat nog open." : "Not yet, \u{201C}\(entry.title)\u{201D} is still open."
        }.joined(separator: "\n")
    }

    public var abilities: String {
        isDutch ? """
            Ik ben de assistent van Displini. Dit kan ik voor je doen:
            • Plannen: \u{201C}Tandarts dinsdag om 14:00\u{201D}
            • Verplaatsen, afvinken of verwijderen: \u{201C}Verplaats sporten naar vrijdag\u{201D}
            • Vertellen wat er is: \u{201C}Wat heb ik morgen?\u{201D} of \u{201C}Wanneer ben ik vrij?\u{201D}
            • Je dag rustiger maken: \u{201C}Ik heb te veel te doen vandaag\u{201D}
            • Water noteren en terugkijken: \u{201C}Hoe was mijn week?\u{201D}
            Ik verander pas iets als jij het goedkeurt.
            """ : """
            I'm the assistant in Displini. Here is what I can do:
            • Plan things: \u{201C}Dentist Tuesday at 14:00\u{201D}
            • Move, finish or delete: \u{201C}Move the gym to Friday\u{201D}
            • Tell you what's on: \u{201C}What do I have tomorrow?\u{201D} or \u{201C}When am I free?\u{201D}
            • Make a day lighter: \u{201C}I have too much to do today\u{201D}
            • Log water and look back: \u{201C}How was my week?\u{201D}
            Nothing changes until you say yes.
            """
    }

    // MARK: Tasks

    /// What to start with: what is important first, then what comes next today.
    public func priorities(in snapshot: PlannerSnapshot) -> String {
        let today = snapshot.days.first { $0.day == now.day }?.entries ?? []
        let open = today.filter { !$0.isDone && $0.taskID != nil } + snapshot.missed + snapshot.reminders
        let important = open.filter(\.isImportant)
        let chosen = important.isEmpty ? Array(open.prefix(3)) : Array(important.prefix(5))
        guard !chosen.isEmpty else {
            return isDutch ? "Er staat vandaag niets meer open." : "Nothing is open for today."
        }
        let title = important.isEmpty
            ? (isDutch ? "Niets is als belangrijk gemarkeerd. Dit staat het eerst open:" : "Nothing is marked as important. These come first:")
            : (isDutch ? "Begin met wat belangrijk is:" : "Start with what is important:")
        return ([title] + chosen.map { entry in
            let when = entry.day.map { day in day == now.day ? nil : name(day) } ?? (isDutch ? "herinnering" : "reminder")
            let details = [when, entry.start.map(clock)].compactMap { $0 }.joined(separator: ", ")
            return "• \(entry.title)" + (details.isEmpty ? "" : " (\(details))")
        }).joined(separator: "\n")
    }

    /// When things with a title from the question are, or nil when there are none.
    public func times(of question: String, in snapshot: PlannerSnapshot) -> String? {
        let all = snapshot.days.filter { $0.day >= now.day }.flatMap(\.entries) + snapshot.found + snapshot.missed
        let named = all.filter { $0.day != nil && ProposalMaker.names([$0.title], in: question) }
        guard !named.isEmpty else { return nil }
        return named.prefix(5).map { entry in
            let time = entry.start.map { start in
                ", \(clock(start)) – \(clock(min(start + entry.duration, Timeline.minutesPerDay)))"
            }
            return "\(entry.title): \(entry.day.map(name) ?? "")\(time ?? "")"
        }.joined(separator: "\n")
    }

    // MARK: The week

    public struct Week: Hashable, Sendable {
        public struct Average: Hashable, Sendable {
            /// A day, over the days with an entry.
            public let average: Int
            public let goal: Int
            public let today: Int

            public init(average: Int, goal: Int, today: Int) {
                self.average = average
                self.goal = goal
                self.today = today
            }

            var share: Double { goal > 0 ? Double(average) / Double(goal) : 1 }
        }

        public var planned = 0
        public var done = 0
        public var workouts = 0
        /// In milliliters.
        public var water: Average?
        public var steps: Average?
        /// In kcal.
        public var food: Average?

        public init() {}
    }

    /// Today's water, steps, food or workouts, whichever the question is about.
    public func tracker(_ question: String, _ week: Week, amount: (Int) -> String) -> String {
        let words = Set(ProposalMaker.plain(question).split(separator: " ").map(String.init))
        func line(_ value: Week.Average?, _ write: (Int) -> String, _ what: (en: String, nl: String)) -> String {
            guard let value else {
                return isDutch ? "Je hebt de afgelopen 7 dagen geen \(what.nl.replacingOccurrences(of: "aan ", with: "")) bijgehouden." : "You haven't tracked any \(what.en.replacingOccurrences(of: "of ", with: "")) in the last 7 days."
            }
            let left = value.goal - value.today
            let start = isDutch
                ? "Vandaag: \(write(value.today)) \(what.nl), van je doel van \(write(value.goal))."
                : "Today: \(write(value.today)) \(what.en), of your goal of \(write(value.goal))."
            let end = left > 0
                ? (isDutch ? "Nog \(write(left)) te gaan." : "\(write(left)) to go.")
                : (isDutch ? "Je hebt je doel gehaald!" : "You reached your goal!")
            let average = isDutch
                ? "Gemiddeld deze week: \(write(value.average)) per dag." : "Average this week: \(write(value.average)) a day."
            // A question for yes or no gets that first.
            let first = ProposalMaker.plain(question).split(separator: " ").first.map(String.init) ?? ""
            let isYesOrNo = ["have", "did", "am", "is", "heb", "ben"].contains(first) && left > 0
            return (isYesOrNo ? (isDutch ? "Nog niet. " : "Not yet. ") : "") + "\(start) \(end)\n\(average)"
        }
        if !words.isDisjoint(with: ["steps", "step", "stappen", "stappendoel", "walk", "walked", "walking", "moved"]) { return line(week.steps, String.init, ("steps", "stappen")) }
        if !words.isDisjoint(with: ["calories", "kcal", "calorieen", "eaten", "gegeten"]) {
            return line(week.food, { "\($0) kcal" }, ("of food", "aan eten"))
        }
        if words.contains("workouts") {
            return isDutch ? "Je hebt de afgelopen 7 dagen \(week.workouts)x gesport." : "Workouts in the last 7 days: \(week.workouts)."
        }
        return line(week.water, amount, ("of water", "water"))
    }

    /// `amount` writes milliliters in the person's own unit.
    public func review(_ week: Week, amount: (Int) -> String) -> String {
        var lines: [String] = []
        if week.planned > 0 {
            lines.append(isDutch
                ? "• \(week.done) van de \(week.planned) taken gedaan"
                : "• \(week.done) of \(week.planned) tasks done")
        }
        if week.workouts > 0 {
            lines.append(isDutch ? "• \(week.workouts)x gesport" : "• Workouts done: \(week.workouts)")
        }
        if let steps = week.steps {
            lines.append(isDutch
                ? "• Gemiddeld \(steps.average) stappen per dag, je doel is \(steps.goal)"
                : "• \(steps.average) steps a day on average, your goal is \(steps.goal)")
        }
        if let water = week.water {
            lines.append(isDutch
                ? "• Gemiddeld \(amount(water.average)) water per dag, je doel is \(amount(water.goal))"
                : "• \(amount(water.average)) of water a day on average, your goal is \(amount(water.goal))")
        }
        guard !lines.isEmpty else {
            return isDutch
                ? "Ik zie nog niets van de afgelopen 7 dagen. Plan wat taken of houd je water en stappen bij, dan kan ik terugkijken."
                : "I don't see anything from the last 7 days yet. Plan some tasks or track your water and steps, and I can look back."
        }
        lines.insert(isDutch ? "Je afgelopen 7 dagen:" : "Your last 7 days:", at: 0)
        return lines.joined(separator: "\n") + "\n\n" + suggestion(week)
    }

    /// About what is furthest from its goal.
    private func suggestion(_ week: Week) -> String {
        let tasks = week.planned > 0 ? Double(week.done) / Double(week.planned) : 1
        let lowest = min(tasks, week.steps?.share ?? 1, week.water?.share ?? 1)
        if lowest >= 0.8 { return isDutch ? "Mooie week, ga zo door!" : "A good week, keep it up!" }
        if lowest == week.water?.share {
            return isDutch ? "Tip: zet een glas water klaar bij elke maaltijd." : "Tip: have a glass of water with every meal."
        }
        if lowest == week.steps?.share {
            return isDutch ? "Tip: plan een korte wandeling na het eten." : "Tip: plan a short walk after dinner."
        }
        return isDutch
            ? "Tip: plan iets minder per dag, en begin met het belangrijkste."
            : "Tip: plan a little less each day, and start with what matters most."
    }
}
