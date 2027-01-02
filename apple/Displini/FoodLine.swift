import DispliniKit
import SwiftData
import SwiftUI

/// What someone can still eat today, on To Do. A tap opens the food diary.
struct FoodLine: View {
    @Environment(\.dynamicTypeSize) private var size
    @Query private var meals: [Meal]
    @AppStorage(Setting.calorieGoal) private var goal = 2000
    @State private var opensDiary = false
    @State private var logs = false
    private let day: DayKey

    init(day: DayKey) {
        self.day = day
        let key = day.string
        _meals = Query(filter: #Predicate<Meal> { $0.dayString == key })
    }

    private var eaten: Int { meals.reduce(0) { $0 + $1.calories } }

    var body: some View {
        HStack(spacing: 12) {
            Button { opensDiary = true } label: {
                HStack(spacing: 12) {
                    if !size.isAccessibilitySize {
                        Image(systemName: Feature.food.symbol)
                            .font(.title3)
                            .foregroundStyle(Color.brandText)
                            .frame(width: 28)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        // The smaller text goes first when there is no room for both.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline) {
                                left
                                Spacer(minLength: 8)
                                if goal > 0 { Text("\(eaten) eaten").font(.footnote).foregroundStyle(Color.muted) }
                            }
                            left
                        }
                        if goal > 0 { ProgressLine(value: eaten, goal: goal, height: 6) }
                    }
                }
                .monospacedDigit()
                .contentShape(.rect)
            }
            .buttonStyle(.pressCard)
            .accessibilityLabel(Text(Feature.food.title))
            .accessibilityValue(leftText)
            LogButton { logs = true }.accessibilityLabel("Log food")
        }
        .rolls(eaten)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .cardBackground()
        .sheet(isPresented: $opensDiary) { FeatureSheet(feature: .food).leavesCard() }
        .sheet(isPresented: $logs) {
            FoodLogView(kind: .usual(at: TimeText.minute(of: Date())), day: day).leavesCard()
        }
    }

    private var left: some View {
        leftText.font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
    }

    private var leftText: Text {
        if goal <= 0 { return Text("\(eaten) kcal eaten") }
        return eaten > goal ? Text("\(eaten - goal) kcal over") : Text("\(goal - eaten) kcal left")
    }
}
