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

    private let hourHeight = 48.0
    private let timeWidth = 44.0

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
                    .padding(.bottom, 8)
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
                    Button { open(item, on: day) } label: {
                        let isDone = item.isDone(on: day)
                        HStack(spacing: 4) {
                            if isDone { Image(systemName: "checkmark").accessibilityHidden(true) }
                            Text("\(item.emoji) \(item.title)").strikethrough(isDone).lineLimit(1)
                        }
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(isDone ? Color.muted : .primary)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 32)
                        .background(item.color.opacity(isDone ? 0.15 : 0.4), in: .rect(cornerRadius: 8))
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(item.title)
                    .accessibilityValue(item.isDone(on: day) ? Text("Done") : Text(verbatim: ""))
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
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(item.isDone(on: day) ? Color.muted : .primary)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                                .background(item.color.opacity(item.isDone(on: day) ? 0.15 : 0.4), in: .rect(cornerRadius: 6))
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
                    .foregroundStyle(day == selected ? Color("Page") : Color.primary)
                    .frame(width: 32, height: 32)
                    .background {
                        Circle().fill(day == selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.clear))
                        Circle().strokeBorder(day == today && day != selected ? Color.brand : .clear, lineWidth: 2)
                    }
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
        .accessibilityHidden(true)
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
                    block(item, on: day, isBehind: lane == nil && time.duration > 30, isNarrow: width < 44)
                        .frame(width: max(0, width - 2), height: height(of: time))
                        .offset(x: width * Double(lane?.index ?? 0) + 1, y: Double(time.start) / 60 * hourHeight)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hourHeight * 24)
        .overlay(alignment: .leading) { Divider() }
        // Behind the blocks, so it doesn't cross out their text.
        .background(alignment: .top) {
            if day == today { nowLine }
        }
    }

    /// Short things stay tall enough to tap, without covering what comes right after them by much.
    private func height(of time: TimelineItem) -> Double {
        max(20, Double(min(time.end, Timeline.minutesPerDay) - time.start) / 60 * hourHeight - 1)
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
                    if clashes.contains(where: { $0.day == day && ($0.first.id == item.id || $0.second.id == item.id) }) {
                        Image(systemName: "exclamationmark.triangle.fill").imageScale(.small).foregroundStyle(.orange)
                    }
                    if isDone && !isNarrow { Image(systemName: "checkmark").imageScale(.small) }
                    // Words don't fit in a narrow block.
                    Text(isNarrow && !item.emoji.isEmpty ? item.emoji : "\(item.emoji) \(item.title)")
                        .strikethrough(isDone)
                }
                if days.count <= 3, !isNarrow, let time = item.timelineItem, time.duration >= 45 {
                    Text("\(TimeText.clock(time.start)) – \(TimeText.clock(time.end % Timeline.minutesPerDay))")
                        .font(.caption2)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
                .font(days.count > 1 ? .caption2.weight(.medium) : .footnote.weight(.medium))
                .foregroundStyle(isDone ? Color.muted : .primary)
                .multilineTextAlignment(.leading)
                // Less than elsewhere, because a day is only 48 points wide on an iPhone.
                .padding(2)
                .padding(.leading, 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(item.color.opacity(isBehind || isDone ? 0.15 : 0.4), in: .rect(cornerRadius: 6))
                .overlay(alignment: .leading) {
                    Rectangle().fill(item.color.opacity(isDone ? 0.4 : 1)).frame(width: 3)
                }
                .background(isBehind ? Color.clear : Color("Card"), in: .rect(cornerRadius: 6))
                .clipShape(.rect(cornerRadius: 6))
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
