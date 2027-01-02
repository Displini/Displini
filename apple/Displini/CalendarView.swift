import DispliniKit
import SwiftData
import SwiftUI

/// The Calendar tab: a list of what is coming, a day, three days or a week by the hour, or a month that fills the page.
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
    @AppStorage(Setting.showsMoonInCalendar) private var showsMoon = true
    @AppStorage(Setting.acceptedClashes) private var acceptedClashes = ""
    @AppStorage(Setting.calendarMode) private var mode = CalendarMode.month
    @State private var shownMonth = ShownMonth(DayKey(Date()))
    /// How far the list goes.
    @State private var listWeeks = 4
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
                header
                ViewSwitch(selection: $mode, options: [
                    .init(choice: .list, title: "List"), .init(choice: .day, title: "Day"),
                    .init(choice: .threeDays, title: "3 Days"), .init(choice: .week, title: "Week"),
                    .init(choice: .month, title: "Month"),
                ])
                .frame(maxWidth: 480)
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 4)

                views
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottom) {
                        HStack(spacing: 12) {
                            arrow(forward: false)
                            BackToToday(isAway: isAway, isPast: selection.day < selection.today, showsArrow: !hasArrows) {
                                show(selection.today)
                            }
                            arrow(forward: true)
                        }
                    }
            }
            .pageLook()
            .environment(\.hasQuietIcons, true)
            .navigationTitle("Calendar")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // The header has the bar's buttons, next to a larger title.
            .toolbar(.hidden, for: .navigationBar)
            #else
            .featuresMenu()
            .toolbar { ToolbarItemGroup(placement: .primaryAction) { actions } }
            #endif
        }
        .onChange(of: selection.day) { listWeeks = 4 }
        .sheet(isPresented: $showsCalendars) { CalendarsSheet() }
        .eventSheet($openedEvent)
    }

    /// On iPhone and iPad a swipe goes to the next view. On a Mac the picked one fades in.
    @ViewBuilder
    private var views: some View {
        #if os(iOS)
        CalendarViews(mode: $mode) { view(for: $0) }
        #else
        ZStack { view(for: mode).id(mode).transition(.opacity) }
            .animation(.move, value: mode)
        #endif
    }

    @ViewBuilder
    private func view(for mode: CalendarMode) -> some View {
        switch mode {
        case .month: month
        case .week: week
        case .threeDays: threeDays
        case .day: dayHours
        case .list: list
        }
    }

    /// Whether the arrows to the next and previous page lie at the bottom. A Mac has them beside the title, and the
    /// month and the list scroll on.
    private var hasArrows: Bool {
        #if os(iOS)
        mode == .day || mode == .threeDays || mode == .week
        #else
        false
        #endif
    }

    @ViewBuilder
    private func arrow(forward: Bool) -> some View {
        if hasArrows, let step {
            Button(forward ? "Next" : "Previous", systemImage: forward ? "chevron.right" : "chevron.left") {
                show(step.moving(selection.day, by: forward ? 1 : -1))
            }
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.semibold))
            .frame(width: 44, height: 44)
            .background { SoftSurface(shape: .circle) }
            .contentShape(.circle)
            .buttonStyle(.press)
            .padding(.bottom, 12)
            .clearsBottomBar()
            .transition(.opacity)
        }
    }

    /// Whether today is not on the page.
    private var isAway: Bool {
        guard let step else { return selection.day != selection.today }
        if step == .threeDays { return !(0..<3).contains(selection.today.ordinal - selection.day.ordinal) }
        return step.pages(from: selection.today, to: selection.day, calendar: weekCalendar) != 0
    }

    /// How far the arrows go. The list has no pages.
    private var step: CalendarStep? {
        switch mode {
        case .month: .month
        case .week: .week
        case .threeDays: .threeDays
        case .day: .day
        case .list: nil
        }
    }

    @ViewBuilder
    private var actions: some View {
        SearchButton()
        Button("Calendar settings", systemImage: "slider.horizontal.3") {
            Haptics.play(.tap)
            showsCalendars = true
        }
        .tint(.primary)
        .accessibilityIdentifier("calendarsButton")
    }

    @ViewBuilder
    private var header: some View {
        #if os(iOS)
        PageHeader(sideWidth: 108) { titleButton } actions: { actions }
        #else
        HStack {
            if let step {
                Button("Previous", systemImage: "chevron.left") { show(step.moving(selection.day, by: -1)) }
            }
            Spacer()
            titleButton
            Spacer()
            if let step {
                Button("Next", systemImage: "chevron.right") { show(step.moving(selection.day, by: 1)) }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(RoomyButtonStyle())
        .padding(.horizontal)
        .padding(.top, 8)
        #endif
    }

    /// Opens a calendar to pick a day. VoiceOver turns the page with a swipe up or down.
    private var titleButton: some View {
        DayPickerButton(day: Binding(get: { selection.day }, set: { show($0) }), today: selection.today, showsArrow: false) {
            if mode == .month {
                MonthTitle(shown: shownMonth)
            } else {
                PageTitle(title: title, subtitle: subtitle, showsArrow: true)
            }
        }
        .accessibilityAdjustableAction { direction in
            guard let step else { return }
            show(step.moving(selection.day, by: direction == .increment ? 1 : -1))
        }
        .accessibilityIdentifier("calendarTitle")
    }

    /// The page on screen. A new one fades in, because a swipe goes to the next view.
    private func pages<Page: View>(_ step: CalendarStep, @ViewBuilder page: (DayKey) -> Page) -> some View {
        ZStack {
            page(selection.day)
                .id(step.pages(from: selection.today, to: selection.day, calendar: weekCalendar) ?? selection.day.ordinal)
                .transition(.opacity)
        }
    }

    private func show(_ day: DayKey) {
        withAnimation(.move) { selection.day = day }
    }

    private var month: some View {
        VStack(spacing: 0) {
            if calendar.access == .notAsked {
                Button("Connect Calendars", systemImage: "link") { calendar.connect() }
                    .buttonStyle(.quiet)
                    .padding(.vertical, 8)
            }
            monthPage.clearsBottomBar()
        }
    }

    private var monthPage: some View {
        let tasks = TaskIndex(self.tasks)
        return MonthPage(
            selection: Bindable(selection).day, today: selection.today, shown: shownMonth,
            source: MonthSource { days in
                let events = calendar.entries(on: days)
                return days.map { day in
                    let onDay = events[day] ?? []
                    let items = agendaItems(on: day, events: onDay, tasks: tasks)
                    // Trackers come back every day, so their names would fill the month.
                    return DayMarks(
                        items: items.filter { $0.feature == nil }, count: items.count,
                        clashes: !clashes(on: day, events: onDay).isEmpty
                    )
                }
            },
            showsMoon: showsMoon
        ) { day in
            let events = calendar.entries(on: day)
            openDay(
                day, items: agendaItems(on: day, events: events, tasks: tasks), clashes: clashes(on: day, events: events)
            )
        }
    }

    /// What is on a day that was opened in the month.
    private func openDay(_ day: DayKey, items: [AgendaItem], clashes: [DayClash]) -> some View {
        let special = specialDay(in: items), rows = items.filter { $0.id != special?.id }
        return VStack(alignment: .leading, spacing: 0) {
            heading(of: day, special: special)
            ClashNotice(clashes: clashes)
            if items.isEmpty {
                Text("Nothing planned").foregroundStyle(Color.muted).padding(.vertical, 12)
            }
            ForEach(rows, id: \.id) { item in
                if item.id != rows.first?.id { Divider() }
                row(item, on: day).padding(.vertical, 4).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var week: some View {
        let tasks = TaskIndex(self.tasks)
        return pages(.week) { columns($0.week(calendar: weekCalendar), selected: $0, tasks: tasks) }
    }

    /// The selected day and the two after it.
    private var threeDays: some View {
        let tasks = TaskIndex(self.tasks)
        return pages(.threeDays) { first in
            columns((0..<3).map { first.adding(days: $0) }, selected: first, tasks: tasks)
        }
    }

    private func columns(_ days: [DayKey], selected: DayKey, tasks: TaskIndex) -> some View {
        let events = calendar.entries(on: days)
        return WeekGrid(
            days: days, today: selection.today, selected: selected,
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
    }

    /// One day by the hour, below the days of its week.
    private var dayHours: some View {
        let tasks = TaskIndex(self.tasks)
        return VStack(spacing: 0) {
            #if os(iOS)
            // Gives the row its height, because pages take all there is.
            DaysOfWeek(day: selection.day, today: selection.today, colors: { _ in [] }, onPick: { _ in })
                .hidden()
                .accessibilityHidden(true)
                .overlay {
                    // A swipe over it goes to the next week.
                    CalendarPager(selection: Bindable(selection).day, step: .week) { daysOfWeek(around: $0, tasks: tasks) }
                }
            #else
            pages(.week) { daysOfWeek(around: $0, tasks: tasks) }
            #endif
            pages(.day) { columns([$0], selected: $0, tasks: tasks) }
        }
    }

    private func daysOfWeek(around day: DayKey, tasks: TaskIndex) -> some View {
        let events = calendar.entries(on: day.week(calendar: weekCalendar))
        return DaysOfWeek(day: day, today: selection.today, colors: { day in
            agendaItems(on: day, events: events[day] ?? [], tasks: tasks).filter { $0.feature == nil }.map(\.color)
        }, onPick: { day in
            Haptics.play(.selection)
            show(day)
        })
    }

    /// The coming weeks, without the empty days.
    private var list: some View {
        let days = (0..<listWeeks * 7).map { selection.day.adding(days: $0) }, tasks = TaskIndex(self.tasks)
        let events = calendar.entries(on: days)
        let agendas = days.map { (day: $0, items: agendaItems(on: $0, events: events[$0] ?? [], tasks: tasks)) }
            .filter { $0.day == selection.day || !$0.items.isEmpty }
        return CardList {
            calendarAccess
            ForEach(agendas, id: \.day) {
                agenda(
                    on: $0.day, items: $0.items, clashes: clashes(on: $0.day, events: events[$0.day] ?? [])
                )
            }
            Section {
                Button("Show Later Days", systemImage: "chevron.down") {
                    Haptics.play(.tap)
                    withAnimation(.move) { listWeeks += 4 }
                }
                .tint(.primary)
            }
        }
        .contentMargins(.top, 12, for: .scrollContent)
        // Room for the button that goes back to today.
        .contentMargins(.bottom, isAway ? 64 : 16, for: .scrollContent)
        .clearsBottomBar()
    }

    private var title: String {
        switch mode {
        case .month, .week, .threeDays, .list: selection.day.date().formatted(.dateTime.month(.wide))
        case .day: selection.day.date().formatted(.dateTime.weekday(.wide))
        }
    }

    /// The year, and the week's number in the views where that says something.
    private var subtitle: String {
        let number = weekCalendar.component(.weekOfYear, from: selection.day.date())
        switch mode {
        case .month, .list:
            return selection.day.date().formatted(.dateTime.year())
        case .day:
            let date = selection.day.date().formatted(.dateTime.day().month(.wide).year())
            return String(localized: "\(date) · Week \(number)")
        case .threeDays:
            return String(localized: "Week \(number) · \(span(selection.day, selection.day.adding(days: 2)))")
        case .week:
            let days = selection.day.week(calendar: weekCalendar)
            return String(localized: "Week \(number) · \(span(days[0], days[6]))")
        }
    }

    private func span(_ first: DayKey, _ last: DayKey) -> String {
        [first, last].map { $0.date().formatted(.dateTime.day().month()) }.joined(separator: " – ")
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
        on day: DayKey, items: [AgendaItem], clashes: [DayClash]
    ) -> some View {
        let special = specialDay(in: items)
        return Section {
            ClashNotice(clashes: clashes)
            if items.isEmpty {
                Text("Nothing planned").foregroundStyle(Color.muted)
            }
            ForEach(items.filter { $0.id != special?.id }) { row($0, on: day) }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        } header: {
            heading(of: day, special: special)
        }
    }

    /// A birthday or holiday, which stands next to the day's name. Anything else gets a row.
    private func specialDay(in items: [AgendaItem]) -> AgendaItem? {
        items.first { if case .event(let event) = $0.content { event.isAllDay && event.special != nil } else { false } }
    }

    private func heading(of day: DayKey, special: AgendaItem?) -> some View {
        HStack(spacing: 12) {
            DayHeading(day: day, today: selection.today).layoutPriority(1)
            Spacer(minLength: 0)
            if let special, case .event(let event) = special.content {
                Button { openedEvent = event } label: { WholeDayPill(item: special, isDone: false) }
                    .buttonStyle(.press)
                    .textCase(nil)
            }
        }
    }

    @ViewBuilder
    private func row(_ item: AgendaItem, on day: DayKey) -> some View {
        switch item.content {
        case .event(let event):
            Button { openedEvent = event } label: { AgendaEventRow(event: event) }.buttonStyle(.plain)
        case .task(let task): TaskRow(task: task, day: day, editor: $editor)
        case .tracker(let item): TrackerListRow(item: item, day: day)
        }
    }
}

/// Something from a tracker in the list. A swipe there turns the page, so Edit is in a menu, as for a task.
private struct TrackerListRow: View {
    let item: TrackerItem
    let day: DayKey
    @State private var opensFeature = false

    var body: some View {
        TrackerRow(item: item, day: day)
            // Like the tasks in the same list.
            .environment(\.hasCheckCircle, true)
            .contextMenu { Button("Edit", systemImage: "pencil") { opensFeature = true } }
            .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature) }
    }
}

/// The month on the page. Apart from the rest, because it changes while the page scrolls.
private struct MonthTitle: View {
    let shown: ShownMonth

    var body: some View {
        let date = shown.first.date()
        PageTitle(
            title: date.formatted(.dateTime.month(.wide)), subtitle: date.formatted(.dateTime.year()), showsArrow: true
        )
    }
}

/// An event in the list, with its times in front and a line in the color of its calendar.
private struct AgendaEventRow: View {
    @ScaledMetric(relativeTo: .footnote) private var timeWidth = 48.0
    let event: CalendarEntry

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if event.isAllDay {
                    Text("All day").fontWeight(.semibold)
                } else {
                    Text(TimeText.clock(event.start)).fontWeight(.semibold)
                    Text(TimeText.clock(event.end % Timeline.minutesPerDay)).foregroundStyle(Color.muted)
                }
            }
            .font(.footnote)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(width: timeWidth, alignment: .leading)
            Capsule().fill(event.color).frame(width: 4).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.emoji.map { "\($0) \(event.title)" } ?? event.title).font(.headline)
                Text(event.calendarName).font(.caption).foregroundStyle(Color.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .padding(.vertical, 2)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The days of a week, with the picked one filled and a dot in the color of what is on each day.
private struct DaysOfWeek: View {
    @Environment(\.calendar) private var calendar
    let day: DayKey
    let today: DayKey
    let colors: (DayKey) -> [Color]
    let onPick: (DayKey) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(day.week(calendar: calendar), id: \.self) { item in
                let colors = colors(item)
                Button { onPick(item) } label: { label(item, colors: colors) }
                    .buttonStyle(.press)
                    .accessibilityLabel(item.date().formatted(date: .complete, time: .omitted))
                    .accessibilityValue("\(colors.count) planned")
                    .accessibilityAddTraits(item == day ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func label(_ item: DayKey, colors: [Color]) -> some View {
        let isPicked = item == day
        return VStack(spacing: 4) {
            Text(item.date().formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(isPicked ? .semibold : .regular))
                .foregroundStyle(isPicked ? .primary : Color.muted)
            Text(item.day, format: .number)
                .font(.body.weight(isPicked ? .bold : item == today ? .semibold : .regular))
                .foregroundStyle(isPicked ? Color.onBrand : item == today ? Color.brandText : .primary)
                .frame(width: 34, height: 34)
                .background(isPicked ? Color.brand : .clear, in: .circle)
            HStack(spacing: 3) {
                ForEach(Array(colors.prefix(3).enumerated()), id: \.offset) { Circle().fill($0.element).frame(width: 5, height: 5) }
            }
            .frame(height: 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}

/// Something that takes the whole day, in its own color.
struct WholeDayPill: View {
    let item: AgendaItem
    let isDone: Bool

    var body: some View {
        HStack(spacing: 4) {
            if isDone { Image(systemName: "checkmark").accessibilityHidden(true) }
            Text(item.emoji.isEmpty ? item.title : "\(item.emoji) \(item.title)").strikethrough(isDone).lineLimit(1)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(isDone ? Color.muted : item.color.readable)
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(SoftTint(color: item.color, isFaint: isDone), in: .capsule)
        // Easy to hit, although it looks lower.
        .padding(.vertical, 7)
        .contentShape(.rect)
        .accessibilityElement()
        .accessibilityLabel(item.title)
        .accessibilityValue(isDone ? Text("Done") : Text(verbatim: ""))
    }
}

enum CalendarMode: String {
    case month, week, threeDays, day, list

    /// From left to right.
    static let inOrder: [CalendarMode] = [.list, .day, .threeDays, .week, .month]
}
