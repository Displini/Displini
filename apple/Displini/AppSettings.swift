import DispliniKit
import Foundation
import SwiftUI

/// Names of the values kept in `UserDefaults`, with the value each one starts with.
///
/// Views read them with `@AppStorage`, and everything else through `UserDefaults.standard`,
/// which knows the starting values once `registerDefaults` has run.
enum Setting {
    static let hasSeenWelcome = "hasSeenWelcome"
    /// The last `TryOut.welcomeRound` someone went through.
    static let welcomeRound = "welcomeRound"
    static let appearance = "appearance"
    /// The name of an `Accent`, or six hexadecimal digits. Read it through `Theme`.
    static let accent = "accent"
    /// A `CurrentTaskLook`.
    static let currentTaskLook = "currentTaskLook"
    static let newTaskMinutes = "newTaskMinutes"
    /// Minutes before the start, or -1 for no alert.
    static let newTaskAlert = "newTaskAlert"
    static let newTaskColor = "newTaskColor"
    /// Whether one alert at the start of the day tells about its all-day tasks.
    static let remindsAllDay = "remindsAllDay"
    /// Alerts that were put off: a list of `Snooze`. Read them through `Notifications`.
    static let snoozes = "snoozes"
    /// `Calendar.firstWeekday`, or 0 to follow the device.
    static let firstWeekday = "firstWeekday"
    static let confetti = "confetti"
    static let haptics = "haptics"
    static let scrollsToNow = "scrollsToNow"
    /// Whether ticking something off shows a few kind words.
    static let encourages = "encourages"
    static let remindersOldestFirst = "remindersOldestFirst"
    /// Whether Reminders also has the tasks from To Do that weren't done on their day.
    static let remindersShowMissed = "remindersShowMissed"
    static let showsQuote = "showsQuote"
    static let showsAffirmation = "showsAffirmation"
    /// `DayKey.ordinal` of the day it was removed for, or 0.
    static let quoteRemovedOn = "quoteRemovedOn"
    static let affirmationRemovedOn = "affirmationRemovedOn"
    static let shortensDailyText = "shortensDailyText"
    /// The line on To Do with what the assistant offers.
    static let showsIdeas = "showsIdeas"
    static let ideasRemovedOn = "ideasRemovedOn"
    /// "Not now" on the AI tab. See `DayIdea.settingAside`.
    static let ideasSetAside = "ideasSetAside"
    /// `DayKey.ordinal` of the last day on which the assistant was asked something, or 0.
    static let assistantAskedOn = "assistantAskedOn"
    static let offersMail = "offersMail"
    static let calendarMode = "calendarMode"
    /// Clashes that the person wants to keep, one per line. See `DayClash.acceptedKey`.
    static let acceptedClashes = "acceptedClashes"
    /// Where the last event was put. Read it through `EventCalendar`.
    static let newEventCalendar = "newEventCalendar"
    static let showsTasksInCalendar = "showsTasksInCalendar"
    static let showsTrackersInCalendar = "showsTrackersInCalendar"
    static let showsMoonInCalendar = "showsMoonInCalendar"
    /// Identifiers of connected calendars that are turned off. Read them through `CalendarStore`.
    static let hiddenCalendars = "hiddenCalendars"
    /// Identifiers of connected calendars that stay off To Do.
    static let calendarsOffToDo = "calendarsOffToDo"
    /// Single events that stay off To Do: `CalendarEntry.eventKey`, with when each one starts.
    static let eventsOffToDo = "eventsOffToDo"
    /// Events that were ticked off on To Do: `CalendarEntry.id`, with when each one starts.
    static let eventsDone = "eventsDone"
    /// Identifiers of lists in the Reminders app that are turned off. Read them through `ReminderStore`.
    static let hiddenReminderLists = "hiddenReminderLists"
    /// Which tasks stand in for which reminders. Read them through `ReminderStore`.
    static let reminderLinks = "reminderLinks"

    static let showsWater = "showsWater"
    static let waterGoalMl = "waterGoalMl"
    static let waterUnit = "waterUnit"
    /// `RemindersMode`
    static let waterReminders = "waterReminders"
    static let waterInterval = "waterIntervalHours"
    static let waterTimes = "waterTimes"

    static let showsFood = "showsFood"
    static let calorieGoal = "calorieGoal"
    static let proteinGoal = "proteinGoal"
    /// In grams, or 0 for no goal.
    static let carbsGoal = "carbsGoal"
    static let fatGoal = "fatGoal"
    /// Whether a meal is on To Do, and when, in minutes after midnight.
    static let showsBreakfast = "showsBreakfast"
    static let showsLunch = "showsLunch"
    static let showsDinner = "showsDinner"
    static let breakfastMinute = "breakfastMinute"
    static let lunchMinute = "lunchMinute"
    static let dinnerMinute = "dinnerMinute"

    /// For the goal calculator. They never leave the device.
    static let bodySex = "bodySex"
    /// 0 when not filled in, like the height and weight.
    static let birthYear = "birthYear"
    /// A `DayKey.string`, or empty.
    static let birthDate = "birthDate"
    static let heightCm = "heightCm"
    static let weightKg = "weightKg"
    static let activityLevel = "activityLevel"
    static let weightAim = "weightAim"

    /// Whether alerts leave out the name and dosage of medication.
    static let hidesMedicationInAlerts = "hidesMedicationInAlerts"

    /// A `CycleSituation`. Read these through `CycleOptions`.
    static let cycleSituation = "cycleSituation"
    static let cycleShowsOvulation = "cycleShowsOvulation"
    /// Whether To Do and the calendar leave out that it is about a period.
    static let cycleIsPrivate = "cycleIsPrivate"
    static let cycleReminds = "cycleReminds"
    static let cycleRemindDays = "cycleRemindDays"
    static let cycleRemindMinute = "cycleRemindMinute"
    /// `DayKey.ordinal` of the day someone said that a late period hadn't started yet.
    static let cycleNotYetOn = "cycleNotYetOn"

    static let showsSteps = "showsSteps"
    /// Whether steps, workouts and food come from Apple Health too. Change it through `HealthStore`.
    static let usesHealth = "usesHealth"
    /// The weather now, above the all-day things on today.
    static let showsWeather = "showsWeather"
    static let stepGoal = "stepGoal"

    /// The language someone talks in for the journal. Empty for the one of the device.
    static let speechLanguage = "speechLanguage"
    /// Whether the journal shows a question of the day. New entries are always empty.
    static let journalAsks = "journalAsks"
    static let journalReminds = "journalReminds"
    static let journalTimes = "journalTimes"
    static let journalDays = "journalDays"

    static let paydayIsOn = "paydayIsOn"
    static let payFrequency = "payFrequency"
    static let firstPayday = "firstPayday"

    /// Seconds since 1970, or 0 when the timer is off.
    static let focusEnd = "focusEnd"
    static let focusIsBreak = "focusIsBreak"
    /// Seconds left while the timer is paused, or 0.
    static let focusLeft = "focusLeft"
    /// How many times the person focused since the last long break.
    static let focusRound = "focusRound"
    static let focusMinutes = "focusMinutes"
    static let shortBreakMinutes = "shortBreakMinutes"
    static let longBreakMinutes = "longBreakMinutes"

    private static var startValues: [String: Any] {
        [
            hasSeenWelcome: false,
            welcomeRound: 0,
            calendarMode: CalendarMode.month.rawValue,
            newEventCalendar: "",
            acceptedClashes: "",
            appearance: Appearance.system.rawValue,
            accent: Accent.blue.rawValue,
            currentTaskLook: CurrentTaskLook.flow.rawValue,
            newTaskMinutes: PlannerTask.defaultDuration,
            newTaskAlert: -1,
            newTaskColor: Color.taskPalette[0],
            remindsAllDay: true,
            snoozes: Data(),
            firstWeekday: 0,
            confetti: true,
            haptics: true,
            scrollsToNow: true,
            encourages: false,
            remindersOldestFirst: false,
            remindersShowMissed: false,
            showsQuote: true,
            showsAffirmation: true,
            quoteRemovedOn: 0,
            affirmationRemovedOn: 0,
            showsIdeas: true,
            ideasRemovedOn: 0,
            ideasSetAside: "",
            assistantAskedOn: 0,
            offersMail: true,
            shortensDailyText: false,
            showsTasksInCalendar: true,
            showsTrackersInCalendar: true,
            showsMoonInCalendar: true,
            hiddenCalendars: [String](),
            calendarsOffToDo: [String](),
            eventsOffToDo: [String: Double](),
            eventsDone: [String: Double](),
            hiddenReminderLists: [String](),
            reminderLinks: Data(),
            showsWater: false,
            waterGoalMl: 2000,
            waterUnit: WaterUnit.ml.rawValue,
            waterReminders: RemindersMode.off.rawValue,
            waterInterval: 2,
            waterTimes: "540,780,1020",
            showsFood: false,
            calorieGoal: 2000,
            proteinGoal: 150,
            carbsGoal: 0,
            fatGoal: 0,
            showsBreakfast: false,
            showsLunch: false,
            showsDinner: false,
            breakfastMinute: MealTimes.breakfast,
            lunchMinute: MealTimes.lunch,
            dinnerMinute: MealTimes.dinner,
            bodySex: BodyProfile.Sex.unspecified.rawValue,
            birthYear: 0,
            birthDate: "",
            heightCm: 0.0,
            weightKg: 0.0,
            activityLevel: BodyProfile.Activity.light.rawValue,
            weightAim: BodyProfile.Aim.keep.rawValue,
            hidesMedicationInAlerts: false,
            cycleSituation: CycleSituation.natural.rawValue,
            cycleShowsOvulation: false,
            cycleIsPrivate: false,
            cycleReminds: false,
            cycleRemindDays: 2,
            cycleRemindMinute: 9 * 60,
            cycleNotYetOn: 0,
            showsSteps: false,
            usesHealth: false,
            showsWeather: false,
            stepGoal: 10_000,
            journalAsks: false,
            speechLanguage: "",
            journalReminds: false,
            journalTimes: "1200",
            journalDays: "0,1,2,3,4,5,6",
            paydayIsOn: false,
            payFrequency: PayFrequency.monthly.rawValue,
            firstPayday: "",
            focusEnd: 0.0,
            focusIsBreak: false,
            focusLeft: 0.0,
            focusRound: 0,
            focusMinutes: 25,
            shortBreakMinutes: 5,
            longBreakMinutes: 15,
            SleepTimes.isOnKey: true,
            SleepTimes.wakeKey: SleepTimes.defaultWake,
            SleepTimes.sleepKey: SleepTimes.defaultSleep,
            SleepTimes.wakeEmojiKey: SleepTimes.defaultWakeEmoji,
            SleepTimes.sleepEmojiKey: SleepTimes.defaultSleepEmoji,
        ]
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: startValues)
    }

    /// The color every new item starts with.
    static var newItemColor: String { UserDefaults.standard.string(forKey: newTaskColor) ?? Color.taskPalette[0] }
    static var newTaskDuration: Int { UserDefaults.standard.integer(forKey: newTaskMinutes) }

    /// What the person chose, or the starting value, for a copy of their data.
    static var all: [String: Any] {
        startValues.reduce(into: [:]) { $0[$1.key] = UserDefaults.standard.object(forKey: $1.key) }
    }

    @MainActor
    static func resetAll() { reset(Array(startValues.keys)) }

    /// Only what the Settings screen shows, so goals, reminder times and paydays stay.
    @MainActor
    static func resetLook() {
        reset([
            appearance, accent, currentTaskLook, newTaskMinutes, newTaskAlert, newTaskColor, remindsAllDay, firstWeekday, confetti, haptics,
            scrollsToNow, encourages, remindersShowMissed, showsQuote, showsAffirmation, showsWater, showsFood, showsSteps,
            showsWeather,
            showsBreakfast, showsLunch, showsDinner, showsTasksInCalendar, showsTrackersInCalendar, showsMoonInCalendar,
            SleepTimes.isOnKey,
            quoteRemovedOn, affirmationRemovedOn, showsIdeas, ideasRemovedOn, ideasSetAside, offersMail,
        ])
    }

    @MainActor
    private static func reset(_ keys: [String]) {
        for key in keys { UserDefaults.standard.removeObject(forKey: key) }
        Theme.shared.reload()
    }
}

enum Appearance: String, CaseIterable {
    case system, light, dark

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum RemindersMode: String, CaseIterable {
    case off, interval, custom
}

/// A short list of numbers, stored as text because `@AppStorage` can't hold arrays.
enum NumberList {
    static func read(_ text: String) -> [Int] {
        text.split(separator: ",").compactMap { Int($0) }
    }

    static func write(_ numbers: [Int]) -> String {
        numbers.map(String.init).joined(separator: ",")
    }
}

extension Binding where Value == String {
    var numbers: Binding<[Int]> {
        Binding<[Int]>(get: { NumberList.read(wrappedValue) }, set: { wrappedValue = NumberList.write($0) })
    }
}

extension Calendar {
    /// The device's calendar, with the first day of the week from Settings.
    ///
    /// Views under `RootView` can also read it from the environment, which follows changes.
    static var planner: Calendar {
        planner(firstWeekday: UserDefaults.standard.integer(forKey: Setting.firstWeekday))
    }

    static func planner(firstWeekday: Int) -> Calendar {
        var calendar = Calendar.current
        if (1...7).contains(firstWeekday) { calendar.firstWeekday = firstWeekday }
        return calendar
    }
}

/// What someone chose on the cycle page.
struct CycleOptions {
    var situation = CycleSituation.natural
    var showsOvulation = false
    var isPrivate = false

    init(situation: String, showsOvulation: Bool, isPrivate: Bool) {
        self.situation = CycleSituation(rawValue: situation) ?? .natural
        self.showsOvulation = showsOvulation && self.situation.canOvulate
        self.isPrivate = isPrivate
    }

    static var saved: CycleOptions {
        let settings = UserDefaults.standard
        return CycleOptions(
            situation: settings.string(forKey: Setting.cycleSituation) ?? "",
            showsOvulation: settings.bool(forKey: Setting.cycleShowsOvulation),
            isPrivate: settings.bool(forKey: Setting.cycleIsPrivate)
        )
    }
}

/// When the meals are, until the person picks other times.
enum MealTimes {
    static let breakfast = 8 * 60
    static let lunch = 12 * 60 + 30
    static let dinner = 18 * 60
}

/// When the person's day starts and ends on days without a sleep schedule, in minutes after midnight.
enum SleepTimes {
    static let isOnKey = "showsSleepTimes"
    static let wakeKey = "wakeMinute"
    static let sleepKey = "sleepMinute"
    static let defaultWake = 7 * 60
    static let defaultSleep = 23 * 60
    static let wakeEmojiKey = "wakeEmoji"
    static let sleepEmojiKey = "sleepEmoji"
    static let defaultWakeEmoji = "☀️"
    static let defaultSleepEmoji = "🌕"
}
