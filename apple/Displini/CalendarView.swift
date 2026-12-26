import DispliniKit
import SwiftData
import SwiftUI

/// The Calendar tab: a month, and what is on the selected day.
struct CalendarView: View {
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.calendar) private var weekCalendar
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }, sort: \PlannerTask.createdAt)
    private var allTasks: [PlannerTask]
    @Trackers() private var trackers
    @AppStorage(Setting.showsTasksInCalendar) private var showsTasks = true
    @AppStorage(Setting.showsTrackersInCalendar) private var showsTrackers = true
    @Binding var editor: EditorRequest?
    let onOpenDay: () -> Void

    private var tasks: [PlannerTask] { showsTasks ? allTasks : [] }

    var body: some View {
        let days = selection.day.monthGrid(calendar: weekCalendar)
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
            .clearsBottomBar()
            .navigationTitle("Calendar")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if selection.day != selection.today {
                        Button("Today") { selection.day = selection.today }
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
        let tasks = tasks, trackers = trackers
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
            // Not identified by day, because the grid would then drop the first week as a duplicate.
            ForEach(Array(days.prefix(7).enumerated()), id: \.offset) { _, day in
                Text(day.date().formatted(.dateTime.weekday(.short)))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            ForEach(days, id: \.self) { day in
                let dayTasks = tasks.filter { $0.occurs(on: day) }
                let dayEvents = events[day] ?? []
                let items = showsTrackers ? trackers.items(on: day) : []
                Button { selection.day = day } label: {
                    dayCell(day, dots: dots(tasks: dayTasks, events: dayEvents, items: items))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                .accessibilityValue("\(dayTasks.count + dayEvents.count + items.count) planned")
                .accessibilityAddTraits(day == selection.day ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// One for each task and event, and one for each tracker.
    private func dots(tasks: [PlannerTask], events: [CalendarEntry], items: [TrackerItem]) -> [Color] {
        let features = Feature.allCases.filter { feature in items.contains { $0.feature == feature } }
        return tasks.map { Color(hex: $0.colorHex) } + events.map(\.color) + features.map(\.color)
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
            + dayTasks.map { AgendaItem(start: $0.startMinute ?? -1, content: .task($0)) }
            + (showsTrackers ? trackers.items(on: day) : [])
                .map { AgendaItem(start: $0.start ?? -1, content: .tracker($0)) })
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }

        return Section {
            if items.isEmpty {
                Text("Nothing planned").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                switch item.content {
                case .event(let event): EventRow(event: event)
                case .task(let task): TaskRow(task: task, day: day, editor: $editor)
                case .tracker(let item): TrackerRow(item: item, day: day)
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
        case tracker(TrackerItem)
    }

    let start: Int
    let content: Content

    var id: String {
        switch content {
        case .event(let event): event.id
        case .task(let task): task.id.uuidString
        case .tracker(let item): item.id
        }
    }
}
