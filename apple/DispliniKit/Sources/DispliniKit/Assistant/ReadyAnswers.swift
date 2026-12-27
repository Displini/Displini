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

    /// What is on some days, or when there is time. `length` is what should fit, in minutes.
    public func overview(_ days: [PlannerSnapshot.Day], showsFreeTime: Bool, length: Int?) -> String {
        days.map { day in
            var lines: [String] = []
            let name = name(day.day)
            if showsFreeTime {
                let free = day.freeTime(now: now, minimum: max(length ?? 30, 5))
                let isWholeDay = day.entries.isEmpty
                if free.isEmpty {
                    lines.append(isDutch ? "\(name) heb je daar geen ruimte meer voor." : "\(name) has no room left for that.")
                } else if isWholeDay {
                    lines.append(isDutch ? "Ja, \(name.lowercased()) is helemaal vrij." : "Yes, \(inSentence(name)) is completely free.")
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
            lines += day.entries.map { entry in
                "• \(entry.start.map { "\(clock($0))  " } ?? "")\(entry.title)\(entry.isDone ? " ✓" : "")"
            }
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

    private func inSentence(_ name: String) -> String { ["Today", "Tomorrow"].contains(name) ? name.lowercased() : name }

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
            return "\(start) \(end)\n\(average)"
        }
        if !words.isDisjoint(with: ["steps", "step", "stappen", "stappendoel"]) { return line(week.steps, String.init, ("steps", "stappen")) }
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
