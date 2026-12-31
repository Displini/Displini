import DispliniKit
import SwiftUI
import WidgetKit

// MARK: Food

/// What someone ate today. A tap opens Food to log more.
struct FoodWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Food", provider: SummaryProvider()) { entry in
            FoodWidgetView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.food.url)
        }
        .configurationDisplayName("Food")
        .description("See what you ate today, and log a meal.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

private struct FoodWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SummaryEntry

    var body: some View {
        let day = entry.day.string
        let food = entry.summary?.food.on(day)
            ?? WidgetFood(day: day, calories: 0, calorieGoal: 2000, protein: 0, proteinGoal: 150)
        let fraction = food.calorieGoal > 0 ? min(1, Double(food.calories) / Double(food.calorieGoal)) : 0
        if family == .accessoryCircular {
            Gauge(value: fraction) {
                Image(systemName: "fork.knife")
            } currentValueLabel: {
                Text("\(food.calories)")
            }
            .gaugeStyle(.accessoryCircular)
            .accessibilityLabel("Food")
            .accessibilityValue("\(food.calories) of \(food.calorieGoal) kcal")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                RingHeader(title: "Food", symbol: "fork.knife", fraction: fraction, colors: entry.colors)
                Spacer(minLength: 4)
                Text("\(food.calories) kcal").font(.title3.weight(.semibold)).monospacedDigit()
                Text("of \(food.calorieGoal) kcal").font(.caption).foregroundStyle(Color.muted)
                Text("Protein \(food.protein) of \(food.proteinGoal) g")
                    .font(.caption).foregroundStyle(Color.muted).padding(.top, 8)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }
}

// MARK: Medication

/// Today's doses, with a tick box. Someone who adds this chooses to show the names on their home screen.
struct MedicationWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Medication", provider: SummaryProvider()) { entry in
            MedicationWidgetView(entry: entry)
                .privacySensitive()
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.medication.url)
        }
        .configurationDisplayName("Medication")
        .description("Shows the names of your medication, and ticks off what you took.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct MedicationWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SummaryEntry

    var body: some View {
        let doses = entry.today?.doses ?? []
        let agenda = doses.agenda(at: entry.minute)
        // A dose that was missed comes first here, unlike a task.
        let open = agenda.filter { !$0.isDone }.sorted { ($0.start ?? .max, $0.id) < ($1.start ?? .max, $1.id) }
        let taken = doses.count - open.count
        let emptyText: LocalizedStringKey = entry.today == nil
            ? "Open Displini to see your medication" : doses.isEmpty ? "No medication today" : "All taken"
        Group {
            switch family {
            case .accessoryRectangular:
                NextLine(item: open.first, entry: entry, emptyText: emptyText)
            case .systemSmall:
                VStack(alignment: .leading, spacing: 0) {
                    SymbolHeader(title: "\(taken) of \(doses.count) taken", symbol: "pills.fill")
                    Spacer(minLength: 4)
                    NextItem(item: open.first, entry: entry, emptyText: emptyText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 8) {
                    SymbolHeader(title: "\(taken) of \(doses.count) taken", symbol: "pills.fill")
                    ItemList(items: open + agenda.filter(\.isDone), entry: entry, most: 2, emptyText: emptyText)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

// MARK: Cycle

/// The day of the cycle and when the next period is expected. Only for someone who adds it.
struct CycleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Cycle", provider: SummaryProvider()) { entry in
            CycleWidgetView(entry: entry)
                .privacySensitive()
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.cycle.url)
        }
        .configurationDisplayName("Menstrual Cycle")
        .description("Shows the day of your cycle and an estimate of your next period.")
        .supportedFamilies([.systemSmall])
    }
}

private struct CycleWidgetView: View {
    let entry: SummaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SymbolHeader(title: "Cycle", symbol: "heart.fill")
            Spacer(minLength: 4)
            if let cycle = entry.summary?.cycle, let day = cycle.cycleDay(on: entry.day), let left = cycle.daysLeft(on: entry.day) {
                Text("Day \(day)").font(.title3.weight(.semibold)).monospacedDigit()
                Text(expectation(left)).font(.caption).foregroundStyle(Color.muted).lineLimit(3)
            } else {
                Text("Log your period to see an estimate").font(.subheadline).foregroundStyle(Color.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func expectation(_ left: Int) -> LocalizedStringKey {
        switch left {
        case 0: "Period expected today"
        case 1: "Period expected tomorrow"
        case 2...: "Period expected in \(left) days"
        case -1: "Period was expected yesterday"
        default: "Period was expected \(-left) days ago"
        }
    }
}

// MARK: Journal

/// The question of the day. What someone wrote never shows.
struct JournalWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Journal", provider: SummaryProvider()) { entry in
            JournalWidgetView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.journal.url)
        }
        .configurationDisplayName("Journal")
        .description("A question each day to write about.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct JournalWidgetView: View {
    let entry: SummaryEntry

    var body: some View {
        let hasWritten = entry.summary?.journalDay == entry.day.string
        VStack(alignment: .leading, spacing: 0) {
            SymbolHeader(title: "Journal", symbol: "book.fill")
            Spacer(minLength: 4)
            Text(entry.today?.prompt ?? String(localized: "How was your day?"))
                .font(.subheadline.weight(.semibold))
                .minimumScaleFactor(0.8)
            Label(
                hasWritten ? "Written today" : "Tap to write",
                systemImage: hasWritten ? "checkmark.circle.fill" : "square.and.pencil"
            )
            .font(.caption)
            .foregroundStyle(Color.muted)
            .lineLimit(1)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
