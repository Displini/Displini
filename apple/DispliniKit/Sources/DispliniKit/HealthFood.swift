import Foundation
import SwiftData

/// One number that another app wrote in Apple Health about something that was eaten.
public struct HealthFoodSample: Sendable {
    public enum Nutrient: Sendable { case calories, protein, carbs, fat }

    public var nutrient: Nutrient
    /// In kcal, or in grams.
    public var amount: Double
    /// Empty when the app didn't say what was eaten.
    public var food: String
    public var app: String
    public var appID: String
    public var date: Date

    public init(_ nutrient: Nutrient, _ amount: Double, food: String, app: String, appID: String, date: Date) {
        self.nutrient = nutrient
        self.amount = amount
        self.food = food
        self.app = app
        self.appID = appID
        self.date = date
    }
}

/// Something that was eaten, put together from the separate numbers in Apple Health.
public struct HealthMeal: Equatable, Sendable {
    /// Stays the same when the other app changes the amounts.
    public var id: String
    public var name: String
    public var app: String
    public var date: Date
    public var calories = 0
    public var protein = 0
    public var carbs = 0
    public var fat = 0

    /// Health keeps calories, protein, carbs and fat apart. What one app wrote for the same food and time belongs
    /// together.
    public static func meals(from samples: [HealthFoodSample]) -> [HealthMeal] {
        let groups = Dictionary(grouping: samples) {
            "\($0.appID)|\(Int($0.date.timeIntervalSince1970))|\($0.food)"
        }
        return groups.compactMap { id, samples in
            let first = samples[0]
            func total(_ nutrient: HealthFoodSample.Nutrient) -> Int {
                let sum = samples.reduce(0) { $0 + ($1.nutrient == nutrient ? $1.amount : 0) }
                // Another app wrote this, so it can be anything.
                return sum.isFinite ? Int(min(max(0, sum), 100_000).rounded()) : 0
            }
            let meal = HealthMeal(
                id: id, name: first.food.isEmpty ? first.app : first.food, app: first.app, date: first.date,
                calories: total(.calories), protein: total(.protein), carbs: total(.carbs), fat: total(.fat)
            )
            return meal.calories + meal.protein + meal.carbs + meal.fat > 0 ? meal : nil
        }
        .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }
}

extension ModelContext {
    /// Makes the meals from Apple Health since a day the same as what is there now. Doesn't save.
    ///
    /// Returns whether anything changed. What the person logged in Displini is never touched.
    public func takeOver(_ meals: [HealthMeal], since first: DayKey) throws -> Bool {
        var known: [String: Meal] = [:]
        for meal in try healthMeals() { known[meal.healthID] = meal }
        var changed = false
        for new in meals {
            let day = DayKey(new.date)
            let minute = Calendar.current.component(.hour, from: new.date) * 60
                + Calendar.current.component(.minute, from: new.date)
            let kind = Meal.Kind.usual(at: minute)
            let meal: Meal
            if let old = known.removeValue(forKey: new.id) {
                let isSame = old.dayString == day.string && old.kindRaw == kind.rawValue
                    && [old.calories, old.protein, old.carbs, old.fat] == [new.calories, new.protein, new.carbs, new.fat]
                if isSame { continue }
                meal = old
            } else {
                meal = Meal(name: new.name, kind: kind, day: day)
                meal.healthID = new.id
                meal.healthSource = new.app
                meal.createdAt = new.date
                insert(meal)
            }
            meal.dayString = day.string
            meal.kindRaw = kind.rawValue
            (meal.calories, meal.protein, meal.carbs, meal.fat) = (new.calories, new.protein, new.carbs, new.fat)
            changed = true
        }
        // Deleted in the other app. Older ones weren't looked up, so they stay.
        for meal in known.values where meal.dayString >= first.string {
            delete(meal)
            changed = true
        }
        return changed
    }

    /// Returns whether there were any. Doesn't save.
    public func deleteHealthMeals() throws -> Bool {
        let meals = try healthMeals()
        for meal in meals { delete(meal) }
        return !meals.isEmpty
    }

    private func healthMeals() throws -> [Meal] {
        try fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.healthID != "" }))
    }
}
