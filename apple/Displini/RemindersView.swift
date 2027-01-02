import DispliniKit
import SwiftData
import SwiftUI

/// The Reminders tab: things to do that have no day yet, or what is planned. Unfinished tasks from earlier days are a
/// choice.
struct RemindersView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(filter: #Predicate<PlannerTask> { $0.repeatRaw == nil }, sort: \PlannerTask.createdAt, order: .reverse)
    private var tasks: [PlannerTask]
    /// The person's own calendars. Here they are groups.
    @Query(sort: \TaskCalendar.createdAt) private var groups: [TaskCalendar]
    @Binding var editor: EditorRequest?

    @State private var editedGroup: TaskCalendar?
    @State private var newTitle = ""
    @State private var newIsImportant = false
    /// The day, time, length and repeat in the new title, as in New Task.
    @State private var typed = TypedDetails()
    /// Words that look like one of those, but belong to the title.
    @State private var titleWords: Set<String> = []
    /// Where the last one went, because something with a day isn't on this page.
    @State private var addedNote: String?
    /// Set right after flagging, to offer a reminder.
    @State private var flagged: PlannerTask?
    @State private var page = Page.toSchedule
    @State private var picked = Filter.all
    @AppStorage(Setting.remindersOldestFirst) private var oldestFirst = false
    @AppStorage(Setting.remindersShowMissed) private var showsMissed = false
    @State private var showsDone = false
    @FocusState private var addFocused: Bool

    private enum Page {
        case toSchedule, scheduled
    }

    private enum Filter: Hashable {
        case all, important, other
        case group(UUID)

        func includes(_ task: PlannerTask) -> Bool {
            switch self {
            case .all: true
            case .important: task.isImportant
            case .other: !task.isImportant
            case .group(let id): task.calendarID == id
            }
        }

        func includes(_ reminder: DeviceReminder) -> Bool {
            switch self {
            case .all: true
            case .important: reminder.isImportant
            case .other: !reminder.isImportant
            // Those have lists of their own in the Reminders app.
            case .group: false
            }
        }
    }

    /// The picked filter, unless its group is gone.
    private var filter: Filter {
        if case .group(let id) = picked, !groups.contains(where: { $0.id == id }) { .all } else { picked }
    }

    private func group(of task: PlannerTask) -> TaskCalendar? { groups.first { $0.id == task.calendarID } }

    var body: some View {
        // The query has the newest first.
        let shown = (oldestFirst ? tasks.reversed() : tasks).filter { filter.includes($0) }
        let inbox = shown.filter { $0.day == nil }
        let open = inbox.filter { $0.completedAt == nil }
        let done = inbox.filter { $0.completedAt != nil }
        let planned = shown.filter { $0.day != nil && $0.completedAt == nil }
        let missed = planned
            .filter { showsMissed && $0.dayString < selection.today.string }
            .sorted { oldestFirst ? $0.dayString < $1.dayString : $0.dayString > $1.dayString }
        let scheduled = planned
            .filter { $0.dayString >= selection.today.string }
            .sorted { ($0.dayString, $0.startMinute ?? -1) < ($1.dayString, $1.startMinute ?? -1) }

        let fromApp = ReminderStore.shared.shown.filter { filter.includes($0) }
        let fromAppLater = fromApp.filter { $0.day.map { $0 >= selection.today } ?? false }
        let fromAppNow = fromApp.filter { $0.day.map { $0 < selection.today } ?? true }

        NavigationStack {
            VStack(spacing: 0) {
                #if os(iOS)
                PageHeader(sideWidth: 108) {
                    PageTitle(
                        title: String(localized: "Reminders"),
                        subtitle: selection.today.date().formatted(.dateTime.day().month(.wide).year())
                    )
                    .accessibilityIdentifier("remindersTitle")
                } actions: {
                    SearchButton()
                    orderMenu
                }
                #endif
                ViewSwitch(selection: $page, options: [
                    .init(
                        choice: .toSchedule, title: "To schedule",
                        count: open.count + missed.count + openCount(fromAppNow)
                    ),
                    .init(choice: .scheduled, title: "Scheduled", count: scheduled.count + openCount(fromAppLater)),
                ])
                .frame(maxWidth: 480)
                .padding(.horizontal)
                .padding(.top, 8)
                .onChange(of: page) { addFocused = false }
                filters

                CardList {
                    switch page {
                    case .toSchedule:
                        toSchedule(open: open, missed: missed, done: done)
                        DeviceReminders(
                            reminders: fromAppNow, today: selection.today, offersToConnect: filter == .all,
                            editor: $editor
                        )
                    case .scheduled:
                        self.scheduled(scheduled)
                        DeviceReminders(reminders: fromAppLater, today: selection.today, editor: $editor)
                    }
                }
                .contentMargins(.top, 8, for: .scrollContent)
                .scrollDismissesKeyboard(.immediately)
                .keepsOpenRowsFromTabs()
                .clearsBottomBar()
                .animation(.move, value: page)
                .animation(.move, value: filter)
            }
            .pageLook()
            .environment(\.hasQuietIcons, true)
            // Otherwise the keyboard returns when the editor closes, and hides the bottom bar.
            .onChange(of: editor?.id) { _, id in
                if id != nil { addFocused = false }
            }
            .offersReminder(for: $flagged, editor: $editor)
            .sheet(item: $editedGroup) { CalendarEditor(calendar: $0, isGroup: true) }
            .navigationTitle("Reminders")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // The header has the bar's buttons, next to a larger title.
            .toolbar(.hidden, for: .navigationBar)
            #else
            .featuresMenu()
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    SearchButton()
                    orderMenu
                }
            }
            #endif
        }
    }

    /// Those that were just ticked off stay on screen for a while.
    private func openCount(_ reminders: [DeviceReminder]) -> Int { reminders.count { !$0.isDone } }

    /// Buttons, like in the web app, so that it shows which reminders are left out.
    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(.all, id: "filter-all") { Text("All") }
                chip(.important, id: "filter-important") {
                    // On the accent color, red can be hard to see.
                    Image(systemName: "flag.fill")
                        .foregroundStyle(filter == .important ? Color.onBrand : .red)
                        .accessibilityHidden(true)
                    Text("Important")
                }
                chip(.other, id: "filter-other") { Text("Not important") }
                ForEach(groups) { group in
                    chip(.group(group.id), id: "filter-group") {
                        Circle().fill(Color(hex: group.colorHex)).frame(width: 10, height: 10)
                        Text(group.name)
                    }
                    .contextMenu {
                        Button("Edit Group", systemImage: "pencil") { editedGroup = group }
                    }
                }
                Button {
                    addFocused = false
                    editedGroup = TaskCalendar(colorHex: groups.unusedColor)
                } label: {
                    ChipLabel(isSelected: false) {
                        Image(systemName: "folder.badge.plus").accessibilityHidden(true)
                        Text("New Group")
                    }
                }
                .buttonStyle(.press)
                .accessibilityIdentifier("newGroup")
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .keepsSwipesFromTabs()
        .animation(.feedback, value: filter)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show")
    }

    private func chip(_ choice: Filter, id: String, @ViewBuilder label: () -> some View) -> some View {
        let isSelected = filter == choice
        let content = label()
        return Button {
            Haptics.play(.selection)
            picked = choice
        } label: {
            ChipLabel(isSelected: isSelected) { content }
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var orderMenu: some View {
        Menu {
            Picker("Order", selection: $oldestFirst) {
                Text("Newest first").tag(false)
                Text("Oldest first").tag(true)
            }
            Toggle("Show unfinished To Do tasks", systemImage: "clock.arrow.circlepath", isOn: $showsMissed.animation(.move))
        } label: {
            HeaderIcon { Label("Order", systemImage: "arrow.up.arrow.down") }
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
                Section {
                    ForEach(days[key] ?? []) { row($0, day: day) }
                } header: {
                    DayHeading(day: day, today: selection.today)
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
                    .background(alignment: .leading) {
                        // A longer title scrolls in its field, and the marks would not.
                        if !typed.ranges.isEmpty {
                            ViewThatFits(in: .horizontal) {
                                TypedMarks(text: newTitle, ranges: typed.ranges)
                                Color.clear
                            }
                        }
                    }
                    .onChange(of: newTitle) { readTitle() }
                    .onTypedWordsReady(typed, in: newTitle, isTyping: addFocused) { takeWordsOut() }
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
                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.onBrand)
                        .frame(width: 34, height: 34)
                        .background(Color.brand, in: .circle)
                }
                .buttonStyle(RoomyButtonStyle())
                .disabled(trimmedTitle.isEmpty)
                .accessibilityLabel("Add reminder")
            }
            if !typed.isEmpty {
                TypedChips(typed: typed) { typed.label($0) } onRemove: { keepInTitle($0) }
            }
        } footer: {
            if let addedNote { Text(addedNote).accessibilityIdentifier("addedNote") }
        }
        let byGroup = Dictionary(grouping: open) { group(of: $0)?.id }
        let loose = byGroup[nil] ?? []
        if !loose.isEmpty || open.isEmpty {
            Section {
                ForEach(loose) { row($0, day: nil) }
            } header: {
                Label("To schedule", systemImage: "tray").labelStyle(HeaderLabelStyle())
            } footer: {
                if open.isEmpty {
                    Text(filter != .all
                         ? "No reminders like this."
                         : "Write down anything you don't want to forget. Give it a day when you know one.")
                }
            }
        }
        ForEach(groups) { group in
            if let tasks = byGroup[group.id] {
                Section {
                    ForEach(tasks) { row($0, day: nil) }
                } header: {
                    Label {
                        Text(group.name)
                    } icon: {
                        Image(systemName: "folder.fill").foregroundStyle(Color(hex: group.colorHex))
                    }
                    .labelStyle(HeaderLabelStyle())
                }
            }
        }
        if !missed.isEmpty {
            Section {
                ForEach(missed) { row($0, day: $0.day) }
            } header: {
                Label("Not done on earlier days", systemImage: "clock.arrow.circlepath").labelStyle(HeaderLabelStyle())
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
        TaskRow(
            task: task, day: day, editor: $editor,
            onMoveToToday: day == selection.today ? nil : { moveToToday(task) },
            onSchedule: day == nil ? { editor = .schedule(task) } : nil,
            groups: groups, detail: detail(of: task, day: day)
        )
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
                // Otherwise it takes over the accent color.
                .tint(.red)
            Button("Edit", systemImage: "pencil") { editor = .edit(task, day: day) }
                .tint(Color.brandDark)
        }
    }

    /// On the other page, the day is above the rows.
    private func detail(of task: PlannerTask, day: DayKey?) -> String? {
        guard page == .toSchedule else { return nil }
        if let day { return day.date().formatted(.dateTime.weekday(.wide).day().month()) }
        return String(localized: "Added \(task.createdAt.formatted(.dateTime.day().month(.wide)))")
    }

    private var trimmedTitle: String {
        (typed.isEmpty ? newTitle : typed.title).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// See `TaskEditor.readTitle`.
    private func readTitle(after older: TypedDetails? = nil) {
        let now = Date()
        let new = TypedDetails(
            newTitle, today: DayKey(now), minute: TimeText.minute(of: now), ignoring: titleWords, needsDay: true,
            after: older ?? typed
        )
        guard new != typed else { return }
        withAnimation(.move) {
            typed = new
            if !newTitle.isEmpty { addedNote = nil }
        }
    }

    private func keepInTitle(_ kind: TypedDetails.Kind) {
        titleWords.formUnion(typed.phrases(of: kind))
        var left = typed
        newTitle = left.putBack(kind, in: newTitle)
        readTitle(after: left)
    }

    private func takeWordsOut() {
        var left = typed
        guard let title = left.takeOut(of: newTitle) else { return }
        withAnimation(.move) {
            typed = left
            newTitle = addFocused ? title + " " : title
        }
    }

    /// Plans the new one as its title says, with the same settings as New Task.
    private func plan(_ task: PlannerTask) {
        if let length = typed.length { task.durationMinutes = length }
        guard let day = typed.day else { return }
        if typed.length == nil { task.durationMinutes = Setting.newTaskDuration }
        task.day = typed.repeatChoice.firstDay(from: day)
        task.repeats = typed.repeatChoice
        task.startMinute = typed.time
        let alert = UserDefaults.standard.integer(forKey: Setting.newTaskAlert)
        task.alertMinutesBefore = typed.time == nil || alert < 0 ? nil : alert
        let isAlerted = typed.time == nil
            ? UserDefaults.standard.bool(forKey: Setting.remindsAllDay) : task.alertMinutesBefore != nil
        if isAlerted {
            // Asks only the first time. Without an answer the alert can't be planned.
            Task { if await Notifications.requestPermission() { Notifications.reschedule(from: context) } }
        }
        var when = [typed.repeats == nil ? TypedChips.text(day) : TypedChips.text(typed.repeatChoice)]
        if let time = typed.time { when.append(TimeText.clock(time)) }
        addedNote = String(localized: "Planned \(task.title): \(when.joined(separator: ", "))")
    }

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        let task = PlannerTask(title: trimmedTitle)
        task.colorHex = Setting.newItemColor
        task.isImportant = newIsImportant || filter == .important
        if case .group(let id) = filter { task.join(groups.first { $0.id == id }) }
        addedNote = nil
        plan(task)
        // Otherwise it would not show up.
        if task.isImportant, filter == .other { picked = .all }
        Haptics.play(.success)
        withAnimation(.move) { context.insert(task) }
        context.saveNow()
        newTitle = ""
        typed = TypedDetails()
        titleWords = []
        // One with an alert already has what this offers.
        if newIsImportant, task.alertMinutesBefore == nil { flagged = task }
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

/// One of the buttons that pick what is shown.
private struct ChipLabel<Content: View>: View {
    let isSelected: Bool
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 4) { content }
            .foregroundStyle(isSelected ? Color.onBrand : .primary)
            .font(.footnote.weight(isSelected ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background { if isSelected { Capsule().fill(Color.brand) } else { SoftSurface(shape: .capsule) } }
            // Easy to hit, although it looks lower. It also keeps the shadow from being cut off.
            .padding(.vertical, 8)
            .contentShape(.rect)
    }
}

/// An icon close to the name above a part of a list.
private struct HeaderLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.accessibilityHidden(true)
            configuration.title
        }
    }
}

extension PlannerTask {
    /// Puts it in a group and gives it that color, or takes it out of its group.
    @MainActor
    func join(_ group: TaskCalendar?) {
        calendarID = group?.id
        if let group { colorHex = group.colorHex }
    }
}
