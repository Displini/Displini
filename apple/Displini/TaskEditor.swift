import DispliniKit
import SwiftData
import SwiftUI

struct TaskEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool
    @FocusState private var focusedItem: UUID?

    private let existing: PlannerTask?
    /// The day a repeating task was opened from. Its checklist is ticked for this day.
    private let occurrence: DayKey?
    @State private var draft: Draft
    @State private var alertsAreOff = false
    @State private var confirmsDelete = false

    /// What is being edited. The task itself changes only on Save.
    private struct Draft {
        var title = ""
        var emoji = "📝"
        var colorHex = Color.taskPalette[0]
        var notes = ""
        var isImportant = false
        var hasDay = true
        var date = Date()
        var isAllDay = false
        var start = TimeText.date(at: TimeText.nextQuarterHour())
        var duration = PlannerTask.defaultDuration
        var alert: Int?
        var repeatRule: RepeatRule?
        var checklist: [ChecklistItem] = []
        var checked: Set<UUID> = []
    }

    private static let emojis = ["📝", "💪", "🍽️", "💧", "📚", "💼", "🧘", "🛒", "🧹", "📞", "🚗", "😴"]
    private static let durations = [5, 10, 15, 30, 45, 60, 90, 120, 180, 240]

    init(request: EditorRequest) {
        var draft = Draft()
        switch request {
        case .newTask(let day, let startMinute):
            existing = nil
            occurrence = nil
            draft.date = day.date()
            draft.start = TimeText.date(at: startMinute)
        case .newReminder:
            existing = nil
            occurrence = nil
            draft.hasDay = false
        case .edit(let task, let day):
            existing = task
            occurrence = day
            draft.title = task.title
            draft.emoji = task.emoji
            draft.colorHex = task.colorHex
            draft.notes = task.notes
            draft.isImportant = task.isImportant
            draft.hasDay = task.day != nil
            draft.date = (task.day ?? DayKey(Date())).date()
            draft.isAllDay = task.day != nil && task.startMinute == nil
            if let start = task.startMinute { draft.start = TimeText.date(at: start) }
            draft.duration = task.durationMinutes
            draft.alert = task.alertMinutesBefore
            draft.repeatRule = task.repeatRule
            draft.checklist = task.checklist
            draft.checked = Set(task.checklist.filter { task.isChecked($0, on: day) }.map(\.id))
        }
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What do you need to do?", text: $draft.title)
                        .focused($titleFocused)
                        .accessibilityIdentifier("taskTitle")
                    Picker("Icon", selection: $draft.emoji) {
                        ForEach(emojiChoices, id: \.self) { Text($0).tag($0) }
                    }
                    colorPicker
                    Toggle("Important", isOn: $draft.isImportant)
                }
                scheduleSection
                checklistSection
                Section("Notes") {
                    TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(3...8).labelsHidden()
                }
                if let existing {
                    Button("Delete Task", role: .destructive) {
                        if existing.repeatRule == nil { delete() } else { confirmsDelete = true }
                    }
                    .deleteDialog(for: existing, on: occurrence, isPresented: $confirmsDelete) { dismiss() }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(trimmedTitle.isEmpty)
                }
            }
        }
        .onAppear { titleFocused = existing == nil }
        .onChange(of: draft.alert) { _, newValue in
            guard newValue != nil else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        #if os(macOS)
        .frame(width: 440, height: 600)
        #endif
    }

    private var title: LocalizedStringKey {
        if existing != nil { return "Edit Task" }
        return draft.hasDay ? "New Task" : "New Reminder"
    }

    private var scheduleSection: some View {
        Section {
            Toggle("Schedule", isOn: $draft.hasDay.animation())
            if draft.hasDay {
                DatePicker(draft.repeatRule == nil ? "Date" : "Starts", selection: $draft.date, displayedComponents: .date)
                Toggle("All day", isOn: $draft.isAllDay.animation())
                if !draft.isAllDay {
                    DatePicker("Time", selection: $draft.start, displayedComponents: .hourAndMinute)
                    Picker("Length", selection: $draft.duration) {
                        ForEach(durationChoices, id: \.self) { Text(TimeText.duration($0)).tag($0) }
                    }
                    Picker("Alert", selection: $draft.alert) {
                        Text("None").tag(Int?.none)
                        ForEach(Reminder.leadTimes, id: \.self) { minutes in
                            Text(alertLabel(minutes)).tag(Int?.some(minutes))
                        }
                    }
                }
                Picker("Repeat", selection: $draft.repeatRule) {
                    Text("Never").tag(RepeatRule?.none)
                    ForEach(RepeatRule.allCases, id: \.self) { rule in
                        Text(repeatLabel(rule)).tag(RepeatRule?.some(rule))
                    }
                }
            }
        } footer: {
            if !draft.hasDay {
                Text("This stays in Reminders until you schedule it.")
            } else if alertsAreOff && !draft.isAllDay && draft.alert != nil {
                Text("Notifications are off for Displini, so this alert won't appear. You can turn them on in Settings.")
            } else if existing?.repeatRule != nil {
                Text("Changes apply to every day this task repeats.")
            }
        }
    }

    private var checklistSection: some View {
        Section("Checklist") {
            ForEach($draft.checklist) { $item in
                let isChecked = draft.checked.contains(item.id)
                HStack {
                    Button {
                        if isChecked { draft.checked.remove(item.id) } else { draft.checked.insert(item.id) }
                    } label: {
                        Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isChecked ? .primary : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isChecked ? "Uncheck \(item.text)" : "Check \(item.text)")
                    TextField("Item", text: $item.text)
                        .focused($focusedItem, equals: item.id)
                        .onSubmit(addItem)
                    Button("Remove item", systemImage: "minus.circle") {
                        draft.checklist.removeAll { $0.id == item.id }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            Button("Add Item", systemImage: "plus", action: addItem).tint(.primary)
        }
    }

    private var colorPicker: some View {
        HStack {
            Text("Color")
            Spacer()
            ForEach(Color.taskPalette, id: \.self) { hex in
                Button { draft.colorHex = hex } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 24, height: 24)
                        .overlay { Circle().stroke(.primary, lineWidth: hex == draft.colorHex ? 2 : 0).padding(-3) }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Color \((Color.taskPalette.firstIndex(of: hex) ?? 0) + 1)")
                .accessibilityAddTraits(hex == draft.colorHex ? .isSelected : [])
            }
        }
    }

    /// Keeps a value that is not in the standard list, so opening a task never changes it.
    private var emojiChoices: [String] {
        Self.emojis.contains(draft.emoji) ? Self.emojis : [draft.emoji] + Self.emojis
    }

    private var durationChoices: [Int] {
        Self.durations.contains(draft.duration) ? Self.durations : (Self.durations + [draft.duration]).sorted()
    }

    private var trimmedTitle: String { draft.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func alertLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: String(localized: "At start")
        case 1440: String(localized: "1 day before")
        default: String(localized: "\(TimeText.duration(minutes)) before")
        }
    }

    private func repeatLabel(_ rule: RepeatRule) -> LocalizedStringKey {
        switch rule {
        case .daily: "Every day"
        case .weekdays: "Every weekday"
        case .weekly: "Every week"
        case .monthly: "Every month"
        case .yearly: "Every year"
        }
    }

    private func addItem() {
        // Return on an empty item ends the list instead of adding more empty ones.
        if let last = draft.checklist.last, last.text.isEmpty {
            focusedItem = last.id
            return
        }
        let item = ChecklistItem()
        draft.checklist.append(item)
        focusedItem = item.id
    }

    private func save() {
        let task = existing ?? PlannerTask(title: trimmedTitle)
        task.title = trimmedTitle
        task.emoji = draft.emoji
        task.colorHex = draft.colorHex
        task.notes = draft.notes
        task.isImportant = draft.isImportant
        task.startMinute = draft.hasDay && !draft.isAllDay ? TimeText.minute(of: draft.start) : nil
        task.durationMinutes = draft.duration
        task.alertMinutesBefore = task.startMinute == nil ? nil : draft.alert

        // The rule changes while the old day is still set when repeating stops, and after
        // the new day is set when it starts, so progress moves to the right day.
        let rule = draft.hasDay ? draft.repeatRule : nil
        if rule == nil { task.repeatRule = nil }
        task.day = draft.hasDay ? DayKey(draft.date) : nil
        task.repeatRule = rule

        let items = draft.checklist.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        for item in Set(task.checklist).union(items) {
            let isKept = items.contains { $0.id == item.id }
            task.setChecked(isKept && draft.checked.contains(item.id), item, on: occurrence ?? task.day)
        }
        task.checklist = items

        if existing == nil { context.insert(task) }
        context.saveNow()
        dismiss()
    }

    private func delete() {
        guard let existing else { return }
        context.remove(existing)
        dismiss()
    }
}
