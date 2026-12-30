import DispliniKit
import SwiftData
import SwiftUI

// The questions of the welcome screens, and what is done with the answers.

/// What someone fills in. Nothing is stored before the end, so going back and skipping a step after all leaves no trace.
@MainActor
@Observable
final class WelcomeAnswers {
    var used: Set<Feature> = []

    let work: WeeklyBlock
    let school: WeeklyBlock
    let sport: WeeklyBlock
    let medication: Medication
    /// Someone who adds their medication has mostly taken it already that day.
    var isTakenToday = true

    var calorieGoal: Int
    var proteinGoal: Int
    var showsBreakfast: Bool
    var showsLunch: Bool
    var showsDinner: Bool
    var breakfast: Int
    var lunch: Int
    var dinner: Int
    var waterGoalMl: Int
    var waterUnit: WaterUnit
    var waterReminders: RemindersMode
    var waterInterval: Int
    var stepGoal: Int
    var journalReminds: Bool
    var journalTimes: [Int]

    var knowsLastPeriod = false
    var lastPeriod = Date()
    var periodLength = CycleForecast.defaultPeriod

    init() {
        let today = DayKey(Date())
        work = WeeklyBlock.Kind.work.newBlock(on: today)
        school = WeeklyBlock.Kind.school.newBlock(on: today)
        school.name = String(localized: "School")
        sport = WeeklyBlock.Kind.workout.newBlock(on: today)
        sport.name = String(localized: "Workout")
        // Today would be a guess, and easy to accept by accident.
        sport.weekdays = []
        medication = Medication(firstDay: today)
        medication.colorHex = Setting.newItemColor
        medication.times = [480]

        let settings = UserDefaults.standard
        calorieGoal = settings.integer(forKey: Setting.calorieGoal)
        proteinGoal = settings.integer(forKey: Setting.proteinGoal)
        // Someone who already tracks food has made this choice before.
        let tracksFood = settings.bool(forKey: Setting.showsFood)
        showsBreakfast = settings.bool(forKey: Setting.showsBreakfast)
        showsLunch = !tracksFood || settings.bool(forKey: Setting.showsLunch)
        showsDinner = !tracksFood || settings.bool(forKey: Setting.showsDinner)
        breakfast = settings.integer(forKey: Setting.breakfastMinute)
        lunch = settings.integer(forKey: Setting.lunchMinute)
        dinner = settings.integer(forKey: Setting.dinnerMinute)
        waterGoalMl = settings.integer(forKey: Setting.waterGoalMl)
        waterUnit = WaterUnit(rawValue: settings.string(forKey: Setting.waterUnit) ?? "") ?? .ml
        waterReminders = RemindersMode(rawValue: settings.string(forKey: Setting.waterReminders) ?? "") ?? .off
        waterInterval = settings.integer(forKey: Setting.waterInterval)
        stepGoal = settings.integer(forKey: Setting.stepGoal)
        journalReminds = settings.bool(forKey: Setting.journalReminds)
        journalTimes = NumberList.read(settings.string(forKey: Setting.journalTimes) ?? "")
    }

    func block(for feature: Feature) -> WeeklyBlock? {
        switch feature {
        case .work: work
        case .school: school
        case .sport: sport
        default: nil
        }
    }

    /// Whether there is enough to store.
    func isComplete(_ feature: Feature) -> Bool {
        if feature == .medication { return !medication.name.isBlank }
        guard let block = block(for: feature) else { return true }
        return !block.name.isBlank && !block.weekdays.isEmpty
    }

    /// The doses that were due before now.
    func dueDoses(on today: DayKey) -> [Int?] {
        let now = TimeText.minute(of: Date())
        return medication.doses(on: today).filter { ($0 ?? 0) <= now }
    }

    /// `existing` are the features that someone already has something for, which get nothing new.
    func save(in context: ModelContext, today: DayKey, keeping existing: Set<Feature>) {
        let settings = UserDefaults.standard
        for feature in Feature.allCases where used.contains(feature) && !existing.contains(feature) {
            switch feature {
            case .work, .school, .sport:
                if let block = block(for: feature), isComplete(feature) { context.insert(block) }
            case .medication:
                guard isComplete(feature) else { continue }
                if isTakenToday {
                    for dose in dueDoses(on: today) { medication.setTaken(true, dose, on: today) }
                }
                context.insert(medication)
            case .food:
                settings.set(true, forKey: Setting.showsFood)
                settings.set(calorieGoal, forKey: Setting.calorieGoal)
                settings.set(proteinGoal, forKey: Setting.proteinGoal)
                settings.set(showsBreakfast, forKey: Setting.showsBreakfast)
                settings.set(showsLunch, forKey: Setting.showsLunch)
                settings.set(showsDinner, forKey: Setting.showsDinner)
                settings.set(breakfast, forKey: Setting.breakfastMinute)
                settings.set(lunch, forKey: Setting.lunchMinute)
                settings.set(dinner, forKey: Setting.dinnerMinute)
            case .water:
                settings.set(true, forKey: Setting.showsWater)
                settings.set(waterGoalMl, forKey: Setting.waterGoalMl)
                settings.set(waterUnit.rawValue, forKey: Setting.waterUnit)
                settings.set(waterReminders.rawValue, forKey: Setting.waterReminders)
                settings.set(waterInterval, forKey: Setting.waterInterval)
            case .steps:
                settings.set(true, forKey: Setting.showsSteps)
                settings.set(stepGoal, forKey: Setting.stepGoal)
            case .cycle:
                if knowsLastPeriod { logPeriod(in: context, today: today) }
            case .journal:
                settings.set(journalReminds, forKey: Setting.journalReminds)
                settings.set(NumberList.write(journalTimes), forKey: Setting.journalTimes)
            case .sleep:
                // Its screen stores the times itself.
                break
            }
        }
        context.saveNow()
    }

    /// Fills in the days of the last period, up to today. Days that already have an entry stay as they are.
    private func logPeriod(in context: ModelContext, today: DayKey) {
        let known = Set(((try? context.fetch(FetchDescriptor<CycleDay>())) ?? []).map(\.dayString))
        let first = DayKey(lastPeriod)
        for offset in 0..<periodLength {
            let day = first.adding(days: offset)
            guard day <= today, !known.contains(day.string) else { continue }
            let entry = CycleDay(day: day)
            entry.flowRaw = CycleDay.Flow.medium.rawValue
            context.insert(entry)
        }
    }
}

/// The question above the fields of a step.
struct StepTitle: View {
    private let symbol: String
    private let title: LocalizedStringKey
    private let text: LocalizedStringKey

    init(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) {
        self.symbol = symbol
        self.title = title
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.title2)
                // Symbols differ in height, and the titles have to stand at the same one on each step.
                .frame(height: 32)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(Color.brandText)
                .accessibilityHidden(true)
            // Not `.primary`, which is the grey of a header here.
            Text(title).font(.title2.bold()).foregroundStyle(Color.primary).accessibilityAddTraits(.isHeader)
            Text(text).font(.subheadline).foregroundStyle(Color.muted)
        }
        .textCase(nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }
}

/// Asks about one feature, with only the fields that matter at the start.
struct FeatureQuestion: View {
    @Environment(DaySelection.self) private var selection
    let feature: Feature
    @Bindable var answers: WelcomeAnswers
    /// The names of what someone already has.
    let existing: [String]
    // The goal calculator stores its goals itself.
    @AppStorage(Setting.calorieGoal) private var calorieGoal = 2000
    @AppStorage(Setting.proteinGoal) private var proteinGoal = 150
    @State private var showsCalculator = false

    var body: some View {
        CardForm {
            Section {} header: { StepTitle(feature.symbol, question, explanation) }
            if existing.isEmpty { fields } else {
                Section {
                    ForEach(Array(existing.enumerated()), id: \.offset) { _, name in
                        Label(name, systemImage: "checkmark").foregroundStyle(.primary)
                    }
                } footer: {
                    Text("You already have this. You can change it in the menu.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        // Not on its section, where a sheet closes itself when the section is drawn again.
        .sheet(isPresented: $showsCalculator) { GoalCalculator() }
        .onChange(of: calorieGoal) { answers.calorieGoal = calorieGoal }
        .onChange(of: proteinGoal) { answers.proteinGoal = proteinGoal }
    }

    @ViewBuilder
    private var fields: some View {
        switch feature {
        case .work: BlockQuestion(block: answers.work, asksForBreak: true)
        case .school: BlockQuestion(block: answers.school, asksForBreak: true)
        case .sport: BlockQuestion(block: answers.sport, asksForBreak: false)
        case .medication: MedicationQuestion(medication: answers.medication, answers: answers, today: selection.today)
        case .food: FoodQuestion(answers: answers, showsCalculator: $showsCalculator)
        case .water: water
        case .steps: StepsQuestion(goal: $answers.stepGoal)
        case .cycle: cycle
        case .journal:
            Section {
                Toggle("Remind me to write", isOn: $answers.journalReminds)
                if answers.journalReminds { TimesEditor(times: $answers.journalTimes) }
            }
        case .sleep: EmptyView()
        }
    }

    @ViewBuilder
    private var water: some View {
        Section {
            AmountField("Daily goal", value: Binding(
                get: { answers.waterUnit.amount(fromMl: answers.waterGoalMl) },
                set: { answers.waterGoalMl = answers.waterUnit.ml(from: $0) }
            ), unit: answers.waterUnit.rawValue)
            Picker("Unit", selection: $answers.waterUnit) {
                Text("Milliliters").tag(WaterUnit.ml)
                Text("Ounces").tag(WaterUnit.oz)
            }
        }
        Section {
            Picker("Reminders", selection: $answers.waterReminders) {
                Text("Off").tag(RemindersMode.off)
                Text("Every few hours").tag(RemindersMode.interval)
                // Its times are set in the menu, so this only keeps what someone already has.
                if answers.waterReminders == .custom { Text("At set times").tag(RemindersMode.custom) }
            }
            if answers.waterReminders == .interval {
                Picker("Remind every", selection: $answers.waterInterval) {
                    ForEach([1, 2, 3, 4, 6], id: \.self) { Text(TimeText.duration($0 * 60)).tag($0) }
                }
            }
        }
    }

    private var cycle: some View {
        Section {
            Toggle("I know when my last period started", isOn: $answers.knowsLastPeriod)
            if answers.knowsLastPeriod {
                DatePicker("First day", selection: $answers.lastPeriod, in: ...Date(), displayedComponents: .date)
                Stepper(value: $answers.periodLength, in: 1...10) {
                    LabeledContent("Length", value: String(localized: "\(answers.periodLength) days"))
                }
            }
        } footer: {
            Text("Displini only makes estimates. Don't use them as birth control or as medical advice.")
        }
    }

    private var question: LocalizedStringKey {
        switch feature {
        case .work: "Do you work on fixed days?"
        case .school: "Do you go to school or study?"
        case .sport: "Do you work out?"
        case .food: "Do you want to track what you eat?"
        case .water: "Do you want to track how much you drink?"
        case .steps: "Do you want to see your steps?"
        case .medication: "Do you take medication?"
        case .cycle: "Do you want to track your cycle?"
        case .journal: "Do you want to keep a journal?"
        case .sleep: "When does your day start and end?"
        }
    }

    private var explanation: LocalizedStringKey {
        switch feature {
        case .work: "Your work hours show up on your day, so you see what time is left for the rest."
        case .school: "Your school hours show up on your day. You can add more schedules in the menu."
        case .sport: "Your workouts show up on your day, and the menu shows how many you did this week."
        case .food: "Your meals show up on your day. Tap one to log what you had, and see how far you are from your goals."
        case .water: "Tap a glass each time you drink. Your goal shows up on your day."
        case .steps: "See today's steps on your day, and the last week in the menu."
        case .medication: "Each dose shows up on your day, and you tick it off when you take it. Add the first one here."
        case .cycle: "Log your period, symptoms and mood. Displini estimates when the next period starts."
        case .journal: "Write down how your day was, with a question to get you started."
        case .sleep: "Your timeline runs between these times. Start up and wind down are optional."
        }
    }
}

private struct BlockQuestion: View {
    @Bindable var block: WeeklyBlock
    let asksForBreak: Bool

    var body: some View {
        Section {
            PromptField("Name", text: $block.name).accessibilityIdentifier("welcomeName")
            WeekdayPicker(selection: $block.weekdays)
            MinutePicker("Starts", minute: $block.start)
            MinutePicker("Ends", minute: $block.end)
        } footer: {
            if block.name.isBlank {
                Text("Fill in a name, or skip this.")
            } else if block.weekdays.isEmpty {
                Text("Pick at least one day, or skip this.")
            }
        }
        if asksForBreak {
            Section {
                Toggle("I have a break", isOn: Binding(
                    get: { !block.breaks.isEmpty },
                    set: { block.breaks = $0 ? [TimeSpan(start: 720, end: 750)] : [] }
                ))
                if !block.breaks.isEmpty {
                    MinutePicker("From", minute: time(\.start))
                    MinutePicker("Until", minute: time(\.end))
                }
            }
        }
    }

    private func time(_ part: WritableKeyPath<TimeSpan, Int>) -> Binding<Int> {
        Binding(
            // The row can be read once more after the break was turned off.
            get: { block.breaks.first?[keyPath: part] ?? 0 },
            set: { if !block.breaks.isEmpty { block.breaks[0][keyPath: part] = $0 } }
        )
    }
}

private struct MedicationQuestion: View {
    @Bindable var medication: Medication
    @Bindable var answers: WelcomeAnswers
    let today: DayKey

    var body: some View {
        Section {
            PromptField("Name, such as Vitamin D", text: $medication.name).accessibilityIdentifier("welcomeName")
            PromptField("Dosage, such as 1000 IU", text: $medication.dosage)
        } footer: {
            if medication.name.isBlank { Text("Fill in a name, or skip this.") }
        }
        let hasDueDoses = !answers.dueDoses(on: today).isEmpty
        Section {
            TimesEditor(times: $medication.times)
            if !medication.times.isEmpty { Toggle("Alerts", isOn: $medication.hasAlerts) }
            if hasDueDoses { Toggle("Already taken today", isOn: $answers.isTakenToday) }
        } header: {
            Text("Every day at")
        } footer: {
            if hasDueDoses {
                Text(answers.isTakenToday
                     ? "Today's doses up to now are ticked off for you. Turn this off if you still have to take them."
                     : "Today's doses up to now stay open on your day.")
            }
        }
    }
}

private struct FoodQuestion: View {
    @Bindable var answers: WelcomeAnswers
    @Binding var showsCalculator: Bool

    var body: some View {
        Section("Meals on my day") {
            meal("Breakfast", timeTitle: "Breakfast at", isOn: $answers.showsBreakfast, minute: $answers.breakfast)
            meal("Lunch", timeTitle: "Lunch at", isOn: $answers.showsLunch, minute: $answers.lunch)
            meal("Dinner", timeTitle: "Dinner at", isOn: $answers.showsDinner, minute: $answers.dinner)
        }
        Section("Daily goals") {
            AmountField("Calories", value: $answers.calorieGoal, unit: "kcal")
            AmountField("Protein", value: $answers.proteinGoal, unit: "g")
            Button("Calculate My Goals", systemImage: "function") { showsCalculator = true }.tint(.primary)
        }
    }

    @ViewBuilder
    private func meal(
        _ title: LocalizedStringKey, timeTitle: LocalizedStringKey, isOn: Binding<Bool>, minute: Binding<Int>
    ) -> some View {
        Toggle(title, isOn: isOn)
        if isOn.wrappedValue { MinutePicker(timeTitle, minute: minute) }
    }
}

private struct StepsQuestion: View {
    @Environment(\.modelContext) private var context
    @Environment(StepCounter.self) private var counter
    @Binding var goal: Int

    var body: some View {
        Section {
            AmountField("Daily goal", value: $goal, unit: String(localized: "steps"))
            if counter.access == .notAsked {
                Button("Count my steps", systemImage: "figure.walk") {
                    Task { await counter.connect(to: context) }
                }
                .tint(.primary)
            } else if counter.access == .granted {
                Label("Your steps are counted", systemImage: "checkmark")
            }
        } footer: {
            switch counter.access {
            case .granted: Text("Counted by this iPhone while you carry it.")
            case .notAsked: Text("Your iPhone already counts your steps. Displini only reads them.")
            case .refused: Text("Displini has no access to your steps. You can allow it in the system's settings.")
            case .unavailable: Text("This device doesn't count steps, but you can add them yourself.")
            }
        }
    }
}

/// How the app looks, which applies right away.
struct LookQuestion: View {
    @AppStorage(Setting.appearance) private var appearance = Appearance.system
    @AppStorage(Setting.showsQuote) private var showsQuote = true
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = true

    var body: some View {
        CardForm {
            Section {} header: {
                StepTitle("paintpalette", "Make it yours", "Pick your color. Settings has more, such as other app icons.")
            }
            Section {
                AccentPicker()
                Picker("Appearance", selection: $appearance) {
                    Text("Automatic").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                .pickerStyle(.segmented)
            }
            Section("Show on my day") {
                Toggle("Quote of the day", isOn: $showsQuote)
                Toggle("Daily inspiration", isOn: $showsAffirmation)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}

/// What Displini needs permission for.
struct ConnectQuestion: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @State private var alertAnswer: Bool?

    var body: some View {
        let reminders = ReminderStore.shared
        CardForm {
            Section {} header: {
                StepTitle(
                    "bell", "Alerts and your other apps",
                    "Displini works without these too. You can allow them later."
                )
            }
            Section {
                if let alertAnswer {
                    Label(alertAnswer ? "Alerts are on" : "Alerts are off", systemImage: alertAnswer ? "bell" : "bell.slash")
                } else {
                    Button("Allow alerts", systemImage: "bell") {
                        Task { alertAnswer = await Notifications.requestPermission() }
                    }
                }
            } footer: {
                Text("For your tasks, and for the reminders you just turned on.")
            }
            Section {
                switch calendar.access {
                case .notAsked:
                    Button("Show my Apple Calendar events", systemImage: "calendar") { calendar.connect() }
                case .granted: Label("Apple Calendar is connected", systemImage: "calendar")
                case .refused: Label("No access to Apple Calendar", systemImage: "calendar")
                }
            } footer: {
                Text("Displini shows your events. It only adds or changes one when you do.")
            }
            Section {
                switch reminders.access {
                case .notAsked:
                    Button("Show my Apple Reminders", systemImage: "checklist") {
                        reminders.connect { context.saveNow() }
                    }
                case .granted: Label("Apple Reminders is connected", systemImage: "checklist")
                case .refused: Label("No access to Apple Reminders", systemImage: "checklist")
                }
            } footer: {
                Text("Displini only ticks them off when you do. It changes nothing else.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .tint(.primary)
    }
}
