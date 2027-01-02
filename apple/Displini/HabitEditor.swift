import DispliniKit
import SwiftData
import SwiftUI

enum HabitRequest: Identifiable {
    case new(HabitIdea?)
    case edit(Habit)

    var id: String {
        switch self {
        case .new(let idea): "new-\(idea?.name ?? "")"
        case .edit(let habit): habit.id.uuidString
        }
    }
}

/// Something to start from.
struct HabitIdea: Identifiable {
    let emoji: String
    let name: String
    var goal = 1
    var unit = ""
    var step = 1
    var plan = HabitPlan()

    var id: String { name }

    static let all: [HabitIdea] = {
        var weekly = HabitPlan(kind: .perWeek)
        weekly.times = 1
        var often = HabitPlan(kind: .perWeek)
        often.times = 3
        return [
            HabitIdea(emoji: "📖", name: String(localized: "Read"), goal: 20, unit: String(localized: "pages"), step: 5),
            HabitIdea(emoji: "🧘", name: String(localized: "Stretch")),
            HabitIdea(emoji: "🌳", name: String(localized: "Go outside")),
            HabitIdea(emoji: "🍬", name: String(localized: "No sugar")),
            HabitIdea(emoji: "💬", name: String(localized: "Learn a language"), goal: 15, unit: String(localized: "minutes"), step: 5),
            HabitIdea(emoji: "🎸", name: String(localized: "Make music"), plan: often),
            HabitIdea(emoji: "🧹", name: String(localized: "Tidy up")),
            HabitIdea(emoji: "📞", name: String(localized: "Call family"), plan: weekly),
        ]
    }()
}

/// The ideas as buttons in a row that scrolls sideways.
struct HabitIdeas: View {
    let onPick: (HabitIdea) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(HabitIdea.all) { idea in
                    Button {
                        Haptics.play(.selection)
                        onPick(idea)
                    } label: {
                        Text("\(idea.emoji) \(idea.name)")
                    }
                    .buttonStyle(.quiet)
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

/// Makes a habit or changes one. The habit itself changes only on Save.
struct HabitEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(DaySelection.self) private var selection
    @FocusState private var nameFocused: Bool
    private let existing: Habit?
    @State private var draft: Draft
    @State private var original: Draft
    @State private var picksLook = false
    @State private var confirmsDiscard = false
    @State private var alertsAreOff = false

    private struct Draft: Equatable {
        var name = ""
        var emoji = "🌱"
        var colorHex = Setting.newItemColor
        var hasAmount = false
        var goal = 10
        var unit = ""
        var step = 1
        var plan = HabitPlan()
        var start = Date()
        var hasAlert = false
        var alert = TimeText.date(at: 9 * 60)
        var showsStreak = true
        var notes = ""

        mutating func use(_ idea: HabitIdea) {
            name = idea.name
            emoji = idea.emoji
            hasAmount = idea.goal > 1
            if hasAmount { goal = idea.goal }
            unit = idea.unit
            step = idea.step
            plan = idea.plan
        }
    }

    private static let emojis = [
        "🌱", "📖", "🧘", "🌳", "🏃", "💪", "🚶", "🚴", "🍎", "🥗", "🍬", "🚭",
        "😴", "🦷", "🧴", "🧹", "🛏️", "💬", "✍️", "🎸", "🎨", "📞", "🙏", "💰",
    ]

    init(request: HabitRequest) {
        var draft = Draft()
        switch request {
        case .new(let idea):
            existing = nil
            if let idea { draft.use(idea) }
        case .edit(let habit):
            existing = habit
            draft.name = habit.name
            draft.emoji = habit.emoji
            draft.colorHex = habit.colorHex
            draft.hasAmount = habit.hasAmount
            if habit.hasAmount { draft.goal = habit.goal }
            draft.unit = habit.unit
            draft.step = habit.step
            draft.plan = habit.plan
            draft.start = habit.start.date()
            draft.hasAlert = habit.alertMinute != nil
            if let minute = habit.alertMinute { draft.alert = TimeText.date(at: minute) }
            draft.showsStreak = habit.showsStreak
            draft.notes = habit.notes
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            CardForm {
                lookSection
                if existing == nil { Section("Ideas") { HabitIdeas { idea in pick(idea) } } }
                goalSection
                planSection
                Section {
                    Toggle(isOn: $draft.hasAlert.animation(.move)) { FieldLabel("Reminder", symbol: "bell") }
                    if draft.hasAlert {
                        DatePicker(selection: $draft.alert, displayedComponents: .hourAndMinute) {
                            FieldLabel("Time", symbol: "clock")
                        }
                    }
                    Toggle(isOn: $draft.showsStreak) { FieldLabel("Show streak", symbol: "flame") }
                } footer: {
                    if alertsAreOff && draft.hasAlert {
                        AlertsOffNote()
                    } else {
                        Text("Rest days and breaks don't end a streak, and you can still fill in a day you forgot.")
                    }
                }
                Section("Notes") {
                    TextField(
                        "Notes", text: $draft.notes, prompt: Text("Why you want this").foregroundStyle(Color.muted), axis: .vertical
                    )
                    .lineLimit(1...8)
                    .labelsHidden()
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle(existing == nil ? "New Habit" : "Edit Habit")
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
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!canSave) }
            }
        }
        .interactiveDismissDisabled(draft != original)
        .onAppear { if existing == nil, draft.name.isEmpty { nameFocused = true } }
        .task { alertsAreOff = await Notifications.areRefused() }
        .onChange(of: draft.hasAlert) { _, isOn in
            guard isOn else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        #if os(macOS)
        .frame(width: 440, height: 560)
        #endif
    }

    private var lookSection: some View {
        Section {
            HStack(spacing: 12) {
                LookButton(emoji: draft.emoji, colorHex: draft.colorHex, isOpen: $picksLook) { nameFocused = false }
                TextField(
                    "Name", text: $draft.name, prompt: Text("What do you want to keep doing?").foregroundStyle(Color.muted)
                )
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.title3.weight(.semibold))
                .minimumScaleFactor(0.5)
                .focused($nameFocused)
                .submitLabel(.done)
                .accessibilityLabel("Name")
                .accessibilityIdentifier("habitName")
            }
            .padding(.vertical, 4)
            if picksLook {
                EmojiGrid(choices: Self.emojis, selection: $draft.emoji)
                NavigationLink("All emojis") { EmojiLibrary(suggestions: Self.emojis, selection: $draft.emoji) }
                PalettePicker("Color", selection: $draft.colorHex)
            }
        } footer: {
            if draft.name.isBlank { Text("Fill in a name to save this.") }
        }
    }

    private var goalSection: some View {
        Section {
            Picker(selection: $draft.hasAmount.animation(.move)) {
                Text("Tick it off").tag(false)
                Text("Reach an amount").tag(true)
            } label: {
                FieldLabel("Goal", symbol: "target")
            }
            if draft.hasAmount {
                AmountField("Each day", value: $draft.goal, unit: draft.unit)
                LabeledContent("Counted in") {
                    TextField("Counted in", text: $draft.unit, prompt: Text("pages, minutes…").foregroundStyle(Color.muted))
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("habitUnit")
                }
                AmountField("Each tap adds", value: $draft.step, unit: draft.unit)
            }
        } footer: {
            if draft.hasAmount, draft.goal < 2 { Text("Fill in an amount of 2 or more to save this.") }
        }
    }

    private var planSection: some View {
        Section {
            Picker(selection: $draft.plan.kind.animation(.move)) {
                Text("On set days").tag(HabitPlan.Kind.weekdays)
                Text("Times a week").tag(HabitPlan.Kind.perWeek)
                Text("Every so often").tag(HabitPlan.Kind.every)
            } label: {
                FieldLabel("Repeat", symbol: "repeat")
            }
            switch draft.plan.kind {
            case .weekdays:
                WeekdayPicker(selection: $draft.plan.weekdays)
            case .perWeek:
                Stepper(value: $draft.plan.times, in: 1...7) { Text(draft.plan.text) }
            case .every:
                Stepper(value: $draft.plan.interval, in: 1...365) { Text(draft.plan.text) }
                Picker("Counted in", selection: $draft.plan.unit) {
                    Text("Days").tag(HabitPlan.Unit.day)
                    Text("Weeks").tag(HabitPlan.Unit.week)
                    Text("Months").tag(HabitPlan.Unit.month)
                    Text("Years").tag(HabitPlan.Unit.year)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            DatePicker(selection: $draft.start, displayedComponents: .date) {
                FieldLabel("Starts", symbol: "calendar.day.timeline.left")
            }
        } footer: {
            if draft.plan.kind == .weekdays, draft.plan.weekdays.isEmpty {
                Text("Pick at least one day to save this.")
            } else if let existing, existing.plan.kind != draft.plan.kind {
                Text("Your streak starts again, because it is counted in another way then. The days you filled in stay.")
            } else if draft.plan.kind == .perWeek {
                Text("You choose the days. Your streak counts the weeks.")
            } else if draft.plan.kind == .every {
                Text("It stays on To Do until it's done, and comes back at the next turn.")
            }
        }
    }

    private var canSave: Bool {
        !draft.name.isBlank && (!draft.hasAmount || draft.goal > 1)
            && (draft.plan.kind != .weekdays || !draft.plan.weekdays.isEmpty)
    }

    private func pick(_ idea: HabitIdea) {
        nameFocused = false
        withAnimation(.move) { draft.use(idea) }
    }

    private func save() {
        let today = selection.today
        let start = DayKey(draft.start)
        let habit = existing ?? Habit(name: "", start: start)
        habit.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.emoji = draft.emoji
        habit.colorHex = draft.colorHex
        habit.unit = draft.hasAmount ? draft.unit.trimmingCharacters(in: .whitespaces) : ""
        habit.step = draft.hasAmount ? max(1, draft.step) : 1
        habit.alertMinute = draft.hasAlert ? TimeText.minute(of: draft.alert) : nil
        habit.showsStreak = draft.showsStreak
        habit.notes = draft.notes
        habit.start = start
        habit.setPlan(draft.plan, today: today)
        let goal = draft.hasAmount ? draft.goal : 1
        if goal != habit.goal { habit.setGoal(goal, today: today) }
        if existing == nil { context.insert(habit) }
        Haptics.play(.success)
        context.saveNow()
        dismiss()
    }
}
