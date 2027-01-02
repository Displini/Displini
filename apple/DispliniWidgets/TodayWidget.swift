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
            case .accessoryRectangular: NextLine(item: entry.next, entry: entry, emptyText: entry.emptyText)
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

private extension SummaryEntry {
    var agenda: [WidgetEntry] { today?.entries.agenda(at: minute) ?? [] }
    /// What is not done yet, the first one first.
    var next: WidgetEntry? { agenda.first { !$0.isDone } }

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
            NextItem(item: entry.next, entry: entry, emptyText: entry.emptyText)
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
            ItemList(items: entry.agenda, entry: entry, most: 3, emptyText: entry.emptyText)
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
            ItemList(items: entry.agenda, entry: entry, most: 7, emptyText: entry.emptyText)
        }
    }
}

// MARK: Lock screen

private struct CircularDay: View {
    let entry: SummaryEntry

    var body: some View {
        let done = entry.today?.done ?? 0, total = entry.today?.total ?? 0
        Gauge(value: total > 0 ? Double(done) / Double(total) : 0) {
            Image(systemName: "checkmark")
        } currentValueLabel: {
            Text("\(done)/\(total)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel("\(done) of \(total) done")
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
