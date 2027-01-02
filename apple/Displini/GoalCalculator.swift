import DispliniKit
import SwiftUI

/// Works out daily goals from someone's body, how active they are and what they want.
///
/// What is filled in stays on this device.
struct GoalCalculator: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Setting.bodySex) private var sex = BodyProfile.Sex.unspecified
    @AppStorage(Setting.birthYear) private var birthYear = 0
    @AppStorage(Setting.heightCm) private var heightCm = 0.0
    @AppStorage(Setting.weightKg) private var weightKg = 0.0
    @AppStorage(Setting.activityLevel) private var activity = BodyProfile.Activity.light
    @AppStorage(Setting.weightAim) private var aim = BodyProfile.Aim.keep
    @AppStorage(Setting.calorieGoal) private var calorieGoal = 2000
    @AppStorage(Setting.proteinGoal) private var proteinGoal = 150
    @AppStorage(Setting.carbsGoal) private var carbsGoal = 0
    @AppStorage(Setting.fatGoal) private var fatGoal = 0
    @AppStorage(Setting.showsFood) private var showsFood = false
    private let usesPounds = Locale.current.measurementSystem == .us
    private let thisYear = DayKey(Date()).year

    private var age: Int { birthYear > 0 ? thisYear - birthYear : 0 }

    private var profile: BodyProfile {
        BodyProfile(sex: sex, age: age, heightCm: heightCm, weightKg: weightKg, activity: activity, aim: aim)
    }

    var body: some View {
        NavigationStack {
            CardForm {
                Section("About you") {
                    Picker("Sex", selection: $sex) {
                        Text("Female").tag(BodyProfile.Sex.female)
                        Text("Male").tag(BodyProfile.Sex.male)
                        Text("Rather not say").tag(BodyProfile.Sex.unspecified)
                    }
                    AmountField(
                        "Age", value: Binding(get: { age }, set: { birthYear = $0 > 0 ? thisYear - $0 : 0 }),
                        unit: String(localized: "years")
                    )
                    AmountField("Height", value: converted($heightCm, by: usesPounds ? 2.54 : 1), unit: usesPounds ? "in" : "cm")
                    AmountField("Weight", value: converted($weightKg, by: usesPounds ? 0.45359237 : 1), unit: usesPounds ? "lb" : "kg")
                }
                Section {
                    Picker("Exercise", selection: $activity) {
                        Text("Little or none").tag(BodyProfile.Activity.sedentary)
                        Text("1 to 3 days a week").tag(BodyProfile.Activity.light)
                        Text("3 to 5 days a week").tag(BodyProfile.Activity.moderate)
                        Text("6 or 7 days a week").tag(BodyProfile.Activity.active)
                        Text("Hard, every day").tag(BodyProfile.Activity.veryActive)
                    }
                    Picker("I want to", selection: $aim) {
                        Text("Lose weight").tag(BodyProfile.Aim.lose)
                        Text("Keep my weight").tag(BodyProfile.Aim.keep)
                        Text("Gain weight").tag(BodyProfile.Aim.gain)
                    }
                }
                result
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle("Goal Calculator")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 460, height: 600)
        #endif
    }

    @ViewBuilder
    private var result: some View {
        if let goals = profile.goals {
            Section {
                LabeledContent("Calories", value: "\(goals.calories.formatted()) kcal").font(.headline)
                LabeledContent("Protein", value: "\(goals.protein) g")
                LabeledContent("Carbs", value: "\(goals.carbs) g")
                LabeledContent("Fat", value: "\(goals.fat) g")
                Button("Use These Goals") {
                    Haptics.play(.success)
                    (calorieGoal, proteinGoal, carbsGoal, fatGoal) = (goals.calories, goals.protein, goals.carbs, goals.fat)
                    showsFood = true
                    dismiss()
                }
                .buttonStyle(.brand)
            } header: {
                Text("Per day")
            } footer: {
                if profile.isUnderweight, aim == .lose {
                    Text("Your weight is already low for your height, so this keeps your weight. Talk to your doctor before you try to lose more.")
                } else {
                    Text("An estimate with the Mifflin-St Jeor formula. It doesn't fit pregnancy, breastfeeding or an illness. Ask your doctor or a dietitian then.")
                }
            }
            Section { NavigationLink("Where these numbers come from") { SourcesView() } }
        } else {
            Section {
                Text(age > 0 && age < BodyProfile.adultAge
                    ? "This formula is only for adults. Ask your doctor or a dietitian what is right at your age."
                    : "Fill in your age, height and weight to see your goals.")
                    .foregroundStyle(Color.muted)
            }
        }
    }

    /// Whole numbers in the person's own unit.
    private func converted(_ value: Binding<Double>, by unit: Double) -> Binding<Int> {
        Binding(get: { Int((value.wrappedValue / unit).rounded()) }, set: { value.wrappedValue = Double($0) * unit })
    }
}
