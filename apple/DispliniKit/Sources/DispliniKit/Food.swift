import Foundation

/// Energy in kcal, and the rest in grams.
public struct Nutrition: Hashable, Sendable {
    public var calories: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public init(calories: Double, protein: Double, carbs: Double, fat: Double) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    /// What is in `grams`, when these are the numbers for 100 grams.
    public func amount(grams: Int) -> Nutrition {
        let share = Double(max(0, grams)) / 100
        return Nutrition(calories: calories * share, protein: protein * share, carbs: carbs * share, fat: fat * share)
    }
}

/// Something to eat, with what is in 100 grams of it.
public struct FoodItem: Hashable, Sendable {
    public var name: String
    /// More words to find it by.
    public var otherNames: String
    public var per100: Nutrition
    public var portionGrams: Int
    /// Such as "slice", or empty.
    public var portionName: String
    /// Measured in milliliters, where one counts as a gram.
    public var isDrink: Bool

    public init(
        name: String, otherNames: String = "", per100: Nutrition, portionGrams: Int = 100, portionName: String = "",
        isDrink: Bool = false
    ) {
        self.name = name
        self.otherNames = otherNames
        self.per100 = per100
        self.portionGrams = portionGrams
        self.portionName = portionName
        self.isDrink = isDrink
    }
}

public enum FoodSearch {
    /// The items in which every typed word starts a word, with whole words first.
    public static func matches<Item>(_ query: String, in items: [Item], text: (Item) -> String) -> [Item] {
        let wanted = words(query)
        guard !wanted.isEmpty else { return items }
        var whole: [Item] = [], partly: [Item] = []
        for item in items {
            let present = words(text(item))
            guard wanted.allSatisfy({ word in present.contains { $0.hasPrefix(word) } }) else { continue }
            if wanted.allSatisfy({ present.contains($0) }) { whole.append(item) } else { partly.append(item) }
        }
        return whole + partly
    }

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}

/// Works out how much someone could eat in a day. It is an estimate, and only for adults.
public struct BodyProfile: Hashable, Sendable {
    public enum Sex: String, CaseIterable, Sendable {
        case female, male, unspecified
    }

    public enum Activity: String, CaseIterable, Sendable {
        case sedentary, light, moderate, active, veryActive

        var factor: Double {
            switch self {
            case .sedentary: 1.2
            case .light: 1.375
            case .moderate: 1.55
            case .active: 1.725
            case .veryActive: 1.9
            }
        }
    }

    public enum Aim: String, CaseIterable, Sendable {
        case lose, keep, gain
    }

    public struct Goals: Hashable, Sendable {
        public let calories: Int
        /// In grams, like carbs and fat.
        public let protein: Int
        public let carbs: Int
        public let fat: Int
    }

    public static let adultAge = 18

    public var sex: Sex
    public var age: Int
    public var heightCm: Double
    public var weightKg: Double
    public var activity: Activity
    public var aim: Aim

    public init(sex: Sex, age: Int, heightCm: Double, weightKg: Double, activity: Activity, aim: Aim) {
        self.sex = sex
        self.age = age
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.activity = activity
        self.aim = aim
    }

    /// Under a healthy weight it never helps to lose more.
    public var isUnderweight: Bool {
        heightCm > 0 && weightKg / pow(heightCm / 100, 2) < 18.5
    }

    /// Nil when something is missing or can't be right.
    public var goals: Goals? {
        guard (Self.adultAge...110).contains(age), (120...230).contains(heightCm), (30...350).contains(weightKg)
        else { return nil }
        // Mifflin-St Jeor: the energy a body uses at rest.
        let offset: Double = switch sex {
        case .male: 5
        case .female: -161
        case .unspecified: -78
        }
        let use = (10 * weightKg + 6.25 * heightCm - 5 * Double(age) + offset) * activity.factor
        let aim = isUnderweight && aim == .lose ? .keep : aim
        var calories = use
        switch aim {
        case .keep: break
        case .gain: calories += 300
        case .lose:
            // About half a kilo a week, but never under what is advised without a doctor, nor over what is used.
            let least: Double = sex == .female ? 1200 : 1500
            calories = min(use, max(use - 500, least))
        }
        // Someone with a lot of extra weight doesn't need protein for all of it.
        let weight = min(weightKg, 30 * pow(heightCm / 100, 2))
        let protein = weight * (aim == .keep ? 1.2 : 1.6)
        let fat = calories * 0.3 / 9
        return Goals(
            calories: Int((calories / 10).rounded()) * 10,
            protein: Int(protein.rounded()),
            carbs: Int(max(0, (calories - protein * 4 - fat * 9) / 4).rounded()),
            fat: Int(fat.rounded())
        )
    }
}

/// What walking uses on top of what a body uses at rest.
public enum WalkingEnergy {
    /// Nil when the height or weight is missing or can't be right.
    ///
    /// A step is about 41% of someone's height, and the walking equation of the American College of Sports Medicine
    /// comes down to 0.5 kcal for each kilo and kilometer, at any normal speed.
    public static func calories(steps: Int, heightCm: Double, weightKg: Double) -> Int? {
        guard (80...250).contains(heightCm), (20...350).contains(weightKg) else { return nil }
        let kilometers = Double(max(0, steps)) * heightCm * 0.414 / 100_000
        return Int((kilometers * weightKg * 0.5).rounded())
    }
}

extension Meal.Kind {
    /// The meal that someone most likely eats at a time, in minutes after midnight.
    public static func usual(at minute: Int) -> Self {
        switch minute {
        case 240..<660: .breakfast
        case 660..<900: .lunch
        case 1020..<1290: .dinner
        default: .snack
        }
    }
}

/// The number under a barcode on a package.
public enum Barcode {
    /// The digits, or nil when it isn't a product's number. The last digit checks the others.
    public static func digits(in text: String) -> String? {
        let digits = text.filter { !$0.isWhitespace && $0 != "-" }
        guard [8, 12, 13, 14].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let sum = digits.reversed().enumerated().reduce(0) { sum, digit in
            sum + (digit.element.wholeNumberValue ?? 0) * (digit.offset % 2 == 0 ? 1 : 3)
        }
        return sum % 10 == 0 ? digits : nil
    }
}

/// Reads products from Open Food Facts, a free database that people fill in together.
public enum OpenFoodFacts {
    public static func url(barcode: String) -> URL? {
        URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json"
            + "?fields=product_name,brands,nutriments,serving_quantity,categories_tags")
    }

    /// Nil when the product isn't known, or nobody filled in its calories.
    public static func food(from data: Data) -> FoodItem? {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data), let product = answer.product,
              let nutriments = product.nutriments,
              let calories = nutriments["energy-kcal_100g"]?.value ?? nutriments["energy_100g"]?.value.map({ $0 / 4.184 })
        else { return nil }
        let name = (product.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let brand = (product.brands ?? "").split(separator: ",").first.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        } ?? ""
        let hasBrand = brand.isEmpty || name.localizedCaseInsensitiveContains(brand)
        let fullName = hasBrand ? name : name.isEmpty ? brand : "\(brand) \(name)"
        guard !fullName.isEmpty else { return nil }
        func grams(_ key: String) -> Double { min(100, max(0, nutriments[key]?.value ?? 0)) }
        // Pure fat has 900 kcal. More than that is a mistake in the database.
        guard (0...950).contains(calories) else { return nil }
        let serving = product.serving?.value ?? 0
        return FoodItem(
            name: fullName,
            per100: Nutrition(
                calories: calories, protein: grams("proteins_100g"), carbs: grams("carbohydrates_100g"),
                fat: grams("fat_100g")
            ),
            portionGrams: (1...2000).contains(serving) ? Int(serving.rounded()) : 100,
            isDrink: !drinkCategories.isDisjoint(with: product.categories ?? [])
        )
    }

    private static let drinkCategories: Set = ["en:beverages", "en:milks", "en:plant-based-milk-alternatives"]

    private struct Answer: Decodable {
        let product: Product?
    }

    private struct Product: Decodable {
        let name: String?
        let brands: String?
        let nutriments: [String: Number]?
        let serving: Number?
        let categories: [String]?

        enum CodingKeys: String, CodingKey {
            case name = "product_name", brands, nutriments, serving = "serving_quantity"
            case categories = "categories_tags"
        }
    }

    /// Some numbers are stored as text, and other fields between them, such as units, are no number at all.
    private struct Number: Decodable {
        let value: Double?

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            value = (try? container.decode(Double.self)) ?? (try? container.decode(String.self)).flatMap(Double.init)
        }
    }
}
