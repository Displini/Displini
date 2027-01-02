import Foundation

/// Turns what the model names in a photo of food into something from the list.
///
/// Measured on 25 photos (see `FoodCheck`): the names are mostly right, but the plain search put egg noodles first for
/// "egg" and tuna in water for "water".
public enum FoodGuess {
    /// What a photo doesn't show, although it has most of the calories that food scanners miss.
    public static let easyToMiss: [FoodItem] = ["Butter", "Olive oil", "Mayonnaise", "Ketchup"].compactMap(named)

    /// The most likely food or drink. Nil when nothing in the list comes close.
    public static func item(for name: String) -> FoodItem? {
        let name = plain(name)
        guard !name.isEmpty, !isWater(name) else { return nil }
        if let item = find(name) { return item }
        // "Roast chicken" is a kind of chicken, so the last word says the most.
        let words = name.split(separator: " ").map(String.init)
        guard words.count > 1 else { return nil }
        return words.reversed().lazy.filter { !fillers.contains($0) }.compactMap(find).first
    }

    /// Water has no calories, and a tracker of its own.
    public static func isWater(_ name: String) -> Bool {
        let words = Set(plain(name).split(separator: " ").map(String.init))
        return words.contains("water") && words.subtracting(fillers).subtracting(["water", "sparkling", "ice", "mineral"]).isEmpty
    }

    private static func find(_ name: String) -> FoodItem? {
        let forms = [name] + otherForms(name)
        if let usual = forms.lazy.compactMap({ usual[$0] }).first { return named(usual) }
        // Whole words only: "pens" are no penne.
        return forms.lazy.compactMap { form in
            let wanted = Set(form.split(separator: " "))
            return all.first { wanted.isSubset(of: plain("\($0.name) \($0.otherNames)").split(separator: " ")) }
        }.first
    }

    private static let all = FoodLibrary.foods + FoodLibrary.drinks
    private static let fillers: Set = ["a", "of", "with", "and", "in", "glass", "cup", "mug", "bottle", "bowl", "plate", "slice", "slices", "piece", "pieces"]

    /// What someone most likely means, where the first one in the list would be something else.
    private static let usual = [
        "egg": "Boiled egg", "boiled eggs": "Boiled egg", "omelette": "Scrambled eggs", "omelet": "Scrambled eggs",
        "milk": "Semi-skimmed milk", "toast": "Whole wheat bread", "sandwich": "Whole wheat bread",
        "bun": "White bread", "roll": "White bread", "baguette": "White bread",
        "sausage": "Hot dog sausage", "bean": "Kidney beans, canned", "potato": "Potatoes, boiled",
        "roasted potatoes": "Potatoes, boiled", "beef": "Beef steak, grilled", "meat": "Beef steak, grilled",
        "salad": "Lettuce", "green salad": "Lettuce", "greens": "Lettuce", "burger": "Hamburger with bun", "cake": "Chocolate cake",
        "chocolate": "Milk chocolate", "chocolate sprinkles": "Milk chocolate", "sprinkle": "Milk chocolate",
        "corn": "Sweetcorn", "oil": "Olive oil", "soda": "Cola", "nut": "Almonds", "noodle": "Egg noodles, cooked",
    ]

    private static func named(_ name: String) -> FoodItem? { all.first { $0.name == name } }

    private static func plain(_ name: String) -> String {
        name.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    /// A plural as one thing, and one thing as a plural.
    private static func otherForms(_ name: String) -> [String] {
        if name.hasSuffix("ies") { return [name.dropLast(3) + "y"] }
        if name.hasSuffix("y") { return [name.dropLast() + "ies"] }
        if name.hasSuffix("oes") { return [String(name.dropLast(2))] }
        return name.hasSuffix("s") && !name.hasSuffix("ss") ? [String(name.dropLast())] : [name + "s"]
    }
}
