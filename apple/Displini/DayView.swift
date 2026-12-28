import DispliniKit
import SwiftData
import SwiftUI

/// The timeline of one day, with tasks and calendar events.
struct DayView: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @AppStorage(SleepTimes.isOnKey) private var showsSleep = true
    @AppStorage(Setting.confetti) private var usesConfetti = true
    @AppStorage(Setting.scrollsToNow) private var scrollsToNow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Trackers() private var trackers
    @Query private var candidates: [PlannerTask]
    @Binding private var editor: EditorRequest?
    @State private var editsSleep = false
    @State private var celebrates = false
    @State private var drag = TaskDrag()
    private let day: DayKey

    init(day: DayKey, editor: Binding<EditorRequest?>) {
        self.day = day
        _editor = editor
        let key = day.string
        _candidates = Query(
            filter: #Predicate<PlannerTask> { $0.dayString == key || $0.repeatRaw != nil },
            sort: \PlannerTask.createdAt
        )
    }

    var body: some View {
        let tasks = candidates.filter { $0.occurs(on: day) }
        let allEvents = calendar.entries(on: day)
        let events = allEvents.filter { calendar.isOnToDo($0) }
        let trackers = trackers
        let items = trackers.items(on: day)
        let checkable = items.filter(\.isCheckable)
        let done = tasks.filter { $0.isCompleted(on: day) }.count + checkable.filter { $0.isDone(on: day) }.count
        let total = tasks.count + checkable.count
        Group {
            // With sleep times there is always a day to show, from waking up to going to bed.
            if tasks.isEmpty && events.isEmpty && items.isEmpty && !showsSleep {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        AllDayGrid(day: day, tasks: [], events: [], items: [], editor: $editor)
                        ToDoEventsButton(day: day, shown: 0, total: allEvents.count)
                        DayHeader(day: day)
                    }
                    .padding([.horizontal, .top], 12)
                    ContentUnavailableView {
                        Label("Nothing planned", systemImage: "checklist")
                    } description: {
                        Text("Add a task to start building this day.")
                    } actions: {
                        Button("Add Task") {
                            let start = context.suggestedStart(on: day, duration: Setting.newTaskDuration)
                            editor = .newTask(day: day, startMinute: start)
                        }
                        .buttonStyle(.brand)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                // Redraws each minute, so the timeline keeps up with the clock.
                TimelineView(.everyMinute) { clock in
                    content(
                        tasks: tasks, events: events, eventTotal: allEvents.count, items: items,
                        sleepPlan: showsSleep ? trackers.sleepPlan(on: day) : nil, now: clock.date
                    )
                }
            }
        }
        .dropsTasks(
            drag, on: day,
            blocks: tasks.compactMap(DayBlock.init) + events.compactMap(DayBlock.init) + items.compactMap(DayBlock.init)
        )
        .environment(drag)
        .overlay { if celebrates { Confetti() } }
        .onChange(of: DoneCount(day: day, count: done)) { old, new in
            guard usesConfetti, !reduceMotion, old.day == new.day, new.count > old.count, done == total else { return }
            celebrates = true
        }
        .task(id: celebrates) {
            guard celebrates else { return }
            try? await Task.sleep(for: .seconds(3))
            celebrates = false
        }
        .sheet(isPresented: $editsSleep) { FeatureSheet(feature: .sleep) }
    }

    private func content(
        tasks: [PlannerTask], events: [CalendarEntry], eventTotal: Int, items: [TrackerItem],
        sleepPlan: SleepPlan?, now: Date
    ) -> some View {
        let allDayTasks = tasks.filter { $0.startMinute == nil }
        let allDayEvents = events.filter(\.isAllDay)
        let tasksByID = Dictionary(tasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let itemsByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let groups = Timeline.groups(Timeline.rows(
            for: tasks.compactMap(\.timelineItem) + eventsByID.values.compactMap(\.timelineItem)
                + items.compactMap(\.timelineItem),
            wake: sleepPlan?.wake,
            sleep: sleepPlan?.bedtime
        ))
        let rows = groups.map(\.row)
        let allDayItems = items.filter { $0.start == nil }
        let moment = moment(at: now)
        let line = moment.line(through: rows)
        let isItemDone = { (id: String) -> Bool? in
            if let item = itemsByID[id] { return item.isCheckable ? item.isDone(on: day) : nil }
            return tasksByID[id]?.isCompleted(on: day)
        }
        // A row with more than one thing is done when all of them are.
        let isRowDone = groups.reduce(into: [String: Bool]()) { result, group in
            let states = group.members.compactMap { isItemDone($0.id) }
            if !states.isEmpty { result[group.id] = !states.contains(false) }
        }
        let isDone = { (id: String) -> Bool? in isRowDone[id] }
        let filled = Timeline.connectedRows(rows, isDone: isDone)
        let lastCheckable = rows.lastIndex { isDone($0.id) != nil } ?? 0
        // The line reaches a task first, then the task fills, and the end of the day comes last.
        let fillDelays = rows.indices.map { index -> Double in
            isDone(rows[index].id) == nil ? (index > lastCheckable ? 0.6 : 0) : index == 0 ? 0 : 0.25
        }

        return ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AllDayGrid(
                        day: day, tasks: allDayTasks, events: allDayEvents, items: allDayItems, editor: $editor
                    )
                    ToDoEventsButton(day: day, shown: events.count, total: eventTotal)
                    DayHeader(day: day)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        TimelineRowView(
                            row: row,
                            progress: line.fill(ofRow: index),
                            isFilled: filled[index],
                            fillDelay: fillDelays[index],
                            currentMinute: line.isMoving && line.index == index ? moment.minute : nil,
                            isCurrent: moment.isDuring(row),
                            isShared: groups[index].isShared,
                            isFirst: index == 0,
                            isLast: index == rows.count - 1,
                            // "Wake up" right above it already shows the time.
                            showsStart: index == 0 || rows[index - 1].content != .wake
                                || rows[index - 1].start != row.start,
                            // The next row shows the same time, or an earlier one when the two overlap.
                            showsEnd: index == rows.count - 1 || rows[index + 1].isGap,
                            isMissable: isOver(row, now: now) && isDone(row.id) != nil
                        ) {
                            groupContent(
                                groups[index], tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID,
                                now: now
                            )
                        } onEditSleep: {
                            editsSleep = true
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                guard scrollsToNow, case .today(let minute) = moment else { return }
                scroll.scrollTo(rows.first { $0.end > minute }?.id, anchor: .center)
            }
        }
    }

    @ViewBuilder
    private func groupContent(
        _ group: TimelineGroup,
        tasksByID: [String: PlannerTask],
        eventsByID: [String: CalendarEntry],
        itemsByID: [String: TrackerItem],
        now: Date
    ) -> some View {
        if group.isShared {
            let members = Dictionary(group.members.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            SideBySide(
                ids: group.members.map(\.id),
                // Without the space above and below the cards.
                minHeight: Timeline.height(forDuration: group.row.end - group.row.start) - 8,
                isCurrent: { id in members[id].map(moment(at: now).isDuring) ?? false }
            ) { id in
                if let row = members[id] {
                    rowContent(row, tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID, now: now)
                }
            }
        } else {
            rowContent(group.row, tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID, now: now)
        }
    }

    @ViewBuilder
    private func rowContent(
        _ row: TimelineRow,
        tasksByID: [String: PlannerTask],
        eventsByID: [String: CalendarEntry],
        itemsByID: [String: TrackerItem],
        now: Date
    ) -> some View {
        switch row.content {
        case .item(let id, let overlaps):
            if let task = tasksByID[id] {
                TaskCard(
                    task: task, day: day, overlapsEarlier: overlaps, minutesLeft: minutesLeft(in: row, now: now),
                    editor: $editor
                )
            } else if let event = eventsByID[id] {
                EventCard(event: event)
            } else if let item = itemsByID[id] {
                TrackerCard(item: item, day: day, overlapsEarlier: overlaps)
            }
        case .freeTime:
            let free = freeMinutes(in: row, now: now)
            HStack(spacing: 8) {
                Text("\(TimeText.duration(free)) free").foregroundStyle(Color.muted)
                // Tasks start on a quarter, and most don't fit in a few minutes.
                if free >= 15, !isOver(row) {
                    Button("Add task", systemImage: "plus") {
                        editor = .newTask(day: day, startMinute: freeStart(in: row))
                    }
                    .buttonStyle(.quiet)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
            }
            .font(.footnote)
        case .shortBreak, .wake, .sleep:
            EmptyView()
        }
    }

    /// What is left of it, while it is going on.
    private func freeMinutes(in row: TimelineRow, now: Date) -> Int {
        minutesLeft(in: row, now: now) ?? row.end - row.start
    }

    /// Set only while the row is going on.
    private func minutesLeft(in row: TimelineRow, now: Date) -> Int? {
        guard case .today(let minute) = moment(at: now), minute >= row.start, minute < row.end else { return nil }
        return row.end - minute
    }

    private func isOver(_ row: TimelineRow, now: Date = Date()) -> Bool {
        moment(at: now).progress(of: row) >= 1
    }

    /// Never suggests a time that has already passed.
    private func freeStart(in row: TimelineRow) -> Int {
        // The gap before a bedtime after midnight can start at midnight.
        let latest = Timeline.minutesPerDay - 15
        guard case .today = moment(at: Date()) else { return min(row.start, latest) }
        let next = TimeText.nextQuarterHour()
        return min(next < row.end ? max(row.start, next) : row.start, latest)
    }

    private func moment(at date: Date) -> DayMoment {
        let today = DayKey(date)
        if day == today { return .today(minute: TimeText.minute(of: date)) }
        return day < today ? .past : .future
    }
}

/// Tells finishing something apart from opening another day.
private struct DoneCount: Equatable {
    let day: DayKey
    let count: Int
}

enum DayMoment: Equatable {
    case past
    case today(minute: Int)
    case future

    func progress(of row: TimelineRow) -> Double {
        switch self {
        case .past: 1
        case .today(let minute): Timeline.progress(of: row, at: minute)
        case .future: 0
        }
    }

    /// Only for today.
    var minute: Int? {
        if case .today(let minute) = self { minute } else { nil }
    }

    func isDuring(_ row: TimelineRow) -> Bool {
        minute.map { $0 >= row.start && $0 < row.end } ?? false
    }

    func line(through rows: [TimelineRow]) -> TimelineLine {
        switch self {
        case .past: TimelineLine(index: rows.count, progress: 1, isMoving: false)
        case .today(let minute): Timeline.line(through: rows, at: minute)
        case .future: TimelineLine(index: -1, progress: 0, isMoving: false)
        }
    }
}

extension TimelineRow {
    var isGap: Bool { content == .freeTime || content == .shortBreak }
}

/// The day on screen, for above the day strip. How far that day is shows as the ring around it in the strip.
struct DayTitle: View {
    let day: DayKey

    var body: some View {
        VStack(spacing: 0) {
            Text(day.date().formatted(.dateTime.weekday(.wide))).font(.title3.weight(.semibold))
            Text(day.date().formatted(.dateTime.day().month(.wide).year()))
                .font(.footnote)
                .foregroundStyle(Color.muted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        // Two names that fade into each other can't be read.
        .contentTransition(.identity)
        .frame(minHeight: 44)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
