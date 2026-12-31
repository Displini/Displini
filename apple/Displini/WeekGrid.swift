import DispliniKit
import SwiftUI

/// Something on a day in the calendar.
@MainActor
struct AgendaItem {
    enum Content {
        case event(CalendarEntry)
        case task(PlannerTask)
        case tracker(TrackerItem)
    }

    let id: String
    let title: String
    /// Empty for calendar events.
    let emoji: String
    let color: Color
    let timelineItem: TimelineItem?
    let content: Content

    /// Minutes after midnight, or nil for the whole day.
    var start: Int? { timelineItem?.start }

    /// Nil for a task or an event.
    var feature: Feature? {
        if case .tracker(let item) = content { item.feature } else { nil }
    }

    var isTask: Bool {
        if case .task = content { true } else { false }
    }

    func isDone(on day: DayKey) -> Bool {
        switch content {
        case .event: false
        case .task(let task): task.isCompleted(on: day)
        case .tracker(let item): item.isCheckable && item.isDone(on: day)
        }
    }

    init(_ content: Content) {
        self.content = content
        switch content {
        case .event(let event):
            (id, title, emoji, color) = (event.id, event.title, event.emoji ?? "", event.color)
            timelineItem = event.timelineItem
        case .task(let task):
            (id, title, emoji, color) = (task.id.uuidString, task.title, task.emoji, Color(hex: task.colorHex))
            timelineItem = task.timelineItem
        case .tracker(let item):
            (id, title, emoji, color) = (item.id, item.title, item.emoji, Color(hex: item.colorHex))
            timelineItem = item.timelineItem
        }
    }
}

extension AgendaItem: Identifiable {}

/// Days next to each other, with the hours from top to bottom.
struct WeekGrid: View {
    let days: [DayKey]
    let today: DayKey
    let selected: DayKey
    let items: [DayKey: [AgendaItem]]
    var clashes: [DayClash] = []
    let onSelectDay: (DayKey) -> Void
    let onEdit: (PlannerTask, DayKey) -> Void
    @State private var openedFeature: Feature?
    @State private var openedEvent: CalendarEntry?

    private var isOneDay: Bool { days.count == 1 }
    /// One day has room for icons and round marks.
    private var hourHeight: Double { isOneDay ? 72 : 48 }
    private var timeWidth: Double { isOneDay ? 56 : 44 }

    var body: some View {
        VStack(spacing: 0) {
            ClashNotice(clashes: clashes).padding(.horizontal)
            if days.count > 1 {
                HStack(spacing: 0) {
                    Color.clear.frame(width: timeWidth, height: 1)
                    ForEach(days, id: \.self) { dayHeader($0) }
                }
                .padding(.vertical, 8)
                if days.count <= 3 { allDayColumns }
            } else {
                // One day has room for the names of what has no time.
                ForEach(days, id: \.self) { allDayRow($0) }
            }
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        hours
                        ForEach(days, id: \.self) { column($0) }
                    }
                    .background(alignment: .top) { lines }
                    // Room for the button that goes back to today.
                    .padding(.bottom, days.contains(today) ? 8 : 64)
                }
                // Keeps the first hour just below the edge, which would cut its label in half.
                .contentMargins(.top, 10, for: .scrollContent)
                .clearsBottomBar()
                .onAppear { scroll.scrollTo(firstHour, anchor: .top) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sheet(item: $openedFeature) { FeatureSheet(feature: $0) }
        .eventSheet($openedEvent)
    }

    /// An hour before the first thing of the week, but 7:00 at the latest.
    private var firstHour: Int {
        let first = items.values.joined().compactMap(\.start).min() ?? 7 * 60
        return max(0, min(7, first / 60 - 1))
    }

    private func allDayRow(_ day: DayKey) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach((items[day] ?? []).filter { $0.start == nil }) { item in
                    Button { open(item, on: day) } label: { WholeDayPill(item: item, isDone: item.isDone(on: day)) }
                        .buttonStyle(.press)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .keepsSwipesFromTabs()
    }

    /// A few days next to each other have room for the names of what has no time.
    private var allDayColumns: some View {
        let rows = days.map { day in (items[day] ?? []).filter { $0.start == nil } }
        let shown = min(3, rows.map(\.count).max() ?? 0)
        return HStack(alignment: .top, spacing: 0) {
            Color.clear.frame(width: timeWidth, height: 1)
            ForEach(Array(zip(days, rows)), id: \.0) { day, all in
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(all.count > shown ? Array(all.prefix(shown - 1)) : all) { item in
                        Button { open(item, on: day) } label: {
                            Text("\(item.emoji) \(item.title)")
                                .strikethrough(item.isDone(on: day))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(item.isDone(on: day) ? Color.muted : item.color.readable)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                                .background(
                                    SoftTint(color: item.color, isFaint: item.isDone(on: day)), in: .rect(cornerRadius: 8)
                                )
                                .contentShape(.rect)
                        }
                        .buttonStyle(.press)
                        .accessibilityLabel(item.title)
                        .accessibilityValue(item.isDone(on: day) ? Text("Done") : Text(verbatim: ""))
                    }
                    if all.count > shown {
                        Button { onSelectDay(day) } label: {
                            Text("\(all.count - shown + 1) more")
                                .font(.caption2)
                                .foregroundStyle(Color.muted)
                                .padding(.horizontal, 6)
                                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.press)
                        .accessibilityHint("Opens the day")
                    }
                }
                .padding(.horizontal, 1)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 6)
    }

    private func dayHeader(_ day: DayKey) -> some View {
        let allDay = (items[day] ?? []).filter { $0.start == nil }
        return Button { onSelectDay(day) } label: {
            VStack(spacing: 4) {
                Text(day.date().formatted(.dateTime.weekday(days.count > 3 ? .narrow : .abbreviated))).font(.caption2).foregroundStyle(Color.muted)
                Text(day.day, format: .number)
                    .font(.callout.weight(day == today ? .semibold : .regular))
                    .foregroundStyle(day == today ? Color.onBrand : Color.primary)
                    .frame(width: 32, height: 32)
                    .background(day == today ? Color.brand : day == selected ? Color("Track") : .clear, in: .circle)
                HStack(spacing: 4) {
                    // With a few days, their names are below.
                    ForEach(days.count > 3 ? allDay.prefix(3) : []) { Circle().fill($0.color).frame(width: 4, height: 4) }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
        .accessibilityValue("\((items[day] ?? []).count) planned")
        .accessibilityHint("Opens the day")
    }

    private var hours: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(TimeText.clock(hour * 60))
                    .font(.caption2)
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .offset(y: -7)
                    .frame(width: timeWidth - 8, height: hourHeight, alignment: .topTrailing)
                    .padding(.trailing, 8)
                    .id(hour)
            }
        }
        .overlay(alignment: .topTrailing) { if isOneDay, days.contains(today) { nowLabel } }
        .accessibilityHidden(true)
    }

    /// The time it is now, with a dot in the accent color. It covers an hour that is close by.
    private var nowLabel: some View {
        TimelineView(.everyMinute) { clock in
            let minute = TimeText.minute(of: clock.date)
            HStack(spacing: 3) {
                Text(TimeText.clock(minute))
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Circle().fill(Color.brand).frame(width: 9, height: 9)
            }
            .frame(height: 16)
            .background(Color("Page"))
            .offset(y: Double(minute) / 60 * hourHeight - 8)
        }
        .padding(.trailing, 2)
    }

    private var lines: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { _ in
                Divider().frame(height: hourHeight, alignment: .top)
            }
        }
        .padding(.leading, timeWidth)
        .accessibilityHidden(true)
    }

    private func column(_ day: DayKey) -> some View {
        // Only one day has room for how far something is.
        Group {
            if isOneDay, day == today {
                TimelineView(.everyMinute) { blocks(on: day, now: TimeText.minute(of: $0.date)) }
            } else {
                blocks(on: day, now: nil)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hourHeight * 24)
        .padding(.trailing, isOneDay ? 16 : 0)
        .overlay(alignment: .leading) { if !isOneDay { Divider() } }
        // Behind the blocks, so it doesn't cross out their text.
        .background(alignment: .top) {
            if day == today { nowLine }
        }
    }

    private func blocks(on day: DayKey, now: Int?) -> some View {
        // The grid ends at midnight.
        let timed = (items[day] ?? []).filter { ($0.start ?? Timeline.minutesPerDay) < Timeline.minutesPerDay }
        let lanes = Timeline.lanes(for: timed.compactMap(\.timelineItem))
        // What allows overlap lies behind the rest.
        let ordered = timed.filter { lanes[$0.id] == nil } + timed.filter { lanes[$0.id] != nil }
        return GeometryReader { space in
            ForEach(ordered) { item in
                if let time = item.timelineItem {
                    let lane = lanes[item.id]
                    let width = space.size.width / Double(lane?.count ?? 1)
                    let size = CGSize(width: max(0, width - (isOneDay ? 4 : 2)), height: height(of: time))
                    Group {
                        if isOneDay {
                            HourBlock(
                                item: item, day: day, size: size,
                                minutesLeft: now.flatMap { $0 >= time.start && $0 < time.end ? time.end - $0 : nil },
                                clashes: hasClash(item, on: day), isBehind: lane == nil && time.duration > 30,
                                onOpen: { open(item, on: day) }
                            )
                        } else {
                            block(item, on: day, isBehind: lane == nil && time.duration > 30, isNarrow: width < 44)
                        }
                    }
                    .frame(width: size.width, height: size.height)
                    .offset(x: width * Double(lane?.index ?? 0) + 1, y: Double(time.start) / 60 * hourHeight)
                }
            }
        }
    }

    private func hasClash(_ item: AgendaItem, on day: DayKey) -> Bool {
        clashes.contains { $0.day == day && ($0.first.id == item.id || $0.second.id == item.id) }
    }

    /// Short things stay tall enough to tap, without covering what comes right after them by much.
    private func height(of time: TimelineItem) -> Double {
        max(isOneDay ? 28 : 20, Double(min(time.end, Timeline.minutesPerDay) - time.start) / 60 * hourHeight - (isOneDay ? 3 : 1))
    }

    private var nowLine: some View {
        TimelineView(.everyMinute) { clock in
            Rectangle()
                .fill(Color.brandText)
                .frame(height: 2)
                .offset(y: Double(TimeText.minute(of: clock.date)) / 60 * hourHeight)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func block(_ item: AgendaItem, on day: DayKey, isBehind: Bool, isNarrow: Bool) -> some View {
        let isDone = item.isDone(on: day)
        let start = item.start.map(TimeText.clock) ?? ""
        return Button { open(item, on: day) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    if hasClash(item, on: day) {
                        Image(systemName: "exclamationmark.triangle.fill").imageScale(.small).foregroundStyle(.orange)
                    }
                    if isDone && !isNarrow { Image(systemName: "checkmark").imageScale(.small) }
                    // Words don't fit in a narrow block.
                    Text(isNarrow && !item.emoji.isEmpty ? item.emoji : "\(item.emoji) \(item.title)")
                        .strikethrough(isDone)
                }
                if !isNarrow, days.count <= 3, let time = item.timelineItem, time.duration >= 45 {
                    Text("\(TimeText.clock(time.start)) – \(TimeText.clock(time.end % Timeline.minutesPerDay))")
                        .font(.caption2)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isDone ? Color.muted : item.isTask ? .primary : item.color.readable)
                .multilineTextAlignment(.leading)
                // Less than elsewhere, because a day is only 48 points wide on an iPhone.
                .padding(4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipShape(.rect(cornerRadius: 8))
                .background { BlockSurface(item: item, isBehind: isBehind, isFaint: isDone, corner: 8) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(item.title)
        .accessibilityValue(isDone ? "\(start), \(String(localized: "Done"))" : start)
    }

    private func open(_ item: AgendaItem, on day: DayKey) {
        switch item.content {
        case .task(let task): onEdit(task, day)
        case .tracker(let tracker): openedFeature = tracker.feature
        case .event(let event): openedEvent = event
        }
    }
}

/// A soft card for a task, and the color of its calendar for anything else.
private struct BlockSurface: View {
    let item: AgendaItem
    let isBehind: Bool
    let isFaint: Bool
    let corner: Double

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        if item.isTask, !isBehind {
            SoftSurface(shape: shape)
        } else {
            shape
                .fill(SoftTint(color: item.color, isFaint: isFaint || isBehind))
                // The lines of the hours don't show through.
                .background { if !isBehind { shape.fill(Color("Page")) } }
        }
    }
}

/// Something on the page of one day. What is going on now has the flowing color and the bar for its time, as on To Do.
private struct HourBlock: View {
    @Environment(\.modelContext) private var context
    let item: AgendaItem
    let day: DayKey
    let size: CGSize
    /// Set only while it is going on.
    let minutesLeft: Int?
    let clashes: Bool
    let isBehind: Bool
    let onOpen: () -> Void

    private var isDone: Bool { item.isDone(on: day) }
    private var isWide: Bool { size.width >= 240 }
    /// Next to something else it stays calm, because that can be going on too.
    private var isNow: Bool { minutesLeft != nil && !isDone && !isBehind && isWide && size.height >= 44 }
    private var hasBadge: Bool { !item.emoji.isEmpty && size.height >= (isWide ? 60 : 110) }
    private var hasCheck: Bool { item.isTask && size.height >= 44 }

    var body: some View {
        Button(action: onOpen) { label }
            .buttonStyle(.pressCard)
            .accessibilityLabel(item.title)
            .accessibilityValue(value)
            .overlay(alignment: .topTrailing) {
                if case .task(let task) = item.content, hasCheck {
                    Button { toggle(task) } label: {
                        CheckMark(isDone: isDone).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.press)
                    .padding(.top, hasBadge ? 8 : 0)
                    .padding(.trailing, 4)
                    .accessibilityLabel(isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
                }
            }
            .flowBackground(isOn: isNow)
            .background {
                if !isNow { BlockSurface(item: item, isBehind: isBehind, isFaint: isDone, corner: size.height < 44 ? 10 : 16) }
            }
    }

    private var value: String {
        let start = item.start.map(TimeText.clock) ?? ""
        return isDone ? "\(start), \(String(localized: "Done"))" : start
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 0) {
            let line = isWide || !hasBadge
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            line {
                if hasBadge { EmojiBadge(emoji: item.emoji, color: item.color, isDone: isDone) }
                words
            }
            Spacer(minLength: 0)
            if isNow, size.height >= 90, let minutesLeft, let time = item.timelineItem {
                ElapsedLine(minutesLeft: minutesLeft, from: time.start, to: time.end)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, size.height < 44 ? max(4, size.height / 2 - 10) : hasBadge ? 8 : 6)
        .padding(.bottom, isNow && size.height >= 90 ? 6 : 0)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(.rect(cornerRadius: 10))
        .contentShape(.rect)
    }

    @ViewBuilder
    private var words: some View {
        let words = VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(hasBadge || item.emoji.isEmpty ? item.title : "\(item.emoji) \(item.title)")
                    .font(size.height < 52 ? .footnote.weight(.semibold) : .headline)
                    .strikethrough(isDone)
                if clashes { Image(systemName: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange) }
            }
            if size.height >= 44, let time = item.timelineItem {
                Text(timeText(time)).font(.footnote).opacity(isColored ? 0.85 : 1).foregroundStyle(timeStyle)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        // Clear of the round mark, which lies on top.
        .padding(.trailing, hasCheck && (isWide || !hasBadge) ? 36 : 0)
        .padding(.top, hasBadge && isWide ? 2 : 0)
        if isColored { words.foregroundStyle(item.color.readable) } else { words.foregroundStyle(isDone ? .secondary : .primary) }
    }

    /// Whether the words have the color of the calendar.
    private var isColored: Bool { !item.isTask && !isNow && !isDone }

    private var timeStyle: AnyShapeStyle { isColored ? AnyShapeStyle(item.color.readable) : AnyShapeStyle(.lessImportant) }

    private func timeText(_ time: TimelineItem) -> String {
        let span = "\(TimeText.clock(time.start)) – \(TimeText.clock(time.end % Timeline.minutesPerDay))"
        guard isNow, let minutesLeft else { return span }
        return String(localized: "\(span), \(TimeText.duration(minutesLeft)) left")
    }

    private func toggle(_ task: PlannerTask) {
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { task.setCompleted(!isDone, on: day) }
        context.saveNow()
    }
}
