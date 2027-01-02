import DispliniKit
import SwiftData
import SwiftUI

struct TaskEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var titleFocused: Bool

    @Query(sort: \SavedTask.createdAt, order: .reverse) private var savedTasks: [SavedTask]
    private let existing: PlannerTask?
    /// Opened from the Calendar tab. An event is a task there, with another title above the form.
    private let isEvent: Bool
    /// The day a repeating task was opened from. Its checklist is ticked for this day.
    private let occurrence: DayKey?
    @State private var draft: Draft
    /// What the form opened with.
    @State private var original: Draft
    @State private var alertsAreOff = false
    /// When the picked day starts.
    @State private var wake = SleepTimes.defaultWake
    /// What is already planned at the time that is picked.
    @State private var overlaps: [String] = []
    @Environment(CalendarStore.self) private var calendar: CalendarStore?
    /// Whether the icons and colors are open.
    @State private var picksLook = false
    /// Whether Save also keeps the task to use again.
    @State private var keepsForLater = false
    @State private var confirmsDelete = false
    @State private var confirmsDiscard = false
    /// Whether Save asks which days of a repeating task to change.
    @State private var confirmsDays = false
    /// Whether picked photos are still being read.
    @State private var loadsPhotos = false
    @State private var hasOpened = false
    @State private var saveError: String?
    /// The day, time, length and repeat that the title of a new task names.
    @State private var typed = TypedDetails()
    /// Words that look like one of those, but belong to the title.
    @State private var titleWords: Set<String> = []
    /// The form from before the title filled in something, for when those words go again.
    @State private var beforeTyping: [TypedDetails.Kind: Draft] = [:]

    /// What is being edited. The task itself changes only on Save.
    private struct Draft: Equatable {
        var title = ""
        var emoji = "📝"
        var colorHex = Setting.newItemColor
        var notes = ""
        var isImportant = false
        var hasDay = true
        var date = Date()
        var isAllDay = false
        var start = TimeText.date(at: TimeText.nextQuarterHour())
        var duration = Setting.newTaskDuration
        var alert: Int?
        var calendarID: UUID?
        /// A connected calendar to put a new event in, instead of in Displini.
        var deviceCalendarID: String?
        /// The last day of an event of whole days.
        var endDate = Date()
        var extraAlerts: [Int] = []
        var repeats = RepeatChoice()
        /// The last day it repeats.
        var repeatEnd: Date?
        var checklist: [ChecklistItem] = []
        var checked: Set<UUID> = []
        var place: TaskPlace?
        var photos: [PhotoDraft] = []
    }

    private static let emojis = [
        "📝", "💪", "🍽️", "💧", "📚", "💼", "🧘", "🛒", "🧹", "📞", "🚗", "😴",
        "🏃", "☕️", "🎂", "🎮", "🎵", "✈️", "🐶", "🌱", "💊", "💡", "💰", "❤️"
    ]
    static let durations = [5, 10, 15, 30, 45, 60, 90, 120, 180, 240]

    init(request: EditorRequest) {
        var draft = Draft()
        isEvent = if case .newEvent = request { true } else { false }
        switch request {
        case .newTask(let day, let startMinute), .newEvent(let day, let startMinute):
            existing = nil
            occurrence = nil
            draft.date = day.date()
            draft.endDate = draft.date
            draft.start = TimeText.date(at: startMinute)
            let alert = UserDefaults.standard.integer(forKey: Setting.newTaskAlert)
            draft.alert = alert < 0 ? nil : alert
        case .newReminder:
            existing = nil
            occurrence = nil
            draft.hasDay = false
        case .edit(let task, _), .schedule(let task):
            existing = task
            let openedDay: DayKey? = if case .edit(_, let day) = request { day } else { nil }
            occurrence = openedDay
            draft.title = task.title
            draft.emoji = task.emoji
            draft.colorHex = task.colorHex
            draft.notes = task.notes
            draft.isImportant = task.isImportant
            draft.hasDay = task.day != nil || request.isScheduling
            // One that repeats after it is done shows its next day, which is the one that can be moved.
            draft.date = (task.schedule?.openDay ?? task.day ?? DayKey(Date())).date()
            draft.isAllDay = task.day != nil && task.startMinute == nil
            if let start = task.startMinute { draft.start = TimeText.date(at: start) }
            draft.duration = task.durationMinutes
            draft.alert = task.alertMinutesBefore
            draft.calendarID = task.calendarID
            draft.extraAlerts = task.extraAlerts
            draft.repeats = task.repeats
            draft.repeatEnd = DayKey(task.repeatEndString)?.date()
            draft.place = task.place
            draft.checklist = task.checklist
            draft.checked = Set(task.checklist.filter { task.isChecked($0, on: openedDay) }.map(\.id))
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            CardForm {
                Section {
                    titleRow
                    if draft.isImportant, !isForDevice, draft.alert == nil, draft.hasDay, !draft.isAllDay {
                        PriorityReminderRow(alert: $draft.alert)
                    }
                    if picksLook, !isForDevice {
                        EmojiGrid(choices: Self.emojis, selection: $draft.emoji)
                        NavigationLink("All emojis") {
                            EmojiLibrary(suggestions: Self.emojis, selection: $draft.emoji)
                        }
                        PalettePicker("Color", selection: $draft.colorHex)
                    }
                } footer: {
                    if trimmedTitle.isEmpty { Text("Fill in a title to save this.") }
                }
                if isEvent { EventCalendarPicker(selection: eventCalendar) }
                if existing == nil, !isForDevice, !hidesSaved { savedSection }
                scheduleSection
                if !isEvent { CalendarPicker(selection: $draft.calendarID, colorHex: $draft.colorHex) }
                if !isForDevice { checklistSection }
                PlaceSection(place: $draft.place)
                if !isForDevice { PhotosSection(photos: $draft.photos, isLoading: $loadsPhotos) }
                Section("Notes") {
                    TextField("Notes", text: $draft.notes, prompt: Text("Add notes").foregroundStyle(Color.muted), axis: .vertical)
                        .lineLimit(1...8)
                        .labelsHidden()
                    NotesLink(notes: draft.notes)
                }
                if !isForDevice {
                    Section {
                        Toggle(isOn: $keepsForLater) { FieldLabel("Save for later use", symbol: "bookmark") }
                    } footer: {
                        Text("Keeps a copy under Saved tasks, at the top of New Task.")
                    }
                }
                if let existing {
                    Button("Delete Task", role: .destructive) {
                        confirmsDelete = true
                    }
                    .deleteDialog(for: existing, on: occurrence, isPresented: $confirmsDelete) { dismiss() }
                }
            }
            .formStyle(.grouped)
            .animation(.move, value: hidesSaved)
            .pageLook()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft == original { dismiss() } else { confirmsDiscard = true } }
                        .confirmationDialog(
                            existing == nil ? "Discard what you filled in?" : "Discard your changes?",
                            isPresented: $confirmsDiscard, titleVisibility: .visible
                        ) {
                            Button("Discard", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if canChangeOneDay { confirmsDays = true } else { save() } }
                        .disabled(trimmedTitle.isEmpty || loadsPhotos)
                        .confirmationDialog(
                            "Change this repeating task?", isPresented: $confirmsDays, titleVisibility: .visible
                        ) {
                            Button("This Day Only") { save(thisDayOnly: true) }
                            Button("All Days") { save() }
                        }
                }
            }
        }
        .offersUndo()
        // A swipe down would throw away what was filled in. Cancel asks first.
        .interactiveDismissDisabled(draft != original)
        .onAppear {
            // Only once: the form appears again when the photo picker or the camera closes, and the title would
            // then take the person back to the top.
            guard !hasOpened else { return }
            hasOpened = true
            if isEvent {
                eventCalendar.wrappedValue = usableLastCalendar
                original = draft
            }
            titleFocused = existing == nil
            readPhotos()
        }
        .alert("The event is not saved", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK") {}
        } message: {
            Text(saveError ?? "")
        }
        .task { alertsAreOff = await Notifications.areRefused() }
        .onChange(of: draft.title) { readTitle() }
        .onChange(of: titleFocused) { if !titleFocused { takeWordsOut() } }
        .task(id: draft.title) {
            // While someone still types, the words stay, because the text would jump.
            guard !typed.ranges.isEmpty, !TypedDetails.isUnfinished(draft.title) else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            takeWordsOut()
        }
        .onChange(of: pickedTime, initial: true) { overlaps = findOverlaps() }
        .onChange(of: firstDay, initial: true) { wake = TrackerData(context: context).sleepPlan(on: firstDay).wake }
        .onChange(of: draft.date) { old, new in
            // An event of more days keeps its length when it moves.
            draft.endDate = draft.endDate.addingTimeInterval(new.timeIntervalSince(old))
        }
        .onChange(of: draft.alert) { _, newValue in
            // The calendar itself gives the alerts of its events.
            guard newValue != nil, !isForDevice else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        #if os(macOS)
        .frame(width: 440, height: 560)
        #endif
    }

    private var title: LocalizedStringKey {
        if existing != nil { return "Edit Task" }
        return !draft.hasDay ? "New Reminder" : isEvent ? "New Event" : "New Task"
    }

    private var titleRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                if !isForDevice {
                    LookButton(emoji: draft.emoji, colorHex: draft.colorHex, isOpen: $picksLook) { titleFocused = false }
                }
                titleField
                if !isForDevice { flagButton }
            }
            if !typed.isEmpty {
                FlowRow {
                    ForEach(TypedDetails.Kind.allCases.filter(typed.names), id: \.self) { kind in
                        TypedChip(label: typedLabel(kind), symbol: typedSymbol(kind)) { keepInTitle(kind) }
                            .accessibilityIdentifier("typed-\(kind)")
                    }
                }
                // Below the title, which starts after the icon.
                .padding(.leading, isForDevice || size.isAccessibilitySize ? 0 : 56)
            }
        }
        .padding(.vertical, 4)
    }

    /// While someone types, the day and time they fill in that way have to stay in sight above the keyboard.
    private var hidesSaved: Bool { titleFocused && !draft.title.isEmpty }

    private func typedSymbol(_ kind: TypedDetails.Kind) -> String {
        switch kind {
        case .day: "calendar"
        case .time: "clock"
        case .length: "hourglass"
        case .repeats: "repeat"
        }
    }

    /// Shows what the form has, because a field can still be changed by hand.
    private func typedLabel(_ kind: TypedDetails.Kind) -> Text {
        switch kind {
        case .day: return Text(draft.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
        case .time: return draft.isAllDay ? Text("All day") : Text(TimeText.clock(TimeText.minute(of: draft.start)))
        case .length: return Text(TimeText.duration(draft.duration))
        case .repeats:
            let repeats = draft.repeats
            guard repeats.picksWeekdays, repeats.count == 1, let first = repeats.weekdays.first else {
                return Text(RepeatPicker.text(repeats))
            }
            guard repeats.weekdays.count == 1 else { return Text(WeekdayPicker.text(repeats.weekdays)) }
            let today = DayKey(Date())
            let day = today.adding(days: (first - today.weekdayIndex + 7) % 7).date()
            return Text("Every \(day.formatted(.dateTime.weekday(.wide)))")
        }
    }

    /// Reads the title again. What was taken out of it still counts, unless `older` leaves it out.
    private func readTitle(after older: TypedDetails? = nil) {
        guard existing == nil else { return }
        let now = Date()
        let new = TypedDetails(
            draft.title, today: DayKey(now), minute: TimeText.minute(of: now), ignoring: titleWords,
            needsDay: !(beforeTyping[.day] ?? draft).hasDay, after: older ?? typed
        )
        let old = typed
        guard new != old else { return }
        withAnimation(.move) {
            typed = new
            if new.day != old.day {
                fill(.day, with: new.day) { $0.hasDay = true; $0.date = $1.date() } restore: { $0.hasDay = $1.hasDay; $0.date = $1.date }
            }
            if new.time != old.time {
                fill(.time, with: new.time) { $0.isAllDay = false; $0.start = TimeText.date(at: $1) }
                    restore: { $0.isAllDay = $1.isAllDay; $0.start = $1.start }
            }
            if new.length != old.length {
                fill(.length, with: new.length) { $0.duration = $1 } restore: { $0.duration = $1.duration }
            }
            if new.repeats != old.repeats {
                fill(.repeats, with: new.repeats) { $0.repeats = RepeatChoice(rule: $1.rule, weekdays: $1.weekdays) }
                    restore: { $0.repeats = $1.repeats }
            }
        }
    }

    /// Puts what was typed in its fields, or gives those fields back what they had before.
    private func fill<Value>(
        _ kind: TypedDetails.Kind, with value: Value?, set: (inout Draft, Value) -> Void, restore: (inout Draft, Draft) -> Void
    ) {
        if let value {
            if beforeTyping[kind] == nil { beforeTyping[kind] = draft }
            set(&draft, value)
        } else if let before = beforeTyping.removeValue(forKey: kind) {
            restore(&draft, before)
        }
    }

    private func keepInTitle(_ kind: TypedDetails.Kind) {
        titleWords.formUnion(typed.phrases(of: kind))
        var left = typed
        draft.title = left.putBack(kind, in: draft.title)
        readTitle(after: left)
    }

    /// Leaves only the title in its field. The day and time are in the buttons below it and in their own fields.
    private func takeWordsOut() {
        var left = typed
        guard existing == nil, let title = left.takeOut(of: draft.title) else { return }
        withAnimation(.move) {
            typed = left
            // With a space, so that someone can go on typing.
            draft.title = titleFocused ? title + " " : title
        }
    }

    private var titleField: some View {
        TextField("Title", text: $draft.title, prompt: Text(verbatim: ""), axis: .vertical)
            .lineLimit(1...5)
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.title3.weight(.semibold))
            .focused($titleFocused)
            .submitLabel(.done)
            // Return closes the keyboard, because a title has no line breaks.
            .onChange(of: draft.title) {
                guard draft.title.contains(where: \.isNewline) else { return }
                let isTyped = draft.title.last?.isNewline == true
                draft.title = draft.title.split(whereSeparator: \.isNewline).joined(separator: " ")
                if isTyped { titleFocused = false }
            }
            .accessibilityLabel("Title")
            .accessibilityIdentifier("taskTitle")
            .background(alignment: .topLeading) {
                if !typed.isEmpty { TypedMarks(text: draft.title, ranges: typed.ranges).font(.title3.weight(.semibold)) }
            }
            .background(alignment: .leading) {
                // The field's own hint is cut off on a small screen. This one gets smaller, or shorter in large text.
                if draft.title.isEmpty {
                    Text(size.isAccessibilitySize ? "Title" : isEvent ? "What is the event?" : "What do you need to do?")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .accessibilityHidden(true)
                }
            }
    }

    private var flagButton: some View {
        Button {
            Haptics.play(.selection)
            withAnimation(.feedback) { draft.isImportant.toggle() }
        } label: {
            Image(systemName: draft.isImportant ? "flag.fill" : "flag")
                .font(.title3)
                .foregroundStyle(draft.isImportant ? .red : Color.muted)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .padding(.trailing, -12)
        .accessibilityLabel("Important")
        .accessibilityAddTraits(draft.isImportant ? .isSelected : [])
    }

    /// Whether this is an event for a connected calendar. Those have no icon, checklist or photos.
    private var isForDevice: Bool { draft.deviceCalendarID != nil }

    private var eventCalendar: Binding<EventCalendar> {
        Binding(
            get: { draft.deviceCalendarID.map(EventCalendar.device) ?? .displini(draft.calendarID) },
            set: { new in
                switch new {
                case .device(let id):
                    draft.deviceCalendarID = id
                    draft.calendarID = nil
                    draft.hasDay = true
                    // A calendar doesn't know when something is done.
                    if draft.repeats.kind == .afterDone { draft.repeats.kind = .regular }
                case .displini(let id):
                    draft.deviceCalendarID = nil
                    draft.calendarID = id
                    if let id, let color = ownCalendar(id)?.colorHex { draft.colorHex = color }
                }
            }
        )
    }

    private func ownCalendar(_ id: UUID) -> TaskCalendar? {
        try? context.fetch(FetchDescriptor<TaskCalendar>(predicate: #Predicate { $0.id == id })).first
    }

    /// The calendar of the last event, unless it is gone.
    private var usableLastCalendar: EventCalendar {
        switch EventCalendar.last {
        case .device(let id) where calendar?.canAdd(to: id) == true: .device(id)
        case .displini(let id?) where ownCalendar(id) != nil: .displini(id)
        default: .displini(nil)
        }
    }

    private var savedSection: some View {
        Section {
            if savedTasks.isEmpty {
                Text("Turn on \u{201C}Save for later use\u{201D} below, and the task shows up here.")
                    .font(.footnote)
                    .foregroundStyle(Color.muted)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(savedTasks) { saved in
                            Button { use(saved) } label: { Text("\(saved.emoji) \(saved.title)") }
                                .buttonStyle(.quiet)
                                .accessibilityLabel("Use \(saved.title)")
                                .contextMenu {
                                    Button("Remove from Saved Tasks", systemImage: "trash", role: .destructive) {
                                        Haptics.play(.warning)
                                        withAnimation(.feedback) { context.deleteWithUndo(saved, title: saved.title) }
                                        context.saveNow()
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        } header: {
            Text("Saved tasks")
        } footer: {
            if !savedTasks.isEmpty { Text("Hold one to remove it.") }
        }
    }

    private var scheduleSection: some View {
        Section {
            if !isForDevice {
                Toggle(isOn: $draft.hasDay.animation(.move)) { FieldLabel("Schedule", symbol: "calendar") }
            }
            if draft.hasDay {
                DatePicker(selection: $draft.date, displayedComponents: .date) {
                    FieldLabel(draft.repeats.kind == .never ? "Date" : original.repeats.kind == .afterDone ? "Next" : "Starts", symbol: "calendar.day.timeline.left")
                }
                Toggle(isOn: $draft.isAllDay.animation(.move)) { FieldLabel("All day", symbol: "sun.max") }
                if isForDevice, draft.isAllDay {
                    DatePicker(selection: lastDay, in: draft.date..., displayedComponents: .date) {
                        FieldLabel("Last day", symbol: "calendar.badge.checkmark")
                    }
                }
                if !draft.isAllDay {
                    DatePicker(selection: $draft.start, displayedComponents: .hourAndMinute) {
                        FieldLabel("Time", symbol: "clock")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        if size.isAccessibilitySize {
                            FieldLabel("Length", symbol: "hourglass")
                            Text("Ends \(endTime)").foregroundStyle(Color.muted)
                        } else {
                            HStack {
                                FieldLabel("Length", symbol: "hourglass").lineLimit(1).layoutPriority(1)
                                Spacer()
                                Text("Ends \(endTime)").foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.5)
                            }
                        }
                        DurationPicker(choices: durationChoices, selection: $draft.duration)
                    }
                    .padding(.vertical, 4)
                    if !overlaps.isEmpty {
                        Label("Overlaps with \(overlaps.formatted(.list(type: .and)))", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Color.muted)
                            .accessibilityIdentifier("overlap")
                    }
                    AlertPicker(selection: $draft.alert, symbol: "bell")
                    if draft.alert != nil { extraAlerts }
                }
                RepeatPicker(selection: $draft.repeats, firstDay: DayKey(draft.date), allowsAfterDone: !isForDevice)
                if draft.repeats.kind != .never {
                    Toggle(isOn: hasRepeatEnd.animation(.move)) { FieldLabel("End date", symbol: "flag.checkered") }
                    if draft.repeatEnd != nil {
                        DatePicker(selection: repeatEnd, in: firstDay.date()..., displayedComponents: .date) {
                            FieldLabel("Last day", symbol: "calendar.badge.checkmark")
                        }
                    }
                }
            }
        } footer: {
            if !draft.hasDay {
                Text("This stays in Reminders until you schedule it.")
            } else if let allDayNote {
                Text(allDayNote)
            } else if alertsAreOff && !isForDevice && !draft.isAllDay && draft.alert != nil {
                Text("Notifications are off for Displini, so this alert won't appear. You can turn them on in Settings.")
            } else if draft.repeats.kind == .afterDone {
                Text("It waits on today until you've done it. The next one is counted from that day.")
            } else if existing?.repeatRule != nil, draft != original, !canChangeOneDay {
                Text("Changes apply to every day this task repeats.")
            }
        }
    }

    /// When the alert for an all-day task comes.
    private var allDayNote: LocalizedStringKey? {
        guard draft.isAllDay, !isForDevice, UserDefaults.standard.bool(forKey: Setting.remindsAllDay) else { return nil }
        // Today's alert has already been when the day started a while ago.
        if existing?.repeatRule == nil, draft.repeats.kind == .never,
           WallTime(day: DayKey(draft.date), minute: wake) <= WallTime(day: DayKey(Date()), minute: TimeText.minute(of: Date())) {
            return nil
        }
        guard !alertsAreOff else {
            return "Notifications are off for Displini, so it can't remind you of this. You can turn them on in Settings."
        }
        let time = TimeText.clock(wake)
        return "You get a notification when your day starts, at \(time)."
    }

    @ViewBuilder
    private var extraAlerts: some View {
        ForEach(Array(draft.extraAlerts.enumerated()), id: \.element) { index, minutes in
            AlertPicker(selection: Binding(
                get: { minutes },
                set: { new in
                    guard draft.extraAlerts.indices.contains(index) else { return }
                    if let new, new != draft.alert, !draft.extraAlerts.contains(new) {
                        draft.extraAlerts[index] = new
                    } else if new == nil {
                        draft.extraAlerts.remove(at: index)
                    }
                }
            ), symbol: "bell")
        }
        if let next = Reminder.leadTimes.first(where: { $0 != draft.alert && !draft.extraAlerts.contains($0) }) {
            Button("Add Alert", systemImage: "plus") { draft.extraAlerts.append(next) }.tint(.primary)
        }
    }

    private struct PickedTime: Equatable {
        let day: DayKey
        let start: Int
        let duration: Int
    }

    /// Nil for a task without a time.
    private var pickedTime: PickedTime? {
        guard draft.hasDay, !draft.isAllDay else { return nil }
        return PickedTime(day: DayKey(draft.date), start: TimeText.minute(of: draft.start), duration: draft.duration)
    }

    private func findOverlaps() -> [String] {
        guard let time = pickedTime else { return [] }
        let key = time.day.string
        let descriptor = FetchDescriptor<PlannerTask>(
            predicate: #Predicate { $0.dayString == key || $0.repeatRaw != nil }
        )
        let tasks = ((try? context.fetch(descriptor)) ?? [])
            .filter { $0.id != existing?.id && $0.occurs(on: time.day) }
            .compactMap { task in task.timelineItem.map { ($0, task.title) } }
        // Work, school and medication can share their time with a task.
        let trackers = TrackerData(context: context).items(on: time.day)
            .compactMap { item in item.timelineItem.map { ($0, item.title) } }
            .filter { !$0.0.allowsOverlap }
        let events = (calendar?.entries(on: time.day) ?? [])
            .compactMap { event in event.timelineItem.map { ($0, event.title) } }
        return (tasks + trackers + events)
            .filter { $0.0.start < time.start + time.duration && $0.0.end > time.start }
            .map(\.1)
    }

    private var checklistSection: some View {
        Section("Checklist") { StepsEditor(steps: $draft.checklist, checked: $draft.checked) }
    }

    private var endTime: String {
        TimeText.clock((TimeText.minute(of: draft.start) + draft.duration) % Timeline.minutesPerDay)
    }

    /// Keeps a value that is not in the standard list, so opening a task never changes it.
    private var durationChoices: [Int] {
        Self.durations.contains(draft.duration) ? Self.durations : (Self.durations + [draft.duration]).sorted()
    }

    /// Without the words that filled in a day, time, length or repeat.
    private var trimmedTitle: String {
        (typed.isEmpty ? draft.title : typed.title).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasRepeatEnd: Binding<Bool> {
        Binding(
            get: { draft.repeatEnd != nil },
            set: { draft.repeatEnd = $0 ? max(firstDay.adding(months: 1), firstDay.adding(draft.repeats.count * 4, draft.repeats.unit)).date() : nil }
        )
    }

    /// Never before the first day, or the task would not show at all.
    private var repeatEnd: Binding<Date> {
        Binding(get: { max(draft.repeatEnd ?? draft.date, firstDay.date()) }, set: { draft.repeatEnd = $0 })
    }

    private var lastRepeatDay: DayKey? {
        draft.repeats.kind == .never || draft.repeatEnd == nil ? nil : DayKey(repeatEnd.wrappedValue)
    }

    /// Whether another date was picked. The date picker can give the same day with another time.
    private var movesDay: Bool { DayKey(draft.date) != DayKey(original.date) }

    /// Whether one day can change alone. A change of the days themselves is always for the whole task.
    private var canChangeOneDay: Bool {
        guard let existing, existing.repeatRule != nil, let occurrence, existing.occurs(on: occurrence),
              draft.hasDay else { return false }
        // Ticks on the checklist are for one day anyway.
        var unticked = draft
        unticked.checked = original.checked
        return unticked != original && !movesDay && draft.repeats == original.repeats
            && draft.repeatEnd == original.repeatEnd
    }

    /// Fills the form, but keeps the day and time that were already picked.
    private func use(_ saved: SavedTask) {
        Haptics.play(.selection)
        titleFocused = false
        withAnimation(.move) {
            // A saved title stays as it is. What was typed before it goes first, or it would take its length along.
            titleWords = TypedDetails.allPhrases(in: saved.title, today: DayKey(Date()))
            draft.title = saved.title
            readTitle(after: TypedDetails())
            draft.emoji = saved.emoji
            draft.colorHex = saved.colorHex
            draft.notes = saved.notes
            draft.isImportant = saved.isImportant
            draft.duration = saved.durationMinutes
            draft.alert = saved.alertMinutesBefore
            draft.checklist = saved.checklist.map { ChecklistItem(text: $0.text) }
            draft.checked = []
            draft.place = saved.place
        }
    }

    /// Saving a task with the same title again replaces the old copy.
    private func keepForLater(_ items: [ChecklistItem]) {
        let saved = savedTasks.first { $0.title.localizedCaseInsensitiveCompare(trimmedTitle) == .orderedSame }
            ?? SavedTask(title: trimmedTitle)
        saved.title = trimmedTitle
        saved.emoji = draft.emoji
        saved.colorHex = draft.colorHex
        saved.notes = draft.notes
        saved.isImportant = draft.isImportant
        saved.durationMinutes = draft.duration
        saved.alertMinutesBefore = draft.alert
        saved.checklist = items
        saved.place = draft.place
        saved.createdAt = Date()
        if saved.modelContext == nil { context.insert(saved) }
    }

    private func readPhotos() {
        guard let existing else { return }
        draft.photos = context.photos(of: existing.id).map(PhotoDraft.init)
        original.photos = draft.photos
    }

    private var lastDay: Binding<Date> {
        Binding(get: { max(draft.endDate, draft.date) }, set: { draft.endDate = $0 })
    }

    private var firstDay: DayKey { draft.repeats.firstDay(from: DayKey(draft.date)) }

    private func saveEvent(in calendarID: String) {
        let first = firstDay
        let clock = Calendar.current
        let midnight = clock.startOfDay(for: first.date())
        let minute = TimeText.minute(of: draft.start)
        let timed = clock.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: midnight) ?? midnight
        let start = draft.isAllDay ? midnight : timed
        let end = draft.isAllDay ? max(lastDay.wrappedValue, start) : start.addingTimeInterval(Double(draft.duration * 60))
        do {
            guard let calendar else { throw CocoaError(.featureUnsupported) }
            try calendar.add(
                NewEvent(
                    title: trimmedTitle, notes: draft.notes, place: draft.place, start: start, end: end,
                    isAllDay: draft.isAllDay,
                    alerts: draft.isAllDay ? [] : (draft.alert.map { [$0] + draft.extraAlerts } ?? []),
                    repeats: draft.repeats, repeatEnd: lastRepeatDay
                ),
                to: calendarID
            )
            EventCalendar.device(calendarID).remember()
            Haptics.play(.success)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    /// `thisDayOnly` takes the day it was opened from out of a repeating task, and changes only that one.
    private func save(thisDayOnly: Bool = false) {
        if let id = draft.deviceCalendarID { return saveEvent(in: id) }
        let single = thisDayOnly ? occurrence.flatMap { existing?.detachedCopy(on: $0, start: 0) } : nil
        let task = single ?? existing ?? PlannerTask(title: trimmedTitle)
        task.title = trimmedTitle
        task.emoji = draft.emoji
        task.colorHex = draft.colorHex
        task.notes = draft.notes
        task.isImportant = draft.isImportant
        task.startMinute = draft.hasDay && !draft.isAllDay ? TimeText.minute(of: draft.start) : nil
        task.durationMinutes = draft.duration
        task.alertMinutesBefore = task.startMinute == nil ? nil : draft.alert
        task.calendarID = draft.calendarID
        task.extraAlerts = task.alertMinutesBefore == nil ? [] : draft.extraAlerts
        task.place = draft.place

        // The rule changes while the old day is still set when repeating stops, and after
        // the new day is set when it starts, so progress moves to the right day.
        let repeats = draft.hasDay && single == nil ? draft.repeats : RepeatChoice()
        if repeats.kind == .never { task.repeatRule = nil }
        // The next day of a task that repeats after it is done is worked out, unless someone picks another one.
        let keepsDay = repeats.kind == .afterDone && existing?.repeatRule == .afterDone && !movesDay
        if single == nil, !keepsDay { task.day = draft.hasDay ? firstDay : nil }
        task.repeats = repeats
        task.repeatEndString = repeats.kind == .never ? "" : lastRepeatDay?.string ?? ""

        let checkedOn = occurrence ?? task.day
        let wasDone = task.isChecklistDone(on: checkedOn)
        let items = draft.checklist.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        for item in Set(task.checklist).union(items) {
            let isKept = items.contains { $0.id == item.id }
            task.setChecked(isKept && draft.checked.contains(item.id), item, on: checkedOn)
        }
        task.checklist = items
        task.followChecklist(wasDone: wasDone, on: checkedOn)

        if keepsForLater { keepForLater(items) }
        if existing == nil || single != nil { context.insert(task) }
        // Otherwise the new event would not show on the page it was made on.
        if isEvent {
            UserDefaults.standard.set(true, forKey: Setting.showsTasksInCalendar)
            eventCalendar.wrappedValue.remember()
        }
        context.savePhotos(single == nil ? draft.photos : draft.photos.map(PhotoDraft.init(copyOf:)), of: task.id)
        Haptics.play(.success)
        context.saveNow()
        if task.startMinute == nil, task.day != nil, UserDefaults.standard.bool(forKey: Setting.remindsAllDay) {
            // Asks only the first time. Without an answer the alert can't be planned.
            Task { if await Notifications.requestPermission() { Notifications.reschedule(from: context) } }
        }
        dismiss()
    }
}
