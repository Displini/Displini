import DispliniKit
import SwiftData
import SwiftUI

/// At the top of a day that has passed: what wasn't done, with a way to do it on another day.
struct MissedTasks: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Environment(\.dynamicTypeSize) private var size
    /// Not the ones that repeat, because they come back by themselves.
    let tasks: [PlannerTask]
    /// The tasks to pick a day for.
    @State private var picking: Picking?

    private struct Picking: Identifiable {
        let id = UUID()
        let tasks: [PlannerTask]
    }

    var body: some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                let line = size.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
                line {
                    Text("Not done").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    if tasks.count > 1 {
                        moveMenu(tasks) { Text("Move All") }.accessibilityIdentifier("moveAll")
                    }
                }
                .frame(minHeight: 44)
                ForEach(tasks) { task in
                    Divider()
                    HStack(spacing: 8) {
                        if !size.isAccessibilitySize { Text(task.emoji).accessibilityHidden(true) }
                        Text(task.title)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        moveMenu([task]) { Text("Move") }
                            .accessibilityLabel("Move \(task.title) to another day")
                            .accessibilityIdentifier("moveMissed")
                    }
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .cardBackground()
            .padding(.bottom, 16)
            .transition(.opacity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("missedTasks")
            .sheet(item: $picking) { picking in
                MoveDaySheet(today: selection.today) { move(picking.tasks, to: $0) }
            }
        }
    }

    private func moveMenu(_ tasks: [PlannerTask], @ViewBuilder label: () -> Text) -> some View {
        Menu {
            Button("Today", systemImage: "sun.max") { move(tasks, to: selection.today) }
            Button("Tomorrow", systemImage: "sunrise") { move(tasks, to: selection.today.adding(days: 1)) }
            Button("Pick a Day…", systemImage: "calendar") { picking = Picking(tasks: tasks) }
        } label: {
            label()
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.quiet)
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func move(_ tasks: [PlannerTask], to day: DayKey) {
        Haptics.play(.success)
        withAnimation(.move) { context.move(tasks, to: day) }
    }
}

private struct MoveDaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let today: DayKey
    let onMove: (DayKey) -> Void
    @State private var date: Date

    init(today: DayKey, onMove: @escaping (DayKey) -> Void) {
        self.today = today
        self.onMove = onMove
        _date = State(initialValue: today.adding(days: 1).date())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Day", selection: $date, in: today.date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    // The selected day has white text, which the accent colors are too light for.
                    .tint(Color.brandCalendar)
                    .padding()
            }
            .pageLook()
            .navigationTitle("Move to")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move") {
                        onMove(DayKey(date))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(width: 360, height: 420)
        #endif
    }
}
