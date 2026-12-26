import DispliniKit
import SwiftData
import SwiftUI

/// What stands above the timeline: today's water, food and steps, and a text for the day.
struct DayHeader: View {
    @Environment(\.modelContext) private var context
    @Query private var drinks: [WaterDrink]
    @Query private var meals: [Meal]
    @Query private var stepDays: [StepDay]
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.waterGoalMl) private var waterGoalMl = 2000
    @AppStorage(Setting.waterUnit) private var waterUnit = WaterUnit.ml
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.calorieGoal) private var calorieGoal = 2000
    @AppStorage(Setting.showsSteps) private var showsSteps = false
    @AppStorage(Setting.stepGoal) private var stepGoal = 10_000
    @AppStorage(Setting.showsQuote) private var showsQuote = false
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = false
    @State private var opened: Feature?
    private let day: DayKey

    init(day: DayKey) {
        self.day = day
        let key = day.string
        _drinks = Query(filter: #Predicate<WaterDrink> { $0.dayString == key })
        _meals = Query(filter: #Predicate<Meal> { $0.dayString == key })
        _stepDays = Query(filter: #Predicate<StepDay> { $0.dayString == key })
    }

    var body: some View {
        VStack(spacing: 10) {
            if showsAffirmation {
                text(Text(DailyText.affirmation(on: day)).font(.subheadline.weight(.medium)))
            }
            if showsQuote {
                let quote = DailyText.quote(on: day)
                text(Text("“\(quote.text)”").font(.subheadline.italic())
                    + Text("\n\(quote.author)").font(.caption).foregroundStyle(.secondary))
            }
            if showsWater || showsFood {
                HStack(spacing: 10) {
                    if showsWater { water }
                    if showsFood { food }
                }
            }
            if showsSteps { steps }
        }
        .sheet(item: $opened) { FeatureSheet(feature: $0) }
    }

    private func text(_ text: Text) -> some View {
        text
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground(tint: Color.brand)
    }

    private var water: some View {
        HStack(spacing: 4) {
            goal(.water, value: waterUnit.amount(fromMl: drinks.reduce(0) { $0 + $1.ml }),
                 of: waterUnit.amount(fromMl: waterGoalMl), unit: waterUnit.rawValue)
            Button {
                withAnimation(.snappy) { context.logWater(ml: waterUnit.ml(from: waterUnit.quickAmounts[0]), on: day) }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Feature.water.color)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(waterUnit.quickAmounts[0]) \(waterUnit.rawValue) of water")
        }
        .padding(.leading, 12)
        .cardBackground(tint: Feature.water.color)
    }

    private var food: some View {
        goal(.food, value: meals.reduce(0) { $0 + $1.calories }, of: calorieGoal, unit: "kcal")
            .padding(.horizontal, 12)
            .cardBackground(tint: Feature.food.color)
    }

    private var steps: some View {
        goal(.steps, value: stepDays.map(\.total).max() ?? 0, of: stepGoal, unit: String(localized: "steps"))
            .padding(.horizontal, 12)
            .cardBackground(tint: Feature.steps.color)
    }

    private func goal(_ feature: Feature, value: Int, of goal: Int, unit: String) -> some View {
        Button { opened = feature } label: {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text("\(value) / \(goal) \(unit)").monospacedDigit().contentTransition(.numericText())
                } icon: {
                    Image(systemName: feature.symbol).foregroundStyle(feature.color)
                }
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                ProgressLine(value: value, goal: goal, color: feature.color)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(feature.title))
        .accessibilityValue("\(value) of \(goal) \(unit)")
    }
}
