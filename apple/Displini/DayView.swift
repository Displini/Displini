import DispliniKit
import SwiftData
import SwiftUI

/// The timeline of one day, with tasks and calendar events.
struct DayView: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @AppStorage(SleepTimes.isOnKey) private var showsSleep = true
    @AppStorage(SleepTimes.wakeKey) private var wake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var sleep = SleepTimes.defaultSleep
    @Query private var candidates: [PlannerTask]
    @Binding private var editor: EditorRequest?
    @State private var editsSleep = false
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
        Group {
            if tasks.isEmpty && events.isEmpty {
                ContentUnavailableView {
                    Label("Nothing planned", systemImage: "checklist")
                } description: {
                    Text("Add a task to start building this day.")
                } actions: {
                    Button("Add Task") { editor = .newTask(day: day, startMinute: context.suggestedStart(on: day)) }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(.black)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Redraws each minute, so the timeline keeps up with the clock.
                TimelineView(.everyMinute) { clock in
                    content(tasks: tasks, events: events, now: clock.date)
                }
            }
        }
        .sheet(isPresented: $editsSleep) { SleepEditor() }
    }

    private func content(tasks: [PlannerTask], events: [CalendarEntry], now: Date) -> some View {
        let allDayTasks = tasks.filter { $0.startMinute == nil }
        let allDayEvents = events.filter(\.isAllDay)
        let tasksByID = Dictionary(tasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = Timeline.rows(
            for: tasks.compactMap(\.timelineItem) + eventsByID.values.compactMap(\.timelineItem),
            wake: showsSleep ? wake : nil,
            sleep: showsSleep ? sleep : nil
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !tasks.isEmpty {
                    DayProgress(done: tasks.filter { $0.isCompleted(on: day) }.count, total: tasks.count)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 20)
                }
                if !allDayTasks.isEmpty || !allDayEvents.isEmpty {
                    Text("All day").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(allDayEvents) { EventRow(event: $0) }
                    ForEach(allDayTasks) { TaskRow(task: $0, day: day, editor: $editor) }
                    Divider().padding(.vertical, 16)
                }
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    TimelineRowView(
                        row: row,
                        moment: moment(at: now),
                        isFirst: index == 0,
                        isLast: index == rows.count - 1,
                        // The next row shows the same time when it follows directly.
                        showsEnd: index == rows.count - 1 || rows[index + 1].start != row.end || rows[index + 1].isGap,
                        isMissed: isMissed(row, tasksByID: tasksByID, now: now)
                    ) {
                        rowContent(row, tasksByID: tasksByID, eventsByID: eventsByID)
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
    }

    @ViewBuilder
    private func rowContent(
        _ row: TimelineRow,
        tasksByID: [String: PlannerTask],
        eventsByID: [String: CalendarEntry]
    ) -> some View {
        switch row.content {
        case .item(let id, let overlaps):
            if let task = tasksByID[id] {
                TaskCard(task: task, day: day, overlapsEarlier: overlaps, editor: $editor)
            } else if let event = eventsByID[id] {
                EventCard(event: event)
            }
        case .freeTime:
            HStack(spacing: 10) {
                Text("Free time: \(TimeText.duration(row.end - row.start))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if !isOver(row) {
                    Button("Add task") { editor = .newTask(day: day, startMinute: freeStart(in: row)) }
                        .font(.footnote)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(.primary)
                }
            }
        case .shortBreak, .wake, .sleep:
            EmptyView()
        }
    }

    private func isMissed(_ row: TimelineRow, tasksByID: [String: PlannerTask], now: Date) -> Bool {
        guard case .item(let id, _) = row.content, let task = tasksByID[id] else { return false }
        return moment(at: now).progress(of: row) >= 1 && !task.isCompleted(on: day)
    }

    private func isOver(_ row: TimelineRow) -> Bool {
        moment(at: Date()).progress(of: row) >= 1
    }

    /// Never suggests a time that has already passed.
    private func freeStart(in row: TimelineRow) -> Int {
        guard case .today = moment(at: Date()) else { return row.start }
        let next = TimeText.nextQuarterHour()
        return next < row.end ? max(row.start, next) : row.start
    }

    private func moment(at date: Date) -> DayMoment {
        let today = DayKey(date)
        if day == today { return .today(minute: TimeText.minute(of: date)) }
        return day < today ? .past : .future
    }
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

/// How many of the day's tasks are done.
struct DayProgress: View {
    let done: Int
    let total: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            number(total - done, "remaining")
            ZStack(alignment: .bottom) {
                arc(to: 1).stroke(Color.accentColor.opacity(0.25), style: Self.line)
                arc(to: total == 0 ? 0 : Double(done) / Double(total)).stroke(Color.accentColor, style: Self.line)
                number(done, "completed")
            }
            .frame(width: 116, height: 62)
            number(total, "planned")
        }
        .animation(.snappy, value: done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(total) tasks completed")
    }

    private static let line = StrokeStyle(lineWidth: 6, lineCap: .round)

    private func arc(to fraction: Double) -> some Shape {
        HalfCircle().trim(from: 0, to: fraction)
    }

    private func number(_ value: Int, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            Text(value, format: .number).font(.headline).contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(minWidth: 72)
    }
}

private struct HalfCircle: Shape {
    func path(in rect: CGRect) -> Path {
        Path {
            $0.addArc(
                center: CGPoint(x: rect.midX, y: rect.maxY - 4),
                radius: min(rect.width / 2, rect.height) - 5,
                startAngle: .degrees(180),
                endAngle: .degrees(360),
                clockwise: false
            )
        }
    }
}
