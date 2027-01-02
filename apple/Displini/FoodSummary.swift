import DispliniKit
import SwiftData
import SwiftUI

/// What someone can still eat today, with a bar that fills up.
struct CalorieSummary: View {
    @Environment(\.dynamicTypeSize) private var size
    let eaten: Int
    let goal: Int

    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        VStack(alignment: .leading, spacing: 12) {
            Text(left)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(eaten)))
                .fixedSize(horizontal: false, vertical: true)
            ProgressLine(value: eaten, goal: goal, height: 12)
            layout {
                Text("\(eaten) eaten").foregroundStyle(Color.brandText)
                if !size.isAccessibilitySize { Spacer() }
                Text("Goal: \(goal)").foregroundStyle(Color.muted)
            }
            .font(.subheadline)
            .monospacedDigit()
        }
        .animation(.filling, value: eaten)
        .padding(.vertical, 8)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calorieSummary")
    }

    private var left: LocalizedStringKey {
        let amount = Text(abs(goal - eaten), format: .number).font(.title.bold())
        return eaten > goal ? "You ate \(amount) calories over your goal" : "You can still eat \(amount) calories"
    }
}

/// What someone burned on a day: what Apple Health measured, or else an estimate from the steps, which needs someone's
/// height and weight.
struct BurnedRow: View {
    @Query private var stepDays: [StepDay]
    @AppStorage(Setting.heightCm) private var heightCm = 0.0
    @AppStorage(Setting.weightKg) private var weightKg = 0.0
    private let day: DayKey
    private let onAddBody: () -> Void

    init(day: DayKey, onAddBody: @escaping () -> Void) {
        let key = day.string
        _stepDays = Query(filter: #Predicate<StepDay> { $0.dayString == key })
        self.day = day
        self.onAddBody = onAddBody
    }

    var body: some View {
        let steps = stepDays.map(\.total).max() ?? 0
        let estimate = WalkingEnergy.calories(steps: steps, heightCm: heightCm, weightKg: weightKg)
        let measured = HealthStore.shared.burned[day] ?? 0
        // Never added up, because the steps are in both. Without a watch, Health may only have one workout of a whole
        // day, so the higher one counts.
        if measured > 0, measured >= estimate ?? 0 {
            row(measured, source: "Measured by Apple Health")
        } else if let estimate {
            row(estimate, source: "Estimated from \(steps) steps")
        } else {
            Button("Add your height and weight to see what you burn", systemImage: "flame", action: onAddBody)
                .tint(.primary)
        }
    }

    private func row(_ calories: Int, source: LocalizedStringKey) -> some View {
        NavigationLink { FeatureScreen(feature: .steps) } label: {
            Label {
                VStack(alignment: .leading) {
                    Text("\(calories) calories burned").monospacedDigit()
                    Text(source).font(.caption).foregroundStyle(Color.muted)
                }
            } icon: {
                Image(systemName: "flame.fill").foregroundStyle(Color.brandText)
            }
        }
    }
}

/// How much of something was eaten, in grams. A goal of 0 means that there is none.
struct Nutrient {
    let grams: Int
    let goal: Int

    init(_ grams: Int, of goal: Int) { (self.grams, self.goal) = (grams, goal) }

    var fraction: Double { goal > 0 ? max(0, Double(grams) / Double(goal)) : 0 }
}

/// Carbs, protein and fat next to each other, each with a ring in its own color.
struct NutrientRings: View {
    @Environment(\.dynamicTypeSize) private var size
    let carbs: Nutrient
    let protein: Nutrient
    let fat: Nutrient

    var body: some View {
        // Three rings don't fit next to each other with the largest text.
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 24)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            NutrientRing(title: "Carbs", symbol: "leaf.fill", color: Color(hex: "D81B60"), nutrient: carbs)
            NutrientRing(title: "Protein", symbol: "fish.fill", color: Color(hex: "1E88E5"), nutrient: protein)
            NutrientRing(title: "Fat", symbol: "drop.halffull", color: Color(hex: "E65100"), nutrient: fat)
        }
        .padding(.vertical, 8)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

private struct NutrientRing: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color
    let nutrient: Nutrient
    @State private var isShown = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(title).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.subheadline.weight(.medium))
            ProgressRing(
                fraction: isShown ? min(1, nutrient.fraction) : 0, width: 8, color: color, track: .primary.opacity(0.1)
            )
            .frame(maxWidth: 88)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Text(nutrient.goal > 0 ? nutrient.fraction.formatted(.percent.precision(.fractionLength(0))) : "–")
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .contentTransition(.numericText(value: nutrient.fraction))
                    .padding(12)
            }
            Text(amount)
                .font(.footnote)
                .foregroundStyle(Color.muted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .animation(.filling, value: isShown)
        .animation(.filling, value: nutrient.grams)
        .onAppear { isShown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(amount))
    }

    private var amount: LocalizedStringKey {
        nutrient.goal > 0 ? "\(nutrient.grams) of \(nutrient.goal) g" : "\(nutrient.grams) g"
    }
}
