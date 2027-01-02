import DispliniKit
import SwiftData
import SwiftUI

extension Habit {
    /// The habit's days, with the week starting on the day that is set for the whole app.
    func plannerLog(today: DayKey) -> HabitLog {
        log(weekStart: (Calendar.planner.firstWeekday + 5) % 7, today: today)
    }

    /// Whether there is an amount to reach, instead of only something to tick off.
    var hasAmount: Bool { goal > 1 }

    /// Such as "20 pages".
    func amount(_ count: Int) -> String { unit.isBlank ? count.formatted() : "\(count.formatted()) \(unit)" }

    /// Such as "5 of 20 pages".
    func progressText(on day: DayKey) -> String {
        String(localized: "\(count(on: day).formatted()) of \(amount(goal))")
    }
}

/// An own habit on To Do. The ring counts, and the name opens the habit.
struct HabitTile: View {
    @Environment(\.isSmallTile) private var isSmall
    let habit: Habit
    let day: DayKey
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 4) {
            HabitButton(habit: habit, day: day, size: Tile.size(isSmall: isSmall)) { isOpen = true }
                // Leaves room for a finger around a small icon.
                .frame(minWidth: isSmall ? 44 : nil, minHeight: isSmall ? 44 : nil)
            if !isSmall {
                Button { isOpen = true } label: {
                    TileName(title: Text(habit.name), detail: detail).contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityLabel("Open \(habit.name)")
            }
        }
        .sheet(isPresented: $isOpen) { HabitSheet(habit: habit, day: day).leavesCard() }
    }

    private var detail: Text {
        let isDone = habit.isDone(on: day)
        if !isDone, habit.hasAmount { return Text(habit.progressText(on: day)) }
        let streak = habit.showsStreak ? habit.plannerLog(today: day).streak.current : 0
        let flame = Text("\(Image(systemName: "flame.fill")) \(streak)")
        if isDone { return streak > 1 ? Text("Done \(flame)") : Text("Done") }
        return streak > 0 ? flame : Text(verbatim: " ")
    }
}

/// The ring of a habit as a button that adds one tap. A full amount opens the habit, because a tap too many would
/// otherwise throw the whole amount away.
struct HabitButton: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    let habit: Habit
    let day: DayKey
    var size = 52.0
    /// Nil where the habit is already open.
    var onOpen: (() -> Void)?

    private var isDone: Bool { habit.isDone(on: day) }

    var body: some View {
        Button(action: tap) { HabitRing(habit: habit, day: day, size: size).contentShape(.circle) }
            .buttonStyle(.press)
            .accessibilityLabel(label)
            .accessibilityValue(habit.hasAmount ? habit.progressText(on: day) : "")
    }

    private var label: Text {
        if habit.hasAmount { return isDone ? Text("\(habit.name), done") : Text("Add \(habit.amount(habit.step)) to \(habit.name)") }
        return isDone ? Text("Mark \(habit.name) as not done") : Text("Mark \(habit.name) as done")
    }

    private func tap() {
        // Nobody can have done tomorrow's already.
        guard day <= selection.today, !(isDone && habit.hasAmount) else {
            Haptics.play(.tap)
            onOpen?()
            return
        }
        let wasDone = isDone
        withAnimation(.feedback) {
            if habit.hasAmount { habit.add(on: day) } else { habit.setDone(!wasDone, on: day) }
        }
        Haptics.play(wasDone ? .selection : isDone ? .success : .tap)
        context.saveNow()
    }
}

/// The icon of a habit in a ring, which fills up towards the goal. Once it is reached the whole circle has the colour.
struct HabitRing: View {
    let habit: Habit
    let day: DayKey
    var size = 52.0
    @State private var isShown = false

    private var fraction: Double { min(1, Double(habit.count(on: day)) / Double(max(habit.goal, 1))) }

    var body: some View {
        let isFull = isShown && habit.isDone(on: day)
        let color = Color(hex: habit.colorHex)
        Text(habit.emoji)
            .font(.system(size: size * 0.46))
            .frame(width: size, height: size)
            .background { if isFull { Circle().fill(color).transition(.opacity) } }
            .background {
                ProgressRing(fraction: isFull ? 1 : isShown ? fraction : 0, width: size < 40 ? 3 : 4, color: color)
            }
            .background { SoftSurface(shape: .circle) }
            .animation(.filling, value: isShown)
            .animation(.filling, value: habit.count(on: day))
            .onAppear { isShown = true }
            .accessibilityHidden(true)
    }
}
