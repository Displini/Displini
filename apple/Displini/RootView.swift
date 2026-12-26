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
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = DaySelection()
    @State private var calendar = CalendarStore()
    @State private var assistant = Assistant()
    @State private var section = AppSection.toDo
    @State private var editor: EditorRequest?
    @State private var isTyping = false
    @State private var barHeight = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Setting.appearance) private var appearance = Appearance.system
    @AppStorage(Setting.firstWeekday) private var firstWeekday = 0

    var body: some View {
        pages
            .background(Color("Page"))
            .overlay(alignment: .bottom) {
                // Makes room for the keyboard.
                if !isTyping {
                    BottomBar(section: animatedSection, onAdd: add)
                        .onGeometryChange(for: Double.self) { $0.size.height } action: { barHeight = $0 }
                }
            }
            .onChange(of: section) { Haptics.play(.selection) }
            .onChange(of: selection.day) { Haptics.play(.selection) }
        #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isTyping = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isTyping = false
            }
        #endif
            .environment(selection)
            .environment(calendar)
            .checksMail()
            .sheet(item: $editor) { TaskEditor(request: $0) }
            .environment(\.calendar, .planner(firstWeekday: firstWeekday))
            .preferredColorScheme(appearance.colorScheme)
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

    /// On iPhone and iPad the tabs lie next to each other, so a swipe moves between them.
    @ViewBuilder
    private var pages: some View {
        #if os(iOS)
        TabView(selection: $section) {
            ForEach(AppSection.allCases, id: \.self) { page($0).tag($0) }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        #else
        page(section)
            .id(section)
            .transition(.opacity)
        #endif
    }

    private func page(_ section: AppSection) -> some View {
        Group {
            switch section {
            case .reminders: RemindersView(editor: $editor)
            case .toDo: PlannerView(editor: $editor)
            case .calendar: CalendarView(editor: $editor) { animatedSection.wrappedValue = .toDo }
            case .assistant: AssistantView(assistant: assistant)
            }
        }
        // Each page makes its own room for the bar, because pages don't take over an inset from outside.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: isTyping ? 0 : barHeight)
        }
    }

    private var animatedSection: Binding<AppSection> {
        $section.animation(reduceMotion ? nil : .smooth(duration: 0.35))
    }

    private func add() {
        Haptics.play(.tap)
        if section == .reminders {
            editor = .newReminder
        } else {
            editor = .newTask(day: selection.day, startMinute: context.suggestedStart(on: selection.day))
        }
    }
}
