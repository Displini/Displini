import AppIntents
import DispliniKit
import SwiftUI
import WidgetKit

/// How much water someone drank today, with a button for one more glass.
struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Water", provider: SummaryProvider()) { entry in
            WaterView(entry: entry)
                .containerBackground(Color("Card"), for: .widget)
                .widgetURL(WidgetLink.water.url)
        }
        .configurationDisplayName("Water")
        .description("Log a glass of water with one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

private struct WaterView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: SummaryEntry

    private var water: WidgetWater {
        entry.summary?.water ?? WidgetWater(day: entry.day.string, ml: 0, goalMl: 2000, unit: .ml)
    }
    private var ml: Int { water.ml(on: entry.day.string) }
    private var fraction: Double { water.goalMl > 0 ? min(1, Double(ml) / Double(water.goalMl)) : 0 }
    private var amount: Int { water.unit.amount(fromMl: ml) }
    private var goal: Int { water.unit.amount(fromMl: water.goalMl) }

    var body: some View {
        if family == .accessoryCircular {
            Gauge(value: fraction) {
                Image(systemName: "drop.fill")
            } currentValueLabel: {
                Text("\(amount)")
            }
            .gaugeStyle(.accessoryCircular)
            .accessibilityLabel("Water")
            .accessibilityValue("\(amount) of \(goal) \(water.unit.rawValue)")
        } else {
            small.dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    private var small: some View {
        let shade = entry.colors.shade(scheme)
        let glass = water.unit.quickAmounts[0]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Water").font(.headline)
                Spacer(minLength: 4)
                Ring(fraction: fraction, color: Color(hex: shade.fill), width: 4)
                    .overlay { Image(systemName: "drop.fill").font(.caption).foregroundStyle(Color.muted) }
                    .frame(width: 36, height: 36)
            }
            Spacer(minLength: 4)
            Text("\(amount) \(water.unit.rawValue)")
                .font(.title3.weight(.semibold)).monospacedDigit()
                .contentTransition(.numericText())
            Text("of \(goal) \(water.unit.rawValue)").font(.caption).foregroundStyle(Color.muted)
            Button(intent: DrinkIntent(ml: water.unit.ml(from: glass))) {
                Label("\(glass) \(water.unit.rawValue)", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: shade.onFill))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Color(hex: shade.fill), in: .rect(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .accessibilityLabel("Add \(glass) \(water.unit.rawValue)")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}
