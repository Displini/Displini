import DispliniKit
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Assistant.self) private var assistant
    @Environment(CalendarStore.self) private var calendar
    @AppStorage(Setting.appearance) private var appearance = Appearance.system
    @AppStorage(Setting.firstWeekday) private var firstWeekday = 0
    @AppStorage(Setting.scrollsToNow) private var scrollsToNow = true
    @AppStorage(Setting.encourages) private var encourages = false
    @AppStorage(Setting.remindersShowMissed) private var showsMissed = false
    @AppStorage(Setting.confetti) private var confetti = true
    @AppStorage(Setting.haptics) private var haptics = true
    @AppStorage(Setting.showsQuote) private var showsQuote = true
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = true
    @AppStorage(Setting.quoteRemovedOn) private var quoteRemovedOn = 0
    @AppStorage(Setting.affirmationRemovedOn) private var affirmationRemovedOn = 0
    @AppStorage(Setting.showsIdeas) private var showsIdeas = true
    @AppStorage(Setting.ideasRemovedOn) private var ideasRemovedOn = 0
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.showsSteps) private var showsSteps = false
    @AppStorage(Setting.showsWeather) private var showsWeather = false
    @AppStorage(SleepTimes.isOnKey) private var showsSleep = true
    @AppStorage(Setting.showsTasksInCalendar) private var showsTasks = true
    @AppStorage(Setting.showsTrackersInCalendar) private var showsTrackers = true
    @AppStorage(Setting.showsMoonInCalendar) private var showsMoon = true
    @AppStorage(Setting.newTaskMinutes) private var newTaskMinutes = PlannerTask.defaultDuration
    @AppStorage(Setting.newTaskAlert) private var newTaskAlert = -1
    @AppStorage(Setting.newTaskColor) private var newTaskColor = Color.taskPalette[0]
    @AppStorage(Setting.remindsAllDay) private var remindsAllDay = true
    @State private var alertsAreOff = false
    @State private var confirmsReset = false
    @State private var confirmsDelete = false
    @State private var deleteFailed = false
    @State private var export: ExportedData?
    @State private var exportFailed = false
    @State private var showsWelcome = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        CardForm {
            Section {
                Picker("Appearance", selection: $appearance) {
                    Text("Automatic").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                .pickerStyle(.segmented)
                AccentPicker()
            } header: {
                Text("Colors")
            } footer: {
                Text("The accent color is used for the timeline, the + button and the rings. The last circle opens all colors.")
            }
            Section {
                CurrentTaskLookPicker()
            } header: {
                Text("Current task")
            } footer: {
                Text("How the card of what is going on now looks on To Do.")
            }
            Section {
                AppIconPicker()
            } header: {
                Text("App icon")
            } footer: {
                #if os(macOS)
                Text("The Dock shows this icon while Displini is open.")
                #endif
            }
            Section("New tasks") {
                Picker("Duration", selection: $newTaskMinutes) {
                    ForEach(TaskEditor.durations, id: \.self) { Text(TimeText.duration($0)).tag($0) }
                }
                AlertPicker(selection: Binding(
                    get: { newTaskAlert < 0 ? nil : newTaskAlert }, set: { newTaskAlert = $0 ?? -1 }
                ))
                .onChange(of: newTaskAlert) { _, minutes in
                    guard minutes >= 0 else { return }
                    Task { alertsAreOff = !(await Notifications.requestPermission()) }
                }
                PalettePicker("Color", selection: $newTaskColor)
            }
            Section {
                Toggle("Remind me when my day starts", isOn: $remindsAllDay)
                    .onChange(of: remindsAllDay) { _, isOn in
                        Task {
                            if isOn { alertsAreOff = !(await Notifications.requestPermission()) }
                            Notifications.reschedule(from: context)
                        }
                    }
            } header: {
                Text("All-day tasks")
            } footer: {
                Text("One notification with the all-day tasks of that day, at the time you wake up.")
            }
            Section {
                Toggle("Open today at the current time", isOn: $scrollsToNow)
                Toggle("Wake and sleep times", isOn: $showsSleep)
                Toggle("Water", isOn: $showsWater)
                Toggle("Food", isOn: $showsFood)
                Toggle("Steps", isOn: $showsSteps)
                Toggle("Quote of the day", isOn: shown($showsQuote, removedOn: $quoteRemovedOn))
                Toggle("Daily inspiration", isOn: shown($showsAffirmation, removedOn: $affirmationRemovedOn))
                Toggle("Ideas from the AI", isOn: shown($showsIdeas, removedOn: $ideasRemovedOn))
                Toggle("Weather now", isOn: $showsWeather)
                    .onChange(of: showsWeather) { _, isOn in if isOn { WeatherStore.shared.turnOn() } }
                #if os(iOS)
                if showsWeather, WeatherStore.shared.isRefused {
                    Button("Open System Settings", systemImage: "gearshape", action: openSystemSettings).tint(.primary)
                }
                #endif
            } header: {
                Text("To Do page")
            } footer: {
                if showsWeather, WeatherStore.shared.isRefused {
                    Text("There is no weather, because Displini may not use your location. You can allow it in your device's settings.")
                } else if showsWeather, WeatherStore.shared.hasFailed {
                    Text("The weather could not be loaded. Displini keeps trying while it is open.")
                } else {
                    Text("The weather is an icon at the top of today. It comes from the nearest airport, so it needs your approximate location.")
                }
            }
            Section("Calendar page") {
                Picker("Week starts on", selection: $firstWeekday) {
                    Text("Same as device").tag(0)
                    ForEach([2, 7, 1], id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) }
                }
                Toggle("Show To Do tasks", isOn: $showsTasks)
                Toggle("Show my trackers", isOn: $showsTrackers)
                Toggle("Show moon phases", isOn: $showsMoon)
                NavigationLink("Calendars") { CalendarsView() }
                NavigationLink("Reminders app") { ReminderListsView() }
            }
            Section {
                Toggle("Show unfinished To Do tasks", isOn: $showsMissed)
            } header: {
                Text("Reminders")
            } footer: {
                Text("Tasks from earlier days that aren't done. You can also move them from their day on To Do.")
            }
            Section("Feedback") {
                Toggle("Kind words when you finish something", isOn: $encourages)
                Toggle("Confetti when everything is done", isOn: $confetti)
                #if os(iOS)
                Toggle("Vibrations", isOn: $haptics)
                #endif
            }
            if alertsAreOff {
                Section {
                    Button("Open System Settings", systemImage: "gearshape", action: openSystemSettings).tint(.primary)
                } footer: {
                    Text("Alerts are turned off for Displini, so it can't remind you.")
                }
            }
            Section {
                NavigationLink("How Displini works") { TourView() }
                NavigationLink("Siri and Share") { SiriHelpView() }
                Button("Go through the setup again") { showsWelcome = true }.tint(.primary)
            } header: {
                Text("Help")
            } footer: {
                Text("What you already have stays.")
            }
            Section("Privacy, terms and sources") {
                NavigationLink("Privacy") { PrivacyView() }
                NavigationLink("Terms of Use") { TermsView() }
                NavigationLink("Where the numbers come from") { SourcesView() }
            }
            Section {
                Button("Export My Data", action: makeExport).tint(.primary)
                if CloudSync.isOn { CloudSyncRow() }
                Button("Reset Settings") { confirmsReset = true }
                    .tint(.primary)
                    .confirmationDialog(
                        "Put all settings back?", isPresented: $confirmsReset, titleVisibility: .visible
                    ) {
                        Button("Reset Settings", action: resetSettings)
                    } message: {
                        Text("Your tasks and trackers stay.")
                    }
                Button("Delete All Data", role: .destructive) { confirmsDelete = true }
                    .confirmationDialog(
                        "Delete all tasks, trackers and settings?",
                        isPresented: $confirmsDelete,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Everything", role: .destructive, action: deleteAll)
                    } message: {
                        if CloudSync.isOn {
                            Text("This also deletes your tasks on your other devices. It can't be undone.")
                        } else {
                            Text("This can't be undone.")
                        }
                    }
            } header: {
                Text("Data")
            } footer: {
                if deleteFailed {
                    Text("Your data could not be deleted. Please try again.")
                } else if exportFailed {
                    Text("Your data could not be exported. Please try again.")
                } else if CloudSync.isOn {
                    Text("Tasks, saved tasks, habits, calendars, work, school, sport, sleep and journal sync through your own iCloud. Medication, cycle, food, water, steps and email stay on this device. Deleting also signs out of your email.")
                } else {
                    Text("The export is one file with everything you entered, also about your health. It isn't locked with a password, so keep it somewhere safe. Deleting everything also signs you out of your email.")
                }
            }
            Section {
                LabeledContent("Version", value: version)
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Settings")
        .welcomeCover(isPresented: $showsWelcome) {
            WelcomeView(isTrial: TryOut.isOn, pageScheme: colorScheme) { showsWelcome = false }
        }
        .fileExporter(
            isPresented: Binding(get: { export != nil }, set: { if !$0 { export = nil } }),
            document: export, contentType: .json, defaultFilename: "Displini \(DayKey(Date()).string)"
        ) { result in
            if case .failure = result { exportFailed = true }
        }
        // Also after coming back from the system's settings.
        .task(id: scenePhase) { alertsAreOff = await Notifications.areRefused() }
    }

    /// Off for as long as it was removed for today. Turning it on also brings it back then.
    private func shown(_ isOn: Binding<Bool>, removedOn: Binding<Int>) -> Binding<Bool> {
        Binding(
            get: { isOn.wrappedValue && removedOn.wrappedValue != DayKey(Date()).ordinal },
            set: {
                isOn.wrappedValue = $0
                removedOn.wrappedValue = 0
            }
        )
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func openSystemSettings() {
        #if os(iOS)
        let address = UIApplication.openSettingsURLString
        #else
        let address = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        #endif
        if let url = URL(string: address) { openURL(url) }
    }

    private func makeExport() {
        exportFailed = false
        do {
            export = ExportedData(json: try DataExport.file(from: context, settings: Setting.all))
        } catch {
            exportFailed = true
        }
    }

    private func resetSettings() {
        Haptics.play(.success)
        Setting.resetLook()
        Notifications.reschedule(from: context)
    }

    private func deleteAll() {
        do {
            try context.deleteEverything()
            Deletions.shared.clear()
            Haptics.play(.warning)
            Setting.resetAll()
            HealthStore.shared.forget()
            calendar.refresh()
            ReminderStore.shared.refresh()
            assistant.clear()
            Notifications.removeDelivered()
            Notifications.reschedule(from: context)
            WidgetUpdates.clear()
            SharedItems.clear()
        } catch {
            context.rollback()
            deleteFailed = true
        }
    }
}

/// Picks the app's accent colour: one of the ready-made ones, or any other from the colour wheel.
struct AccentPicker: View {
    var body: some View {
        let theme = Theme.shared
        VStack(alignment: .leading, spacing: 4) {
            Text("Accent color")
            HStack(spacing: 0) {
                ForEach(Accent.allCases, id: \.self) { accent in
                    let isSelected = accent.rawValue == theme.choice
                    Button {
                        Haptics.play(.selection)
                        theme.pick(accent)
                    } label: {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 28, height: 28)
                            .overlay {
                                if isSelected {
                                    Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.black)
                                        // It has to stay inside the circle.
                                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(Text(accent.title))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("accent-\(accent.rawValue)")
                }
                OwnColorWell(
                    hex: Binding(get: { theme.customHex ?? "30C4FF" }, set: { theme.pick(customHex: $0) }),
                    isSelected: theme.customHex != nil
                )
                .frame(maxWidth: .infinity, minHeight: 44)
            }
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
        try PlannerStore.app.removeOriginal()
    }
}

#if os(macOS)
/// The settings by themselves, for the menu bar.
struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SettingsView().toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .frame(width: 480, height: 560)
    }
}
#endif
