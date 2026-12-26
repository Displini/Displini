import DispliniKit
import SwiftData
import SwiftUI

struct TaskEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool

    private let existing: PlannerTask?
    @State private var title: String
    @State private var emoji: String
    @State private var colorHex: String
    @State private var notes: String
    @State private var date: Date
    @State private var isAllDay: Bool
    @State private var start: Date
    @State private var duration: Int
    @State private var alert: Int?
    @State private var alertsAreOff = false

    private static let emojis = ["📝", "💪", "🍽️", "💧", "📚", "💼", "🧘", "🛒", "🧹", "📞", "🚗", "😴"]
    private static let durations = [5, 10, 15, 30, 45, 60, 90, 120, 180, 240]

    init(request: EditorRequest) {
        switch request {
        case .new(let day, let startMinute):
            existing = nil
            _title = State(initialValue: "")
            _emoji = State(initialValue: Self.emojis[0])
            _colorHex = State(initialValue: Color.taskPalette[0])
            _notes = State(initialValue: "")
            _date = State(initialValue: day.date())
            _isAllDay = State(initialValue: false)
            _start = State(initialValue: TimeText.date(at: startMinute ?? Self.nextQuarterHour()))
            _duration = State(initialValue: 30)
            _alert = State(initialValue: nil)
        case .edit(let task):
            existing = task
            _title = State(initialValue: task.title)
            _emoji = State(initialValue: task.emoji)
            _colorHex = State(initialValue: task.colorHex)
            _notes = State(initialValue: task.notes)
            _date = State(initialValue: (task.day ?? DayKey(Date())).date())
            _isAllDay = State(initialValue: task.startMinute == nil)
            _start = State(initialValue: TimeText.date(at: task.startMinute ?? Self.nextQuarterHour()))
            _duration = State(initialValue: task.durationMinutes)
            _alert = State(initialValue: task.alertMinutesBefore)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What do you need to do?", text: $title)
                        .focused($titleFocused)
                        .accessibilityIdentifier("taskTitle")
                    Picker("Icon", selection: $emoji) {
                        ForEach(emojiChoices, id: \.self) { Text($0).tag($0) }
                    }
                    colorPicker
                }
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Toggle("All day", isOn: $isAllDay)
                    if !isAllDay {
                        DatePicker("Start", selection: $start, displayedComponents: .hourAndMinute)
                        Picker("Length", selection: $duration) {
                            ForEach(durationChoices, id: \.self) { Text(TimeText.duration($0)).tag($0) }
                        }
                        Picker("Alert", selection: $alert) {
                            Text("None").tag(Int?.none)
                            ForEach(Reminder.leadTimes, id: \.self) { minutes in
                                Text(alertLabel(minutes)).tag(Int?.some(minutes))
                            }
                        }
                    }
                } footer: {
                    if alertsAreOff && !isAllDay && alert != nil {
                        Text("Notifications are off for Displini, so this alert won't appear. You can turn them on in Settings.")
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8).labelsHidden()
                }
                if existing != nil {
                    Button("Delete Task", role: .destructive, action: delete)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(existing == nil ? "New Task" : "Edit Task")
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
        .onChange(of: alert) { _, newValue in
            guard newValue != nil else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        #if os(macOS)
        .frame(width: 440, height: 560)
        #endif
    }

    private var colorPicker: some View {
        HStack {
            Text("Color")
            Spacer()
            ForEach(Color.taskPalette, id: \.self) { hex in
                Button { colorHex = hex } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 24, height: 24)
                        .overlay { Circle().stroke(.primary, lineWidth: hex == colorHex ? 2 : 0).padding(-3) }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Color \((Color.taskPalette.firstIndex(of: hex) ?? 0) + 1)")
                .accessibilityAddTraits(hex == colorHex ? .isSelected : [])
            }
        }
    }

    /// Keeps a value that is not in the standard list, so opening a task never changes it.
    private var emojiChoices: [String] {
        Self.emojis.contains(emoji) ? Self.emojis : [emoji] + Self.emojis
    }

    private var durationChoices: [Int] {
        Self.durations.contains(duration) ? Self.durations : (Self.durations + [duration]).sorted()
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func alertLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: String(localized: "At start")
        case 1440: String(localized: "1 day before")
        default: String(localized: "\(TimeText.duration(minutes)) before")
        }
    }

    private func save() {
        let day = DayKey(date)
        let task = existing ?? PlannerTask(title: trimmedTitle, day: day)
        task.title = trimmedTitle
        task.emoji = emoji
        task.colorHex = colorHex
        task.notes = notes
        task.day = day
        task.startMinute = isAllDay ? nil : TimeText.minute(of: start)
        task.durationMinutes = duration
        task.alertMinutesBefore = isAllDay ? nil : alert
        if existing == nil { context.insert(task) }
        Notifications.update(for: task)
        dismiss()
    }

    private func delete() {
        guard let existing else { return }
        Notifications.cancel(existing.id)
        context.delete(existing)
        dismiss()
    }

    /// 23:45 at the latest, so a new task never lands on the wrong day.
    private static func nextQuarterHour() -> Int {
        min((TimeText.minute(of: Date()) / 15 + 1) * 15, Timeline.minutesPerDay - 15)
    }
}
