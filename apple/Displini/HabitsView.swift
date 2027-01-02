import DispliniKit
import SwiftData
import SwiftUI

/// All own habits, with today's progress and their streaks.
struct HabitsView: View {
    @Environment(DaySelection.self) private var selection
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @State private var request: HabitRequest?

    var body: some View {
        CardForm {
            if habits.isEmpty {
                Section {
                    HabitIdeas { request = .new($0) }
                } header: {
                    Text("Ideas to start with")
                } footer: {
                    Text("You can change everything about it. One or two habits are easier to keep than ten.")
                }
            } else {
                Section {
                    ForEach(habits) { habit in
                        HabitRow(habit: habit, today: selection.today)
                            .swipesToEdit(habit, onEdit: { request = .edit(habit) })
                    }
                } footer: {
                    Text("Your habits are at the top of To Do, on the days you want to do them.")
                }
            }
            Button("New Habit", systemImage: "plus") { request = .new(nil) }.tint(.primary)
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Habits")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $request) { HabitEditor(request: $0) }
    }
}

private struct HabitRow: View {
    let habit: Habit
    let today: DayKey

    var body: some View {
        HStack(spacing: 12) {
            HabitButton(habit: habit, day: today, size: 44)
            NavigationLink { HabitPage(habit: habit, day: today) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(habit.name)
                        Text(habit.isPaused ? String(localized: "Taking a break") : habit.plan.text)
                            .font(.footnote).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 8)
                    if habit.showsStreak {
                        let streak = habit.plannerLog(today: today).streak.current
                        if streak > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill").imageScale(.small)
                                Text(streak.formatted()).rolls(streak)
                            }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.brandText)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text("Streak: \(habit.plan.streakText(streak))"))
                        }
                    }
                }
            }
            .accessibilityIdentifier("habit-\(habit.name)")
        }
        .padding(.vertical, 4)
    }
}

/// A habit opened by itself, from To Do.
struct HabitSheet: View {
    @Environment(\.dismiss) private var dismiss
    let habit: Habit
    let day: DayKey

    var body: some View {
        NavigationStack {
            HabitPage(habit: habit, day: day)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        .offersUndo()
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}

/// One habit: a day to fill in, the streak and a month.
struct HabitPage: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(DaySelection.self) private var selection
    let habit: Habit
    /// The day at the top. A tap in the month picks another.
    @State private var day: DayKey
    @State private var month: DayKey
    @State private var request: HabitRequest?
    @State private var confirmsDelete = false
    /// The habit goes once the page is gone, because the page still reads it while closing.
    @State private var isDeleted = false

    init(habit: Habit, day: DayKey) {
        self.habit = habit
        _day = State(initialValue: day)
        _month = State(initialValue: day)
    }

    var body: some View {
        let log = habit.plannerLog(today: selection.today)
        CardForm {
            Section { dayRow } header: { Text(day.title(today: selection.today)) }
            if habit.showsStreak { Section { streakRow(log) } }
            Section {
                HabitMonth(month: $month, selected: $day, colorHex: habit.colorHex, today: selection.today, log: log)
            } footer: {
                Text("Forgot to fill in a day? Tap it, and then the circle at the top.")
            }
            if !habit.notes.isBlank { Section("Notes") { Text(habit.notes) } }
            Section {
                Button("Edit Habit", systemImage: "pencil") { request = .edit(habit) }.tint(.primary)
                Toggle(isOn: Binding(get: { habit.isPaused }, set: pause)) {
                    Label("Take a break", systemImage: "pause.circle")
                }
                .tint(Color.brand)
                Button("Delete Habit", role: .destructive) { confirmsDelete = true }
                    .confirmationDialog(
                        "Delete this habit and its streak?", isPresented: $confirmsDelete, titleVisibility: .visible
                    ) {
                        Button("Delete", role: .destructive) {
                            Haptics.play(.warning)
                            isDeleted = true
                            dismiss()
                        }
                    }
            } footer: {
                Text("For a holiday or when you're sick. Your streak waits until you're back.")
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle(habit.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $request) { HabitEditor(request: $0) }
        .onDisappear {
            guard isDeleted else { return }
            context.deleteWithUndo(habit, title: habit.name)
            context.saveNow()
        }
    }

    private var dayRow: some View {
        HStack(spacing: 16) {
            HabitButton(habit: habit, day: day, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(status).font(.headline).rolls(habit.count(on: day))
                Text(habit.plan.text).font(.footnote).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            if habit.hasAmount, day <= selection.today {
                HStack(spacing: 8) {
                    step("Less", symbol: "minus", by: -habit.step).disabled(habit.count(on: day) == 0)
                    step("More", symbol: "plus", by: habit.step)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var status: String {
        if habit.hasAmount { return habit.progressText(on: day) }
        return habit.isDone(on: day) ? String(localized: "Done") : String(localized: "Not done")
    }

    private func step(_ title: LocalizedStringKey, symbol: String, by change: Int) -> some View {
        Button(title, systemImage: symbol) {
            let wasDone = habit.isDone(on: day)
            withAnimation(.feedback) { habit.setCount(max(0, habit.count(on: day) + change), on: day) }
            Haptics.play(!wasDone && habit.isDone(on: day) ? .success : .tap)
            context.saveNow()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.quiet)
    }

    private func streakRow(_ log: HabitLog) -> some View {
        let streak = log.streak, total = log.total
        // Three next to each other have no room for large text.
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            number(habit.plan.streakText(streak.current), value: streak.current, title: "Streak", symbol: "flame.fill")
            number(habit.plan.streakText(streak.best), value: streak.best, title: "Best", symbol: "trophy.fill")
            number(total.formatted(), value: total, title: "Days done", symbol: "checkmark.circle.fill")
        }
        .padding(.vertical, 8)
    }

    private func number(_ text: String, value: Int, title: LocalizedStringKey, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(Color.brandText).accessibilityHidden(true)
            Text(text).font(.headline).rolls(value).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func pause(_ isOn: Bool) {
        Haptics.play(.selection)
        withAnimation(.feedback) { habit.setPaused(isOn, today: selection.today) }
        context.saveNow()
    }
}

/// A month with the days that are done filled in.
private struct HabitMonth: View {
    @Binding var month: DayKey
    @Binding var selected: DayKey
    let colorHex: String
    let today: DayKey
    let log: HabitLog

    var body: some View {
        let calendar = Calendar.planner
        let days = month.monthGrid(calendar: calendar)
        VStack(spacing: 12) {
            HStack {
                Button("Previous month", systemImage: "chevron.left") { turn(-1) }
                Spacer()
                Text(month.date().formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button("Next month", systemImage: "chevron.right") { turn(1) }
                    .disabled((month.year, month.month) >= (today.year, today.month))
            }
            .labelStyle(.iconOnly)
            .buttonStyle(RoomyButtonStyle())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(days.prefix(7), id: \.weekdayIndex) { day in
                    Text(day.date().formatted(.dateTime.weekday(.narrow)))
                        .font(.caption).foregroundStyle(Color.muted)
                        .accessibilityHidden(true)
                }
                ForEach(days, id: \.self) { day in
                    if day.month == month.month { cell(day) } else { Color.clear.frame(height: 40) }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.vertical, 8)
    }

    private func cell(_ day: DayKey) -> some View {
        let state = log.state(on: day)
        let color = Color(hex: colorHex)
        return Button {
            Haptics.play(.selection)
            withAnimation(.feedback) { selected = day }
        } label: {
            Text(day.day.formatted())
                .font(.subheadline.weight(state == .done ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(state == .done ? Color.readable(on: colorHex) : day > today ? Color.muted : .primary)
                .frame(width: 34, height: 34)
                .background {
                    switch state {
                    case .done: Circle().fill(color)
                    case .missed: Circle().strokeBorder(Color("Track"), lineWidth: 2)
                    case .open: Circle().strokeBorder(color, lineWidth: 2)
                    case .paused: Circle().fill(Color("Tile"))
                    case .free: EmptyView()
                    }
                }
                .overlay { if day == selected { Circle().stroke(.primary, lineWidth: 2).padding(-3) } }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .disabled(day > today)
        .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
        .accessibilityValue(spoken(state))
        .accessibilityAddTraits(day == selected ? .isSelected : [])
    }

    private func spoken(_ state: HabitLog.DayState) -> Text {
        switch state {
        case .done: Text("Done")
        case .missed, .open: Text("Not done")
        case .paused: Text("Taking a break")
        case .free: Text(verbatim: "")
        }
    }

    private func turn(_ months: Int) {
        Haptics.play(.selection)
        withAnimation(.move) { month = month.adding(months: months) }
    }
}

extension HabitPlan {
    /// Such as "3 times a week" or "Every 2 months".
    @MainActor var text: String {
        switch kind {
        case .weekdays: return WeekdayPicker.text(weekdays)
        case .perWeek: return times == 1 ? String(localized: "Once a week") : String(localized: "\(times) times a week")
        case .every: return String(localized: "Every \(intervalText)")
        }
    }

    /// Such as "month" or "2 months".
    private var intervalText: String {
        switch unit {
        case .day: interval == 1 ? String(localized: "day") : String(localized: "\(interval) days")
        case .week: interval == 1 ? String(localized: "week") : String(localized: "\(interval) weeks")
        case .month: interval == 1 ? String(localized: "month") : String(localized: "\(interval) months")
        case .year: interval == 1 ? String(localized: "year") : String(localized: "\(interval) years")
        }
    }

    /// What a streak of this plan is counted in.
    func streakText(_ count: Int) -> String {
        switch kind {
        case .weekdays: count == 1 ? String(localized: "1 day") : String(localized: "\(count) days")
        case .perWeek: count == 1 ? String(localized: "1 week") : String(localized: "\(count) weeks")
        case .every: count == 1 ? String(localized: "1 time") : String(localized: "\(count) times")
        }
    }
}
