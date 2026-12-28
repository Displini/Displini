import DispliniKit
import SwiftUI
import WidgetKit

// MARK: Reminders

/// What still has to be given a day, as on the Reminders tab.
struct RemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Reminders", provider: SummaryProvider()) { entry in
            RemindersWidgetView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.reminders.url)
        }
        .configurationDisplayName("Reminders")
        .description("Things to do that have no day yet.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

private struct RemindersWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SummaryEntry

    var body: some View {
        let all = entry.summary?.reminders ?? []
        let open = all.filter { !$0.isDone }
        // What was just ticked off stays below the rest, so that a mistake can be undone.
        let items = open + all.filter(\.isDone)
        let emptyText: LocalizedStringKey = entry.summary == nil ? "Open Displini to see your reminders" : "No reminders"
        Group {
            switch family {
            case .accessoryRectangular:
                NextLine(item: open.first, entry: entry, emptyText: emptyText, isReminder: true).privacySensitive()
            case .systemSmall:
                VStack(alignment: .leading, spacing: 0) {
                    SymbolHeader(title: "\(open.count) to do", symbol: "bell")
                    Spacer(minLength: 4)
                    NextItem(item: open.first, entry: entry, emptyText: emptyText, isReminder: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Reminders").font(.headline)
                        Text("\(open.count)").font(.headline).foregroundStyle(Color.muted)
                        Spacer(minLength: 0)
                        AddButton(colors: entry.colors, link: .addReminder)
                    }
                    ItemList(
                        items: items, entry: entry, most: family == .systemLarge ? 7 : 2,
                        emptyText: emptyText, isReminder: true
                    )
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

// MARK: Calendar

/// The month, and what is coming up.
struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Calendar", provider: SummaryProvider()) { entry in
            CalendarWidgetView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.calendar.url)
        }
        .configurationDisplayName("Calendar")
        .description("See the month and what is coming up.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct CalendarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SummaryEntry

    var body: some View {
        switch family {
        case .systemSmall:
            MonthView(entry: entry)
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                MonthView(entry: entry)
                ComingUp(entry: entry, most: 4)
            }
        default:
            VStack(spacing: 12) {
                MonthView(entry: entry).frame(height: 160)
                Divider()
                ComingUp(entry: entry, most: 6)
            }
        }
    }
}

private struct MonthView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: SummaryEntry

    private var calendar: Calendar {
        var calendar = Calendar.current
        if let first = entry.summary?.firstWeekday, (1...7).contains(first) { calendar.firstWeekday = first }
        return calendar
    }

    var body: some View {
        let today = entry.day
        let days = today.monthGrid(calendar: calendar)
        let shade = entry.colors.shade(scheme)
        VStack(spacing: 0) {
            Text(today.date(), format: .dateTime.month(.wide))
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { day in
                    Text(day.date(), format: .dateTime.weekday(.narrow))
                        .foregroundStyle(Color.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(days[start..<min(start + 7, days.count)], id: \.self) { day in
                        cell(day, isToday: day == today, isInMonth: day.month == today.month, shade: shade)
                    }
                }
            }
        }
        .font(.caption2)
        .monospacedDigit()
        // Six weeks have to fit in the smallest widget.
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(today.date(), format: .dateTime.weekday(.wide).day().month(.wide)))
    }

    @ViewBuilder
    private func cell(_ day: DayKey, isToday: Bool, isInMonth: Bool, shade: WidgetColors.Shade) -> some View {
        let isBusy = entry.summary?.busyDays.contains(day.string) ?? false
        // Days of other months only keep their place.
        Text("\(day.day)")
            .fontWeight(isToday ? .bold : .regular)
            .foregroundStyle(isToday ? Color(hex: shade.onFill) : .primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isToday { Circle().fill(Color(hex: shade.fill)).padding(-1).widgetAccentable() }
            }
            .overlay(alignment: .bottom) {
                if isBusy, !isToday { Circle().fill(Color.muted).frame(width: 3, height: 3) }
            }
            .opacity(isInMonth ? 1 : 0)
    }
}

/// The next things on the calendar, by day.
private struct ComingUp: View {
    private struct Line: Identifiable {
        let day: DayKey
        let item: WidgetEntry
        let startsDay: Bool
        var id: String { "\(day.string) \(item.id)" }
    }

    let entry: SummaryEntry
    let most: Int

    var body: some View {
        let lines = lines
        Group {
            if lines.isEmpty {
                Text(entry.summary == nil ? "Open Displini to see your calendar" : "Nothing coming up")
                    .font(.subheadline).foregroundStyle(Color.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ViewThatFits(in: .vertical) {
                    ForEach((1...most).reversed(), id: \.self) { list(lines.prefix($0)) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var lines: [Line] {
        (entry.summary?.days ?? []).flatMap { summary -> [Line] in
            guard let day = DayKey(summary.day), day >= entry.day else { return [] }
            let items = summary.calendar.filter { !$0.isDone }.schedule(after: day == entry.day ? entry.minute : 0)
            return items.enumerated().map { Line(day: day, item: $1, startsDay: $0 == 0) }
        }
    }

    private func list(_ shown: ArraySlice<Line>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(shown) { line in
                if line.startsDay { name(of: line.day) }
                HStack(spacing: 8) {
                    Capsule().fill(Color(hex: line.item.colorHex)).frame(width: 3, height: 16).widgetAccentable()
                    Text(line.item.title).font(.caption.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    if let start = line.item.start {
                        Text(ClockText.text(start, on: line.day))
                            .font(.caption).monospacedDigit().foregroundStyle(Color.muted).fixedSize()
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func name(of day: DayKey) -> some View {
        Group {
            if day == entry.day {
                Text("Today")
            } else if day == entry.day.adding(days: 1) {
                Text("Tomorrow")
            } else {
                Text(day.date(), format: .dateTime.weekday(.wide).day())
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Color.muted)
        .lineLimit(1)
    }
}

// MARK: AI

/// Goes straight to the AI tab.
struct AssistantWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Assistant", provider: SummaryProvider()) { entry in
            AssistantWidgetView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.assistant.url)
        }
        .configurationDisplayName("AI Assistant")
        .description("Ask or plan anything with one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

private struct AssistantWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: SummaryEntry

    var body: some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "sparkles").font(.title2).widgetAccentable()
            }
            .accessibilityLabel("AI Assistant")
        } else {
            let shade = entry.colors.shade(scheme)
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "sparkles")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color(hex: shade.onFill))
                    .frame(width: 36, height: 36)
                    .background(Color(hex: shade.fill), in: .circle)
                    .accessibilityHidden(true)
                Spacer(minLength: 4)
                Text("What do you want to plan?").font(.headline).minimumScaleFactor(0.7)
                Text("Ask the AI").font(.caption).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }
}
