import DispliniKit
import Foundation
import SwiftData
import UserNotifications

/// Keeps the alerts waiting on this device in step with the tasks.
@MainActor
enum Notifications {
    /// Asks the first time, then returns the earlier answer.
    static func requestPermission() async -> Bool {
        #if DEBUG
        // The system's question would cover the screen at a random moment in a UI test.
        if ProcessInfo.processInfo.arguments.contains("-resetData"), !alertsSoon { return false }
        #endif
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// True once the person has said no. Never asks.
    static func areRefused() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Alerts that already went off stay in Notification Center, with the names of tasks and medication.
    static func removeDelivered() {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    #if DEBUG
    /// For a UI test that can't wait for the time of a task.
    private static let alertsSoon = ProcessInfo.processInfo.arguments.contains("-alertsSoon")
    #endif

    /// Replaces all waiting alerts with the soonest ones, since the device holds a limited number.
    static func reschedule(from context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let trackers = TrackerData(context: context)
        add(
            taskAlerts(from: context) + allDayAlerts(from: context, trackers: trackers) + trackers.alerts()
                + journalAlerts(from: context) + habitAlerts(from: context),
            limit: Reminder.alertLimit
        )
        add(trackers.nudges() + waterNudges(from: context, trackers: trackers), limit: Reminder.nudgeLimit)
        addFocusEnd()
    }

    private static func add(_ alerts: [AlertMessage], limit: Int) {
        let alertsByID = Dictionary(alerts.map { ($0.source.id, $0) }, uniquingKeysWith: { first, _ in first })
        for planned in Reminder.nextAlerts(for: alerts.map(\.source), after: now, snoozed: snoozes, limit: limit) {
            guard let alert = alertsByID[planned.sourceID] else { continue }
            var trigger: UNNotificationTrigger = UNCalendarNotificationTrigger(
                dateMatching: planned.time.components, repeats: false
            )
            #if DEBUG
            if alertsSoon { trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false) }
            #endif
            send(
                id: planned.id, title: alert.title, body: alert.body ?? AlertMessage.startText(alert.source, planned),
                trigger: trigger, buttons: alert.buttons,
                about: AlertSubject(
                    sourceID: planned.sourceID, day: planned.day.string, startMinute: alert.source.startMinute,
                    itemID: alert.itemID
                )
            )
        }
    }

    private static var now: WallTime { WallTime(day: DayKey(Date()), minute: TimeText.minute(of: Date())) }

    private static func send(
        id: String, title: String, body: String, trigger: UNNotificationTrigger,
        buttons: AlertButtons? = nil, about subject: AlertSubject? = nil
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let buttons { content.categoryIdentifier = buttons.rawValue }
        if let subject { content.userInfo = subject.userInfo }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    // MARK: Buttons on an alert

    private static var snoozes: [Snooze] {
        UserDefaults.standard.data(forKey: Setting.snoozes)
            .flatMap { try? JSONDecoder().decode([Snooze].self, from: $0) } ?? []
    }

    fileprivate static func snooze(_ subject: AlertSubject, minutes: Int, in context: ModelContext) {
        let new = Snooze(
            sourceID: subject.sourceID, day: subject.day, startMinute: subject.startMinute,
            until: now.adding(minutes: minutes)
        )
        let all = Snooze.adding(new, to: snoozes, now: now)
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Setting.snoozes)
        reschedule(from: context)
    }

    // MARK: What to alert about

    private static func taskAlerts(from context: ModelContext) -> [AlertMessage] {
        let descriptor = FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.alertMinutesBefore != nil })
        return ((try? context.fetch(descriptor)) ?? []).flatMap { task in
            task.alertSources.map { source in
                AlertMessage(
                    source: source, title: "\(task.emoji) \(task.title)", body: nil,
                    buttons: .doneAndSnooze, itemID: task.id.uuidString
                )
            }
        }
    }

    /// One alert for all of them together, when the day starts.
    private static func allDayAlerts(from context: ModelContext, trackers: TrackerData) -> [AlertMessage] {
        guard UserDefaults.standard.bool(forKey: Setting.remindsAllDay) else { return [] }
        let descriptor = FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.startMinute == nil })
        let tasks = (try? context.fetch(descriptor)) ?? []
        return Reminder.allDayTasks(tasks, from: DayKey(Date())).map { day, tasks -> AlertMessage in
            let source = AlertSource(
                id: "allday-\(day.string)", schedule: Schedule(start: day),
                startMinute: trackers.sleepPlan(on: day).wake, minutesBefore: 0, doneDays: []
            )
            let names = tasks.map { "\($0.emoji) \($0.title)" }
            if tasks.count == 1 {
                return AlertMessage(
                    source: source, title: names[0], body: String(localized: "On your list for today"),
                    buttons: .doneAndSnooze, itemID: tasks[0].id.uuidString
                )
            }
            // What fits in an opened alert.
            let most = 6
            var lines = names.count > most ? Array(names.prefix(most - 1)) : names
            if names.count > most { lines.append(String(localized: "and \(names.count - lines.count) more")) }
            return AlertMessage(
                source: source, title: String(localized: "\(tasks.count) things for today"),
                body: lines.joined(separator: "\n"), buttons: .snooze
            )
        }
    }

    private static func journalAlerts(from context: ModelContext) -> [AlertMessage] {
        let settings = UserDefaults.standard
        guard settings.bool(forKey: Setting.journalReminds) else { return [] }
        let today = DayKey(Date()), key = today.string
        let written = (try? context.fetchCount(FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.dayString == key }))) ?? 0
        let days = Set(NumberList.read(settings.string(forKey: Setting.journalDays) ?? ""))
        return NumberList.read(settings.string(forKey: Setting.journalTimes) ?? "").map { minute in
            AlertMessage(
                source: AlertSource(
                    id: "journal-\(minute)", schedule: Schedule(start: today, rule: .daily, weekdays: days),
                    startMinute: minute, minutesBefore: 0, doneDays: written > 0 ? [key] : []
                ),
                title: String(localized: "📖 Time for your journal"),
                body: DailyText.prompt(on: today), buttons: .snooze
            )
        }
    }

    /// One for each day, because a habit that is done often enough this week needs no more.
    private static func habitAlerts(from context: ModelContext) -> [AlertMessage] {
        let descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.alertMinute != nil })
        let today = DayKey(Date())
        return ((try? context.fetch(descriptor)) ?? []).flatMap { habit -> [AlertMessage] in
            guard let minute = habit.alertMinute else { return [] }
            return habit.plannerLog(today: today).alertDays(limit: 14).map { day in
                AlertMessage(
                    source: AlertSource(
                        id: "habit-\(habit.id)-\(day.string)", schedule: Schedule(start: day),
                        startMinute: minute, minutesBefore: 0, doneDays: []
                    ),
                    title: "\(habit.emoji) \(habit.name)",
                    body: habit.hasAmount
                        ? String(localized: "Today's goal: \(habit.amount(habit.goal))") : String(localized: "Time for your habit"),
                    buttons: .doneAndSnooze, itemID: habit.id.uuidString
                )
            }
        }
    }

    private static func waterNudges(from context: ModelContext, trackers: TrackerData) -> [AlertMessage] {
        let settings = UserDefaults.standard
        let today = DayKey(Date()), key = today.string
        let plan = trackers.sleepPlan(on: today)
        let times: [Int]
        switch RemindersMode(rawValue: settings.string(forKey: Setting.waterReminders) ?? "") ?? .off {
        case .off: return []
        case .interval:
            let hours = settings.integer(forKey: Setting.waterInterval)
            times = Nudges.times(from: plan.wake, until: plan.bedtime, every: hours * 60)
        case .custom:
            times = NumberList.read(settings.string(forKey: Setting.waterTimes) ?? "")
        }
        let drinks = (try? context.fetch(FetchDescriptor<WaterDrink>(predicate: #Predicate { $0.dayString == key }))) ?? []
        let isDone = drinks.reduce(0) { $0 + $1.ml } >= settings.integer(forKey: Setting.waterGoalMl)
        return times.map { minute in
            AlertMessage(
                source: AlertSource(
                    id: "water-\(minute)", schedule: Schedule(start: today, rule: .daily),
                    startMinute: minute, minutesBefore: 0, doneDays: isDone ? [key] : []
                ),
                title: String(localized: "💧 Time to drink some water"),
                body: String(localized: "Log it in Displini to keep up with your goal.")
            )
        }
    }

    private static func addFocusEnd() {
        let settings = UserDefaults.standard
        let left = settings.double(forKey: Setting.focusEnd) - Date().timeIntervalSince1970
        guard left > 1 else { return }
        let isBreak = settings.bool(forKey: Setting.focusIsBreak)
        send(
            id: "focus",
            title: isBreak ? String(localized: "Your break is over") : String(localized: "Well done, take a break"),
            body: isBreak ? String(localized: "Ready for the next round?") : String(localized: "Your focus time is up."),
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)
        )
    }
}

/// When to alert, and what to say.
struct AlertMessage {
    let source: AlertSource
    let title: String
    /// Nil to tell when it starts.
    let body: String?
    var buttons: AlertButtons?
    /// What Done ticks off, see `ModelContext.setDone`.
    var itemID: String?

    static func startText(_ source: AlertSource, _ planned: PlannedAlert) -> String {
        let start = Reminder.fireTime(day: planned.day, startMinute: source.startMinute, minutesBefore: 0)
        // A snoozed alert can come after the start.
        return if planned.time == start {
            String(localized: "Starts now")
        } else if planned.time < start {
            String(localized: "Starts at \(TimeText.clock(start.minute))")
        } else {
            String(localized: "Started at \(TimeText.clock(start.minute))")
        }
    }
}

/// The buttons under an alert. The system knows each set by its name.
enum AlertButtons: String, CaseIterable {
    case doneAndSnooze, snooze

    fileprivate static let done = "done"
    private static let snoozePrefix = "snooze-"

    /// The minutes of a snooze button, or nil for another one.
    fileprivate static func snoozeMinutes(_ action: String) -> Int? {
        action.hasPrefix(snoozePrefix) ? Int(action.dropFirst(snoozePrefix.count)) : nil
    }

    fileprivate var category: UNNotificationCategory {
        // None of them opens the app.
        let done = UNNotificationAction(
            identifier: Self.done, title: String(localized: "Done"), options: [],
            icon: UNNotificationActionIcon(systemImageName: "checkmark.circle")
        )
        let snoozes = Reminder.snoozeTimes.map { minutes in
            UNNotificationAction(
                identifier: "\(Self.snoozePrefix)\(minutes)",
                title: minutes == 60
                    ? String(localized: "Snooze for 1 hour") : String(localized: "Snooze for \(minutes) minutes"),
                options: [], icon: UNNotificationActionIcon(systemImageName: "clock")
            )
        }
        return UNNotificationCategory(
            identifier: rawValue, actions: (self == .doneAndSnooze ? [done] : []) + snoozes, intentIdentifiers: []
        )
    }
}

/// What an alert was about, kept with it for when someone presses a button.
private struct AlertSubject: Sendable {
    let sourceID: String
    let day: String
    let startMinute: Int
    let itemID: String?

    var userInfo: [String: Any] {
        var info: [String: Any] = ["source": sourceID, "day": day, "start": startMinute]
        info["item"] = itemID
        return info
    }
}

private extension AlertSubject {
    init?(_ info: [AnyHashable: Any]) {
        guard let sourceID = info["source"] as? String, let day = info["day"] as? String,
              let startMinute = info["start"] as? Int else { return nil }
        self.init(sourceID: sourceID, day: day, startMinute: startMinute, itemID: info["item"] as? String)
    }
}

extension TrackerData {
    func alerts() -> [AlertMessage] {
        medicationAlerts() + blockAlerts() + bedtimeAlerts() + cycleAlerts()
    }

    private func medicationAlerts() -> [AlertMessage] {
        let hidesNames = UserDefaults.standard.bool(forKey: Setting.hidesMedicationInAlerts)
        return medications.filter { $0.isActive && $0.hasAlerts && !$0.isAsNeeded }.flatMap { medication in
            Set(medication.times).map { minute in
                let suffix = "@\(minute)"
                let doneDays = medication.taken.filter { $0.hasSuffix(suffix) }.map { String($0.dropLast(suffix.count)) }
                return AlertMessage(
                    source: AlertSource(
                        id: "dose-\(medication.id)-\(minute)",
                        schedule: Schedule(start: DayKey(medication.firstDay) ?? today, rule: .daily),
                        startMinute: minute, minutesBefore: 0, doneDays: Set(doneDays)
                    ),
                    title: hidesNames
                        ? String(localized: "Displini reminder") : "\(medication.emoji) \(medication.name)",
                    body: hidesNames ? String(localized: "Open Displini to see what it is.")
                        : medication.dosage.isEmpty ? String(localized: "Time to take it") : medication.dosage,
                    buttons: .doneAndSnooze, itemID: "dose-\(medication.id)-\(minute)"
                )
            }
        }
    }

    /// Never says what it is about, because anyone can see a lock screen.
    private func cycleAlerts() -> [AlertMessage] {
        let settings = UserDefaults.standard
        guard settings.bool(forKey: Setting.cycleReminds), cycle.situation.hasEstimates,
              let next = CycleForecast(periodDays: periodDays).nextStart else { return [] }
        return [AlertMessage(
            source: AlertSource(
                id: "cycle", schedule: Schedule(start: next.adding(days: -settings.integer(forKey: Setting.cycleRemindDays))),
                startMinute: settings.integer(forKey: Setting.cycleRemindMinute), minutesBefore: 0, doneDays: []
            ),
            title: String(localized: "Displini reminder"),
            body: String(localized: "Open Displini to see what it is.")
        )]
    }

    private func blockAlerts() -> [AlertMessage] {
        blocks.compactMap { block in
            guard let schedule = block.schedule, let before = block.alertMinutesBefore else { return nil }
            let source = AlertSource(
                id: "block-\(block.id)", schedule: schedule, startMinute: block.start,
                minutesBefore: before, doneDays: Set(block.doneDays)
            )
            return AlertMessage(source: source, title: "\(block.emoji) \(block.name)", body: nil, buttons: .snooze)
        }
    }

    private func bedtimeAlerts() -> [AlertMessage] {
        sleepSchedules.filter { $0.isActive && $0.hasAlerts }.map { schedule in
            AlertMessage(
                source: AlertSource(
                    id: "bedtime-\(schedule.id)",
                    schedule: Schedule(
                        start: today.adding(days: -1), rule: .daily, weekdays: Set(schedule.weekdays)
                    ),
                    startMinute: schedule.plan.windDownStart, minutesBefore: 0, doneDays: []
                ),
                title: schedule.plan.windDown > 0
                    ? String(localized: "🌙 Time to wind down")
                    : String(localized: "🌙 Time for bed"),
                body: String(localized: "Your bedtime is \(TimeText.clock(schedule.bedtime))."), buttons: .snooze
            )
        }
    }

    /// Frequent, small reminders during work.
    func nudges() -> [AlertMessage] {
        blocks.filter { $0.kind == .work }.flatMap { block -> [AlertMessage] in
            guard let schedule = block.schedule else { return [] }
            func alerts(_ name: String, every interval: Int, title: String, body: String) -> [AlertMessage] {
                Nudges.times(from: block.start, until: block.start + block.duration, every: interval, breaks: block.breaks)
                    .map { minute in
                        AlertMessage(
                            source: AlertSource(
                                id: "\(name)-\(block.id)-\(minute)", schedule: schedule,
                                startMinute: minute, minutesBefore: 0, doneDays: []
                            ),
                            title: title, body: body
                        )
                    }
            }
            let stand = block.remindsToStand ? alerts(
                "stand", every: 60,
                title: String(localized: "🧍 Time to change position"),
                body: String(localized: "Stand up, or sit down if you were standing.")
            ) : []
            let eyes = block.remindsToRestEyes ? alerts(
                "eyes", every: 20,
                title: String(localized: "👀 Rest your eyes"),
                body: String(localized: "Look at something far away for 20 seconds.")
            ) : []
            let posture = block.remindsToCheckPosture ? alerts(
                "posture", every: 30,
                title: String(localized: "🪑 Check your posture"),
                body: String(localized: "Sit up straight and relax your shoulders.")
            ) : []
            return stand + eyes + posture
        }
    }
}

/// Shows alerts while the app is open, which the system hides by default, and carries out their buttons.
///
/// A button can start the app in the background, so nothing here may depend on a screen.
@MainActor
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    private var context: ModelContext?

    /// Call it while the app starts, or the button that started it is missed.
    func register(context: ModelContext) {
        self.context = context
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories(Set(AlertButtons.allCases.map(\.category)))
        center.delegate = self
    }

    private func carryOut(_ action: String, on subject: AlertSubject) {
        guard let context else { return }
        if action == AlertButtons.done {
            guard let itemID = subject.itemID, let day = DayKey(subject.day) else { return }
            context.setDone(true, itemID: itemID, on: day)
        } else if let minutes = AlertButtons.snoozeMinutes(action) {
            Notifications.snooze(subject, minutes: minutes, in: context)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let action = response.actionIdentifier
        let subject = AlertSubject(response.notification.request.content.userInfo)
        let finish = Finish(call: completionHandler)
        Task { @MainActor in
            if let subject { carryOut(action, on: subject) }
            // The app may be stopped right after it finishes. This answer comes after the new alerts are in place.
            UNUserNotificationCenter.current().getPendingNotificationRequests { @Sendable _ in
                Task { @MainActor in finish.call() }
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

/// The system lets this be called later, but doesn't say so in its type.
private struct Finish: @unchecked Sendable {
    let call: () -> Void
}
