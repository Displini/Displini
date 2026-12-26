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
        case routine(SleepSchedule, SleepSchedule.Routine)
        /// Only tells something, such as a payday.
        case notice
    }

    let id: String
    let feature: Feature
    let title: String
    var detail = ""
    let emoji: String
    let colorHex: String
    /// Minutes after midnight, or nil for the whole day.
    var start: Int?
    var duration = 0
    var source = Source.notice

    var timelineItem: TimelineItem? {
        start.map { TimelineItem(id: id, start: $0, duration: duration, allowsOverlap: allowsOverlap) }
    }

    /// Work, school and a dose can share their time with a task.
    private var allowsOverlap: Bool {
        switch source {
        case .block(let block): block.kind != .workout
        case .dose, .notice: true
        case .routine: false
        }
    }

    /// Work, school and notices are not something to tick off.
    var isCheckable: Bool {
        switch source {
        case .dose, .routine: true
        case .block(let block): block.kind == .workout
        case .notice: false
        }
    }

    func isDone(on day: DayKey) -> Bool {
        switch source {
        case .dose(let medication, let minute): medication.isTaken(minute, on: day)
        case .block(let block): block.doneDays.contains(day.string)
        case .routine(let schedule, let routine): schedule.isDone(routine, on: day)
        case .notice: false
        }
    }

    func setDone(_ done: Bool, on day: DayKey) {
        switch source {
        case .dose(let medication, let minute): medication.setTaken(done, minute, on: day)
        case .block(let block): block.doneDays.set(day.string, done)
        case .routine(let schedule, let routine): schedule.setDone(done, routine, on: day)
        case .notice: break
        }
    }

    var checklist: [ChecklistItem] {
        let steps = switch source {
        case .block(let block): block.checklist
        case .routine(let schedule, .startUp): schedule.startUpSteps
        case .routine(let schedule, .windDown): schedule.windDownSteps
        case .dose, .notice: [ChecklistItem]()
        }
        return steps.filter { !$0.text.isBlank }
    }

    var checklistOwner: (any DailyChecklist)? {
        switch source {
        case .block(let block): block
        case .routine(let schedule, _): schedule
        case .dose, .notice: nil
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
    var usualWake = SleepTimes.defaultWake
    var usualBedtime = SleepTimes.defaultSleep
    var payday: (frequency: PayFrequency, first: DayKey)?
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
        days.filter { $0.flowRaw != nil }.compactMap { DayKey($0.dayString) }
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
        doses(on: day) + weekly(on: day) + routines(on: day) + notices(on: day)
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
                    emoji: "☕️", colorHex: block.colorHex, start: pause.start, duration: pause.end - pause.start
                )
            }
            return [item] + breaks
        }
    }

    private func routines(on day: DayKey) -> [TrackerItem] {
        var items: [TrackerItem] = []
        func add(_ routine: SleepSchedule.Routine, of schedule: SleepSchedule, at start: Int) {
            let isMorning = routine == .startUp
            items.append(TrackerItem(
                id: "\(routine.rawValue)-\(schedule.id)", feature: .sleep,
                title: isMorning ? String(localized: "Start up") : String(localized: "Wind down"),
                emoji: isMorning ? "🌅" : "🌙",
                colorHex: isMorning ? schedule.startUpColorHex : schedule.windDownColorHex,
                start: start, duration: isMorning ? schedule.startUp : schedule.windDown,
                source: .routine(schedule, routine)
            ))
        }

        if let schedule = sleepSchedule(on: day) {
            if schedule.startUp > 0 { add(.startUp, of: schedule, at: schedule.wake) }
            let start = schedule.plan.windDownStart
            if schedule.windDown > 0, start < Timeline.minutesPerDay { add(.windDown, of: schedule, at: start) }
        }
        // Last night's routine belongs to this day when it starts after midnight.
        if let schedule = sleepSchedule(on: day.adding(days: -1)) {
            let start = schedule.plan.windDownStart - Timeline.minutesPerDay
            if schedule.windDown > 0, start >= 0 { add(.windDown, of: schedule, at: start) }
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

        if let payday, payday.frequency.isPayday(day, first: payday.first) {
            add(String(localized: "Payday"), "💰", .work)
        }
        if periodDays.contains(day) {
            add(String(localized: "Period"), "🌸", .cycle)
        } else if day >= today, !periodDays.isEmpty {
            let forecast = CycleForecast(periodDays: periodDays)
            if forecast.predictsPeriod(on: day) {
                add(String(localized: "Period expected"), "🌸", .cycle)
            } else if day == forecast.nextOvulation {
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
    @AppStorage(SleepTimes.wakeKey) private var usualWake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var usualBedtime = SleepTimes.defaultSleep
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
        data.usualWake = usualWake
        data.usualBedtime = usualBedtime
        data.payday = TrackerData.payday(isOn: paydayIsOn, frequency: payFrequency, first: firstPayday)
        return data
    }
}
