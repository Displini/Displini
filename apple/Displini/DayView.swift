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
        let events = calendar.entries(on: day)
        let trackers = trackers
        let items = trackers.items(on: day)
        let checkable = items.filter(\.isCheckable)
        let done = tasks.filter { $0.isCompleted(on: day) }.count + checkable.filter { $0.isDone(on: day) }.count
        let total = tasks.count + checkable.count
        Group {
            if tasks.isEmpty && events.isEmpty && items.isEmpty {
                VStack(spacing: 0) {
                    DayHeader(day: day).padding([.horizontal, .top], 12)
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
                        tasks: tasks, events: events, items: items,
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
        tasks: [PlannerTask], events: [CalendarEntry], items: [TrackerItem],
        sleepPlan: SleepPlan?, now: Date
    ) -> some View {
        let allDayTasks = tasks.filter { $0.startMinute == nil }
        let allDayEvents = events.filter(\.isAllDay)
        let tasksByID = Dictionary(tasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let itemsByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = Timeline.rows(
            for: tasks.compactMap(\.timelineItem) + eventsByID.values.compactMap(\.timelineItem)
                + items.compactMap(\.timelineItem),
            wake: sleepPlan?.wake,
            sleep: sleepPlan?.bedtime
        )
        let allDayItems = items.filter { $0.start == nil }

        return ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DayHeader(day: day).padding(.bottom, 16)
                    if !allDayTasks.isEmpty || !allDayEvents.isEmpty || !allDayItems.isEmpty {
                        Text("All day").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(allDayEvents) { EventRow(event: $0) }
                        ForEach(allDayItems) { TrackerRow(item: $0, day: day) }
                        ForEach(allDayTasks) { TaskRow(task: $0, day: day, editor: $editor) }
                        Divider().padding(.vertical, 16)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        TimelineRowView(
                            row: row,
                            moment: moment(at: now),
                            isFirst: index == 0,
                            isLast: index == rows.count - 1,
                            // "Wake up" right above it already shows the time.
                            showsStart: index == 0 || rows[index - 1].content != .wake
                                || rows[index - 1].start != row.start,
                            // The next row shows the same time, or an earlier one when the two overlap.
                            showsEnd: index == rows.count - 1 || rows[index + 1].isGap,
                            isMissed: isMissed(row, tasksByID: tasksByID, itemsByID: itemsByID, now: now),
                            color: color(of: row, tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID)
                        ) {
                            rowContent(
                                row, tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID, now: now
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
                guard scrollsToNow, case .today(let minute) = moment(at: now) else { return }
                scroll.scrollTo(rows.first { $0.end > minute }?.id, anchor: .center)
            }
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
            HStack(spacing: 10) {
                Text("Free time: \(TimeText.duration(row.end - row.start))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if !isOver(row) {
                    Button { editor = .newTask(day: day, startMinute: freeStart(in: row)) } label: {
                        Label("Add task", systemImage: "plus")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 28)
                            .overlay {
                                Capsule().strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        case .shortBreak, .wake, .sleep:
            EmptyView()
        }
    }

    private func color(
        of row: TimelineRow, tasksByID: [String: PlannerTask],
        eventsByID: [String: CalendarEntry], itemsByID: [String: TrackerItem]
    ) -> Color? {
        guard case .item(let id, _) = row.content else { return nil }
        if let task = tasksByID[id] { return Color(hex: task.colorHex) }
        return eventsByID[id]?.color ?? itemsByID[id].map { Color(hex: $0.colorHex) }
    }

    /// Set only while the row is going on.
    private func minutesLeft(in row: TimelineRow, now: Date) -> Int? {
        guard case .today(let minute) = moment(at: now), minute >= row.start, minute < row.end else { return nil }
        return row.end - minute
    }

    private func isMissed(
        _ row: TimelineRow, tasksByID: [String: PlannerTask], itemsByID: [String: TrackerItem], now: Date
    ) -> Bool {
        guard case .item(let id, _) = row.content, moment(at: now).progress(of: row) >= 1 else { return false }
        if let item = itemsByID[id] { return item.isCheckable && !item.isDone(on: day) }
        return tasksByID[id].map { !$0.isCompleted(on: day) } ?? false
    }

    private func isOver(_ row: TimelineRow) -> Bool {
        moment(at: Date()).progress(of: row) >= 1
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
}

extension TimelineRow {
    var isGap: Bool { content == .freeTime || content == .shortBreak }
}

/// The progress of one day, for above the day strip.
struct DaySummary: View {
    @Query private var candidates: [PlannerTask]
    @Trackers() private var trackers
    private let day: DayKey

    init(day: DayKey) {
        self.day = day
        let key = day.string
        _candidates = Query(filter: #Predicate<PlannerTask> { $0.dayString == key || $0.repeatRaw != nil })
    }

    var body: some View {
        let tasks = candidates.filter { $0.occurs(on: day) }
        let items = trackers.items(on: day).filter(\.isCheckable)
        DayProgress(
            done: tasks.filter { $0.isCompleted(on: day) }.count + items.filter { $0.isDone(on: day) }.count,
            total: tasks.count + items.count
        )
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// How many of the day's tasks are done.
struct DayProgress: View {
    let done: Int
    let total: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            number(total - done, "remaining", font: .title3)
            ZStack(alignment: .bottom) {
                arc(to: 1).stroke(Color("Track"), style: Self.line)
                arc(to: total == 0 ? 0 : Double(done) / Double(total)).stroke(Color.brandGradient, style: Self.line)
                number(done, "completed", font: .title)
            }
            .frame(width: 124, height: 74)
            number(total, "planned", font: .title3)
        }
        .animation(.snappy, value: done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(total) tasks completed")
    }

    private static let line = StrokeStyle(lineWidth: 9, lineCap: .round)

    private func arc(to fraction: Double) -> some Shape {
        HalfCircle().trim(from: 0, to: fraction)
    }

    private func number(_ value: Int, _ label: LocalizedStringKey, font: Font) -> some View {
        VStack(spacing: 0) {
            Text(value, format: .number).font(font.weight(.heavy)).contentTransition(.numericText())
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }
        .frame(minWidth: 72)
    }
}

private struct HalfCircle: Shape {
    func path(in rect: CGRect) -> Path {
        Path {
            $0.addArc(
                center: CGPoint(x: rect.midX, y: rect.maxY - 5),
                radius: min(rect.width / 2, rect.height) - 5,
                startAngle: .degrees(180),
                endAngle: .degrees(360),
                clockwise: false
            )
        }
    }
}
