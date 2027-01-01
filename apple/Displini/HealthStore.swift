import DispliniKit
import Foundation
import SwiftData
import SwiftUI
#if os(iOS)
@preconcurrency import HealthKit
#endif

/// A workout that the Apple Watch or another app put in Apple Health.
struct HealthWorkout: Identifiable, Sendable {
    let id: UUID
    let name: String
    let symbol: String
    let start: Date
    let minutes: Int
    /// 0 when the app didn't write it down.
    let calories: Int
    let app: String
}

/// What was read from Apple Health. Nil is something that couldn't be read, such as on a locked iPhone.
struct HealthReading: Sendable {
    var steps: [DayKey: Int]?
    var burned: [DayKey: Int]?
    var workouts: [HealthWorkout]?
    var food: [HealthFoodSample]?
}

/// Reads exercise and food from Apple Health. It never writes there.
///
/// Off until the person turns it on, which is also when Apple asks what Displini may read. Steps and food are stored
/// like the rest of the diary, on this device only. Calories burned and workouts are only kept while the app is open.
@MainActor
@Observable
final class HealthStore {
    static let shared = HealthStore()

    /// Active calories of each day, as Health counts them: what several devices measured at once counts once.
    private(set) var burned: [DayKey: Int] = [:]
    /// The newest first.
    private(set) var workouts: [HealthWorkout] = []
    private(set) var hasFailed = false

    private static let days = 30

    var isOn: Bool { UserDefaults.standard.bool(forKey: Setting.usesHealth) }

    static var isAvailable: Bool {
        #if os(iOS)
        HKHealthStore.isHealthDataAvailable()
        #else
        false
        #endif
    }

    private init() {}

    /// Apple shows its question only once. It never tells what the answer was, so an empty list can also be a no.
    func turnOn(_ context: ModelContext) async {
        #if os(iOS)
        do {
            try await HealthReader.askPermission()
            hasFailed = false
            UserDefaults.standard.set(true, forKey: Setting.usesHealth)
            await refresh(context)
        } catch {
            hasFailed = true
        }
        #endif
    }

    /// Also takes the food from Health out of the diary.
    func turnOff(_ context: ModelContext) {
        UserDefaults.standard.set(false, forKey: Setting.usesHealth)
        forget()
        if (try? context.deleteHealthMeals()) == true { context.saveNow() }
    }

    /// The days with blood that another app logged in the last two years. Asks for permission the first time,
    /// apart from the rest, so that someone who only counts steps never gets this question.
    func cycleDays() async throws -> [DayKey: CycleFlow] {
        #if os(iOS)
        CycleHealthSample.days(from: try await HealthReader.readCycle(since: DayKey(Date()).adding(months: -24)))
        #else
        [:]
        #endif
    }

    func forget() { (burned, workouts, hasFailed) = ([:], [], false) }

    /// Never asks for permission.
    func refresh(_ context: ModelContext) async {
        #if os(iOS)
        guard isOn else { return }
        let first = DayKey(Date()).adding(days: 1 - Self.days)
        let reading = await HealthReader.read(since: first)
        // It can be turned off in the meantime.
        guard isOn else { return }
        if let burned = reading.burned { self.burned = burned }
        if let workouts = reading.workouts { self.workouts = workouts }
        for (day, steps) in reading.steps ?? [:] { StepCounter.store(steps, on: day, in: context) }
        if let food = reading.food, (try? context.takeOver(HealthMeal.meals(from: food), since: first)) == true {
            context.saveNow()
        }
        #endif
    }
}

#if os(iOS)
private enum HealthReader {
    private static let store = HKHealthStore()

    private static var nutrients: [(type: HKQuantityTypeIdentifier, unit: HKUnit, nutrient: HealthFoodSample.Nutrient)] {
        [
            (.dietaryEnergyConsumed, .kilocalorie(), .calories), (.dietaryProtein, .gram(), .protein),
            (.dietaryCarbohydrates, .gram(), .carbs), (.dietaryFatTotal, .gram(), .fat),
        ]
    }

    static func askPermission() async throws {
        #if DEBUG
        if isSample { return }
        #endif
        let amounts: [HKQuantityTypeIdentifier] = [.stepCount, .activeEnergyBurned] + nutrients.map { $0.type }
        var types = Set<HKObjectType>(amounts.map { HKQuantityType($0) })
        types.insert(HKObjectType.workoutType())
        try await store.requestAuthorization(toShare: [], read: types)
    }

    static func read(since day: DayKey) async -> HealthReading {
        #if DEBUG
        if isSample { return sample }
        #endif
        let start = Calendar.current.startOfDay(for: day.date())
        async let steps = daily(.stepCount, unit: .count(), since: start)
        async let burned = daily(.activeEnergyBurned, unit: .kilocalorie(), since: start)
        async let workouts = findWorkouts(since: start)
        async let food = findFood(since: start)
        return await HealthReading(steps: steps, burned: burned, workouts: workouts, food: food)
    }

    /// Totals for each day. Health leaves out what an iPhone and a watch both counted.
    private static func daily(
        _ identifier: HKQuantityTypeIdentifier, unit: HKUnit, since start: Date
    ) async -> [DayKey: Int]? {
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(
                type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
            ),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1)
        )
        guard let result = try? await query.result(for: store) else { return nil }
        var days: [DayKey: Int] = [:]
        for day in result.statistics() {
            if let sum = day.sumQuantity() { days[DayKey(day.startDate)] = Int(sum.doubleValue(for: unit).rounded()) }
        }
        return days
    }

    private static func findWorkouts(since start: Date) async -> [HealthWorkout]? {
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        guard let found = try? await query.result(for: store) else { return nil }
        return found.map { workout in
            let (name, symbol) = describe(workout.workoutActivityType)
            let energy = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()
            return HealthWorkout(
                id: workout.uuid, name: name, symbol: symbol, start: workout.startDate,
                minutes: Int((workout.duration / 60).rounded()),
                calories: Int((energy?.doubleValue(for: .kilocalorie()) ?? 0).rounded()),
                app: workout.sourceRevision.source.name
            )
        }
    }

    /// Nil when one of the four fails, because half a meal would look like a change.
    private static func findFood(since start: Date) async -> [HealthFoodSample]? {
        var samples: [HealthFoodSample] = []
        for (identifier, unit, nutrient) in nutrients {
            let query = HKSampleQueryDescriptor(
                predicates: [.quantitySample(
                    type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
                )],
                sortDescriptors: [SortDescriptor(\.startDate)]
            )
            guard let found = try? await query.result(for: store) else { return nil }
            samples += found.map {
                HealthFoodSample(
                    nutrient, $0.quantity.doubleValue(for: unit),
                    food: $0.metadata?[HKMetadataKeyFoodType] as? String ?? "",
                    app: $0.sourceRevision.source.name, appID: $0.sourceRevision.source.bundleIdentifier,
                    date: $0.startDate
                )
            }
        }
        return samples
    }

    static func readCycle(since day: DayKey) async throws -> [CycleHealthSample] {
        #if DEBUG
        if isSample { return sampleCycle }
        #endif
        let flow = HKCategoryType(.menstrualFlow), spotting = HKCategoryType(.intermenstrualBleeding)
        try await store.requestAuthorization(toShare: [], read: [flow, spotting])
        let since = HKQuery.predicateForSamples(withStart: Calendar.current.startOfDay(for: day.date()), end: nil)
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: flow, predicate: since), .categorySample(type: spotting, predicate: since)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        return try await query.result(for: store).map { sample in
            CycleHealthSample(
                first: DayKey(sample.startDate),
                // A whole day ends at midnight, which already belongs to the next one.
                last: DayKey(max(sample.startDate, sample.endDate.addingTimeInterval(-1))),
                flow: sample.categoryType == spotting ? .spotting : strength(sample.value)
            )
        }
    }

    private static func strength(_ value: Int) -> CycleFlow? {
        switch HKCategoryValueVaginalBleeding(rawValue: value) {
        case .some(.none): nil
        case .some(.light): .light
        case .some(.heavy): .heavy
        default: .medium
        }
    }

    private static func describe(_ type: HKWorkoutActivityType) -> (String, String) {
        switch type {
        case .walking: (String(localized: "Walking"), "figure.walk")
        case .running: (String(localized: "Running"), "figure.run")
        case .cycling: (String(localized: "Cycling"), "figure.outdoor.cycle")
        case .swimming: (String(localized: "Swimming"), "figure.pool.swim")
        case .hiking: (String(localized: "Hiking"), "figure.hiking")
        case .yoga: (String(localized: "Yoga"), "figure.yoga")
        case .pilates: (String(localized: "Pilates"), "figure.pilates")
        case .traditionalStrengthTraining, .functionalStrengthTraining:
            (String(localized: "Strength training"), "figure.strengthtraining.traditional")
        case .coreTraining: (String(localized: "Core training"), "figure.core.training")
        case .highIntensityIntervalTraining: (String(localized: "Interval training"), "figure.highintensity.intervaltraining")
        case .rowing: (String(localized: "Rowing"), "figure.rower")
        case .elliptical: (String(localized: "Elliptical"), "figure.elliptical")
        case .soccer: (String(localized: "Football"), "figure.indoor.soccer")
        case .tennis: (String(localized: "Tennis"), "figure.tennis")
        case .boxing, .kickboxing: (String(localized: "Boxing"), "figure.boxing")
        default: (String(localized: "Workout"), "figure.mixed.cardio")
        }
    }

    #if DEBUG
    private static var isSample: Bool { ProcessInfo.processInfo.arguments.contains("-sampleHealth") }

    /// Three periods of four days. The next one is expected in a week.
    private static var sampleCycle: [CycleHealthSample] {
        [77, 49, 21].map { days in
            let start = DayKey(Date()).adding(days: -days)
            return CycleHealthSample(first: start, last: start.adding(days: 3), flow: .medium)
        }
    }

    /// For the screen tests, which can't answer Apple's question.
    private static var sample: HealthReading {
        let now = Date()
        let today = DayKey(now)
        return HealthReading(
            steps: [today: 8_200], burned: [today: 431],
            workouts: [HealthWorkout(
                id: UUID(), name: "Running", symbol: "figure.run", start: now, minutes: 32, calories: 310, app: "Watch"
            )],
            food: [
                HealthFoodSample(.calories, 350, food: "Oatmeal", app: "Sample Diary", appID: "sample", date: now),
                HealthFoodSample(.protein, 12, food: "Oatmeal", app: "Sample Diary", appID: "sample", date: now),
            ]
        )
    }
    #endif
}
#endif

/// Turns Apple Health on and off. The same switch is on every page that uses it.
struct HealthSection: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Setting.usesHealth) private var isOn = false
    /// Whether the page's numbers are on To Do.
    @Binding var showsOnToDo: Bool

    var body: some View {
        let health = HealthStore.shared
        if HealthStore.isAvailable {
            Section {
                Toggle("Use Apple Health", isOn: Binding(get: { isOn }, set: { turn(on: $0) }))
                    .accessibilityIdentifier("usesHealth")
            } header: {
                Text("Apple Health")
            } footer: {
                if health.hasFailed {
                    Text("Apple Health could not be opened. Please try again.")
                } else if isOn {
                    Text("If something is missing, tap your picture in the Health app to check what Displini may read. Turning this off removes the food that came from there.")
                } else {
                    Text("Takes over your steps, workouts, calories burned and the food you log in other apps, so you don't enter them twice. Displini only reads, and changes nothing in Health.")
                }
            }
        }
    }

    private func turn(on: Bool) {
        guard on else { return HealthStore.shared.turnOff(context) }
        Task {
            await HealthStore.shared.turnOn(context)
            if HealthStore.shared.isOn { showsOnToDo = true }
        }
    }
}

struct WorkoutRow: View {
    let workout: HealthWorkout

    var body: some View {
        Label {
            HStack {
                VStack(alignment: .leading) {
                    Text(workout.name)
                    Text("\(workout.start.formatted(.dateTime.weekday().hour().minute())) · \(workout.app)")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("\(workout.minutes) min")
                    if workout.calories > 0 {
                        Text("\(workout.calories) kcal").font(.caption).foregroundStyle(Color.muted)
                    }
                }
                .monospacedDigit()
            }
        } icon: {
            Image(systemName: workout.symbol).foregroundStyle(Color.brandText)
        }
        .accessibilityElement(children: .combine)
    }
}
