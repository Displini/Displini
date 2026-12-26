import DispliniKit
import EventKit
import SwiftData
import SwiftUI

/// What the task editor was opened for.
enum EditorRequest: Identifiable {
    case newTask(day: DayKey, startMinute: Int)
    case newReminder
    /// `day` is the day a repeating task was opened from.
    case edit(PlannerTask, day: DayKey?)

    var id: String {
        switch self {
        case .newTask: "task"
        case .newReminder: "reminder"
        case .edit(let task, _): task.id.uuidString
        }
    }
}

/// The day on screen, shared by the To Do and Calendar tabs.
@MainActor
@Observable
final class DaySelection {
    var day = DayKey(Date())
    private(set) var today = DayKey(Date())

    /// Moves along at midnight, but only for someone who was looking at today.
    func refreshToday() {
        let current = DayKey(Date())
        guard current != today else { return }
        if day == today { day = current }
        today = current
    }
}

struct RootView: View {
    private enum Section { case reminders, toDo, calendar }

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = DaySelection()
    @State private var calendar = CalendarStore()
    @State private var section = Section.toDo
    @State private var editor: EditorRequest?

    var body: some View {
        TabView(selection: $section) {
            Tab("Reminders", systemImage: "bell", value: .reminders) {
                RemindersView(editor: $editor)
            }
            Tab("To Do", systemImage: "checklist", value: .toDo) {
                PlannerView(editor: $editor)
            }
            Tab("Calendar", systemImage: "calendar", value: .calendar) {
                CalendarView(editor: $editor) { section = .toDo }
            }
        }
        .environment(selection)
        .environment(calendar)
        .sheet(item: $editor) { TaskEditor(request: $0) }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active else { return }
            selection.refreshToday()
            calendar.refresh()
            // Only the next alerts fit on the device, so opening the app tops them up.
            Notifications.reschedule(from: context)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            selection.refreshToday()
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: RunLoop.main)) { _ in
            calendar.refresh()
        }
    }
}
