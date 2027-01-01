import DispliniKit
import SwiftData
import SwiftUI

/// Logs what someone ate at one meal: search a food, pick how much, and the rest is worked out.
struct FoodLogView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var eaten: [Meal]
    @Query private var recent: [Meal]
    @Query(sort: \SavedFood.createdAt, order: .reverse) private var saved: [SavedFood]
    @State private var query = ""
    @State private var editing: Meal?
    @State private var editingFood: SavedFood?
    @State private var scans: Bool
    /// Opens once the sheet before it has closed.
    @State private var next: FoodItem?
    private let kind: Meal.Kind
    private let day: DayKey

    /// `scans` starts with the barcode.
    init(kind: Meal.Kind, day: DayKey, scans: Bool = false) {
        _scans = State(initialValue: scans)
        self.kind = kind
        self.day = day
        let key = day.string, kindRaw = kind.rawValue
        _eaten = Query(
            filter: #Predicate<Meal> { $0.dayString == key && $0.kindRaw == kindRaw }, sort: \Meal.createdAt
        )
        var newest = FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        newest.fetchLimit = 300
        _recent = Query(newest)
    }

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
                                        context.delete(meal)
                                        context.saveNow()
                                    }
                                }
                            }
                        }
                        LabeledContent("Total", value: "\(eaten.reduce(0) { $0 + $1.calories }) kcal").font(.headline)
                    }
                }
                Section {
                    PromptField("Search a food", text: $query)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("foodSearch")
                    Button("Scan or Type a Barcode", systemImage: "barcode.viewfinder") { scans = true }
                    Button("Only Calories", systemImage: "number") {
                        editing = Meal(name: query, kind: kind, day: day)
                    }
                    Button("New Food", systemImage: "plus") { editingFood = SavedFood(name: query) }
                }
                .tint(.primary)
                results
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle(kind.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .sheet(item: $editing) { MealEditor(meal: $0) }
        .sheet(item: $editingFood, onDismiss: logNext) { food in
            SavedFoodEditor(food: food) { next = $0 }
        }
        .sheet(isPresented: $scans, onDismiss: logNext) { BarcodeView { next = $0 } }
        #if os(macOS)
        .frame(width: 460, height: 600)
        #endif
    }

    @ViewBuilder
    private var results: some View {
        let before = Array(FoodSearch.matches(query, in: earlier) { $0.name }.prefix(query.isBlank ? 8 : 5))
        let own = FoodSearch.matches(query, in: saved) { $0.name }
        let common = FoodSearch.matches(query, in: FoodLibrary.foods) { "\($0.name) \($0.otherNames)" }
        if !before.isEmpty {
            Section("Eaten before") {
                ForEach(before) { meal in
                    Button { editing = meal.copy(kind: kind, day: day) } label: { MealRow(meal: meal) }
                        .buttonStyle(.plain)
                }
            }
        }
        if !own.isEmpty {
            Section("My foods") {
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
        if !common.isEmpty {
            Section("Foods") { ForEach(common, id: \.self) { row($0) } }
        }
        if before.isEmpty, own.isEmpty, common.isEmpty {
            Section {
                Text("Nothing found. Scan its barcode, or add it with the numbers on the package.")
                    .foregroundStyle(Color.muted)
            }
        }
    }

    /// Each thing once, with the amount of the last time.
    private var earlier: [Meal] {
        var names: Set<String> = []
        return recent.filter { names.insert($0.name.lowercased()).inserted }
    }

    private func row(_ food: FoodItem) -> some View {
        Button { editing = Meal(food, kind: kind, day: day) } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(food.name)
                    Text(food.portionName.isEmpty ? "\(food.portionGrams) g" : "1 \(food.portionName), \(food.portionGrams) g")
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

    private func logNext() {
        guard let food = next else { return }
        next = nil
        editing = Meal(food, kind: kind, day: day)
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
            "Food", record: food, canSave: !food.name.isBlank && food.portionGrams > 0,
            onSave: { if isNew { onAdd(food.item) } }
        ) {
            PromptField("Name", text: $food.name).accessibilityIdentifier("foodName")
            Section("In 100 g or 100 ml") {
                DecimalField("Calories", value: $food.calories, unit: "kcal")
                DecimalField("Protein", value: $food.protein, unit: "g")
                DecimalField("Carbs", value: $food.carbs, unit: "g")
                DecimalField("Fat", value: $food.fat, unit: "g")
            }
            AmountField("One portion", value: $food.portionGrams, unit: "g")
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
