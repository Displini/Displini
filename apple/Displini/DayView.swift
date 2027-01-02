import Accessibility
import DispliniKit
import SwiftData
import SwiftUI

/// The timeline of one day, with tasks and calendar events.
struct DayView: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @AppStorage(SleepTimes.isOnKey) private var showsSleep = true
    @AppStorage(Setting.confetti) private var usesConfetti = true
    @AppStorage(Setting.scrollsToNow) private var scrollsToNow = true
    @AppStorage(Setting.acceptedClashes) private var acceptedClashes = ""
    @AppStorage(Setting.encourages) private var encourages = false
    @Environment(DaySelection.self) private var selection
    @Environment(\.isCoveredByLogo) private var isCovered
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Trackers() private var trackers
    @Query private var candidates: [PlannerTask]
    @Binding private var editor: EditorRequest?
    @State private var editsSleep = false
    @State private var celebrates = false
    @State private var drag = TaskDrag()
    /// Kind words after something is ticked off.
    @State private var encouragement: String?
    /// How far the line has come while the app opens.
    @State private var opened = 1.0
    @State private var allDayHeight = 0.0
    @State private var hidesAllDay = false
    /// Whether part of the day is out of sight above.
    @State private var isScrolled = false
    @State private var isMovingToNow = false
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
        let events = calendar.entries(on: day).filter { calendar.isOnToDo($0) }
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
                        DayHeader(day: day)
                        if day == selection.today { IdeaLine(day: day, changes: []) }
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
        .overlay(alignment: .bottom) {
            if let encouragement {
                KindWords(text: encouragement) { self.encouragement = nil }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.move, value: encouragement)
        .onChange(of: DoneCount(day: day, count: done)) { old, new in
            guard old.day == new.day, new.count > old.count else { return }
            if encourages {
                let words = DailyText.encouragement(after: encouragement, on: day)
                encouragement = words
                AccessibilityNotification.Announcement(words).post()
            }
            if usesConfetti, !reduceMotion, done == total { celebrates = true }
        }
        .task(id: encouragement) {
            guard encouragement != nil else { return }
            // Long enough to read it twice.
            guard (try? await Task.sleep(for: .seconds(4))) != nil else { return }
            encouragement = nil
        }
        .task(id: celebrates) {
            guard celebrates else { return }
            try? await Task.sleep(for: .seconds(3))
            celebrates = false
        }
        .sheet(isPresented: $editsSleep) { FeatureSheet(feature: .sleep) }
    }

    @ViewBuilder
    private func clashNotice(tasks: [PlannerTask], events: [CalendarEntry], items: [TrackerItem]) -> some View {
        let clashes = ClashFinder.find(
            on: day, among: tasks.map { AgendaItem(.task($0)) } + events.map { AgendaItem(.event($0)) }
                + items.map { AgendaItem(.tracker($0)) },
            sleep: trackers.sleepPlan(on: day), accepted: acceptedClashes
        )
        if !clashes.isEmpty {
            ClashNotice(clashes: clashes)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .cardBackground()
                .padding(.bottom, 16)
        }
    }

    private func content(
        tasks: [PlannerTask], events: [CalendarEntry], items: [TrackerItem],
        sleepPlan: SleepPlan?, now: Date
    ) -> some View {
        let allDayTasks = tasks.filter { $0.startMinute == nil }
        let allDayEvents = events.filter(\.isAllDay)
        let tasksByID = Dictionary(tasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Work stops for its breaks.
        let pieces = items.flatMap(\.pieces)
        let itemsByID = Dictionary(pieces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let groups = Timeline.groups(Timeline.rows(
            for: tasks.compactMap(\.timelineItem) + eventsByID.values.compactMap(\.timelineItem)
                + pieces.compactMap(\.timelineItem),
            wake: sleepPlan?.wake,
            sleep: sleepPlan?.bedtime
        ), parent: { itemsByID[$0]?.parentID }, isMoment: { itemsByID[$0]?.isMoment ?? false })
        let rows = groups.map(\.row)
        // Something that medication splits is only over at the end of its last piece.
        let ends = groups.flatMap(\.members).reduce(into: [String: Int]()) { result, row in
            guard let id = row.itemID else { return }
            // Nobody takes it on the very minute.
            let end = itemsByID[id]?.isMoment == true ? row.end + 5 : row.end
            result[id] = max(result[id] ?? 0, end)
        }
        let splitIDs = Set(groups.flatMap(\.members).filter { $0.piece > 0 }.compactMap(\.itemID))
        let isPast = groups.map { group in
            group.members.allSatisfy { row in
                isOver(row.itemID.flatMap { ends[$0] } ?? row.end, now: now)
            }
        }
        let allDayItems = items.filter { $0.start == nil }
        let announced = Announcement.all(events: allDayEvents, items: allDayItems).map(\.emoji)
        let moment = moment(at: now)
        let line = moment.line(through: rows)
        let isItemDone = { (id: String) -> Bool? in
            if let item = itemsByID[id] { return item.isCheckable ? item.isDone(on: day) : nil }
            // Nobody has to tick off an event, so one that isn't ticked off is neither open nor missed.
            if let event = eventsByID[id] { return calendar.isDone(event) ? true : nil }
            return tasksByID[id]?.isCompleted(on: day)
        }
        // A row with more than one thing is done when all of them are.
        let isRowDone = groups.reduce(into: [String: Bool]()) { result, group in
            let states = group.members.compactMap { $0.itemID.flatMap(isItemDone) }
            if !states.isEmpty { result[group.id] = !states.contains(false) }
        }
        let isDone = { (id: String) -> Bool? in isRowDone[id] }

        let openings = openings(of: rows, line: line)

        return ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AllDayGrid(
                        day: day, tasks: allDayTasks, events: allDayEvents, items: allDayItems, editor: $editor
                    )
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { allDayHeight = $0 }
                    DayHeader(day: day)
                    clashNotice(tasks: tasks, events: events, items: items)
                    if day < selection.today {
                        MissedTasks(tasks: tasks.filter { $0.repeatRule == nil && !$0.isCompleted(on: day) })
                    }
                    if day == selection.today {
                        // Reads the planner again when something on this day changed.
                        IdeaLine(day: day, changes: tasks.map { [$0.startMinute ?? -1, $0.isCompleted(on: day) ? 1 : 0] })
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        TimelineRowView(
                            row: row,
                            progress: line.fill(ofRow: index),
                            fill: line.fill(
                                ofRow: index, isMissed: isPast[index] && isDone(row.id) == false
                            ),
                            isDone: isDone(row.id) ?? false,
                            currentMinute: line.isMoving && line.index == index ? moment.minute : nil,
                            isShared: groups[index].isShared,
                            isFirst: index == 0,
                            isLast: index == rows.count - 1,
                            // The row with the current time already shows it.
                            showsStart: !(line.isMoving && index != line.index && row.start == moment.minute)
                                && (index == 0 || showsStart(row, after: rows[index - 1])),
                            // The next row shows the same time, or an earlier one when the two overlap.
                            // A moment, such as taking medication, has none.
                            showsEnd: (index == rows.count - 1 || rows[index + 1].isGap)
                                && row.itemID.flatMap { itemsByID[$0] }?.isMoment != true,
                            isMissable: isPast[index] && isDone(row.id) != nil,
                            opening: openings[index]
                        ) {
                            groupContent(
                                groups[index], tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID,
                                splitIDs: splitIDs, now: now
                            )
                        } onEditSleep: {
                            editsSleep = true
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 20)
                // Room for the button that goes back to today, so it isn't in the way of the last rows.
                .padding(.bottom, day == selection.today ? 0 : 56)
                .id(Self.top)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollDisabled(isMovingToNow)
            .onScrollPhaseChange { _, phase in
                if phase == .idle { selection.isScrolling = false } else if selection.day == day { selection.isScrolling = true }
            }
            .onDisappear { if selection.day == day { selection.isScrolling = false } }
            // The habits shrink to small icons that stay in view, with a count of the tasks. Zero means that there are none.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                allDayHeight > 0 && geometry.contentOffset.y + geometry.contentInsets.top > allDayHeight
            } action: { _, isPast in
                withAnimation(.feedback) { hidesAllDay = isPast }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 4
            } action: { _, isPast in
                withAnimation(.feedback) { isScrolled = isPast }
            }
            .overlay(alignment: .top) { if isScrolled, !hidesAllDay { Divider() } }
            .overlay(alignment: .top) {
                if hidesAllDay {
                    AllDayGrid(
                        day: day, tasks: allDayTasks, events: allDayEvents, items: allDayItems, editor: $editor,
                        isSmall: true
                    ) {
                        withAnimation(reduceMotion ? nil : .move) { scroll.scrollTo(Self.top, anchor: .top) }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .clipped()
            .onChange(of: hidesAllDay ? announced : nil, initial: true) { _, emojis in
                if selection.announced[day] != emojis { selection.announced[day] = emojis }
            }
            .environment(\.hasQuietIcons, true)
            .onAppear {
                if day == selection.today, !selection.willFill { scrollToNow(scroll, rows: rows) }
            }
            .task(id: Opening(number: selection.openings, isSeen: selection.day == day && !isCovered)) {
                guard day == selection.today, selection.day == day, selection.willFill, !isCovered else { return }
                selection.startFilling()
                if reduceMotion { scrollToNow(scroll, rows: rows) } else { await open(scroll, rows: rows) }
            }
        }
    }

    /// Fills the line from the top of the day to now, and moves along to it.
    private func open(_ scroll: ScrollViewProxy, rows: [TimelineRow]) async {
        opened = 0
        if scrollsToNow { scroll.scrollTo(Self.top, anchor: .top) }
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.smooth(duration: 1.4)) { opened = 1 }
        try? await Task.sleep(for: .milliseconds(350))
        // Someone who scrolls already goes where they want.
        guard scrollsToNow, !selection.isScrolling else { return }
        // A finger that comes down halfway would make the page jump back to where it started.
        isMovingToNow = true
        withAnimation(.smooth(duration: 1)) { scrollToNow(scroll, rows: rows) }
        try? await Task.sleep(for: .seconds(1))
        isMovingToNow = false
    }

    private func scrollToNow(_ scroll: ScrollViewProxy, rows: [TimelineRow]) {
        guard scrollsToNow, let minute = moment(at: Date()).minute else { return }
        // An optional id is another id, and scrolls to nothing.
        guard let row = rows.first(where: { $0.end > minute }) ?? rows.last else { return }
        scroll.scrollTo(row.id, anchor: .center)
    }

    private static let top = "top"

    /// The line stays empty until the day can be seen.
    private var waitsToFill: Bool { day == selection.today && selection.willFill && !reduceMotion }

    /// Splits the movement of the line over the rows, by how high each of them is at least.
    private func openings(of rows: [TimelineRow], line: TimelineLine) -> [LineOpening] {
        // Always reads it, or the page wouldn't notice that it changes once the wait is over.
        let opened = opened
        let progress = waitsToFill ? 0 : opened
        guard progress < 1 || line.isMoving else { return rows.map { _ in LineOpening() } }
        let lengths = rows.enumerated().map { index, row in
            let minutes = row.end - row.start
            let height = switch row.content {
            case .wake, .sleep: 40.0
            case .item: Timeline.height(forDuration: minutes)
            case .freeTime, .shortBreak: Timeline.height(forGap: minutes)
            }
            return height * line.fill(ofRow: index)
        }
        let total = lengths.reduce(0, +)
        var above = 0.0
        return lengths.map { own in
            defer { above += own }
            return LineOpening(progress: progress, above: above, own: own, total: total)
        }
    }

    @ViewBuilder
    private func groupContent(
        _ group: TimelineGroup,
        tasksByID: [String: PlannerTask],
        eventsByID: [String: CalendarEntry],
        itemsByID: [String: TrackerItem],
        splitIDs: Set<String>,
        now: Date
    ) -> some View {
        if group.isShared {
            let members = Dictionary(group.members.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            SideBySide(
                columns: group.columns,
                // Without the space above and below the cards.
                minHeight: Timeline.height(forDuration: group.row.end - group.row.start) - 8
            ) { id in
                if let row = members[id] {
                    rowContent(row, tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID, now: now)
                        .environment(\.cardPiece, piece(row, splitIDs: splitIDs))
                }
            }
        } else {
            rowContent(group.row, tasksByID: tasksByID, eventsByID: eventsByID, itemsByID: itemsByID, now: now)
                .environment(\.cardPiece, piece(group.row, splitIDs: splitIDs))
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
                EventCard(event: event, minutesLeft: minutesLeft(in: row, now: now))
            } else if let item = itemsByID[id] {
                TrackerCard(
                    item: item, day: day, overlapsEarlier: overlaps, minutesLeft: minutesLeft(in: row, now: now)
                )
            }
        case .freeTime:
            let left = minutesLeft(in: row, now: now)
            let free = left ?? row.end - row.start
            let line = size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
            line {
                HStack(spacing: 4) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    // Not the whole of it, so it says so.
                    if left == nil || left == row.end - row.start {
                        Text("\(TimeText.duration(free)) free")
                    } else {
                        Text("\(TimeText.duration(free)) free from now")
                    }
                }
                .foregroundStyle(Color.muted)
                .rolls(free)
                .accessibilityElement(children: .combine)
                // Tasks start on a quarter, and most don't fit in a few minutes.
                if free >= 15, !isOver(row.end) {
                    Button { editor = .newTask(day: day, startMinute: freeStart(in: row)) } label: {
                        Label("Add task", systemImage: "plus")
                            .labelStyle(.titleAndIcon)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.press)
                    // Easy to hit, without making the row higher.
                    .padding(.vertical, -4)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
            }
            .font(.footnote)
        case .shortBreak, .wake, .sleep:
            EmptyView()
        }
    }

    /// Set only while the row is going on.
    private func minutesLeft(in row: TimelineRow, now: Date) -> Int? {
        guard case .today(let minute) = moment(at: now), minute >= row.start, minute < row.end else { return nil }
        return row.end - minute
    }

    private func isOver(_ end: Int, now: Date = Date()) -> Bool {
        switch moment(at: now) {
        case .past: true
        case .today(let minute): minute >= end
        case .future: false
        }
    }

    private func piece(_ row: TimelineRow, splitIDs: Set<String>) -> CardPiece? {
        guard let id = row.itemID, splitIDs.contains(id) else { return nil }
        return CardPiece(start: row.start, end: row.end, isFirst: row.piece == 0)
    }

    /// Whether a row shows its start. Not when the row above it already shows the same time.
    private func showsStart(_ row: TimelineRow, after last: TimelineRow) -> Bool {
        // Free time only shows one when what is above it ended earlier, such as the break of a work day.
        if row.isGap { return row.content == .freeTime && last.end < row.start }
        return last.start != row.start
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

/// A few kind words at the bottom of the day. A tap puts them away.
private struct KindWords: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            HStack(spacing: 12) {
                Image(systemName: "hands.clap.fill").foregroundStyle(Color.brandText).accessibilityHidden(true)
                Text(text).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(minHeight: 44)
            .cardBackground()
            .contentShape(.rect)
        }
        .buttonStyle(.pressCard)
        .frame(maxWidth: 480)
        .padding(12)
        .accessibilityHint("Closes this")
        .accessibilityIdentifier("kindWords")
    }
}

/// Starts the opening movement again each time today's page can be seen.
private struct Opening: Equatable {
    let number: Int
    let isSeen: Bool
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
    @Environment(DaySelection.self) private var selection
    @AppStorage(Setting.showsWeather) private var showsWeather = false
    let day: DayKey

    /// What only tells something moves here when the day is scrolled down: the weather, birthdays and holidays.
    private func emojis(at date: Date) -> String {
        guard let announced = selection.announced[day] else { return "" }
        let weather = showsWeather && day == selection.today ? WeatherStore.shared.report?.emoji(at: date) : nil
        // More than a few would push the weekday aside.
        return ([weather].compactMap(\.self) + announced).prefix(4).joined(separator: " ")
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(date)
                .font(.title.weight(.semibold))
                .rolls(day.ordinal)
            HStack(spacing: 8) {
                Text(day.date().formatted(.dateTime.weekday(.wide)))
                    .foregroundStyle(Color.muted)
                    // Two names that fade into each other can't be read.
                    .contentTransition(.identity)
                let emojis = emojis(at: Date())
                if !emojis.isEmpty { Text(emojis).transition(.opacity) }
            }
            .font(.footnote)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(minHeight: 44)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(.isHeader)
    }

    /// The whole date, with the number of the day in the color of the picked day in the row below.
    private var date: AttributedString {
        var text = day.date().formatted(.dateTime.day().month(.wide).year().attributedStyle)
        for run in text.runs where run.dateField == .day { text[run.range].foregroundColor = Color.brandText }
        return text
    }
}
