import DispliniKit
import SwiftData
import SwiftUI

/// The Calendar tab: a month with the selected day, a week, a day by the hour, or a list of what is coming.
struct CalendarView: View {
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.calendar) private var weekCalendar
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }, sort: \PlannerTask.createdAt)
    private var allTasks: [PlannerTask]
    @Trackers() private var trackers
    @AppStorage(Setting.showsTasksInCalendar) private var showsTasks = true
    @AppStorage(Setting.showsTrackersInCalendar) private var showsTrackers = true
    @AppStorage(Setting.calendarMode) private var mode = CalendarMode.month
    @Binding var editor: EditorRequest?
    let onOpenDay: () -> Void

    private var tasks: [PlannerTask] { showsTasks ? allTasks : [] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $mode) {
                    Text("Month").tag(CalendarMode.month)
                    Text("Week").tag(CalendarMode.week)
                    Text("Day").tag(CalendarMode.day)
                    Text("List").tag(CalendarMode.list)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 420)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .onChange(of: mode) { Haptics.play(.selection) }

                ZStack {
                    switch mode {
                    case .month: month.transition(.opacity)
                    case .week: week.transition(.opacity)
                    case .day: dayHours.transition(.opacity)
                    case .list: list.transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.smooth(duration: 0.25), value: mode)
            }
            .pageLook()
            .navigationTitle("Calendar")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if selection.day != selection.today {
                        Button("Today") { show(selection.today) }
                    }
                }
            }
        }
    }

    private func show(_ day: DayKey) {
        withAnimation(.smooth(duration: 0.25)) { selection.day = day }
    }

    private var month: some View {
        let days = selection.day.monthGrid(calendar: weekCalendar)
        let events = calendar.entries(on: days)
        return CardList {
            Section {
                header("Previous month", "Next month") { show(selection.day.adding(months: $0)) }
                // The stack keeps this one row, so what is below it stays in place.
                ZStack {
                    monthGrid(days: days, events: events)
                        // A new month fades in as a whole. Otherwise the days that both months show would fly around.
                        .id(days.first)
                        .transition(.opacity)
                }
            }
            .listRowSeparator(.hidden)
            calendarAccess
            agenda(on: selection.day, events: events[selection.day] ?? [], opensDay: true)
        }
        .clearsBottomBar()
    }

    private var week: some View {
        let days = selection.day.week(calendar: weekCalendar)
        let events = calendar.entries(on: days)
        return VStack(spacing: 0) {
            header("Previous week", "Next week") { show(selection.day.adding(days: $0 * 7)) }
                .padding(.horizontal)
            WeekGrid(
                days: days, today: selection.today, selected: selection.day,
                items: Dictionary(uniqueKeysWithValues: days.map { ($0, agendaItems(on: $0, events: events[$0] ?? [])) }),
                onSelectDay: { day in
                    selection.day = day
                    onOpenDay()
                },
                onEdit: { editor = .edit($0, day: $1) }
            )
            .id(days.first)
            .transition(.opacity)
        }
    }

    /// One day by the hour.
    private var dayHours: some View {
        let day = selection.day
        let items = agendaItems(on: day, events: calendar.entries(on: [day])[day] ?? [])
        return VStack(spacing: 0) {
            header("Previous day", "Next day") { show(day.adding(days: $0)) }.padding(.horizontal)
            WeekGrid(
                days: [day], today: selection.today, selected: day, items: [day: items],
                onSelectDay: { _ in onOpenDay() },
                onEdit: { editor = .edit($0, day: $1) }
            )
            .id(day)
            .transition(.opacity)
        }
    }

    /// The coming four weeks, without the empty days.
    private var list: some View {
        let days = (0..<28).map { selection.day.adding(days: $0) }
        let events = calendar.entries(on: days)
        let busyDays = days.filter { $0 == selection.day || !agendaItems(on: $0, events: events[$0] ?? []).isEmpty }
        return CardList {
            Section { header("Four weeks earlier", "Four weeks later") { show(selection.day.adding(days: $0 * 28)) } }
            calendarAccess
            ForEach(busyDays, id: \.self) { agenda(on: $0, events: events[$0] ?? [], opensDay: false) }
        }
        .clearsBottomBar()
    }

    private func header(
        _ previous: LocalizedStringKey, _ next: LocalizedStringKey, onMove: @escaping (Int) -> Void
    ) -> some View {
        HStack {
            DayPickerButton(day: Binding(get: { selection.day }, set: { show($0) }), today: selection.today) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    if let subtitle { Text(subtitle).font(.caption).foregroundStyle(Color.muted) }
                }
                .contentTransition(.opacity)
            }
            .accessibilityIdentifier("month")
            Spacer()
            Button(previous, systemImage: "chevron.left") { onMove(-1) }
            Button(next, systemImage: "chevron.right") { onMove(1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .tint(.primary)
    }

    private var title: String {
        switch mode {
        case .month, .week: selection.day.date().formatted(.dateTime.month(.wide).year())
        case .day, .list: selection.day.title(today: selection.today)
        }
    }

    /// The week's number, in the views where that says something.
    private var subtitle: LocalizedStringKey? {
        let number = weekCalendar.component(.weekOfYear, from: selection.day.date())
        switch mode {
        case .month, .list: return nil
        case .day: return "Week \(number)"
        case .week:
            let days = selection.day.week(calendar: weekCalendar).map { $0.date().formatted(.dateTime.day().month()) }
            return "Week \(number) · \(days[0]) – \(days[6])"
        }
    }

    private func monthGrid(days: [DayKey], events: [DayKey: [CalendarEntry]]) -> some View {
        let tasks = tasks, trackers = trackers
        // Not lazy: that guesses its height during a fade, and what is below it would jump.
        return Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                ForEach(days.prefix(7), id: \.self) { day in
                    Text(day.date().formatted(.dateTime.weekday(.short)))
                        .font(.caption2)
                        .foregroundStyle(Color.muted)
                        .accessibilityHidden(true)
                }
            }
            ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { week in
                GridRow {
                    ForEach(days[week..<min(week + 7, days.count)], id: \.self) { day in
                        let dayTasks = tasks.filter { $0.occurs(on: day) }
                        let dayEvents = events[day] ?? []
                        let items = showsTrackers ? trackers.items(on: day) : []
                        Button { show(day) } label: {
                            dayCell(day, dots: dots(tasks: dayTasks, events: dayEvents, items: items))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                        .accessibilityValue("\(dayTasks.count + dayEvents.count + items.count) planned")
                        .accessibilityAddTraits(day == selection.day ? .isSelected : [])
                    }
                }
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
        return VStack(spacing: 4) {
            Text(day.day, format: .number)
                .font(.body.weight(day == selection.today ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color("Page") : day.month == selection.day.month ? .primary : .muted)
                .frame(width: 32, height: 32)
                .background {
                    Circle().fill(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.clear))
                    Circle().strokeBorder(day == selection.today && !isSelected ? Color.brand : .clear, lineWidth: 2)
                }
            HStack(spacing: 4) {
                ForEach(Array(dots.prefix(3).enumerated()), id: \.offset) { _, color in
                    Circle().fill(color).frame(width: 4, height: 4)
                }
            }
            .frame(height: 4)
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

    /// All-day items come first, then everything by time.
    private func agendaItems(on day: DayKey, events: [CalendarEntry]) -> [AgendaItem] {
        let contents: [AgendaItem.Content] = events.map { .event($0) }
            + tasks.filter { $0.occurs(on: day) }.map { .task($0) }
            + (showsTrackers ? trackers.items(on: day) : []).map { .tracker($0) }
        return contents.map(AgendaItem.init).sorted { ($0.start ?? -1, $0.id) < ($1.start ?? -1, $1.id) }
    }

    private func agenda(on day: DayKey, events: [CalendarEntry], opensDay: Bool) -> some View {
        let items = agendaItems(on: day, events: events)
        return Section {
            if items.isEmpty {
                Text("Nothing planned").foregroundStyle(Color.muted)
            }
            ForEach(items) { item in
                switch item.content {
                case .event(let event): EventRow(event: event)
                case .task(let task): TaskRow(task: task, day: day, editor: $editor)
                case .tracker(let item): TrackerRow(item: item, day: day)
                }
            }
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            if opensDay {
                Button("Open Day Timeline", systemImage: "arrow.right", action: onOpenDay).tint(.primary)
            }
        } header: {
            Text(day.title(today: selection.today))
        }
    }
}

enum CalendarMode: String {
    case month, week, day, list
}
