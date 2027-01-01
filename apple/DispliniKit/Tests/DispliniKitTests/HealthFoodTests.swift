import Foundation
import SwiftData
import Testing
@testable import DispliniKit

@MainActor
struct HealthFoodTests {
    private let noon = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 12))!

    private func sample(
        _ nutrient: HealthFoodSample.Nutrient, _ amount: Double, food: String = "Soup", appID: String = "a", date: Date? = nil
    ) -> HealthFoodSample {
        HealthFoodSample(nutrient, amount, food: food, app: "Diary", appID: appID, date: date ?? noon)
    }

    @Test func numbersOfOneFoodBecomeOneMeal() {
        let meals = HealthMeal.meals(from: [
            sample(.calories, 249.6), sample(.protein, 10), sample(.carbs, 30), sample(.fat, 8),
            sample(.calories, 90, food: "Apple"), sample(.calories, 250, appID: "b"),
        ])
        #expect(meals.count == 3)
        let soup = meals.first { $0.id.hasPrefix("a|") && $0.name == "Soup" }
        #expect(soup.map { [$0.calories, $0.protein, $0.carbs, $0.fat] } == [250, 10, 30, 8])
    }

    @Test func oddNumbersAndNamelessFood() {
        #expect(HealthMeal.meals(from: [sample(.calories, 0), sample(.fat, -5), sample(.carbs, .infinity)]).isEmpty)
        #expect(HealthMeal.meals(from: [sample(.calories, 100, food: "")]).first?.name == "Diary")
    }

    @Test func theDiaryFollowsHealth() throws {
        let container = try ModelContainer(
            for: Schema(DispliniSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let day = DayKey(noon)
        context.insert(Meal(name: "Own", kind: .lunch, day: day))
        func names() throws -> [String] { try context.fetch(FetchDescriptor<Meal>()).map(\.name).sorted() }
        func takeOver(_ samples: [HealthFoodSample], since: DayKey) throws -> Bool {
            let changed = try context.takeOver(HealthMeal.meals(from: samples), since: since)
            try context.save()
            return changed
        }

        #expect(try takeOver([sample(.calories, 250)], since: day))
        #expect(try names() == ["Own", "Soup"])
        // Reading the same again adds nothing.
        #expect(try !takeOver([sample(.calories, 250)], since: day))
        #expect(try names() == ["Own", "Soup"])
        // A changed amount changes the same meal.
        #expect(try takeOver([sample(.calories, 300)], since: day))
        let soup = try #require(try context.fetch(FetchDescriptor<Meal>()).first { $0.isFromHealth })
        #expect(soup.calories == 300 && soup.kind == .lunch && soup.healthSource == "Diary")
        #expect(!soup.copy(kind: .lunch, day: day).isFromHealth)
        // Older than what was looked up, so nothing says that it is gone.
        #expect(try !takeOver([], since: day.adding(days: 1)))
        #expect(try takeOver([], since: day))
        #expect(try names() == ["Own"])

        _ = try takeOver([sample(.calories, 250)], since: day)
        #expect(try context.deleteHealthMeals())
        try context.save()
        #expect(try names() == ["Own"])
    }
}
