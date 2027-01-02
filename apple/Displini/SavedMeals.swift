import DispliniKit
import SwiftData
import SwiftUI

/// Logs everything in a saved meal with one tap.
struct SavedMealButton: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Setting.showsFood) private var showsFood = false
    let meal: SavedMeal
    let kind: Meal.Kind
    let day: DayKey

    var body: some View {
        Button {
            Haptics.play(.success)
            withAnimation(.move) {
                for part in meal.meals(kind: kind, day: day) { context.insert(part) }
                context.saveNow()
            }
            showsFood = true
        } label: {
            HStack {
                // Without it, the meal looks as if it was logged already.
                Image(systemName: "plus.circle.fill").foregroundStyle(Color.brandText).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(meal.name)
                    Text(meal.parts.map(\.name).formatted(.list(type: .and)))
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                        .lineLimit(2)
                }
                Spacer()
                Text("\(meal.calories) kcal").foregroundStyle(Color.muted).monospacedDigit()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Logs everything in it")
    }
}

/// The name of a saved meal, and how much of each thing is in it.
struct SavedMealEditor: View {
    @Bindable var meal: SavedMeal

    private var canSave: Bool {
        !meal.name.isBlank && !meal.parts.isEmpty && meal.parts.allSatisfy { !$0.isWeighed || $0.grams > 0 }
    }

    var body: some View {
        RecordEditor("Saved Meal", record: meal, canSave: canSave) {
            Section {
                PromptField("Name, such as my usual breakfast", text: $meal.name).accessibilityIdentifier("savedMealName")
            }
            Section {
                ForEach($meal.parts) { $part in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(part.name)
                            Text("\(part.calories) kcal").font(.caption).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        RemoveButton { withAnimation(.move) { meal.parts.removeAll { $0.id == part.id } } }
                            .accessibilityLabel("Remove \(part.name)")
                    }
                    if part.isWeighed {
                        AmountField(
                            "Amount", value: Binding(get: { part.grams }, set: { part.setGrams($0) }),
                            unit: part.isDrink ? "ml" : "g"
                        )
                    }
                }
                LabeledContent("Total", value: "\(meal.calories) kcal").font(.headline)
            } footer: {
                Text("Changes here don't change what you logged before.")
            }
        }
    }
}
