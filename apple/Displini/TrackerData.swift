import DispliniKit
import Foundation
import SwiftData
import SwiftUI

/// Something a tracker puts on a day.
@MainActor
struct TrackerItem: Identifiable {
    enum Source {
        /// A dose at a time, or nil for one at any time of the day.
        case dose(Medication, Int?)
        case block(WeeklyBlock)
        case pause(WeeklyBlock, TimeSpan)
        /// Work or a class between two breaks.
        case part(WeeklyBlock, TimeSpan)
        case routine(SleepSchedule, SleepSchedule.Routine)
        case activity(SleepSchedule, RoutineActivity)
        /// A time to eat. It is done once something is logged for it.
        case meal(Meal.Kind, isLogged: Bool)
        /// Only tells something, such as a payday.
        case notice
    }

    private(set) var id: String
    let feature: Feature
    private(set) var title: String
    var detail = ""
    private(set) var emoji: String
    let colorHex: String
    /// Minutes after midnight, or nil for the whole day.
    var start: Int?
    var duration = 0
    var source = Source.notice
    /// Whether there is a place to write something down, at the end of the wind down.
    var hasNote = false
    /// What someone eats in this break. Logging it finishes the break too.
    private(set) var eaten: (kind: Meal.Kind, isLogged: Bool)?

    /// A break and a meal at about the same time are one thing to do.
    func with(meal item: TrackerItem) -> TrackerItem {
        guard case .meal(let kind, let isLogged) = item.source else { return self }
        var copy = self
        copy.eaten = (kind, isLogged)
        copy.title = String(localized: "\(item.title) break")
        copy.emoji = item.emoji
        // That a break is there to log something is clear from its button.
        if isLogged { copy.detail = item.detail }
        return copy
    }

    var timelineItem: TimelineItem? {
        start.map {
            TimelineItem(
                id: id, start: $0, duration: duration, allowsOverlap: allowsOverlap, runsPastMidnight: isRoutine,
                isMoment: isMoment
            )
        }
    }

    /// The work day or class that a break or a later part is in.
    var parentID: String? {
        switch source {
        case .pause(let block, _), .part(let block, _): "block-\(block.id)"
        default: nil
        }
    }

    /// For the timeline, where work stops for its breaks. Most things are one piece.
    var pieces: [TrackerItem] {
        guard case .block(let block) = source, block.parts.count > 1 else { return [self] }
        return block.parts.map { part in
            var piece = self
            piece.source = .part(block, part)
            piece.start = part.start
            piece.duration = part.end - part.start
            // The first one keeps the id, because the breaks look for it.
            if part.start != block.start { piece.id += "-\(part.start)" }
            return piece
        }
    }

    /// Goes above everything at its time, and splits what it falls in.
    var isMoment: Bool {
        if case .dose = source { true } else { false }
    }

    private var isRoutine: Bool {
        switch source {
        case .routine, .activity: true
        case .dose, .block, .part, .pause, .meal, .notice: false
        }
    }

    /// Work, school, a meal and a dose can share their time with a task.
    private var allowsOverlap: Bool {
        switch source {
        case .block(let block), .part(let block, _): block.kind != .workout
        case .dose, .pause, .meal, .notice: true
        case .routine, .activity: false
        }
    }

    /// A notice only tells something, so there is nothing to tick off.
    var isCheckable: Bool {
        switch source {
        case .dose, .block, .part, .pause, .routine, .activity, .meal: true
        case .notice: false
        }
    }

    func isDone(on day: DayKey) -> Bool {
        switch source {
        case .dose(let medication, let minute): medication.isTaken(minute, on: day)
        case .block(let block): block.isDone(on: day)
        case .part(let block, let part): block.isPartDone(part, on: day)
        case .pause(let block, let pause): eaten?.isLogged == true || block.isBreakDone(pause, on: day)
        case .routine(let schedule, let routine): schedule.isDone(routine, on: day)
        case .activity(let schedule, let activity): schedule.isDone(activity, on: day)
        case .meal(_, let isLogged): isLogged
        case .notice: false
        }
    }

    func setDone(_ done: Bool, on day: DayKey) {
        switch source {
        case .dose(let medication, let minute): medication.setTaken(done, minute, on: day)
        case .block(let block): block.setDone(done, on: day)
        case .part(let block, let part): block.setPartDone(done, part, on: day)
        case .pause(let block, let pause): block.setBreakDone(done, pause, on: day)
        case .routine(let schedule, let routine): schedule.setDone(done, routine, on: day)
        case .activity(let schedule, let activity): schedule.setDone(done, activity, on: day)
        // Only logging something finishes a meal.
        case .meal, .notice: break
        }
    }

    /// The meal to log something for.
    var meal: Meal.Kind? {
        if case .meal(let kind, _) = source { kind } else { eaten?.kind }
    }

    /// Something was logged, or can only be logged, so there is nothing to tick off by hand.
    var opensLog: Bool {
        if case .meal = source { true } else { eaten?.isLogged == true }
    }

    var checklist: [ChecklistItem] {
        let steps = switch source {
        case .block(let block): block.checklist
        // Once is enough.
        case .part(let block, let part): part.start == block.start ? block.checklist : []
        case .routine(let schedule, .startUp): schedule.startUpSteps
        case .routine(let schedule, .windDown): schedule.windDownSteps
        case .activity(_, let activity): activity.steps
        case .dose, .pause, .meal, .notice: [ChecklistItem]()
        }
        return steps.filter { !$0.text.isBlank }
    }

    var checklistOwner: (any DailyChecklist)? {
        switch source {
        case .block(let block), .part(let block, _): block
        case .routine(let schedule, _), .activity(let schedule, _): schedule
        case .dose, .pause, .meal, .notice: nil
        }
    }
}

/// What the trackers know, turned into things on a day and alerts.
@MainActor
struct TrackerData {
    var medications: [Medication] = []
    var blocks: [WeeklyBlock] = []
    var sleepSchedules: [SleepSchedule] = []
    var periodDays: [DayKey] = []
    var cycle = CycleOptions.saved
    var usualWake = SleepTimes.defaultWake
    var usualBedtime = SleepTimes.defaultSleep
    var payday: (frequency: PayFrequency, first: DayKey)?
    /// Only the meals that are on To Do, in minutes after midnight.
    var mealTimes: [Meal.Kind: Int] = [:]
    var meals: [Meal] = []
    var today = DayKey(Date())

    /// For code outside a view. Views use `@Trackers`, which follows changes.
    init(context: ModelContext) {
        let settings = UserDefaults.standard
        medications = Self.all(sortedBy: \.createdAt, in: context)
        blocks = Self.all(sortedBy: \.createdAt, in: context)
        sleepSchedules = Self.all(sortedBy: \.createdAt, in: context)
        periodDays = Self.periodDays(in: Self.all(sortedBy: \.dayString, in: context))
        usualWake = settings.integer(forKey: SleepTimes.wakeKey)
        usualBedtime = settings.integer(forKey: SleepTimes.sleepKey)
        mealTimes = Self.mealTimes(
            breakfast: settings.bool(forKey: Setting.showsBreakfast) ? settings.integer(forKey: Setting.breakfastMinute) : nil,
            lunch: settings.bool(forKey: Setting.showsLunch) ? settings.integer(forKey: Setting.lunchMinute) : nil,
            dinner: settings.bool(forKey: Setting.showsDinner) ? settings.integer(forKey: Setting.dinnerMinute) : nil
        )
        if !mealTimes.isEmpty { meals = Self.all(sortedBy: \.createdAt, in: context) }
        payday = Self.payday(
            isOn: settings.bool(forKey: Setting.paydayIsOn),
            frequency: settings.string(forKey: Setting.payFrequency) ?? "",
            first: settings.string(forKey: Setting.firstPayday) ?? ""
        )
    }

    fileprivate init() {}

    private static func all<Model: PersistentModel, Key: Comparable>(
        sortedBy key: KeyPath<Model, Key> & Sendable,
        in context: ModelContext
    ) -> [Model] {
        ((try? context.fetch(FetchDescriptor<Model>())) ?? []).sorted { $0[keyPath: key] < $1[keyPath: key] }
    }

    fileprivate static func periodDays(in days: [CycleDay]) -> [DayKey] {
        days.filter(\.isPeriod).compactMap { DayKey($0.dayString) }
    }

    fileprivate static func mealTimes(breakfast: Int?, lunch: Int?, dinner: Int?) -> [Meal.Kind: Int] {
        var times: [Meal.Kind: Int] = [:]
        times[.breakfast] = breakfast
        times[.lunch] = lunch
        times[.dinner] = dinner
        return times
    }

    fileprivate static func payday(
        isOn: Bool, frequency: String, first: String
    ) -> (frequency: PayFrequency, first: DayKey)? {
        guard isOn, let first = DayKey(first) else { return nil }
        return (PayFrequency(rawValue: frequency) ?? .monthly, first)
    }

    // MARK: Sleep

    func sleepSchedule(on day: DayKey) -> SleepSchedule? {
        sleepSchedules.first { $0.isActive && $0.weekdays.contains(day.weekdayIndex) }
    }

    func sleepPlan(on day: DayKey) -> SleepPlan {
        sleepSchedule(on: day)?.plan ?? SleepPlan(wake: usualWake, bedtime: usualBedtime)
    }

    // MARK: Days

    func items(on day: DayKey) -> [TrackerItem] {
        doses(on: day) + withMeals(weekly(on: day), on: day) + routines(on: day) + notices(on: day)
    }

    /// Puts each meal in the break it belongs to, or else next to the others.
    private func withMeals(_ items: [TrackerItem], on day: DayKey) -> [TrackerItem] {
        var items = items
        for meal in mealItems(on: day) {
            let free = items.indices.compactMap { index -> (index: Int, span: TimeSpan)? in
                guard case .pause(_, let span) = items[index].source, items[index].meal == nil else { return nil }
                return (index, span)
            }
            if let start = meal.start, let match = MealBreak.index(for: start, in: free.map(\.span)) {
                items[free[match].index] = items[free[match].index].with(meal: meal)
            } else {
                items.append(meal)
            }
        }
        return items
    }

    private func doses(on day: DayKey) -> [TrackerItem] {
        medications.flatMap { medication in
            medication.doses(on: day).map { minute in
                TrackerItem(
                    id: "dose-\(medication.id)-\(minute.map(String.init) ?? "day")",
                    feature: .medication, title: medication.name, detail: medication.dosage,
                    emoji: medication.emoji, colorHex: medication.colorHex,
                    start: minute, duration: 5, source: .dose(medication, minute)
                )
            }
        }
    }

    private func weekly(on day: DayKey) -> [TrackerItem] {
        blocks.filter { $0.occurs(on: day) }.flatMap { block in
            let feature: Feature = switch block.kind {
            case .work: .work
            case .school: .school
            case .workout: .sport
            }
            let item = TrackerItem(
                id: "block-\(block.id)", feature: feature, title: block.name, detail: block.detail,
                emoji: block.emoji, colorHex: block.colorHex,
                start: block.start, duration: block.duration, source: .block(block)
            )
            let breaks = block.breaks.enumerated().filter { $1.end > $1.start }.map { index, pause in
                TrackerItem(
                    id: "break-\(block.id)-\(index)", feature: feature, title: String(localized: "Break"),
                    emoji: "☕️", colorHex: block.colorHex, start: pause.start, duration: pause.end - pause.start,
                    source: .pause(block, pause)
                )
            }
            return [item] + breaks
        }
    }

    private func mealItems(on day: DayKey) -> [TrackerItem] {
        guard !mealTimes.isEmpty else { return [] }
        let eaten = Dictionary(grouping: meals.filter { $0.dayString == day.string }, by: \.kind)
        return Meal.Kind.allCases.compactMap { kind in
            guard let start = mealTimes[kind] else { return nil }
            let logged = eaten[kind] ?? []
            // Days from before the meal times were set would all look missed.
            guard day >= today || !logged.isEmpty else { return nil }
            return TrackerItem(
                id: "meal-\(kind.rawValue)", feature: .food, title: kind.name,
                detail: logged.isEmpty
                    ? String(localized: "Tap to log what you eat")
                    : "\(logged.reduce(0) { $0 + $1.calories }.formatted()) kcal",
                emoji: kind.emoji, colorHex: Feature.food.colorHex,
                start: start, duration: 30, source: .meal(kind, isLogged: !logged.isEmpty)
            )
        }
    }

    private func routines(on day: DayKey) -> [TrackerItem] {
        guard let schedule = sleepSchedule(on: day) else { return [] }
        // The wind down stays with this evening when it starts after midnight, right before going to sleep.
        var evening = parts(of: .windDown, in: schedule, from: schedule.plan.windDownStart)
        if !evening.isEmpty { evening[evening.count - 1].hasNote = true }
        return parts(of: .startUp, in: schedule, from: schedule.wake) + evening
    }

    /// The routine and then its activities, one after the other.
    private func parts(
        of routine: SleepSchedule.Routine, in schedule: SleepSchedule, from start: Int
    ) -> [TrackerItem] {
        let isMorning = routine == .startUp
        let minutes = isMorning ? schedule.startUp : schedule.windDown
        let activities = isMorning ? schedule.startUpActivities : schedule.windDownActivities
        var items: [TrackerItem] = []
        var next = start
        if minutes > 0 {
            items.append(TrackerItem(
                id: "\(routine.rawValue)-\(schedule.id)", feature: .sleep,
                title: isMorning ? String(localized: "Start up") : String(localized: "Wind down"),
                emoji: isMorning ? "🌅" : "🌆",
                colorHex: isMorning ? schedule.startUpColorHex : schedule.windDownColorHex,
                start: next, duration: minutes, source: .routine(schedule, routine)
            ))
            next += minutes
        }
        for activity in activities where activity.isActive {
            items.append(TrackerItem(
                id: "activity-\(activity.id)", feature: .sleep, title: activity.name, detail: activity.note,
                emoji: activity.emoji, colorHex: activity.colorHex,
                start: next, duration: activity.minutes, source: .activity(schedule, activity)
            ))
            next += activity.minutes
        }
        return items
    }

    private func notices(on day: DayKey) -> [TrackerItem] {
        var items: [TrackerItem] = []
        func add(_ title: String, _ emoji: String, _ feature: Feature) {
            items.append(TrackerItem(
                id: "notice-\(feature.rawValue)-\(items.count)", feature: feature,
                title: title, emoji: emoji, colorHex: feature.colorHex
            ))
        }

        func addPeriod(_ title: String) {
            if cycle.isPrivate {
                items.append(TrackerItem(
                    id: "notice-cycle", feature: .cycle, title: String(localized: "Note to self"), emoji: "📌",
                    colorHex: "8E8E93"
                ))
            } else {
                add(title, "🌸", .cycle)
            }
        }

        if let payday, payday.frequency.isPayday(day, first: payday.first) {
            add(String(localized: "Payday"), "💰", .work)
        }
        if periodDays.contains(day) {
            addPeriod(String(localized: "Period"))
        } else if day >= today, !periodDays.isEmpty, cycle.situation.hasEstimates {
            let forecast = CycleForecast(periodDays: periodDays)
            if forecast.predictsPeriod(on: day, today: today) {
                addPeriod(String(localized: "Period expected"))
            } else if cycle.showsOvulation, !cycle.isPrivate, day == forecast.nextOvulation {
                add(String(localized: "Ovulation expected"), "🥚", .cycle)
            }
        }
        return items
    }
}

/// The trackers' data in a view, which is redrawn when it changes.
@MainActor
@propertyWrapper
struct Trackers: DynamicProperty {
    @Query(sort: \Medication.createdAt) private var medications: [Medication]
    @Query(sort: \WeeklyBlock.createdAt) private var blocks: [WeeklyBlock]
    @Query(sort: \SleepSchedule.createdAt) private var sleepSchedules: [SleepSchedule]
    @Query(sort: \CycleDay.dayString) private var cycleDays: [CycleDay]
    @AppStorage(Setting.cycleSituation) private var cycleSituation = CycleSituation.natural.rawValue
    @AppStorage(Setting.cycleShowsOvulation) private var showsOvulation = false
    @AppStorage(Setting.cycleIsPrivate) private var cycleIsPrivate = false
    @AppStorage(SleepTimes.wakeKey) private var usualWake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var usualBedtime = SleepTimes.defaultSleep
    @Query(sort: \Meal.createdAt) private var meals: [Meal]
    @AppStorage(Setting.showsBreakfast) private var showsBreakfast = false
    @AppStorage(Setting.showsLunch) private var showsLunch = false
    @AppStorage(Setting.showsDinner) private var showsDinner = false
    @AppStorage(Setting.breakfastMinute) private var breakfast = MealTimes.breakfast
    @AppStorage(Setting.lunchMinute) private var lunch = MealTimes.lunch
    @AppStorage(Setting.dinnerMinute) private var dinner = MealTimes.dinner
    @AppStorage(Setting.paydayIsOn) private var paydayIsOn = false
    @AppStorage(Setting.payFrequency) private var payFrequency = PayFrequency.monthly.rawValue
    @AppStorage(Setting.firstPayday) private var firstPayday = ""

    init() {}

    var wrappedValue: TrackerData {
        var data = TrackerData()
        data.medications = medications
        data.blocks = blocks
        data.sleepSchedules = sleepSchedules
        data.periodDays = TrackerData.periodDays(in: cycleDays)
        data.cycle = CycleOptions(situation: cycleSituation, showsOvulation: showsOvulation, isPrivate: cycleIsPrivate)
        data.usualWake = usualWake
        data.usualBedtime = usualBedtime
        data.mealTimes = TrackerData.mealTimes(
            breakfast: showsBreakfast ? breakfast : nil, lunch: showsLunch ? lunch : nil, dinner: showsDinner ? dinner : nil
        )
        if !data.mealTimes.isEmpty { data.meals = meals }
        data.payday = TrackerData.payday(isOn: paydayIsOn, frequency: payFrequency, first: firstPayday)
        return data
    }
}
