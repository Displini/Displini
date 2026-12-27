import DispliniKit
import SwiftUI
import WidgetKit

/// What is next today, on the home screen and the lock screen.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Today", provider: SummaryProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.today.url)
        }
        .configurationDisplayName("Today")
        .description("See what is next and tick it off.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

private struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SummaryEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: CircularDay(entry: entry)
            case .accessoryRectangular: NextUp(entry: entry)
            case .accessoryInline: InlineNext(entry: entry)
            case .systemMedium: MediumDay(entry: entry)
            case .systemLarge: LargeDay(entry: entry)
            default: SmallDay(entry: entry)
            }
        }
        // The lock screen hides this until the iPhone is unlocked, for someone who chose that.
        .privacySensitive(family.isOnLockScreen)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

private extension WidgetFamily {
    var isOnLockScreen: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: true
        default: false
        }
    }
}

private extension SummaryEntry {
    var agenda: [WidgetEntry] { today?.agenda(at: minute) ?? [] }
    /// What is not done yet, the first one first.
    var next: WidgetEntry? { agenda.first { !$0.isDone } }
    var fraction: Double { today.map { $0.total > 0 ? Double($0.done) / Double($0.total) : 0 } ?? 0 }

    /// Why there is nothing to show.
    var emptyText: LocalizedStringKey {
        guard let today else { return "Open Displini to see your day" }
        return today.total > 0 && today.done == today.total ? "All done" : "Nothing planned"
    }
}

// MARK: Home screen

private struct SmallDay: View {
    let entry: SummaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                DayName(day: entry.day)
                Spacer(minLength: 4)
                DayRing(entry: entry, size: 36)
            }
            Spacer(minLength: 4)
            if let next = entry.next {
                HStack(spacing: 0) {
                    Badge(entry: next)
                    Spacer(minLength: 0)
                    if next.isCheckable { Tick(entry: next, day: entry.day).padding(.trailing, -6) }
                }
                Text(next.title).font(.subheadline.weight(.semibold)).lineLimit(2).padding(.top, 2)
                TimeLine(entry: next, moment: entry)
            } else {
                Text(entry.emptyText).font(.subheadline).foregroundStyle(Color.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumDay: View {
    let entry: SummaryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading) {
                DayName(day: entry.day)
                Spacer(minLength: 4)
                DayRing(entry: entry, size: 48)
            }
            .frame(width: 72, alignment: .leading)
            Agenda(entry: entry, most: 3)
        }
    }
}

private struct LargeDay: View {
    let entry: SummaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                DayRing(entry: entry, size: 40)
                DayName(day: entry.day)
                Spacer(minLength: 0)
                AddButton(colors: entry.colors)
            }
            Divider()
            Agenda(entry: entry, most: 7)
        }
    }
}

private struct DayName: View {
    let day: DayKey

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.date(), format: .dateTime.weekday(.wide)).font(.caption).foregroundStyle(Color.muted)
            Text(day.date(), format: .dateTime.day().month(.abbreviated)).font(.headline)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// How much of the day is done.
private struct DayRing: View {
    @Environment(\.colorScheme) private var scheme
    let entry: SummaryEntry
    let size: Double

    var body: some View {
        let done = entry.today?.done ?? 0, total = entry.today?.total ?? 0
        Ring(fraction: entry.fraction, color: Color(hex: entry.colors.shade(scheme).fill), width: 4)
            .overlay {
                if total > 0 {
                    Text("\(done)/\(total)").font(.caption2.weight(.semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6).padding(7)
                }
            }
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(done) of \(total) done")
    }
}

private struct AddButton: View {
    @Environment(\.colorScheme) private var scheme
    let colors: WidgetColors

    var body: some View {
        let shade = colors.shade(scheme)
        Link(destination: WidgetLink.add.url) {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(hex: shade.onFill))
                .frame(width: 36, height: 36)
                .background(Color(hex: shade.fill), in: .circle)
        }
        .accessibilityLabel("Add Task")
    }
}

/// As many rows as fit.
private struct Agenda: View {
    let entry: SummaryEntry
    let most: Int

    var body: some View {
        let agenda = entry.agenda
        if agenda.isEmpty {
            Text(entry.emptyText).font(.subheadline).foregroundStyle(Color.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ViewThatFits(in: .vertical) {
                ForEach((1...most).reversed(), id: \.self) { rows(agenda.prefix($0)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func rows(_ shown: ArraySlice<WidgetEntry>) -> some View {
        VStack(spacing: 4) {
            ForEach(shown) { Row(item: $0, entry: entry) }
        }
    }
}

private struct Row: View {
    let item: WidgetEntry
    let entry: SummaryEntry

    var body: some View {
        HStack(spacing: 8) {
            Badge(entry: item)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? Color.muted : .primary)
                    .lineLimit(1)
                TimeLine(entry: item, moment: entry)
            }
            Spacer(minLength: 0)
            if item.isCheckable { Tick(entry: item, day: entry.day).padding(.trailing, -6) }
        }
        .frame(minHeight: 36)
    }
}

// MARK: Lock screen

private struct CircularDay: View {
    let entry: SummaryEntry

    var body: some View {
        let done = entry.today?.done ?? 0, total = entry.today?.total ?? 0
        Gauge(value: entry.fraction) {
            Image(systemName: "checkmark")
        } currentValueLabel: {
            Text("\(done)/\(total)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel("\(done) of \(total) done")
    }
}

private struct NextUp: View {
    let entry: SummaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let next = entry.next {
                Text(next.title).font(.headline).lineLimit(2).widgetAccentable()
                TimeLine(entry: next, moment: entry)
            } else {
                Text(entry.emptyText).font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InlineNext: View {
    let entry: SummaryEntry

    var body: some View {
        if let next = entry.next {
            if let start = next.start {
                Text("\(ClockText.text(start, on: entry.day)) \(next.title)")
            } else {
                Text(next.title)
            }
        } else {
            Text(entry.emptyText)
        }
    }
}
