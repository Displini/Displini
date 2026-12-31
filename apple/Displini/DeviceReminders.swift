import DispliniKit
import SwiftData
import SwiftUI

/// The part of the Reminders tab with what is in Apple's Reminders app.
struct DeviceReminders: View {
    @Environment(\.modelContext) private var context
    let reminders: [DeviceReminder]
    let today: DayKey
    /// Shows a way to connect when the person was never asked.
    var offersToConnect = false
    @Binding var editor: EditorRequest?
    @State private var failed = false

    private var store: ReminderStore { .shared }

    var body: some View {
        if store.access == .granted, !reminders.isEmpty {
            Section {
                ForEach(reminders) { row($0) }
            } header: {
                Text("From the Reminders app")
                    // Not on the section, where it would be repeated for each row.
                    .alert("This reminder can't be changed here", isPresented: $failed) {
                        Button("OK") {}
                    } message: {
                        Text("Try it in the Reminders app.")
                    }
            } footer: {
                Text("Tick one off here, and it is done there too.")
            }
        } else if store.access == .notAsked, offersToConnect {
            Section {
                Button("Connect Reminders", systemImage: "link") { store.connect { context.saveNow() } }.tint(.primary)
            } footer: {
                Text("Shows what is in the Reminders app of this device.")
            }
        }
    }

    private func row(_ reminder: DeviceReminder) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if reminder.isImportant {
                        Image(systemName: "flag.fill").font(.caption).foregroundStyle(.red)
                            .accessibilityLabel("Important")
                    }
                    Text(reminder.title)
                        .font(.headline)
                        .strikethrough(reminder.isDone)
                        .foregroundStyle(reminder.isDone ? Color.muted : .primary)
                }
                HStack(spacing: 4) {
                    Circle().fill(reminder.listColor).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(detail(of: reminder))
                    if reminder.isRepeating { Image(systemName: "repeat").accessibilityLabel("Repeats") }
                }
                .font(.caption)
                .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            if canPlan(reminder) {
                Button { schedule(reminder) } label: {
                    Image(systemName: "calendar.badge.plus")
                        .font(.title3)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.trailing, -12)
                .accessibilityLabel("Schedule \(reminder.title)")
            }
            Button { toggle(reminder) } label: {
                CheckMark(isDone: reminder.isDone)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(
                reminder.isDone ? "Mark \(reminder.title) as not done" : "Mark \(reminder.title) as done"
            )
        }
        .padding(.vertical, 4)
        .contextMenu {
            if canPlan(reminder) {
                Button("Move to Today", systemImage: "calendar.badge.plus") { moveToToday(reminder) }
            }
        }
        .keepsSwipesFromTabs()
        .swipeActions(edge: .leading) {
            if canPlan(reminder) {
                Button("Today", systemImage: "calendar.badge.plus") { moveToToday(reminder) }
                    .tint(Color.brandDark)
            }
        }
    }

    /// Each time a repeating reminder is done it moves on, which one task can't follow.
    private func canPlan(_ reminder: DeviceReminder) -> Bool { !reminder.isDone && !reminder.isRepeating }

    private func detail(of reminder: DeviceReminder) -> String {
        var parts: [String] = []
        if let day = reminder.day {
            parts.append(day == today ? String(localized: "Today") : day.date().formatted(.dateTime.weekday().day().month()))
        }
        if let minute = reminder.minute { parts.append(TimeText.clock(minute)) }
        parts.append(reminder.listName)
        return parts.joined(separator: " · ")
    }

    private func toggle(_ reminder: DeviceReminder) {
        guard withAnimation(.feedback, { store.setDone(!reminder.isDone, reminder) }) else {
            Haptics.play(.warning)
            failed = true
            return
        }
        Haptics.play(reminder.isDone ? .selection : .success)
    }

    private func schedule(_ reminder: DeviceReminder) {
        let task = store.makeTask(from: reminder, in: context)
        context.saveNow()
        editor = .schedule(task)
    }

    /// At its own time if it is for today, and otherwise in the next free time.
    private func moveToToday(_ reminder: DeviceReminder) {
        let start = context.suggestedStart(on: today)
        Haptics.play(.success)
        withAnimation(.move) {
            let task = store.makeTask(from: reminder, in: context)
            task.startMinute = (reminder.day == today ? reminder.minute : nil) ?? start
            task.day = today
            context.saveNow()
        }
    }
}

/// Connects the Reminders app, and chooses which of its lists show.
struct ReminderListsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL

    var body: some View {
        let store = ReminderStore.shared
        CardForm {
            if store.access == .granted {
                Section("Lists") {
                    ForEach(store.lists) { list in
                        Toggle(isOn: Binding(get: { store.isShown(list) }, set: { store.setShown($0, list) })) {
                            CalendarLabel(name: list.name, color: list.color)
                        }
                    }
                }
            }
            Section {
                switch store.access {
                case .granted:
                    Label("Connected", systemImage: "checkmark")
                case .notAsked:
                    Button("Connect Reminders", systemImage: "link") { store.connect { context.saveNow() } }.tint(.primary)
                case .refused:
                    Button("Open System Settings", systemImage: "gearshape", action: openSystemSettings).tint(.primary)
                }
            } header: {
                Text("Connection")
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if store.access == .refused {
                        Text("Displini has no access to your reminders. Turn on Reminders for Displini to see them here.")
                    }
                    Text("Your reminders show up on the Reminders tab. Displini ticks them off when you do, and changes nothing else about them.")
                }
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Reminders app")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func openSystemSettings() {
        #if os(iOS)
        let address = UIApplication.openSettingsURLString
        #else
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"
        #endif
        if let url = URL(string: address) { openURL(url) }
    }
}
