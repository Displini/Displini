import DispliniKit
import SwiftData
import SwiftUI

/// What stands above the timeline: today's water, food and steps, and a text for the day.
struct DayHeader: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var size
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
        VStack(spacing: 8) {
            if showsAffirmation {
                text(Text(DailyText.affirmation(on: day)).font(.subheadline.weight(.medium)))
            }
            if showsQuote {
                let quote = DailyText.quote(on: day)
                text(Text("“\(quote.text)”").font(.subheadline.italic())
                    + Text("\n\(quote.author)").font(.caption).foregroundStyle(Color.muted))
            }
            if showsWater || showsFood {
                // Large text needs the whole width.
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    if showsWater { water }
                    if showsFood { food }
                }
                // Both as high as the highest.
                .fixedSize(horizontal: false, vertical: true)
            }
            if showsSteps { steps.fixedSize(horizontal: false, vertical: true) }
        }
        .sheet(item: $opened) { FeatureSheet(feature: $0) }
    }

    private func text(_ text: Text) -> some View {
        text
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
    }

    private var water: some View {
        goal(.water, value: waterUnit.amount(fromMl: drinks.reduce(0) { $0 + $1.ml }),
             of: waterUnit.amount(fromMl: waterGoalMl), unit: waterUnit.rawValue)
            // Beside the button that opens Water, not in it.
            .overlay(alignment: .topTrailing) {
                Button {
                    withAnimation(.feedback) { context.logWater(ml: waterUnit.ml(from: waterUnit.quickAmounts[0]), on: day) }
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 32, height: 32)
                        .background(Color.brand, in: .circle)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .padding(.trailing, 4)
                .accessibilityLabel("Add \(waterUnit.quickAmounts[0]) \(waterUnit.rawValue) of water")
            }
    }

    private var food: some View {
        goal(.food, value: meals.reduce(0) { $0 + $1.calories }, of: calorieGoal, unit: "kcal")
    }

    private var steps: some View {
        goal(.steps, value: stepDays.map(\.total).max() ?? 0, of: stepGoal, unit: String(localized: "steps"))
    }

    @ViewBuilder
    private func amount(_ value: Int, of goal: Int, unit: String) -> some View {
        Text(value, format: .number).font(.headline).contentTransition(.numericText())
        Text("of \(goal) \(unit)").font(.caption).foregroundStyle(Color.muted)
    }

    private func goal(_ feature: Feature, value: Int, of goal: Int, unit: String) -> some View {
        Button { opened = feature } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: feature.symbol)
                        .font(.body)
                        .foregroundStyle(Color.brandText)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(feature.title).font(.caption).foregroundStyle(Color.muted)
                        // Beside another card there may be no room for one line.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) { amount(value, of: goal, unit: unit) }
                            VStack(alignment: .leading, spacing: 0) { amount(value, of: goal, unit: unit) }
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    Spacer(minLength: feature == .water ? 36 : 0)
                }
                ProgressLine(value: value, goal: goal, color: .brand)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cardBackground()
        .accessibilityLabel(Text(feature.title))
        .accessibilityValue("\(value) of \(goal) \(unit)")
    }
}
