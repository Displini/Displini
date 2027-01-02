import DispliniKit
import SwiftData
import SwiftUI

/// Logs what someone ate at one meal: search a food, pick how much, and the rest is worked out.
struct FoodLogView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var dayMeals: [Meal]
    @Query private var recent: [Meal]
    @Query(sort: \SavedFood.createdAt, order: .reverse) private var saved: [SavedFood]
    @Query(sort: \SavedMeal.createdAt, order: .reverse) private var savedMeals: [SavedMeal]
    @State private var query = ""
    @State private var editing: Meal?
    @State private var editingMeal: SavedMeal?
    @State private var editingFood: SavedFood?
    @State private var scans: Bool
    @State private var photographs: Bool
    /// Opens once the sheet before it has closed.
    @State private var next: FoodItem?
    private let kind: Meal.Kind
    private let day: DayKey
    private let onlyDrinks: Bool

    /// `scans` starts with the barcode, `photographs` with the food scanner, and `onlyDrinks` leaves everything to eat out.
    init(kind: Meal.Kind, day: DayKey, scans: Bool = false, photographs: Bool = false, onlyDrinks: Bool = false) {
        self.onlyDrinks = onlyDrinks
        _scans = State(initialValue: scans)
        _photographs = State(initialValue: photographs)
        self.kind = kind
        self.day = day
        let key = day.string
        _dayMeals = Query(filter: #Predicate<Meal> { $0.dayString == key }, sort: \Meal.createdAt)
        var newest = FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        newest.fetchLimit = 300
        _recent = Query(newest)
    }

    /// Whether exactly this was saved as a meal before.
    private var isSaved: Bool {
        func contents(_ parts: [SavedMealPart]) -> [String] { parts.map { "\($0.name) \($0.grams) \($0.calories)" }.sorted() }
        let now = contents(eaten.map { SavedMealPart($0) })
        return savedMeals.contains { contents($0.parts) == now }
    }

    /// What is logged here already.
    private var eaten: [Meal] { dayMeals.filter { onlyDrinks ? $0.isDrink : $0.kind == kind } }

    var body: some View {
        NavigationStack {
            CardForm {
                if !eaten.isEmpty {
                    Section {
                        ForEach(eaten) { meal in
                            if meal.isFromHealth {
                                MealRow(meal: meal)
                            } else {
                                HStack {
                                    Button { editing = meal } label: { MealRow(meal: meal) }.buttonStyle(.plain)
                                    RemoveButton {
                                        Haptics.play(.warning)
                                        context.deleteWithUndo(meal)
                                        context.saveNow()
                                    }
                                }
                            }
                        }
                        LabeledContent("Total", value: "\(eaten.reduce(0) { $0 + $1.calories }) kcal").font(.headline)
                        if eaten.count > 1, !onlyDrinks, !isSaved {
                            Button("Save as a Meal", systemImage: "square.and.arrow.down") {
                                editingMeal = SavedMeal(name: "", kind: kind, parts: eaten.map { SavedMealPart($0) })
                            }
                            .tint(.primary)
                        }
                    }
                }
                Section {
                    PromptField(onlyDrinks ? "Search a drink" : "Search a food or drink", text: $query)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("foodSearch")
                    if FoodScanner.isOffered {
                        Button("Scan Food With a Photo", systemImage: "camera.viewfinder") { photographs = true }
                            .accessibilityIdentifier("scanPhoto")
                    }
                    Button("Scan or Type a Barcode", systemImage: "barcode.viewfinder") { scans = true }
                    Button("Only Calories", systemImage: "number") {
                        let meal = Meal(name: query, kind: kind, day: day)
                        if onlyDrinks { meal.isDrink = true }
                        editing = meal
                    }
                    Button(onlyDrinks ? "New Drink" : "New Food", systemImage: "plus") {
                        let food = SavedFood(name: query)
                        food.isDrink = onlyDrinks
                        editingFood = food
                    }
                }
                .tint(.primary)
                results
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle(onlyDrinks ? "Drinks" : kind.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .offersUndo()
        .sheet(item: $editing) { MealEditor(meal: $0) }
        .sheet(item: $editingMeal) { SavedMealEditor(meal: $0) }
        .sheet(item: $editingFood, onDismiss: logNext) { food in
            SavedFoodEditor(food: food) { next = $0 }
        }
        .sheet(isPresented: $photographs) { FoodScanView(kind: kind, day: day) }
        .sheet(isPresented: $scans, onDismiss: logNext) { BarcodeView { next = $0 } }
        #if os(macOS)
        .frame(width: 460, height: 600)
        #endif
    }

    @ViewBuilder
    private var results: some View {
        let before = Array(FoodSearch.matches(query, in: earlier) { $0.name }.prefix(query.isBlank ? 8 : 5))
        let own = FoodSearch.matches(query, in: saved.filter { $0.isDrink || !onlyDrinks }) { $0.name }
        let foods = onlyDrinks ? [] : library(FoodLibrary.foods)
        let drinks = library(FoodLibrary.drinks)
        let together = onlyDrinks ? [] : FoodSearch.matches(query, in: savedMeals) { $0.name }
        if !together.isEmpty {
            Section("My meals") {
                ForEach(together) { meal in
                    HStack {
                        SavedMealButton(meal: meal, kind: kind, day: day)
                        Button("Edit \(meal.name)", systemImage: "pencil") { editingMeal = meal }
                            .labelStyle(.iconOnly)
                            .buttonStyle(RoomyButtonStyle())
                            .foregroundStyle(Color.muted)
                    }
                }
            }
        }
        if !before.isEmpty {
            Section(onlyDrinks ? "Had before" : "Eaten before") {
                ForEach(before) { meal in
                    Button { editing = meal.copy(kind: kind, day: day) } label: { MealRow(meal: meal) }
                        .buttonStyle(.plain)
                }
            }
        }
        if !own.isEmpty {
            Section(onlyDrinks ? "My drinks" : "My foods") {
                ForEach(own) { food in
                    HStack {
                        row(food.item)
                        Button("Edit \(food.name)", systemImage: "pencil") { editingFood = food }
                            .labelStyle(.iconOnly)
                            .buttonStyle(RoomyButtonStyle())
                            .foregroundStyle(Color.muted)
                    }
                }
            }
        }
        if !foods.isEmpty {
            Section("Foods") { ForEach(foods, id: \.self) { row($0) } }
        }
        if !drinks.isEmpty {
            Section("Drinks") { ForEach(drinks, id: \.self) { row($0) } }
        }
        if together.isEmpty, before.isEmpty, own.isEmpty, foods.isEmpty, drinks.isEmpty {
            Section {
                Text("Nothing found. Scan its barcode, or add it with the numbers on the package.")
                    .foregroundStyle(Color.muted)
            }
        }
    }

    /// Each thing once, with the amount of the last time.
    private var earlier: [Meal] {
        var names: Set<String> = []
        return recent.filter { ($0.isDrink || !onlyDrinks) && names.insert($0.name.lowercased()).inserted }
    }

    private func library(_ items: [FoodItem]) -> [FoodItem] {
        FoodSearch.matches(query, in: items) { "\($0.name) \($0.otherNames)" }
    }

    private func row(_ food: FoodItem) -> some View {
        Button { editing = Meal(food, kind: kind, day: day) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(food.name)
                    Text(portion(of: food))
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
                Spacer()
                Text("\(Int(food.per100.amount(grams: food.portionGrams).calories.rounded())) kcal")
                    .foregroundStyle(Color.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func portion(of food: FoodItem) -> String {
        let amount = "\(food.portionGrams) \(food.isDrink ? "ml" : "g")"
        return food.portionName.isEmpty ? amount : "1 \(food.portionName), \(amount)"
    }

    private func logNext() {
        guard let food = next else { return }
        next = nil
        let meal = Meal(food, kind: kind, day: day)
        if onlyDrinks { meal.isDrink = true }
        editing = meal
    }
}

/// A food of the person's own, with the numbers from its package.
private struct SavedFoodEditor: View {
    @Bindable var food: SavedFood
    let onAdd: (FoodItem) -> Void
    @State private var isNew: Bool

    init(food: SavedFood, onAdd: @escaping (FoodItem) -> Void) {
        self.food = food
        self.onAdd = onAdd
        _isNew = State(initialValue: food.modelContext == nil)
    }

    var body: some View {
        RecordEditor(
            food.isDrink ? "Drink" : "Food", record: food, canSave: !food.name.isBlank && food.portionGrams > 0,
            onSave: { if isNew { onAdd(food.item) } }
        ) {
            Section {
                PromptField("Name", text: $food.name).accessibilityIdentifier("foodName")
                Toggle("Drink", isOn: $food.isDrink)
            }
            Section(food.isDrink ? "In 100 ml" : "In 100 g") {
                DecimalField("Calories", value: $food.calories, unit: "kcal")
                DecimalField("Protein", value: $food.protein, unit: "g")
                DecimalField("Carbs", value: $food.carbs, unit: "g")
                DecimalField("Fat", value: $food.fat, unit: "g")
            }
            AmountField("One portion", value: $food.portionGrams, unit: food.isDrink ? "ml" : "g")
        }
    }
}

/// Like `AmountField`, for the numbers on a package, such as 3.5 g.
private struct DecimalField: View {
    private let title: LocalizedStringKey
    private let unit: String
    @Binding private var value: Double
    @ScaledMetric private var width = 90.0

    init(_ title: LocalizedStringKey, value: Binding<Double>, unit: String) {
        self.title = title
        self.unit = unit
        _value = value
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                TextField(
                    title, value: Binding<Double?>(get: { value == 0 ? nil : value }, set: { value = max(0, $0 ?? 0) }),
                    format: .number.precision(.fractionLength(0...1)),
                    prompt: Text(verbatim: "0").foregroundStyle(Color.muted)
                )
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: width)
                #if os(iOS)
                .keyboardType(UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .decimalPad)
                #endif
                Text(unit).foregroundStyle(Color.muted)
            }
        }
    }
}
