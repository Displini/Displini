import DispliniKit
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Setting.appearance) private var appearance = Appearance.system
    @AppStorage(Setting.firstWeekday) private var firstWeekday = 0
    @AppStorage(Setting.scrollsToNow) private var scrollsToNow = false
    @AppStorage(Setting.confetti) private var confetti = true
    @AppStorage(Setting.haptics) private var haptics = true
    @AppStorage(Setting.showsQuote) private var showsQuote = false
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = false
    @AppStorage(Setting.showsTasksInCalendar) private var showsTasks = true
    @AppStorage(Setting.showsTrackersInCalendar) private var showsTrackers = true
    @State private var confirmsDelete = false
    @State private var deleteFailed = false

    var body: some View {
        Form {
            Section("Look") {
                Picker("Appearance", selection: $appearance) {
                    Text("Same as device").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                Picker("Week starts on", selection: $firstWeekday) {
                    Text("Same as device").tag(0)
                    ForEach([2, 7, 1], id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) }
                }
            }
            Section("To Do page") {
                Toggle("Open today at the current time", isOn: $scrollsToNow)
                Toggle("Quote of the day", isOn: $showsQuote)
                Toggle("Daily affirmation", isOn: $showsAffirmation)
                Toggle("Confetti when everything is done", isOn: $confetti)
                #if os(iOS)
                Toggle("Vibrate when I finish something", isOn: $haptics)
                #endif
            }
            Section("Calendar page") {
                Toggle("Show my tasks", isOn: $showsTasks)
                Toggle("Show my trackers", isOn: $showsTrackers)
            }
            Section {
                Button("Delete All Data", role: .destructive) { confirmsDelete = true }
                    .confirmationDialog(
                        "Delete all tasks, trackers and settings?",
                        isPresented: $confirmsDelete,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Everything", role: .destructive, action: deleteAll)
                    } message: {
                        Text("This can't be undone.")
                    }
            } footer: {
                if deleteFailed {
                    Text("Your data could not be deleted. Please try again.")
                } else {
                    Text("Everything you enter stays on this device. This also signs out of your email.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private func deleteAll() {
        do {
            try context.deleteEverything()
            Haptics.play(.warning)
            Setting.resetAll()
            Notifications.reschedule(from: context)
        } catch {
            context.rollback()
            deleteFailed = true
        }
    }
}

extension ModelContext {
    /// Deletes one by one, because a batch delete leaves the open screens showing what is gone.
    func deleteEverything() throws {
        func deleteAll<Model: PersistentModel>(_ type: Model.Type) throws {
            for model in try fetch(FetchDescriptor<Model>()) { delete(model) }
        }
        for account in try fetch(FetchDescriptor<MailAccount>()) { MailPassword.delete(for: account.id) }
        for type in DispliniSchema.models { try deleteAll(type) }
        try save()
    }
}
