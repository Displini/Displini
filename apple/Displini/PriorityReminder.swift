import DispliniKit
import SwiftData
import SwiftUI

extension View {
    /// Offers a reminder for a task that was just flagged. Asks nothing about one that already has a reminder.
    func offersReminder(for task: Binding<PlannerTask?>, editor: Binding<EditorRequest?>) -> some View {
        modifier(ReminderOffer(task: task, editor: editor))
    }
}

private struct ReminderOffer: ViewModifier {
    /// Nine in the morning.
    private static let morning = 540

    @Environment(\.modelContext) private var context
    @Binding var task: PlannerTask?
    @Binding var editor: EditorRequest?

    private var asks: Bool {
        guard let task else { return false }
        return task.completedAt == nil && task.alertMinutesBefore == nil
    }

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Get a reminder for this priority?",
            isPresented: Binding(get: { asks }, set: { if !$0 { task = nil } }),
            titleVisibility: .visible,
            presenting: task
        ) { task in
            if task.day == nil {
                Button("Tomorrow at \(TimeText.clock(Self.morning))") {
                    task.day = DayKey(Date()).adding(days: 1)
                    task.startMinute = Self.morning
                    remind(task, minutesBefore: 0)
                }
                Button("Pick a Day…") { editor = .schedule(task) }
            } else if task.startMinute == nil {
                Button("Pick a Time…") { editor = .edit(task, day: task.day) }
            } else {
                ForEach(PriorityReminder.choices, id: \.self) { minutes in
                    Button(Reminder.leadTitle(minutes)) { remind(task, minutesBefore: minutes) }
                }
            }
            Button("No Reminder", role: .cancel) {}
        } message: { task in
            Text(task.title)
        }
        // Otherwise the question would come up later, once its reminder is removed.
        .onChange(of: task?.id) { if !asks { task = nil } }
    }

    private func remind(_ task: PlannerTask, minutesBefore: Int) {
        Haptics.play(.success)
        withAnimation(.move) { task.alertMinutesBefore = minutesBefore }
        Task {
            // The answer to the system's question decides whether the alert can be planned.
            _ = await Notifications.requestPermission()
            context.saveNow()
        }
    }
}

enum PriorityReminder {
    /// Minutes before the start.
    static let choices = [0, 15, 60]
}

/// The same offer in the task editor, where it doesn't get in the way of filling in the rest.
struct PriorityReminderRow: View {
    @Binding var alert: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Get a reminder for this priority?").font(.subheadline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("priorityReminder")
    }

    private var buttons: some View {
        ForEach(PriorityReminder.choices, id: \.self) { minutes in
            Button(Reminder.leadTitle(minutes)) {
                Haptics.play(.selection)
                withAnimation(.feedback) { alert = minutes }
            }
            .buttonStyle(.quiet)
            .fixedSize()
        }
    }
}
