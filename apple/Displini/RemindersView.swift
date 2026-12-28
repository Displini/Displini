import DispliniKit
import SwiftData
import SwiftUI

/// The Reminders tab: things to do that have no day yet and unfinished tasks from earlier days, or what is planned.
struct RemindersView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(filter: #Predicate<PlannerTask> { $0.repeatRaw == nil }, sort: \PlannerTask.createdAt, order: .reverse)
    private var tasks: [PlannerTask]
    @Binding var editor: EditorRequest?

    @State private var newTitle = ""
    @State private var newIsImportant = false
    /// Set right after flagging, to offer a reminder.
    @State private var flagged: PlannerTask?
    @State private var page = Page.toSchedule
    @State private var importance = Importance.all
    @AppStorage(Setting.remindersOldestFirst) private var oldestFirst = false
    @State private var showsDone = false
    @FocusState private var addFocused: Bool

    private enum Page {
        case toSchedule, scheduled
    }

    private enum Importance: CaseIterable {
        case all, important, other

        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .important: "Important"
            case .other: "Not important"
            }
        }

        func includes(_ task: PlannerTask) -> Bool {
            switch self {
            case .all: true
            case .important: task.isImportant
            case .other: !task.isImportant
            }
        }
    }

    var body: some View {
        // The query has the newest first.
        let shown = (oldestFirst ? tasks.reversed() : tasks).filter(importance.includes)
        let inbox = shown.filter { $0.day == nil }
        let open = inbox.filter { $0.completedAt == nil }
        let done = inbox.filter { $0.completedAt != nil }
        let planned = shown.filter { $0.day != nil && $0.completedAt == nil }
        let missed = planned
            .filter { $0.dayString < selection.today.string }
            .sorted { oldestFirst ? $0.dayString < $1.dayString : $0.dayString > $1.dayString }
        let scheduled = planned
            .filter { $0.dayString >= selection.today.string }
            .sorted { ($0.dayString, $0.startMinute ?? -1) < ($1.dayString, $1.startMinute ?? -1) }

        let fromApp = ReminderStore.shared.shown.filter {
            switch importance {
            case .all: true
            case .important: $0.isImportant
            case .other: !$0.isImportant
            }
        }
        let fromAppLater = fromApp.filter { $0.day.map { $0 >= selection.today } ?? false }
        let fromAppNow = fromApp.filter { $0.day.map { $0 < selection.today } ?? true }

        NavigationStack {
            VStack(spacing: 0) {
                Picker("Reminders", selection: $page) {
                    Text("To schedule (\(open.count + missed.count + openCount(fromAppNow)))").tag(Page.toSchedule)
                    Text("Scheduled (\(scheduled.count + openCount(fromAppLater)))").tag(Page.scheduled)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 420)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .onChange(of: page) {
                    addFocused = false
                    Haptics.play(.selection)
                }
                filter

                CardList {
                    switch page {
                    case .toSchedule:
                        toSchedule(open: open, missed: missed, done: done)
                        DeviceReminders(
                            reminders: fromAppNow, today: selection.today, offersToConnect: true, editor: $editor
                        )
                    case .scheduled:
                        self.scheduled(scheduled)
                        DeviceReminders(reminders: fromAppLater, today: selection.today, editor: $editor)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
                .clearsBottomBar()
                .animation(.move, value: page)
                .animation(.move, value: importance)
            }
            .pageLook()
            // Otherwise the keyboard returns when the editor closes, and hides the bottom bar.
            .onChange(of: editor?.id) { _, id in
                if id != nil { addFocused = false }
            }
            .offersReminder(for: $flagged, editor: $editor)
            .navigationTitle("Reminders")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) { orderMenu }
            }
        }
    }

    /// Those that were just ticked off stay on screen for a while.
    private func openCount(_ reminders: [DeviceReminder]) -> Int { reminders.count { !$0.isDone } }

    /// Three buttons, like in the web app, so that it shows which reminders are left out.
    private var filter: some View {
        HStack(spacing: 8) {
            ForEach(Importance.allCases, id: \.self) { choice in
                let isSelected = importance == choice
                Button {
                    Haptics.play(.selection)
                    importance = choice
                } label: {
                    HStack(spacing: 4) {
                        if choice == .important {
                            Image(systemName: "flag.fill").foregroundStyle(.red).accessibilityHidden(true)
                        }
                        Text(choice.title).foregroundStyle(isSelected ? .primary : Color.muted)
                    }
                    .font(.footnote.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? Color("Track") : Color("Card"))
                            .strokeBorder(Color("Track"))
                    }
                    // Easy to hit, although it looks lower.
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("filter-\(choice)")
            }
        }
        .animation(.feedback, value: importance)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show")
    }

    private var orderMenu: some View {
        Menu {
            Picker("Order", selection: $oldestFirst) {
                Text("Newest first").tag(false)
                Text("Oldest first").tag(true)
            }
        } label: {
            Label("Order", systemImage: "arrow.up.arrow.down")
        }
        .pickerStyle(.inline)
        .tint(.primary)
    }

    /// What is planned from today on, by day.
    @ViewBuilder
    private func scheduled(_ tasks: [PlannerTask]) -> some View {
        if tasks.isEmpty {
            Section {} footer: { Text("Reminders you give a day show up here.") }
        }
        let days = Dictionary(grouping: tasks, by: \.dayString)
        ForEach(days.keys.sorted(), id: \.self) { key in
            if let day = DayKey(key) {
                Section(day.title(today: selection.today)) {
                    ForEach(days[key] ?? []) { row($0, day: day) }
                }
            }
        }
    }

    @ViewBuilder
    private func toSchedule(open: [PlannerTask], missed: [PlannerTask], done: [PlannerTask]) -> some View {
        Section {
            HStack {
                PromptField("Add a reminder", text: $newTitle)
                    .focused($addFocused)
                    .onSubmit(add)
                    .accessibilityIdentifier("newReminder")
                Button {
                    Haptics.play(.selection)
                    newIsImportant.toggle()
                } label: {
                    Image(systemName: newIsImportant ? "flag.fill" : "flag")
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(newIsImportant ? .red : Color.muted)
                }
                .buttonStyle(RoomyButtonStyle())
                .padding(.trailing, 12)
                .accessibilityLabel("Flag the new reminder as important")
                .accessibilityAddTraits(newIsImportant ? .isSelected : [])
                .accessibilityIdentifier("flagNewReminder")
                Button("Add", systemImage: "plus.circle.fill", action: add)
                    .labelStyle(.iconOnly)
                    .buttonStyle(RoomyButtonStyle())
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
                Text(importance != .all
                     ? "No reminders like this."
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

    private func row(_ task: PlannerTask, day: DayKey?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // On the other page, the day is above the rows.
            if page == .toSchedule {
                Group {
                    if let day {
                        Text(day.date().formatted(.dateTime.weekday(.wide).day().month()))
                    } else {
                        Text("Added \(task.createdAt.formatted(.dateTime.day().month()))")
                    }
                }
                .font(.caption)
                .foregroundStyle(Color.muted)
            }
            TaskRow(
                task: task, day: day, editor: $editor,
                onMoveToToday: day == selection.today ? nil : { moveToToday(task) },
                onSchedule: day == nil ? { editor = .schedule(task) } : nil
            )
        }
        .keepsSwipesFromTabs()
        .swipeActions(edge: .leading) {
            if task.completedAt == nil, day != selection.today {
                Button("Today", systemImage: "calendar.badge.plus") { moveToToday(task) }
                    .tint(Color.brandDark)
            }
            Button(
                task.isImportant ? "Remove Flag" : "Flag",
                systemImage: task.isImportant ? "flag.slash.fill" : "flag.fill"
            ) { flag(task) }
                .tint(.red)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) { context.remove(task) }
        }
    }

    private var trimmedTitle: String { newTitle.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        let task = PlannerTask(title: trimmedTitle)
        task.colorHex = Setting.newItemColor
        task.isImportant = newIsImportant || importance == .important
        // Otherwise it would not show up.
        if task.isImportant, importance == .other { importance = .all }
        Haptics.play(.success)
        withAnimation(.move) { context.insert(task) }
        context.saveNow()
        newTitle = ""
        if newIsImportant { flagged = task }
        newIsImportant = false
        // Focusing again would make the keyboard drop and return, and the bottom bar flash.
        addFocused = false
    }

    private func flag(_ task: PlannerTask) {
        Haptics.play(.selection)
        withAnimation(.move) { task.isImportant.toggle() }
        context.saveNow()
        if task.isImportant { flagged = task }
    }

    /// Goes into today's next free time. An all-day task stays all day.
    private func moveToToday(_ task: PlannerTask) {
        let wasAllDay = task.day != nil && task.startMinute == nil
        if !wasAllDay {
            task.startMinute = context.suggestedStart(on: selection.today, duration: task.durationMinutes)
        }
        Haptics.play(.success)
        withAnimation(.move) { task.day = selection.today }
        context.saveNow()
    }
}
