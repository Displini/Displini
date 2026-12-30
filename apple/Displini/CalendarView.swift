import DispliniKit
import SwiftData
import SwiftUI

/// The Calendar tab: a list of what is coming, a day, three days or a week by the hour, or a month with the selected day.
struct CalendarView: View {
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.calendar) private var weekCalendar
    @Query(filter: #Predicate<PlannerTask> { $0.dayString != "" }, sort: \PlannerTask.createdAt)
    private var allTasks: [PlannerTask]
    @Query private var taskCalendars: [TaskCalendar]
    @Trackers() private var trackers
    @State private var showsCalendars = false
    @AppStorage(Setting.showsTasksInCalendar) private var showsTasks = true
    @AppStorage(Setting.showsTrackersInCalendar) private var showsTrackers = true
    @AppStorage(Setting.acceptedClashes) private var acceptedClashes = ""
    @AppStorage(Setting.calendarMode) private var mode = CalendarMode.month
    @State private var isSearching = false
    @State private var openedEvent: CalendarEntry?
    @Binding var editor: EditorRequest?
    let onOpenDay: () -> Void

    private var tasks: [PlannerTask] {
        guard showsTasks else { return [] }
        let hidden = Set(taskCalendars.filter(\.isHidden).map(\.id))
        guard !hidden.isEmpty else { return allTasks }
        return allTasks.filter { task in !(task.calendarID.map(hidden.contains) ?? false) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $mode) {
                    Text("List").tag(CalendarMode.list)
                    Text("Day").tag(CalendarMode.day)
                    Text("3 Days").tag(CalendarMode.threeDays)
                    Text("Week").tag(CalendarMode.week)
                    Text("Month").tag(CalendarMode.month)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 480)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .onChange(of: mode) { Haptics.play(.selection) }

                ZStack {
                    switch mode {
                    case .month: month.transition(.opacity)
                    case .week: week.transition(.opacity)
                    case .threeDays: threeDays.transition(.opacity)
                    case .day: dayHours.transition(.opacity)
                    case .list: list.transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.move, value: mode)
            }
            .pageLook()
            .navigationTitle("Calendar")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Search", systemImage: "magnifyingglass") {
                        Haptics.play(.tap)
                        isSearching = true
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("searchCalendar")
                }
                ToolbarItem(placement: .primaryAction) {
                    if selection.day != selection.today {
                        Button("Today") { show(selection.today) }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Calendars", systemImage: "calendar.badge.plus") {
                        Haptics.play(.tap)
                        showsCalendars = true
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("calendarsButton")
                }
            }
        }
        .sheet(isPresented: $showsCalendars) { CalendarsSheet() }
        .eventSheet($openedEvent)
        .sheet(isPresented: $isSearching) {
            CalendarSearch(tasks: tasks, today: selection.today, onOpen: show)
        }
    }

    private func show(_ day: DayKey) {
        withAnimation(.move) { selection.day = day }
    }

    private var month: some View {
        let days = selection.day.monthGrid(calendar: weekCalendar), tasks = TaskIndex(tasks)
        let events = calendar.entries(on: days)
        return CardList {
            Section {
                header("Previous month", "Next month") { show(selection.day.adding(months: $0)) }
                // The stack keeps this one row, so what is below it stays in place.
                ZStack {
                    monthGrid(days: days, events: events, tasks: tasks)
                        // A new month fades in as a whole. Otherwise the days that both months show would fly around.
                        .id(days.first)
                        .transition(.opacity)
                }
            }
            .listRowSeparator(.hidden)
            calendarAccess
            agenda(
                on: selection.day, opensDay: true,
                items: agendaItems(on: selection.day, events: events[selection.day] ?? [], tasks: tasks),
                clashes: clashes(on: selection.day, events: events[selection.day] ?? [])
            )
        }
        .clearsBottomBar()
    }

    private var week: some View {
        columns(
            selection.day.week(calendar: weekCalendar), header: header("Previous week", "Next week") {
                show(selection.day.adding(days: $0 * 7))
            }
        )
    }

    /// The selected day and the two after it.
    private var threeDays: some View {
        columns(
            (0..<3).map { selection.day.adding(days: $0) }, header: header("Three days earlier", "Three days later") {
                show(selection.day.adding(days: $0 * 3))
            }
        )
    }

    private func columns(_ days: [DayKey], header: some View) -> some View {
        let tasks = TaskIndex(tasks)
        let events = calendar.entries(on: days)
        return VStack(spacing: 0) {
            header
                .padding(.horizontal)
            WeekGrid(
                days: days, today: selection.today, selected: selection.day,
                items: Dictionary(uniqueKeysWithValues: days.map {
                    ($0, agendaItems(on: $0, events: events[$0] ?? [], tasks: tasks))
                }),
                clashes: days.flatMap { clashes(on: $0, events: events[$0] ?? []) },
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
        let events = calendar.entries(on: day)
        let items = agendaItems(on: day, events: events, tasks: TaskIndex(tasks))
        return VStack(spacing: 0) {
            header("Previous day", "Next day") { show(day.adding(days: $0)) }.padding(.horizontal)
            WeekGrid(
                days: [day], today: selection.today, selected: day, items: [day: items],
                clashes: clashes(on: day, events: events),
                onSelectDay: { _ in onOpenDay() },
                onEdit: { editor = .edit($0, day: $1) }
            )
            .id(day)
            .transition(.opacity)
        }
    }

    /// The coming four weeks, without the empty days.
    private var list: some View {
        let days = (0..<28).map { selection.day.adding(days: $0) }, tasks = TaskIndex(tasks)
        let events = calendar.entries(on: days)
        let agendas = days.map { (day: $0, items: agendaItems(on: $0, events: events[$0] ?? [], tasks: tasks)) }
            .filter { $0.day == selection.day || !$0.items.isEmpty }
        return CardList {
            Section { header("Four weeks earlier", "Four weeks later") { show(selection.day.adding(days: $0 * 28)) } }
            calendarAccess
            ForEach(agendas, id: \.day) {
                agenda(
                    on: $0.day, opensDay: false, items: $0.items, clashes: clashes(on: $0.day, events: events[$0.day] ?? [])
                )
            }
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
                .contentTransition(.identity)
            }
            .accessibilityIdentifier("month")
            Spacer()
            Button(previous, systemImage: "chevron.left") { onMove(-1) }
            Button(next, systemImage: "chevron.right") { onMove(1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(RoomyButtonStyle())
        // The month and year stay readable between the arrows.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var title: String {
        switch mode {
        case .month, .week, .threeDays: selection.day.date().formatted(.dateTime.month(.wide).year())
        case .day, .list: selection.day.title(today: selection.today)
        }
    }

    /// The week's number, in the views where that says something.
    private var subtitle: LocalizedStringKey? {
        let number = weekCalendar.component(.weekOfYear, from: selection.day.date())
        switch mode {
        case .month, .list: return nil
        case .day: return "Week \(number)"
        case .threeDays:
            let last = selection.day.adding(days: 2).date().formatted(.dateTime.day().month())
            return "Week \(number) · \(selection.day.date().formatted(.dateTime.day().month())) – \(last)"
        case .week:
            let days = selection.day.week(calendar: weekCalendar).map { $0.date().formatted(.dateTime.day().month()) }
            return "Week \(number) · \(days[0]) – \(days[6])"
        }
    }

    private func monthGrid(days: [DayKey], events: [DayKey: [CalendarEntry]], tasks: TaskIndex) -> some View {
        MonthGrid(days: days, selected: selection.day, today: selection.today, onSelect: show) { day in
            let items = agendaItems(on: day, events: events[day] ?? [], tasks: tasks)
            let used = Set(items.compactMap(\.feature))
            return DayMarks(
                items: items.filter { $0.feature == nil }, dots: Feature.allCases.filter(used.contains).map(\.color),
                count: items.count, clashes: !clashes(on: day, events: events[day] ?? []).isEmpty
            )
        }
    }

    @ViewBuilder
    private var calendarAccess: some View {
        switch calendar.access {
        case .granted:
            EmptyView()
        case .notAsked:
            Section {
                Button("Connect Calendars", systemImage: "link") { calendar.connect() }
                    .tint(.primary)
            } footer: {
                Text("Displini shows your events, and only adds or changes one when you do.")
            }
        case .refused:
            Section {} footer: {
                Text("To see your calendar events here, allow Displini full access to Calendars in Settings, under Privacy.")
            }
        }
    }

    /// All-day items come first, then everything by time.
    private func agendaItems(on day: DayKey, events: [CalendarEntry], tasks: TaskIndex) -> [AgendaItem] {
        let contents: [AgendaItem.Content] = events.map { .event($0) }
            + tasks.on(day).map { .task($0) }
            + (showsTrackers ? trackers.items(on: day) : []).map { .tracker($0) }
        return contents.map(AgendaItem.init).sorted { ($0.start ?? -1, $0.id) < ($1.start ?? -1, $1.id) }
    }

    /// Also with tasks and trackers that this page hides, because the person still has to be there.
    private func clashes(on day: DayKey, events: [CalendarEntry]) -> [DayClash] {
        guard day >= selection.today else { return [] }
        let items = events.map { AgendaItem(.event($0)) }
            + allTasks.filter { $0.occurs(on: day) }.map { AgendaItem(.task($0)) }
            + trackers.items(on: day).map { AgendaItem(.tracker($0)) }
        return ClashFinder.find(on: day, among: items, sleep: trackers.sleepPlan(on: day), accepted: acceptedClashes)
    }

    private func agenda(
        on day: DayKey, opensDay: Bool, items: [AgendaItem], clashes: [DayClash]
    ) -> some View {
        Section {
            ClashNotice(clashes: clashes)
            if items.isEmpty {
                Text("Nothing planned").foregroundStyle(Color.muted)
            }
            ForEach(items) { item in
                switch item.content {
                case .event(let event):
                    Button { openedEvent = event } label: { EventRow(event: event).contentShape(.rect) }
                        .buttonStyle(.plain)
                case .task(let task): TaskRow(task: task, day: day, editor: $editor)
                case .tracker(let item): TrackerRow(item: item, day: day)
                }
            }
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            if opensDay {
                Button("Open Day Timeline", systemImage: "arrow.right", action: onOpenDay).tint(.primary)
            }
        } header: {
            if opensDay { Text(day.title(today: selection.today)) } else { listHeading(day) }
        }
    }

    /// A big day number, with how far away the day is.
    private func listHeading(_ day: DayKey) -> some View {
        let date = day.date()
        let away = day.ordinal - selection.today.ordinal
        let relative = RelativeDateTimeFormatter()
        relative.dateTimeStyle = .named
        let distance = relative.localizedString(from: DateComponents(day: away))
        return HStack(spacing: 12) {
            Text(day.day, format: .number)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(away == 0 ? Color.brandText : .primary)
            VStack(alignment: .leading, spacing: 0) {
                Text(date.formatted(.dateTime.weekday(.wide))).font(.headline).foregroundStyle(.primary)
                Text("\(date.formatted(.dateTime.month(.wide).year())) · Week \(weekCalendar.component(.weekOfYear, from: date)) · \(distance)")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }
}

enum CalendarMode: String {
    case month, week, threeDays, day, list
}
