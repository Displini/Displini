import DispliniKit
import SwiftData
import SwiftUI

/// The To Do tab: one day at a time.
struct PlannerView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @Binding var editor: EditorRequest?

    private var isWide: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }

    var body: some View {
        @Bindable var selection = selection
        NavigationStack {
            Group {
                if isWide {
                    HStack(spacing: 0) {
                        sidebar
                        Divider()
                        DayView(day: selection.day, editor: $editor)
                    }
                } else {
                    VStack(spacing: 0) {
                        WeekStrip(selection: $selection.day, today: selection.today)
                        Divider()
                        DayView(day: selection.day, editor: $editor)
                    }
                }
            }
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Today") { withAnimation { selection.day = selection.today } }
                        .disabled(selection.day == selection.today)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Task", systemImage: "plus") {
                        editor = .newTask(day: selection.day, startMinute: context.suggestedStart(on: selection.day))
                    }
                    .keyboardShortcut("n")
                }
            }
        }
    }

    private var sidebar: some View {
        VStack {
            DatePicker(
                "Day",
                selection: Binding(get: { selection.day.date() }, set: { selection.day = DayKey($0) }),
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
        let day = selection.day, today = selection.today
        if day == today { return String(localized: "Today") }
        if day == today.adding(days: 1) { return String(localized: "Tomorrow") }
        if day == today.adding(days: -1) { return String(localized: "Yesterday") }
        return day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
