import DispliniKit
import SwiftData
import SwiftUI

/// The person's own calendars and the connected ones, each with a switch to show it.
struct CalendarsView: View {
    var title: LocalizedStringKey = "Calendars"
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(CalendarStore.self) private var store
    /// So the list has the events of the day that was on screen.
    @Environment(DaySelection.self) private var selection: DaySelection?
    @Query(sort: \TaskCalendar.createdAt) private var calendars: [TaskCalendar]
    @State private var edited: TaskCalendar?
    @AppStorage(Setting.showsTasksInCalendar) private var showsTasks = true
    @AppStorage(Setting.showsTrackersInCalendar) private var showsTrackers = true
    @AppStorage(Setting.showsMoonInCalendar) private var showsMoon = true

    var body: some View {
        CardForm {
            Section {
                Toggle(isOn: $showsTasks) {
                    choice("To Do tasks", detail: "Off keeps them on To Do only", symbol: "checkmark.square.fill")
                }
                .accessibilityLabel("Show To Do tasks")
                Toggle(isOn: $showsTrackers) {
                    choice("My trackers", detail: "Medication, meals and sleep", symbol: "clock.fill")
                }
                .accessibilityLabel("Show my trackers")
                Toggle(isOn: $showsMoon) {
                    choice("Moon phases", detail: "New, half and full moon in the month", symbol: "moon.fill")
                }
                .accessibilityLabel("Show moon phases")
            } header: {
                Text("Show on the calendar")
            } footer: {
                Text("Turning off tasks also hides events that are only in Displini.")
            }
            Section {
                ForEach(calendars) { row($0) }
                Button("New Calendar", systemImage: "plus") {
                    edited = TaskCalendar(colorHex: calendars.unusedColor)
                }
                .tint(.primary)
            } header: {
                Text("My calendars")
            } footer: {
                Text(calendars.isEmpty
                    ? "Group your tasks, for example in Family or Work."
                    : "Tap a calendar to change it. Tasks of a calendar that is off are hidden on the Calendar tab, but stay on To Do.")
            }
            ForEach(store.accounts) { account in
                Section(account.name) {
                    ForEach(account.calendars) { calendar in
                        Toggle(isOn: shown(calendar)) { CalendarLabel(name: calendar.name, color: calendar.color) }
                            .toggleStyle(ColorCheckStyle(color: calendar.color))
                    }
                }
            }
            connection
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $edited) { CalendarEditor(calendar: $0) }
    }

    private func row(_ calendar: TaskCalendar) -> some View {
        HStack {
            Button { edited = calendar } label: {
                CalendarLabel(name: calendar.name, color: Color(hex: calendar.colorHex))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(calendar.name)")
            Toggle("Show \(calendar.name)", isOn: Binding(
                get: { !calendar.isHidden },
                set: {
                    calendar.isHidden = !$0
                    context.saveNow()
                }
            ))
            .labelsHidden()
            .toggleStyle(ColorCheckStyle(color: Color(hex: calendar.colorHex), showsLabel: false))
        }
    }

    private func choice(_ title: LocalizedStringKey, detail: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Color.brandText)
                .frame(width: 40, height: 40)
                .background(Color("Tile"), in: .circle)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(Color.muted)
            }
        }
    }

    private var connection: some View {
        Section {
            switch store.access {
            case .granted:
                Label("Connected", systemImage: "checkmark")
                NavigationLink("Choose what shows on To Do") { ToDoEventsView(day: selection?.day ?? DayKey(Date())) }
            case .notAsked:
                Button("Connect Calendars", systemImage: "link") { store.connect() }.tint(.primary)
            case .refused:
                Button("Open System Settings", systemImage: "gearshape", action: openSystemSettings).tint(.primary)
            }
        } header: {
            Text("Connection")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if store.access == .refused {
                    Text("Displini has no access to your calendars. Give it full access to Calendars to see them here.")
                }
                Text("Displini reads the calendars on this device, such as iCloud, Google and Outlook. It only adds or changes an event there when you do.")
                #if os(iOS)
                Text("To add Google or Outlook, open the Settings app, then Apps, Calendar, Calendar Accounts and Add Account.")
                #else
                Text("To add Google or another account, open the Calendar app and choose Add Account in the Calendar menu.")
                #endif
            }
        }
    }

    private func shown(_ calendar: CalendarAccount.Item) -> Binding<Bool> {
        Binding(get: { store.isShown(calendar) }, set: { store.setShown($0, calendar) })
    }

    private func openSystemSettings() {
        #if os(iOS)
        let address = UIApplication.openSettingsURLString
        #else
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        #endif
        if let url = URL(string: address) { openURL(url) }
    }
}

/// The calendars opened by themselves, from the Calendar tab.
struct CalendarsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CalendarsView(title: "Calendar settings")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        .offersUndo()
        #if os(macOS)
        .frame(width: 460, height: 600)
        #endif
    }
}

extension [TaskCalendar] {
    /// For a new one, so it stands out from the others.
    @MainActor
    var unusedColor: String {
        let used = Set(map(\.colorHex))
        return Color.taskPalette.first { !used.contains($0) } ?? Color.taskPalette[0]
    }
}

/// A round mark in the calendar's own color instead of a switch.
private struct ColorCheckStyle: ToggleStyle {
    let color: Color
    var showsLabel = true

    func makeBody(configuration: Configuration) -> some View {
        Button {
            Haptics.play(.selection)
            withAnimation(.feedback) { configuration.isOn.toggle() }
        } label: {
            HStack {
                if showsLabel {
                    configuration.label.foregroundStyle(.primary)
                    Spacer(minLength: 8)
                }
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .symbolRenderingMode(configuration.isOn ? .palette : .monochrome)
                    .foregroundStyle(configuration.isOn ? Color.white : Color.muted, color)
                    .font(.title2.weight(configuration.isOn ? .regular : .light))
                    .frame(minWidth: 44, minHeight: 44)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct CalendarLabel: View {
    let name: String
    let color: Color

    var body: some View {
        Label {
            Text(name)
        } icon: {
            Circle().fill(color).frame(width: 12, height: 12).accessibilityHidden(true)
        }
    }
}

struct CalendarEditor: View {
    @Environment(\.modelContext) private var context
    @Bindable var calendar: TaskCalendar
    /// Reminders calls it a group, because there it says what belongs together.
    var isGroup = false
    /// The tasks that had the calendar's color when it was first changed in this form.
    @State private var followers: [PlannerTask]?

    var body: some View {
        RecordEditor(isGroup ? "Group" : "Calendar", record: calendar, canSave: !calendar.name.isBlank) {
            Section {
                PromptField("Name, such as Family", text: $calendar.name)
                    .accessibilityIdentifier("calendarName")
                PalettePicker("Color", selection: $calendar.colorHex)
            } footer: {
                Text(isGroup
                    ? "Reminders you put in this group get its color. It is also a calendar on the Calendar tab. If you delete the group, its reminders stay."
                    : "Tasks you put in this calendar get its color. If you delete the calendar, its tasks stay.")
            }
        }
        .onChange(of: calendar.colorHex) { old, new in recolorTasks(from: old, to: new) }
    }

    /// Leaves tasks alone that were given a color of their own, also when that color is tried on the way.
    private func recolorTasks(from old: String, to new: String) {
        guard calendar.modelContext != nil else { return }
        let id: UUID? = calendar.id
        let tasks = FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.calendarID == id && $0.colorHex == old })
        let following = followers ?? (try? context.fetch(tasks)) ?? []
        followers = following
        for task in following { task.colorHex = new }
    }
}

/// Puts a task in one of the person's calendars. Shows nothing until there is one.
struct CalendarPicker: View {
    @Query(sort: \TaskCalendar.createdAt) private var calendars: [TaskCalendar]
    @Binding var selection: UUID?
    @Binding var colorHex: String

    var body: some View {
        if !calendars.isEmpty {
            Section {
                Picker(selection: choice) {
                    Text("None").tag(UUID?.none)
                    ForEach(calendars) { Text($0.name).tag(UUID?.some($0.id)) }
                } label: {
                    FieldLabel("Calendar", symbol: "tray")
                }
                .accessibilityIdentifier("taskCalendar")
            }
        }
    }

    private var choice: Binding<UUID?> {
        Binding(
            // The calendar of an older task can be gone.
            get: { calendars.contains { $0.id == selection } ? selection : nil },
            set: { new in
                selection = new
                if let calendar = calendars.first(where: { $0.id == new }) { colorHex = calendar.colorHex }
            }
        )
    }
}
