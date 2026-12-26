import DispliniKit
import SwiftData
import SwiftUI

/// The Calendar tab: a month, and what is on the selected day.
struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }, sort: \PlannerTask.createdAt)
    private var tasks: [PlannerTask]
    @Binding var editor: EditorRequest?
    let onOpenDay: () -> Void

    var body: some View {
        let days = selection.day.monthGrid()
        let events = calendar.entries(on: days)

        NavigationStack {
            List {
                Section {
                    monthHeader
                    monthGrid(days: days, events: events)
                }
                .listRowSeparator(.hidden)
                calendarAccess
                agenda(events: events[selection.day] ?? [])
            }
            .navigationTitle("Calendar")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Today") { selection.day = selection.today }
                        .disabled(selection.day == selection.today)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Task", systemImage: "plus") {
                        editor = .newTask(day: selection.day, startMinute: context.suggestedStart(on: selection.day))
                    }
                }
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            Text(selection.day.date().formatted(.dateTime.month(.wide).year())).font(.title3.bold())
                .accessibilityIdentifier("month")
            Spacer()
            Button("Previous month", systemImage: "chevron.left") { selection.day = selection.day.adding(months: -1) }
            Button("Next month", systemImage: "chevron.right") { selection.day = selection.day.adding(months: 1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .tint(.primary)
    }

    private func monthGrid(days: [DayKey], events: [DayKey: [CalendarEntry]]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
            ForEach(days.prefix(7), id: \.self) { day in
                Text(day.date().formatted(.dateTime.weekday(.short)))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            ForEach(days, id: \.self) { day in
                let dayTasks = tasks.filter { $0.occurs(on: day) }
                let dayEvents = events[day] ?? []
                Button { selection.day = day } label: {
                    dayCell(day, dots: dayTasks.map { Color(hex: $0.colorHex) } + dayEvents.map(\.color))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                .accessibilityValue("\(dayTasks.count + dayEvents.count) planned")
                .accessibilityAddTraits(day == selection.day ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func dayCell(_ day: DayKey, dots: [Color]) -> some View {
        let isSelected = day == selection.day
        return VStack(spacing: 3) {
            Text(day.day, format: .number)
                .font(.body.weight(day == selection.today ? .bold : .regular))
                .foregroundStyle(isSelected ? Color.black : Color.primary)
                .opacity(day.month == selection.day.month ? 1 : 0.35)
                .frame(width: 34, height: 34)
                .background {
                    Circle().fill(isSelected ? Color.accentColor : .clear)
                    Circle().strokeBorder(day == selection.today ? Color.accentColor : .clear, lineWidth: 2)
                }
            HStack(spacing: 2) {
                ForEach(Array(dots.prefix(3).enumerated()), id: \.offset) { _, color in
                    Circle().fill(color).frame(width: 5, height: 5)
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var calendarAccess: some View {
        switch calendar.access {
        case .granted:
            EmptyView()
        case .notAsked:
            Section {
                Button("Show my Apple Calendar events", systemImage: "calendar.badge.plus") { calendar.connect() }
                    .tint(.primary)
            } footer: {
                Text("Displini only reads your events. It never changes them.")
            }
        case .refused:
            Section {} footer: {
                Text("To see your calendar events here, allow Displini full access to Calendars in Settings, under Privacy.")
            }
        }
    }

    private func agenda(events: [CalendarEntry]) -> some View {
        let day = selection.day
        let dayTasks = tasks.filter { $0.occurs(on: day) }
        // All-day items come first, then everything by time.
        let items = (events.map { AgendaItem(start: $0.isAllDay ? -1 : $0.start, content: .event($0)) }
            + dayTasks.map { AgendaItem(start: $0.startMinute ?? -1, content: .task($0)) })
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }

        return Section {
            if items.isEmpty {
                Text("Nothing planned").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                switch item.content {
                case .event(let event): EventRow(event: event, progress: 0, height: 52)
                case .task(let task): TaskRow(task: task, day: day, editor: $editor)
                }
            }
            Button("Open Day Timeline", systemImage: "arrow.right", action: onOpenDay).tint(.primary)
        } header: {
            Text(day.date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
        }
    }
}

private struct AgendaItem: Identifiable {
    enum Content {
        case event(CalendarEntry)
        case task(PlannerTask)
    }

    let start: Int
    let content: Content

    var id: String {
        switch content {
        case .event(let event): event.id
        case .task(let task): task.id.uuidString
        }
    }
}
