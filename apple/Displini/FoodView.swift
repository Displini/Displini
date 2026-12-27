import DispliniKit
import SwiftData
import SwiftUI

struct FoodView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \Meal.createdAt) private var meals: [Meal]
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.calorieGoal) private var calorieGoal = 2000
    @AppStorage(Setting.proteinGoal) private var proteinGoal = 150
    @State private var editing: Meal?

    var body: some View {
        let day = selection.day
        let dayMeals = meals.filter { $0.dayString == day.string }
        CardForm {
            Section {
                DayStepper()
                GoalBar(title: "Calories", symbol: Feature.food.symbol, value: dayMeals.reduce(0) { $0 + $1.calories }, goal: calorieGoal,
                        unit: "kcal")
                GoalBar(title: "Protein", symbol: "fish.fill", value: dayMeals.reduce(0) { $0 + $1.protein }, goal: proteinGoal,
                        unit: "g")
                LabeledContent("Carbs", value: "\(dayMeals.reduce(0) { $0 + $1.carbs }) g")
                LabeledContent("Fat", value: "\(dayMeals.reduce(0) { $0 + $1.fat }) g")
            }
            ForEach(Meal.Kind.allCases, id: \.self) { kind in
                Section(kind.title) {
                    ForEach(dayMeals.filter { $0.kind == kind }) { meal in
                        Button { editing = meal } label: { row(meal) }.buttonStyle(.plain)
                    }
                    Button("Add", systemImage: "plus") { editing = Meal(name: "", kind: kind, day: day) }
                        .tint(.primary)
                        .accessibilityLabel(Text("Add \(Text(kind.title))"))
                }
            }
            Section("Daily goals") {
                AmountField("Calories", value: $calorieGoal, unit: "kcal")
                AmountField("Protein", value: $proteinGoal, unit: "g")
                Toggle("Show on the To Do page", isOn: $showsFood)
            }
        }
        .sheet(item: $editing) { MealEditor(meal: $0, earlier: meals) }
    }

    private func row(_ meal: Meal) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(meal.name)
                Text("\(meal.protein) g protein · \(meal.carbs) g carbs · \(meal.fat) g fat")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
            Spacer()
            Text("\(meal.calories) kcal").foregroundStyle(Color.muted)
        }
        .contentShape(Rectangle())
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

private struct MealEditor: View {
    @AppStorage(Setting.showsFood) private var showsFood = false
    @Bindable var meal: Meal
    let earlier: [Meal]

    var body: some View {
        RecordEditor("Meal", record: meal, canSave: !meal.name.isBlank) {
            Section {
                PromptField("What did you eat?", text: $meal.name).accessibilityIdentifier("mealName")
                Picker("Meal", selection: $meal.kindRaw) {
                    ForEach(Meal.Kind.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
                }
            }
            Section {
                AmountField("Calories", value: $meal.calories, unit: "kcal")
                AmountField("Protein", value: $meal.protein, unit: "g")
                AmountField("Carbs", value: $meal.carbs, unit: "g")
                AmountField("Fat", value: $meal.fat, unit: "g")
            }
            if !suggestions.isEmpty {
                Section("Eaten before") {
                    ForEach(suggestions) { old in
                        Button {
                            meal.name = old.name
                            meal.calories = old.calories
                            meal.protein = old.protein
                            meal.carbs = old.carbs
                            meal.fat = old.fat
                        } label: {
                            LabeledContent(old.name, value: "\(old.calories) kcal")
                        }
                        .tint(.primary)
                    }
                }
            }
        }
        .onDisappear { if meal.modelContext != nil { showsFood = true } }
    }

    /// Earlier meals to fill in again, newest first and each name once.
    private var suggestions: [Meal] {
        guard meal.modelContext == nil else { return [] }
        var names: Set<String> = []
        let matches = earlier.reversed().filter { old in
            (meal.name.isBlank || old.name.localizedCaseInsensitiveContains(meal.name))
                && names.insert(old.name.lowercased()).inserted
        }
        return Array(matches.prefix(5))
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
}
