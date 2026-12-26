import DispliniKit
import SwiftData
import SwiftUI

/// What the task editor was opened for.
enum EditorRequest: Identifiable {
    case new(day: DayKey, startMinute: Int)
    case edit(PlannerTask)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let task): task.id.uuidString
        }
    }
}

struct PlannerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    @State private var day = DayKey(Date())
    @State private var today = DayKey(Date())
    @State private var editor: EditorRequest?

    private var isWide: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }

    var body: some View {
        NavigationStack {
            Group {
                if isWide {
                    HStack(spacing: 0) {
                        sidebar
                        Divider()
                        DayView(day: day, editor: $editor)
                    }
                } else {
                    VStack(spacing: 0) {
                        WeekStrip(selection: $day, today: today)
                        Divider()
                        DayView(day: day, editor: $editor)
                    }
                }
            }
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Today") { withAnimation { day = today } }
                        .disabled(day == today)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Task", systemImage: "plus") {
                        editor = .new(day: day, startMinute: context.suggestedStart(on: day))
                    }
                    .keyboardShortcut("n")
                }
            }
        }
        .sheet(item: $editor) { TaskEditor(request: $0) }
        .onChange(of: scenePhase) { refreshToday() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            refreshToday()
        }
    }

    private var sidebar: some View {
        VStack {
            DatePicker(
                "Day",
                selection: Binding(get: { day.date() }, set: { day = DayKey($0) }),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            // The selected day has white text, which the brand blue is too light for.
            .tint(Color(hex: "0077B6"))
            Spacer()
        }
        .padding()
        .frame(width: 320)
    }

    private var title: String {
        if day == today { return String(localized: "Today") }
        if day == today.adding(days: 1) { return String(localized: "Tomorrow") }
        if day == today.adding(days: -1) { return String(localized: "Yesterday") }
        return day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    /// Moves along at midnight, but only for someone who was looking at today.
    private func refreshToday() {
        let current = DayKey(Date())
        guard current != today else { return }
        if day == today { day = current }
        today = current
    }
}
