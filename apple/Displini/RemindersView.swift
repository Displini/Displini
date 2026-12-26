import DispliniKit
import SwiftData
import SwiftUI

/// The Reminders tab: things to do that have no day yet, and unfinished tasks from earlier days.
struct RemindersView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(filter: #Predicate<PlannerTask> { $0.repeatRaw == nil }, sort: \PlannerTask.createdAt, order: .reverse)
    private var tasks: [PlannerTask]
    @Binding var editor: EditorRequest?

    @State private var newTitle = ""
    @State private var onlyImportant = false
    @State private var showsDone = false
    @FocusState private var addFocused: Bool

    var body: some View {
        let inbox = tasks.filter { $0.day == nil && (!onlyImportant || $0.isImportant) }
        let open = inbox.filter { $0.completedAt == nil }
        let done = inbox.filter { $0.completedAt != nil }
        let missed = tasks
            .filter { task in
                task.completedAt == nil && (!onlyImportant || task.isImportant)
                    && task.day.map { $0 < selection.today } ?? false
            }
            .sorted { $0.dayString > $1.dayString }

        NavigationStack {
            CardList {
                Section {
                    HStack {
                        TextField("Add a reminder", text: $newTitle)
                            .focused($addFocused)
                            .onSubmit(add)
                            .accessibilityIdentifier("newReminder")
                        Button("Add", systemImage: "plus.circle.fill", action: add)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.brandDark)
                            .disabled(trimmedTitle.isEmpty)
                            .accessibilityLabel("Add reminder")
                    }
                }
                Section {
                    ForEach(open) { row($0, day: nil) }
                } header: {
                    Text("To schedule")
                } footer: {
                    if open.isEmpty {
                        Text(onlyImportant
                             ? "No important reminders."
                             : "Write down anything you don't want to forget. Give it a day when you know one.")
                    }
                }
                if !missed.isEmpty {
                    Section("Not done on earlier days") {
                        ForEach(missed) { row($0, day: $0.day) }
                    }
                }
                if !done.isEmpty {
                    Section {
                        DisclosureGroup("Done (\(done.count))", isExpanded: $showsDone) {
                            ForEach(done) { row($0, day: nil) }
                        }
                    }
                }
            }
            .pageLook()
            .scrollDismissesKeyboard(.immediately)
            .clearsBottomBar()
            // Otherwise the keyboard returns when the editor closes, and hides the bottom bar.
            .onChange(of: editor?.id) { _, id in
                if id != nil { addFocused = false }
            }
            .navigationTitle("Reminders")
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Toggle("Only important", systemImage: "flag", isOn: $onlyImportant)
                }
            }
        }
    }

    private func row(_ task: PlannerTask, day: DayKey?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let day {
                Text(day.date().formatted(.dateTime.weekday(.wide).day().month()))
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
            TaskRow(task: task, day: day, editor: $editor) { moveToToday(task) }
        }
        .keepsSwipesFromTabs()
        .swipeActions(edge: .leading) {
            if task.completedAt == nil {
                Button("Today", systemImage: "calendar.badge.plus") { moveToToday(task) }
                    .tint(Color.brandDark)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) { context.remove(task) }
        }
    }

    private var trimmedTitle: String { newTitle.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        let task = PlannerTask(title: trimmedTitle)
        task.isImportant = onlyImportant
        Haptics.play(.success)
        withAnimation { context.insert(task) }
        context.saveNow()
        newTitle = ""
        // Focusing again would make the keyboard drop and return, and the bottom bar flash.
        addFocused = false
    }

    /// Goes into today's next free time. An all-day task stays all day.
    private func moveToToday(_ task: PlannerTask) {
        let wasAllDay = task.day != nil && task.startMinute == nil
        if !wasAllDay {
            task.startMinute = context.suggestedStart(on: selection.today, duration: task.durationMinutes)
        }
        Haptics.play(.success)
        withAnimation { task.day = selection.today }
        context.saveNow()
    }
}
