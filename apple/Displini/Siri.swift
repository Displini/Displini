import AppIntents
import DispliniKit
import SwiftData
import SwiftUI

// What Siri, the Shortcuts app and Spotlight can do. It runs in the app, in the background, without a screen.
//
// Siri in the EU only knows the sentences in `DispliniShortcuts`, and can't take free words in them. So it asks what
// to add, and `SpokenTask` reads the answer.

/// Adds a task or a reminder from one line.
struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Task"
    static let description = IntentDescription("Adds a task, such as \u{201C}Dentist tomorrow at 3pm\u{201D}. Without a day it goes to your reminders.")

    @Parameter(title: "Task", requestValueDialog: "What do you want to add?")
    var text: String

    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$text) to Displini") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply = SpokenReply.now
        guard let task = SpokenTask(text, now: reply.time, defaultDuration: Setting.newTaskDuration) else {
            throw $text.needsValueError("What do you want to add?")
        }
        container.mainContext.add(task)
        return .result(dialog: "\(reply.words.added(task))")
    }
}

/// Tells what is still to come on a day. Medication and the cycle stay out, as they do for the assistant.
struct TellDayIntent: AppIntent {
    static let title: LocalizedStringResource = "What's on My Day"
    static let description = IntentDescription("Tells what is left today, or what is planned for tomorrow.")
    /// Nobody else may ask for it while the device is locked.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Day", default: .today)
    var day: SpokenDay

    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary { Summary("Tell what is planned for \(\.$day)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply = SpokenReply.now
        let key = day == .today ? reply.time.day : reply.time.day.adding(days: 1)
        return .result(dialog: "\(reply.words.agenda(of: AssistantSnapshot.forSiri(container).day(key)))")
    }
}

struct TellRemindersIntent: AppIntent {
    static let title: LocalizedStringResource = "What Are My Reminders"
    static let description = IntentDescription("Tells which reminders have no day yet.")
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(SpokenReply.now.words.reminders(AssistantSnapshot.forSiri(container).reminders))")
    }
}

enum SpokenDay: String, AppEnum {
    case today, tomorrow

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Day"
    static let caseDisplayRepresentations: [SpokenDay: DisplayRepresentation] = [.today: "Today", .tomorrow: "Tomorrow"]
}

/// The sentences that work right after installing the app. Each one has to name the app.
struct DispliniShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Add a task in \(.applicationName)",
                "Add a task to \(.applicationName)",
                "Add to \(.applicationName)",
                "Add something to \(.applicationName)",
                "New task in \(.applicationName)",
                "Add a reminder in \(.applicationName)",
                "Add a reminder to \(.applicationName)",
                "Remind me with \(.applicationName)",
            ],
            shortTitle: "Add Task",
            systemImageName: "plus"
        )
        AppShortcut(
            intent: TellDayIntent(),
            phrases: [
                "What's on \(\.$day) in \(.applicationName)",
                "What's planned \(\.$day) in \(.applicationName)",
                "What do I have \(\.$day) in \(.applicationName)",
                "What's left in \(.applicationName)",
                "What's my day in \(.applicationName)",
                "Ask \(.applicationName) what's left",
            ],
            shortTitle: "My Day",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: TellRemindersIntent(),
            phrases: [
                "What are my reminders in \(.applicationName)",
                "My reminders in \(.applicationName)",
                "My \(.applicationName) reminders",
            ],
            shortTitle: "My Reminders",
            systemImageName: "tray"
        )
    }
}

private extension SpokenReply {
    @MainActor
    static var now: (time: WallTime, words: SpokenReply) {
        let date = Date()
        let time = WallTime(day: DayKey(date), minute: TimeText.minute(of: date))
        return (time, SpokenReply(now: time, clock: TimeText.clock))
    }
}

private extension AssistantSnapshot {
    static func forSiri(_ container: ModelContainer) -> AssistantSnapshot {
        AssistantSnapshot(calendar: CalendarStore(), context: container.mainContext)
    }
}

extension ModelContext {
    /// One task for each day that was named.
    @MainActor
    func add(_ spoken: SpokenTask) {
        let alert = UserDefaults.standard.integer(forKey: Setting.newTaskAlert)
        for day in spoken.days.isEmpty ? [nil] : spoken.days.map(Optional.some) {
            let task = PlannerTask(title: spoken.title, day: day)
            task.colorHex = Setting.newItemColor
            task.startMinute = spoken.start
            task.durationMinutes = spoken.duration
            task.alertMinutesBefore = spoken.start == nil || alert < 0 ? nil : alert
            task.repeatRule = spoken.repeats
            task.repeatWeekdays = spoken.weekdays
            insert(task)
        }
        saveNow()
    }
}

/// How to use Siri and the Share button, from Settings.
struct SiriHelpView: View {
    var body: some View {
        CardForm {
            Section {
                phrase("Add a task in Displini", "Siri asks what to add. Say it in one go, such as \u{201C}Dentist tomorrow at 3pm\u{201D}. Without a day it goes to your reminders.")
                phrase("What's on today in Displini", "Also works for tomorrow. Siri leaves out your medication and cycle.")
                phrase("What are my reminders in Displini", "The ones without a day.")
            } header: {
                Text("Say to Siri")
            } footer: {
                Text("Always name Displini, and set Siri to English.")
            }
            Section {
                ShortcutsLink().frame(maxWidth: .infinity)
            } footer: {
                Text("In the Shortcuts app you can choose your own words for these, or put one on a button.")
            }
            #if os(iOS)
            Section("Share button") {
                Text("In Safari or another app, tap Share and choose Displini. If it isn't there, tap More at the end of the row of apps.")
                Text("It saves a link or a text as a reminder, or on a day you choose. You see it when you open Displini.")
            }
            #endif
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Siri and Share")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func phrase(_ words: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(words)
            Text(detail).font(.subheadline).foregroundStyle(Color.muted)
        }
        .accessibilityElement(children: .combine)
    }
}
