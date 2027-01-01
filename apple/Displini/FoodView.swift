import DispliniKit
import SwiftData
import SwiftUI

/// The food diary of a day.
struct FoodView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \Meal.createdAt) private var meals: [Meal]
    @Query(sort: \SavedMeal.createdAt, order: .reverse) private var savedMeals: [SavedMeal]
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.calorieGoal) private var calorieGoal = 2000
    @AppStorage(Setting.proteinGoal) private var proteinGoal = 150
    @AppStorage(Setting.carbsGoal) private var carbsGoal = 0
    @AppStorage(Setting.fatGoal) private var fatGoal = 0
    @AppStorage(Setting.showsBreakfast) private var showsBreakfast = false
    @AppStorage(Setting.showsLunch) private var showsLunch = false
    @AppStorage(Setting.showsDinner) private var showsDinner = false
    @AppStorage(Setting.breakfastMinute) private var breakfast = MealTimes.breakfast
    @AppStorage(Setting.lunchMinute) private var lunch = MealTimes.lunch
    @AppStorage(Setting.dinnerMinute) private var dinner = MealTimes.dinner
    @State private var editing: Meal?
    @State private var logging: Meal.Kind?
    @State private var calculates = false
    @State private var scans = false
    @State private var photographs = false
    @State private var logsDrink = false

    var body: some View {
        let day = selection.day
        let dayMeals = meals.filter { $0.dayString == day.string }
        let yesterday = meals.filter { $0.dayString == day.adding(days: -1).string }
        let drinks = dayMeals.filter(\.isDrink)
        let calories = dayMeals.reduce(0) { $0 + $1.calories }
        CardForm {
            Section {
                DayStepper()
                CalorieSummary(eaten: calories, goal: calorieGoal)
                BurnedRow(day: day) { calculates = true }
            } footer: {
                Text("What you burn doesn't change your goal.")
            }
            Section {
                NutrientRings(
                    carbs: Nutrient(dayMeals.reduce(0) { $0 + $1.carbs }, of: carbsGoal),
                    protein: Nutrient(dayMeals.reduce(0) { $0 + $1.protein }, of: proteinGoal),
                    fat: Nutrient(dayMeals.reduce(0) { $0 + $1.fat }, of: fatGoal)
                )
                if carbsGoal == 0 || proteinGoal == 0 || fatGoal == 0 {
                    Button("Set Your Goals", systemImage: "function") { calculates = true }.tint(.primary)
                }
            }
            ForEach(Meal.Kind.allCases, id: \.self) { kind in
                let eaten = dayMeals.filter { $0.kind == kind && !$0.isDrink }
                let earlier = yesterday.filter { $0.kind == kind && !$0.isDrink }
                Section {
                    ForEach(eaten) { meal in
                        MealButton(meal: meal) { editing = meal }
                    }
                    Button("Add", systemImage: "plus") { logging = kind }
                        .tint(.primary)
                        .accessibilityLabel(Text("Add \(Text(kind.title))"))
                    if eaten.isEmpty {
                        // The rest is behind Add.
                        ForEach(savedMeals.filter { $0.kindRaw == kind.rawValue }.prefix(2)) {
                            SavedMealButton(meal: $0, kind: kind, day: day)
                        }
                    }
                    if eaten.isEmpty, !earlier.isEmpty {
                        Button("Same as the day before", systemImage: "doc.on.doc") {
                            Haptics.play(.success)
                            for meal in earlier { context.insert(meal.copy(kind: kind, day: day)) }
                            context.saveNow()
                        }
                        .tint(.primary)
                    }
                } header: {
                    HStack {
                        Text(kind.title)
                        Spacer()
                        if !eaten.isEmpty { Text("\(eaten.reduce(0) { $0 + $1.calories }) kcal").monospacedDigit() }
                    }
                }
            }
            Section {
                ForEach(drinks) { drink in
                    MealButton(meal: drink) { editing = drink }
                }
                Button("Add", systemImage: "plus") { logsDrink = true }
                    .tint(.primary)
                    .accessibilityLabel("Add a drink")
                WaterRow(day: day)
            } header: {
                HStack {
                    Text("Drinks")
                    Spacer()
                    if !drinks.isEmpty {
                        Text("\(drinks.reduce(0) { $0 + $1.grams }) ml · \(drinks.reduce(0) { $0 + $1.calories }) kcal").monospacedDigit()
                    }
                }
            }
            Section {
                mealTime(.breakfast, isOn: $showsBreakfast, minute: $breakfast)
                mealTime(.lunch, isOn: $showsLunch, minute: $lunch)
                mealTime(.dinner, isOn: $showsDinner, minute: $dinner)
                Toggle("Calories of the day", isOn: $showsFood)
            } header: {
                Text("On the To Do page")
            } footer: {
                Text("Tap a meal on To Do to log what you ate.")
            }
            HealthSection(showsOnToDo: $showsFood)
            Section("Daily goals") {
                Button("Calculate My Goals", systemImage: "function") { calculates = true }.tint(.primary)
                AmountField("Calories", value: $calorieGoal, unit: "kcal")
                AmountField("Protein", value: $proteinGoal, unit: "g")
                AmountField("Carbs", value: $carbsGoal, unit: "g")
                AmountField("Fat", value: $fatGoal, unit: "g")
            }
        }
        .toolbar {
            if FoodScanner.isOffered {
                ToolbarItem(placement: .primaryAction) {
                    Button("Scan Food With a Photo", systemImage: "camera.viewfinder") { photographs = true }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Scan a Barcode", systemImage: "barcode.viewfinder") { scans = true }
                    .accessibilityIdentifier("scanFood")
            }
        }
        .sheet(item: $editing) { MealEditor(meal: $0) }
        .sheet(isPresented: $scans) {
            FoodLogView(kind: .usual(at: TimeText.minute(of: Date())), day: day, scans: true)
        }
        .sheet(isPresented: $photographs) {
            FoodLogView(kind: .usual(at: TimeText.minute(of: Date())), day: day, photographs: true)
        }
        .sheet(isPresented: $logsDrink) { FoodLogView(kind: .snack, day: day, onlyDrinks: true) }
        .sheet(item: $logging) { FoodLogView(kind: $0, day: day) }
        .sheet(isPresented: $calculates) { GoalCalculator() }
    }

    @ViewBuilder
    private func mealTime(_ kind: Meal.Kind, isOn: Binding<Bool>, minute: Binding<Int>) -> some View {
        Toggle(kind.title, isOn: isOn).accessibilityIdentifier("shows-\(kind.rawValue)")
        if isOn.wrappedValue { MinutePicker("Time", minute: minute) }
    }
}

/// Opens a meal, unless it comes from Apple Health: then it can only be changed in the app that wrote it there.
struct MealButton: View {
    let meal: Meal
    let onEdit: () -> Void

    var body: some View {
        if meal.isFromHealth {
            MealRow(meal: meal)
        } else {
            Button(action: onEdit) { MealRow(meal: meal) }.buttonStyle(.plain)
        }
    }
}

struct MealRow: View {
    let meal: Meal

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(meal.name)
                Text(detail).font(.caption).foregroundStyle(Color.muted)
                if meal.isFromHealth {
                    Text("From \(meal.healthSource), through Apple Health").font(.caption).foregroundStyle(Color.muted)
                }
            }
            Spacer()
            Text("\(meal.calories) kcal").foregroundStyle(Color.muted)
        }
        .contentShape(Rectangle())
    }

    private var detail: String {
        let contents = String(localized: "\(meal.protein) g protein · \(meal.carbs) g carbs · \(meal.fat) g fat")
        let text = meal.grams > 0 ? "\(meal.grams) \(meal.unit) · \(contents)" : contents
        // A long line breaks between two amounts, and not within "0 g fat".
        return text.split(separator: " · ").map { $0.replacing(" ", with: "\u{a0}") }.joined(separator: " · ")
    }
}

/// Moves the day that a tracker shows.
struct DayStepper: View {
    @Environment(DaySelection.self) private var selection

    var body: some View {
        HStack {
            Button("Previous day", systemImage: "chevron.left") { selection.day = selection.day.adding(days: -1) }
            Spacer()
            Text(selection.day == selection.today
                 ? String(localized: "Today")
                 : selection.day.date().formatted(.dateTime.weekday(.wide).day().month()))
                .font(.headline)
            Spacer()
            Button("Next day", systemImage: "chevron.right") { selection.day = selection.day.adding(days: 1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(RoomyButtonStyle())
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

/// Changes one thing that was eaten. With a known food, the amount decides the calories.
struct MealEditor: View {
    @AppStorage(Setting.showsFood) private var showsFood = false
    @Bindable var meal: Meal
    /// Whether the calories follow from the amount. Kept, so that the form stays the same while the amount is empty.
    @State private var isWeighed: Bool

    init(meal: Meal) {
        self.meal = meal
        _isWeighed = State(initialValue: meal.portionGrams > 0)
    }

    var body: some View {
        RecordEditor("Meal", record: meal, canSave: !meal.name.isBlank && (!isWeighed || meal.grams > 0)) {
            Section {
                PromptField("What was it?", text: $meal.name).accessibilityIdentifier("mealName")
                Toggle("Drink", isOn: $meal.isDrink)
                Picker("Meal", selection: $meal.kindRaw) {
                    ForEach(Meal.Kind.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
                }
            }
            if isWeighed {
                Section {
                    AmountField("Amount", value: Binding(get: { meal.grams }, set: { meal.setGrams($0) }), unit: meal.unit)
                        .accessibilityIdentifier("mealAmount")
                    PortionButtons(portion: meal.portionGrams) { meal.setGrams($0) }
                } footer: {
                    Text("One portion is \(meal.portionGrams) \(meal.unit).")
                }
                Section {
                    total("Calories", meal.calories, unit: "kcal").font(.headline)
                    total("Protein", meal.protein, unit: "g")
                    total("Carbs", meal.carbs, unit: "g")
                    total("Fat", meal.fat, unit: "g")
                }
            } else {
                Section {
                    AmountField("Calories", value: $meal.calories, unit: "kcal")
                    AmountField("Protein", value: $meal.protein, unit: "g")
                    AmountField("Carbs", value: $meal.carbs, unit: "g")
                    AmountField("Fat", value: $meal.fat, unit: "g")
                }
            }
        }
        .onDisappear { if meal.modelContext != nil { showsFood = true } }
    }

    private func total(_ title: LocalizedStringKey, _ value: Int, unit: String) -> some View {
        LabeledContent(title) {
            Text("\(value) \(unit)").monospacedDigit().contentTransition(.numericText(value: Double(value)))
        }
    }
}

/// Sets an amount to half a portion, or to one, two or three.
struct PortionButtons: View {
    let portion: Int
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach([0.5, 1, 2, 3], id: \.self) { count in
                Button {
                    Haptics.play(.selection)
                    withAnimation(.feedback) { onPick(Int((Double(portion) * count).rounded())) }
                } label: {
                    Text(verbatim: count < 1 ? "½×" : "\(Int(count))×").frame(maxWidth: .infinity)
                }
                .accessibilityLabel(count < 1 ? "Half a portion" : count == 1 ? "1 portion" : "\(Int(count)) portions")
            }
        }
        .buttonStyle(.quiet)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

extension Meal {
    /// What its amount is in.
    var unit: String { isDrink ? "ml" : "g" }
}

/// The day's water, which has a tracker of its own.
private struct WaterRow: View {
    @Query private var drinks: [WaterDrink]
    @AppStorage(Setting.waterUnit) private var unit = WaterUnit.ml

    init(day: DayKey) {
        let key = day.string
        _drinks = Query(filter: #Predicate<WaterDrink> { $0.dayString == key })
    }

    var body: some View {
        NavigationLink { FeatureScreen(feature: .water) } label: {
            LabeledContent("Water", value: "\(unit.amount(fromMl: drinks.reduce(0) { $0 + $1.ml })) \(unit.rawValue)")
        }
    }
}

extension Meal.Kind {
    var title: LocalizedStringKey {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .snack: "Snack"
        }
    }

    var name: String {
        switch self {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        case .snack: String(localized: "Snack")
        }
    }

    var emoji: String {
        switch self {
        case .breakfast: "🥣"
        case .lunch: "🥪"
        case .dinner: "🍽️"
        case .snack: "🍎"
        }
    }
}
