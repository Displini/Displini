import DispliniKit
import SwiftData
import SwiftUI

// The questions of the welcome screens, and what is done with the answers. What they are made of is in WelcomeParts.

/// What someone fills in. Nothing is stored before the end, so going back and skipping a step after all leaves no trace.
@MainActor
@Observable
final class WelcomeAnswers {
    var used: Set<Feature> = []

    /// Nil until someone answers, and kept only for what they chose to fill in.
    var sex: BodyProfile.Sex?
    var birth: Date?
    var wake: Int
    var bedtime: Int
    var hasSetTimes = false

    let work: WeeklyBlock
    let school: WeeklyBlock
    let sport: WeeklyBlock
    /// At least one, which can still be without a name.
    var medications: [Medication]
    /// The medication that was not taken yet today. Someone who adds theirs has mostly taken it already that day.
    var openToday: Set<UUID> = []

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

    /// A trial starts with the values of a new person instead of what is set now.
    init(isTrial: Bool) {
        let today = DayKey(Date())
        work = WeeklyBlock.Kind.work.newBlock(on: today)
        school = WeeklyBlock.Kind.school.newBlock(on: today)
        school.name = String(localized: "School")
        sport = WeeklyBlock.Kind.workout.newBlock(on: today)
        sport.name = String(localized: "Workout")
        // Today would be a guess, and easy to accept by accident.
        sport.weekdays = []
        medications = [Self.newMedication(on: today)]

        let settings = UserDefaults.standard
        let starts = settings.volatileDomain(forName: UserDefaults.registrationDomain)
        func value(_ key: String) -> Any? { isTrial ? starts[key] : settings.object(forKey: key) }
        func number(_ key: String) -> Int { value(key) as? Int ?? 0 }
        func isOn(_ key: String) -> Bool { value(key) as? Bool ?? false }
        func text(_ key: String) -> String { value(key) as? String ?? "" }

        wake = value(SleepTimes.wakeKey) as? Int ?? SleepTimes.defaultWake
        bedtime = value(SleepTimes.sleepKey) as? Int ?? SleepTimes.defaultSleep
        // Someone who already tracks food has made this choice before.
        let tracksFood = isOn(Setting.showsFood)
        showsBreakfast = isOn(Setting.showsBreakfast)
        showsLunch = !tracksFood || isOn(Setting.showsLunch)
        showsDinner = !tracksFood || isOn(Setting.showsDinner)
        breakfast = number(Setting.breakfastMinute)
        lunch = number(Setting.lunchMinute)
        dinner = number(Setting.dinnerMinute)
        waterGoalMl = number(Setting.waterGoalMl)
        waterUnit = WaterUnit(rawValue: text(Setting.waterUnit)) ?? .ml
        waterReminders = RemindersMode(rawValue: text(Setting.waterReminders)) ?? .off
        waterInterval = number(Setting.waterInterval)
        stepGoal = number(Setting.stepGoal)
        journalReminds = isOn(Setting.journalReminds)
        journalTimes = NumberList.read(text(Setting.journalTimes))

        sex = BodyProfile.Sex(rawValue: text(Setting.bodySex)).flatMap { $0 == .unspecified ? nil : $0 }
        birth = DayKey(text(Setting.birthDate))?.date()
    }

    static func newMedication(on today: DayKey) -> Medication {
        let medication = Medication(firstDay: today)
        medication.colorHex = Setting.newItemColor
        medication.times = [480]
        return medication
    }

    /// The ones with a name, which are stored.
    var namedMedications: [Medication] { medications.filter { !$0.name.isBlank } }

    /// What someone can pick besides work and school. Someone who says they are a woman sees the cycle first.
    var choices: [Feature] {
        let others: [Feature] = [.sport, .food, .water, .steps, .medication, .journal]
        return sex == .female ? [.cycle] + others : others + [.cycle]
    }

    var hasSchedule: Bool { used.contains(.work) || used.contains(.school) }

    /// Next to work, school starts out in the evening. Otherwise the two overlap before anyone changed a thing.
    func placeSchool() {
        let day = (510, 900), evening = (1140, 1260)
        let isBoth = used.contains(.work) && used.contains(.school)
        if isBoth, (school.start, school.end) == day { (school.start, school.end) = evening }
        if !isBoth, (school.start, school.end) == evening { (school.start, school.end) = day }
    }

    func startTimes(from schedule: SleepSchedule) {
        wake = schedule.wake
        bedtime = schedule.bedtime
    }

    private var wantsAlerts: Bool {
        (used.contains(.medication) && namedMedications.contains { $0.hasAlerts && !$0.times.isEmpty })
            || (used.contains(.water) && waterReminders != .off)
            || (used.contains(.journal) && journalReminds)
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
        if feature == .medication { return !namedMedications.isEmpty }
        guard let block = block(for: feature) else { return true }
        return !block.name.isBlank && !block.weekdays.isEmpty
    }

    /// The doses that were due before now.
    func dueDoses(of medication: Medication, on today: DayKey) -> [Int?] {
        let now = TimeText.minute(of: Date())
        return medication.doses(on: today).filter { ($0 ?? 0) <= now }
    }

    /// `existing` are the features that someone already has something for, which get nothing new.
    func save(in context: ModelContext, today: DayKey, keeping existing: Set<Feature>) {
        let settings = UserDefaults.standard
        if let sex { settings.set(sex.rawValue, forKey: Setting.bodySex) }
        if let birth {
            let day = DayKey(birth)
            settings.set(day.string, forKey: Setting.birthDate)
            settings.set(day.year, forKey: Setting.birthYear)
        }
        if hasSetTimes, !existing.contains(.sleep) { saveTimes(in: context) }
        // Someone who picks it wants to see it. The goals and times they have stay.
        for (feature, key) in [
            (Feature.food, Setting.showsFood), (.water, Setting.showsWater), (.steps, Setting.showsSteps),
        ] where used.contains(feature) {
            settings.set(true, forKey: key)
        }
        for feature in Feature.allCases where used.contains(feature) && !existing.contains(feature) {
            switch feature {
            case .work, .school, .sport:
                if let block = block(for: feature), isComplete(feature) { context.insert(block) }
            case .medication:
                for medication in namedMedications {
                    if !openToday.contains(medication.id) {
                        for dose in dueDoses(of: medication, on: today) { medication.setTaken(true, dose, on: today) }
                    }
                    context.insert(medication)
                }
            case .food:
                settings.set(showsBreakfast, forKey: Setting.showsBreakfast)
                settings.set(showsLunch, forKey: Setting.showsLunch)
                settings.set(showsDinner, forKey: Setting.showsDinner)
                settings.set(breakfast, forKey: Setting.breakfastMinute)
                settings.set(lunch, forKey: Setting.lunchMinute)
                settings.set(dinner, forKey: Setting.dinnerMinute)
            case .water:
                settings.set(waterGoalMl, forKey: Setting.waterGoalMl)
                settings.set(waterUnit.rawValue, forKey: Setting.waterUnit)
                settings.set(waterReminders.rawValue, forKey: Setting.waterReminders)
                settings.set(waterInterval, forKey: Setting.waterInterval)
            case .steps:
                settings.set(stepGoal, forKey: Setting.stepGoal)
            case .cycle:
                if knowsLastPeriod { logPeriod(in: context, today: today) }
            case .journal:
                settings.set(journalReminds, forKey: Setting.journalReminds)
                settings.set(NumberList.write(journalTimes), forKey: Setting.journalTimes)
            case .sleep:
                break
            }
        }
        context.saveNow()
        guard wantsAlerts else { return }
        Task {
            // Asked here, because only now it is clear what the alerts are for.
            if await Notifications.requestPermission() { context.saveNow() }
        }
    }

    private func saveTimes(in context: ModelContext) {
        UserDefaults.standard.set(wake, forKey: SleepTimes.wakeKey)
        UserDefaults.standard.set(bedtime, forKey: SleepTimes.sleepKey)
        let schedules = (try? context.fetch(FetchDescriptor<SleepSchedule>())) ?? []
        // Several are for different days, and one pair of times says nothing about those.
        guard schedules.count < 2 else { return }
        let schedule = schedules.first ?? SleepSchedule()
        schedule.wake = wake
        schedule.bedtime = bedtime
        if schedules.isEmpty { context.insert(schedule) }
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

/// The first screen: the logo draws itself, and then a day fills up below it.
struct WelcomeHello: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDrawn = false
    @State private var reached = 0

    private let items = [
        DayLineItem.wake(at: 420),
        DayLineItem(id: "work", emoji: "💼", title: String(localized: "Work"), start: 540, end: 1020),
        DayLineItem(id: "workout", emoji: "🏋️", title: String(localized: "Workout"), start: 1080, end: 1140),
        DayLineItem.sleep(at: 1380),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                DrawnLogo(isDrawn: isDrawn || reduceMotion)
                Text("Welcome to Displini")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Your whole day on one line.").foregroundStyle(Color.muted).padding(.top, 6)
                DayLine(items: items, reached: reduceMotion ? items.count : reached, ticksOff: true)
                    .padding(.top, 28)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
        .task {
            guard !reduceMotion else { return }
            isDrawn = true
            do {
                try await Task.sleep(for: .seconds(DrawnLogo.duration))
                for count in 1...items.count {
                    withAnimation(.linear(duration: 0.6)) { reached = count }
                    try await Task.sleep(for: .seconds(0.6))
                }
            } catch {}
        }
    }
}

struct AboutQuestion: View {
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .subheadline) private var textSize = 14.0
    @Bindable var answers: WelcomeAnswers

    var body: some View {
        WelcomePage(
            "About you",
            text: Text("For your calorie goal, what Displini suggests and a wish on your birthday. It stays on this device.")
        ) {
            // Equally wide, so that the middle one is in the middle of the screen.
            let row = size.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 6))
            row { sexes }
            VStack(alignment: .leading, spacing: 4) {
                Text("Date of birth").font(.headline)
                DatePicker("Date of birth", selection: birth, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    #if os(iOS)
                    .datePickerStyle(.wheel)
                    #endif
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// Nothing is kept until someone turns it.
    private var birth: Binding<Date> {
        Binding(
            get: { answers.birth ?? DayKey(year: 2000, month: 1, day: 1).date() },
            set: { answers.birth = $0 }
        )
    }

    @ViewBuilder
    private var sexes: some View {
        sex("Woman", .female)
        sex("Man", .male)
        sex("Rather not say", .unspecified)
    }

    private func sex(_ title: LocalizedStringKey, _ value: BodyProfile.Sex) -> some View {
        let isOn = answers.sex == value
        return Button {
            Haptics.play(.selection)
            answers.sex = isOn ? nil : value
        } label: {
            Text(title)
                .font(.system(size: textSize, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isOn ? Color.onBrand : Color.primary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background {
                    if isOn { Capsule().fill(Color.brand) } else { SoftSurface(shape: .capsule) }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct TimesQuestion: View {
    @Bindable var answers: WelcomeAnswers

    var body: some View {
        WelcomePage("When does your day start and end?") {
            HStack(alignment: .top, spacing: 12) {
                column("☀️", "Start") { TimeWheel("Start", range: 180...840, minute: $answers.wake) }
                column("🌕", "End") { TimeWheel("End", range: 1080...1620, minute: $answers.bedtime) }
            }
            .padding(.top, 24)
            Text("\(TimeText.duration(awake)) to plan and \(TimeText.duration(Timeline.minutesPerDay - awake)) of sleep")
                .fontWeight(.semibold)
                .foregroundStyle(Color.brandText)
                .rolls(awake)
                .frame(maxWidth: .infinity)
        }
    }

    private var awake: Int {
        let minutes = answers.bedtime - answers.wake
        return minutes > 0 ? minutes : minutes + Timeline.minutesPerDay
    }

    private func column(_ emoji: String, _ title: LocalizedStringKey, @ViewBuilder wheel: () -> some View) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(emoji)
                Text(title).font(.headline)
            }
            .accessibilityHidden(true)
            wheel()
        }
        .frame(maxWidth: .infinity)
    }
}

struct ScheduleQuestion: View {
    @Bindable var answers: WelcomeAnswers

    var body: some View {
        WelcomePage(
            "Do you want to add work or school?",
            text: Text("They show up on your day, so you see what time is left.")
        ) {
            VStack(spacing: 12) {
                card("💼", "Work", [.work])
                card("🎓", "School", [.school])
                card("🗓️", "Both", [.work, .school])
            }
        }
    }

    private func card(_ emoji: String, _ title: LocalizedStringKey, _ features: Set<Feature>) -> some View {
        let schedules: Set<Feature> = [.work, .school]
        let isOn = answers.used.intersection(schedules) == features
        return ChoiceCard(emoji: emoji, title: title, isOn: isOn) {
            answers.used.subtract(schedules)
            if !isOn { answers.used.formUnion(features) }
            answers.placeSchool()
        }
    }
}

struct MoreQuestion: View {
    @Bindable var answers: WelcomeAnswers
    @ScaledMetric private var width = 92.0

    var body: some View {
        WelcomePage(
            "What else do you want to plan?", text: Text("Pick what you'll use. You can add the rest later.")
        ) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: width, maximum: 180), spacing: 12)], spacing: 12) {
                ForEach(answers.choices) { feature in
                    let isOn = answers.used.contains(feature)
                    ChoiceCard(emoji: emoji(feature), title: title(feature), isOn: isOn, isTile: true) {
                        if isOn { answers.used.remove(feature) } else { answers.used.insert(feature) }
                    }
                }
            }
        }
    }

    private func title(_ feature: Feature) -> LocalizedStringKey {
        switch feature {
        case .sport: "Workout"
        case .cycle: "Cycle"
        default: feature.title
        }
    }

    private func emoji(_ feature: Feature) -> String {
        switch feature {
        case .work: "💼"
        case .school: "🎓"
        case .sport: "🏋️"
        case .food: "🍽️"
        case .water: "💧"
        case .steps: "👟"
        case .medication: "💊"
        case .journal: "📔"
        case .cycle: "🌸"
        case .sleep: "🌕"
        }
    }
}

/// Sets up one feature, with only the fields that matter at the start.
struct FeatureQuestion: View {
    @Environment(DaySelection.self) private var selection
    let feature: Feature
    @Bindable var answers: WelcomeAnswers
    /// The names of what someone already has.
    let existing: [String]

    var body: some View {
        switch feature {
        case .water: water
        case .steps:
            WelcomePage(question, text: explanation) {
                AmountDial(
                    text: answers.stepGoal.formatted(), unit: "steps a day", value: answers.stepGoal,
                    less: { answers.stepGoal = max(500, answers.stepGoal - 500) },
                    more: { answers.stepGoal = min(50_000, answers.stepGoal + 500) }
                )
            }
        default: form
        }
    }

    private var form: some View {
        VStack(spacing: 0) {
            WelcomeTitle(question, text: explanation).padding(.horizontal, 24).padding(.top, 20)
            CardForm {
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
        }
    }

    @ViewBuilder
    private var fields: some View {
        switch feature {
        case .work: BlockQuestion(block: answers.work, asksForBreak: true)
        case .school: BlockQuestion(block: answers.school, asksForBreak: true)
        case .sport: BlockQuestion(block: answers.sport, asksForBreak: false)
        case .medication: MedicationQuestion(answers: answers, today: selection.today)
        case .food: FoodQuestion(answers: answers)
        case .cycle: cycle
        case .journal:
            Section {
                Toggle("Remind me to write", isOn: $answers.journalReminds)
                if answers.journalReminds { TimesEditor(times: $answers.journalTimes) }
            }
        case .water, .steps, .sleep: EmptyView()
        }
    }

    private var water: some View {
        let unit = answers.waterUnit
        let step = unit == .ml ? 250 : 8
        let amount = unit.amount(fromMl: answers.waterGoalMl)
        return WelcomePage(question, text: explanation) {
            AmountDial(
                text: unit == .ml ? (Double(answers.waterGoalMl) / 1000).formatted() : amount.formatted(),
                unit: unit == .ml ? "liters a day" : "ounces a day", value: answers.waterGoalMl,
                less: { answers.waterGoalMl = unit.ml(from: max(step, amount - step)) },
                more: { answers.waterGoalMl = unit.ml(from: amount + step) }
            )
            Picker("Unit", selection: $answers.waterUnit) {
                Text("Liters").tag(WaterUnit.ml)
                Text("Ounces").tag(WaterUnit.oz)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 220)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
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
        case .work: "When do you work?"
        case .school: "When do you have school?"
        case .sport: "When do you work out?"
        case .food: "When do you eat?"
        case .water: "How much do you want to drink?"
        case .steps: "How many steps do you want to take?"
        case .medication: "What medication do you take?"
        case .cycle: "When was your last period?"
        case .journal: "Do you want a reminder to write?"
        case .sleep: "Sleep"
        }
    }

    private var explanation: Text? {
        switch feature {
        case .food: Text("Tap a meal on your day to log what you had.")
        default: nil
        }
    }
}

private struct BlockQuestion: View {
    @Bindable var block: WeeklyBlock
    let asksForBreak: Bool

    var body: some View {
        Section {
            WeekdayPicker(selection: $block.weekdays)
            MinutePicker("Starts", minute: $block.start)
            MinutePicker("Ends", minute: $block.end)
        } footer: {
            if block.weekdays.isEmpty { Text("Pick at least one day.") }
        }
        if asksForBreak {
            Section {
                Toggle("I have a break", isOn: Binding(
                    get: { !block.breaks.isEmpty },
                    set: { block.breaks = $0 ? [middle] : [] }
                ))
                if !block.breaks.isEmpty {
                    MinutePicker("From", minute: time(\.start))
                    MinutePicker("Until", minute: time(\.end))
                }
            } footer: {
                // It would be left out of the day without a word.
                if !block.breaks.isEmpty, block.parts.count < 2 {
                    Text("This break won't show up. It has to fall within the times above, before midnight.")
                }
            }
        }
    }

    /// Half an hour halfway, or at noon when that falls within the hours.
    private var middle: TimeSpan {
        let end = block.start + block.duration
        if block.start < 720, end > 750 { return TimeSpan(start: 720, end: 750) }
        // A break after midnight can't be shown yet.
        let start = min((block.start + block.duration / 2) / 15 * 15, Timeline.minutesPerDay - 45)
        return TimeSpan(start: start, end: start + 30)
    }

    private func time(_ part: WritableKeyPath<TimeSpan, Int>) -> Binding<Int> {
        Binding(
            // The row can be read once more after the break was turned off.
            get: { block.breaks.first?[keyPath: part] ?? 0 },
            set: { if !block.breaks.isEmpty { block.breaks[0][keyPath: part] = $0 } }
        )
    }
}

/// One is open to fill in. The others are a row each, which opens them again.
private struct MedicationQuestion: View {
    @Bindable var answers: WelcomeAnswers
    let today: DayKey
    /// Nil opens the last one.
    @State private var openID: UUID?

    private var open: Medication? {
        answers.medications.first { $0.id == openID } ?? answers.medications.last
    }

    var body: some View {
        let others = answers.medications.filter { $0.id != open?.id }
        if !others.isEmpty {
            Section {
                ForEach(others) { medication in row(medication) }
            }
        }
        if let open {
            MedicationFields(medication: open, answers: answers, today: today, isAdded: open.id == openID)
                .id(open.id)
            Section {
                Button("Add Another Medication", systemImage: "plus") {
                    let new = WelcomeAnswers.newMedication(on: today)
                    withAnimation(.move) {
                        answers.medications.append(new)
                        openID = new.id
                    }
                }
                .tint(.primary)
                .disabled(answers.medications.contains { $0.name.isBlank })
            }
        }
    }

    private func row(_ medication: Medication) -> some View {
        HStack {
            Button {
                withAnimation(.move) {
                    // One that was left empty would stay behind as a row without a name.
                    answers.medications.removeAll { $0.name.isBlank }
                    openID = medication.id
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(medication.name)
                    let details = [medication.dosage] + medication.times.sorted().map(TimeText.clock)
                    Text(details.filter { !$0.isBlank }.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens it to change it")
            RemoveButton {
                withAnimation(.move) { answers.medications.removeAll { $0.id == medication.id } }
            }
        }
    }
}

private struct MedicationFields: View {
    @Bindable var medication: Medication
    @Bindable var answers: WelcomeAnswers
    let today: DayKey
    /// One that was just added starts with its name, which can be above the screen.
    let isAdded: Bool
    @FocusState private var isNaming: Bool

    var body: some View {
        Section {
            PromptField("Name, such as Vitamin D", text: $medication.name)
                .focused($isNaming)
                .onAppear { if isAdded, medication.name.isEmpty { isNaming = true } }
                .accessibilityIdentifier("welcomeName")
            PromptField("Dosage, such as 1000 IU", text: $medication.dosage)
        } footer: {
            if answers.namedMedications.isEmpty { Text("Fill in a name, or skip this.") }
        }
        let hasDueDoses = !answers.dueDoses(of: medication, on: today).isEmpty
        let isTaken = !answers.openToday.contains(medication.id)
        Section {
            TimesEditor(times: $medication.times)
            if !medication.times.isEmpty { Toggle("Alerts", isOn: $medication.hasAlerts) }
            if hasDueDoses {
                Toggle("Already taken today", isOn: Binding(
                    get: { isTaken },
                    set: { isOn in
                        if isOn { answers.openToday.remove(medication.id) } else { answers.openToday.insert(medication.id) }
                    }
                ))
            }
        } header: {
            Text("Every day at")
        } footer: {
            if hasDueDoses {
                Text(isTaken
                     ? "Today's doses up to now are ticked off for you. Turn this off if you still have to take them."
                     : "Today's doses up to now stay open on your day.")
            }
        }
    }
}

private struct FoodQuestion: View {
    @Bindable var answers: WelcomeAnswers

    var body: some View {
        Section {
            meal("Breakfast", timeTitle: "Breakfast at", isOn: $answers.showsBreakfast, minute: $answers.breakfast)
            meal("Lunch", timeTitle: "Lunch at", isOn: $answers.showsLunch, minute: $answers.lunch)
            meal("Dinner", timeTitle: "Dinner at", isOn: $answers.showsDinner, minute: $answers.dinner)
        } footer: {
            Text("The Food page can work out a calorie goal for you.")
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
