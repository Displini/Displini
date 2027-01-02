import DispliniKit
import SwiftData
import SwiftUI

/// One thing that was found. It holds copies, because what it is about can be deleted while the results are on screen.
struct SearchResult: Identifiable {
    enum Icon {
        case emoji(String), symbol(String)
    }

    /// What a tap opens.
    enum Target {
        case task(UUID, day: DayKey?)
        case event(CalendarEntry)
        /// Is in Apple's Reminders app, and has no page of its own here.
        case deviceReminder
        case journal(UUID)
        case medication(UUID)
        case habit(UUID)
        case block(UUID)
        /// The food of that day.
        case food(DayKey)
        case page(SearchPage)
    }

    let id: String
    let icon: Icon
    let color: Color
    let title: String
    /// The lines below the title, without the empty ones.
    let details: [String]
    var isDone = false
    var day: DayKey?
    var minute: Int?
    let target: Target

    /// The tab with this day, for a button that goes there.
    var tab: AppSection? {
        guard day != nil else { return nil }
        return switch target {
        case .task(_, .some): .toDo
        case .event: .calendar
        default: nil
        }
    }
}

/// A page of the app that can be found by its name.
enum SearchPage: Hashable {
    case feature(Feature), habits, mail, statistics, settings

    static let all = Feature.allCases.map(Self.feature) + [.habits, .mail, .statistics, .settings]

    var name: String {
        switch self {
        case .feature(.work): String(localized: "Work")
        case .feature(.school): String(localized: "School")
        case .feature(.cycle): String(localized: "Menstrual Cycle")
        case .feature(.medication): String(localized: "Medication")
        case .feature(.water): String(localized: "Water")
        case .feature(.food): String(localized: "Food")
        case .feature(.sport): String(localized: "Sport")
        case .feature(.steps): String(localized: "Steps")
        case .feature(.sleep): String(localized: "Sleep")
        case .feature(.journal): String(localized: "Journal")
        case .habits: String(localized: "Your Habits")
        case .mail: String(localized: "Events from Email")
        case .statistics: String(localized: "Statistics")
        case .settings: String(localized: "Settings")
        }
    }

    /// Other words that someone may look for.
    var words: String {
        switch self {
        case .feature(.work): String(localized: "job payday salary focus timer")
        case .feature(.school): String(localized: "study schedule")
        case .feature(.cycle): String(localized: "period")
        case .feature(.medication): String(localized: "medicine pills")
        case .feature(.water): String(localized: "drink")
        case .feature(.food): String(localized: "calories meals diet nutrition")
        case .feature(.sport): String(localized: "workout exercise training gym")
        case .feature(.steps): String(localized: "walking")
        case .feature(.sleep): String(localized: "wake bedtime routine wind down start up")
        case .feature(.journal): String(localized: "diary mood notes")
        case .habits: String(localized: "streak goal")
        case .mail: String(localized: "mail inbox")
        case .statistics: String(localized: "progress")
        case .settings: String(localized: "preferences color icon dark privacy export")
        }
    }

    var symbol: String {
        switch self {
        case .feature(let feature): feature.symbol
        case .habits: "flame.fill"
        case .mail: "envelope"
        case .statistics: "chart.bar"
        case .settings: "gearshape"
        }
    }
}

struct SearchSection: Identifiable {
    enum Kind {
        case pages, coming, noDay, earlier, journal, routines, food
    }

    let kind: Kind
    let results: [SearchResult]

    var id: Kind { kind }

    var title: LocalizedStringKey {
        switch kind {
        case .pages: "Pages"
        case .coming: "Coming up"
        case .noDay: "Without a day"
        case .earlier: "Earlier"
        case .journal: "Journal"
        case .routines: "Habits, medication, work, school and sport"
        case .food: "Food"
        }
    }
}

/// Looks through everything that the person wrote down, and the events of a year back and a year ahead.
/// It leaves out what was logged about the menstrual cycle, which should not turn up while looking for something else.
@MainActor
struct AppSearch {
    let context: ModelContext
    let calendar: CalendarStore
    let today: DayKey

    func sections(for query: SearchQuery) -> [SearchSection] {
        guard !query.isEmpty else { return [] }
        let planned = tasks(query) + events(query) + deviceReminders(query)
        let coming = planned.filter { $0.day.map { $0 >= today } ?? false }
            .sorted { ($0.day ?? today, $0.minute ?? -1, $0.title) < ($1.day ?? today, $1.minute ?? -1, $1.title) }
        let earlier = planned.filter { $0.day.map { $0 < today } ?? false }
            .sorted { ($0.day ?? today, $0.minute ?? -1, $0.title) > ($1.day ?? today, $1.minute ?? -1, $1.title) }
        // What is still to do comes first.
        let noDay = planned.filter { $0.day == nil }
        return [
            SearchSection(kind: .pages, results: pages(query)),
            SearchSection(kind: .coming, results: coming),
            SearchSection(kind: .noDay, results: noDay.filter { !$0.isDone } + noDay.filter(\.isDone)),
            SearchSection(kind: .earlier, results: earlier),
            SearchSection(kind: .journal, results: journal(query)),
            SearchSection(kind: .routines, results: habits(query) + medication(query) + blocks(query)),
            SearchSection(kind: .food, results: food(query)),
        ].filter { !$0.results.isEmpty }
    }

    private func all<Model: PersistentModel>(_ sort: SortDescriptor<Model>...) -> [Model] {
        (try? context.fetch(FetchDescriptor<Model>(sortBy: sort))) ?? []
    }

    /// The parts of a line, such as the day and the time.
    private func line(_ parts: [String?]) -> String {
        parts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// What was found in the rest of the texts, when the title alone doesn't explain it.
    private func excerpt(_ query: SearchQuery, title: String, others: [String]) -> String {
        guard !query.matches([title]) else { return "" }
        let missing = SearchQuery(query.words.filter { !title.localizedStandardContains($0) }.joined(separator: " "))
        return others.lazy.compactMap { missing.excerpt(of: $0) }.first ?? ""
    }

    private func pages(_ query: SearchQuery) -> [SearchResult] {
        SearchPage.all.filter { query.startsWords(of: "\($0.name) \($0.words)") }.map { page in
            SearchResult(
                id: "page-\(page)", icon: .symbol(page.symbol), color: .primary, title: page.name, details: [],
                target: .page(page)
            )
        }
    }

    private func tasks(_ query: SearchQuery) -> [SearchResult] {
        let groups = Dictionary(
            all(SortDescriptor(\TaskCalendar.createdAt)).map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }
        )
        return all(SortDescriptor(\PlannerTask.createdAt, order: .reverse)).compactMap { task in
            let group = task.calendarID.flatMap { groups[$0] } ?? ""
            let others = [task.notes] + task.checklist.map(\.text) + [task.placeName, task.placeAddress, group]
            guard query.matches([task.title] + others) else { return nil }
            let day = task.searchDay(today: today)
            return SearchResult(
                id: "task-\(task.id)", icon: .emoji(task.emoji), color: Color(hex: task.colorHex), title: task.title,
                details: [
                    line([
                        day?.title(today: today), day == nil ? nil : task.startMinute.map(TimeText.clock),
                        task.repeatRule == nil ? nil : String(localized: "Repeats"),
                    ]),
                    excerpt(query, title: task.title, others: others),
                ].filter { !$0.isEmpty },
                isDone: task.isCompleted(on: day), day: day, minute: task.startMinute, target: .task(task.id, day: day)
            )
        }
    }

    /// An event that repeats is found once in the coming days and once before.
    private func events(_ query: SearchQuery) -> [SearchResult] {
        let days = (-365...365).map { today.adding(days: $0) }
        let entries = calendar.entries(on: days)
        func matching(_ days: some Sequence<DayKey>) -> [(day: DayKey, event: CalendarEntry)] {
            days.flatMap { day in
                (entries[day] ?? []).filter { query.matches([$0.title, $0.location, $0.calendarName]) }.map { (day: day, event: $0) }
            }
        }
        var seen: Set<String> = [], found: [(day: DayKey, event: CalendarEntry)] = []
        // One of several days that is still going on counts as today's.
        let coming = matching(days.filter { $0 >= today })
        for item in coming where seen.insert(item.event.eventID ?? item.event.eventKey).inserted { found.append(item) }
        let comingKeys = Set(coming.map(\.event.eventKey))
        seen = []
        var earlier: [(day: DayKey, event: CalendarEntry)] = []
        for item in matching(days.filter { $0 < today }) where !comingKeys.contains(item.event.eventKey) {
            // On its first day.
            if seen.insert(item.event.eventKey).inserted { earlier.append(item) }
        }
        seen = []
        for item in earlier.reversed() where seen.insert(item.event.eventID ?? item.event.eventKey).inserted {
            found.append(item)
        }
        return found.map { day, event in
            SearchResult(
                id: event.id, icon: event.emoji.map { .emoji($0) } ?? .symbol("calendar"), color: event.color,
                title: event.title,
                details: [
                    line([day.title(today: today), event.isAllDay ? nil : TimeText.clock(event.start), event.calendarName]),
                    excerpt(query, title: event.title, others: [event.location]),
                ].filter { !$0.isEmpty },
                isDone: calendar.isDone(event), day: day, minute: event.isAllDay ? nil : event.start, target: .event(event)
            )
        }
    }

    private func deviceReminders(_ query: SearchQuery) -> [SearchResult] {
        ReminderStore.shared.shown.filter { query.matches([$0.title, $0.notes, $0.listName]) }.map { reminder in
            SearchResult(
                id: "reminder-\(reminder.id)", icon: .symbol("list.bullet"), color: reminder.listColor, title: reminder.title,
                details: [
                    line([
                        reminder.day?.title(today: today), reminder.minute.map(TimeText.clock),
                        String(localized: "Reminders app"), reminder.listName,
                    ]),
                    excerpt(query, title: reminder.title, others: [reminder.notes]),
                ].filter { !$0.isEmpty },
                isDone: reminder.isDone, day: reminder.day, minute: reminder.minute, target: .deviceReminder
            )
        }
    }

    private func journal(_ query: SearchQuery) -> [SearchResult] {
        all(
            SortDescriptor(\JournalEntry.dayString, order: .reverse), SortDescriptor(\JournalEntry.minute, order: .reverse)
        ).compactMap { entry in
            guard query.matches([entry.title, entry.text, entry.placeName, entry.placeAddress] + entry.tags) else { return nil }
            let day = DayKey(entry.dayString)
            let start = entry.text.split(whereSeparator: \.isWhitespace).prefix(12).joined(separator: " ")
            let title = [entry.title, start].first { !$0.isBlank } ?? String(localized: "Journal Entry")
            return SearchResult(
                id: "journal-\(entry.id)", icon: .symbol(Feature.journal.symbol), color: Feature.journal.color, title: title,
                details: [
                    line([day?.title(today: today), TimeText.clock(entry.minute)]),
                    excerpt(query, title: title, others: [entry.text, entry.placeName, entry.placeAddress] + entry.tags),
                ].filter { !$0.isEmpty },
                target: .journal(entry.id)
            )
        }
    }

    private func habits(_ query: SearchQuery) -> [SearchResult] {
        all(SortDescriptor(\Habit.createdAt)).filter { query.matches([$0.name, $0.notes]) }.map { habit in
            SearchResult(
                id: "habit-\(habit.id)", icon: .emoji(habit.emoji), color: Color(hex: habit.colorHex), title: habit.name,
                details: [
                    habit.isPaused ? String(localized: "Taking a break") : habit.plan.text,
                    excerpt(query, title: habit.name, others: [habit.notes]),
                ].filter { !$0.isEmpty },
                target: .habit(habit.id)
            )
        }
    }

    private func medication(_ query: SearchQuery) -> [SearchResult] {
        all(SortDescriptor(\Medication.createdAt)).filter { query.matches([$0.name, $0.dosage]) }.map { medication in
            SearchResult(
                id: "medication-\(medication.id)", icon: .emoji(medication.emoji), color: Color(hex: medication.colorHex),
                title: medication.name, details: [medication.summary], target: .medication(medication.id)
            )
        }
    }

    private func blocks(_ query: SearchQuery) -> [SearchResult] {
        all(SortDescriptor(\WeeklyBlock.createdAt)).compactMap { block in
            let others = [block.detail] + block.checklist.map(\.text)
            guard query.matches([block.name] + others) else { return nil }
            return SearchResult(
                id: "block-\(block.id)", icon: .emoji(block.emoji), color: Color(hex: block.colorHex), title: block.name,
                details: [
                    line([
                        block.isActive ? WeekdayPicker.text(block.weekdays) : String(localized: "Paused"),
                        "\(TimeText.clock(block.start)) – \(TimeText.clock(block.end))",
                    ]),
                    excerpt(query, title: block.name, others: others),
                ].filter { !$0.isEmpty },
                target: .block(block.id)
            )
        }
    }

    private func food(_ query: SearchQuery) -> [SearchResult] {
        all(SortDescriptor(\Meal.dayString, order: .reverse), SortDescriptor(\Meal.createdAt, order: .reverse))
            .compactMap { meal in
                guard query.matches([meal.name]), let day = DayKey(meal.dayString) else { return nil }
                return SearchResult(
                    id: "meal-\(meal.id)", icon: .emoji(meal.isDrink ? "🥤" : meal.kind.emoji), color: Feature.food.color,
                    title: meal.name,
                    details: [line([day.title(today: today), meal.kind.name, "\(meal.calories) kcal"])],
                    target: .food(day)
                )
            }
    }
}
