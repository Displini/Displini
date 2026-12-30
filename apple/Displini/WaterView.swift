import DispliniKit
import SwiftData
import SwiftUI

struct WaterView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Environment(\.dynamicTypeSize) private var size
    @Query(sort: \WaterDrink.createdAt, order: .reverse) private var drinks: [WaterDrink]
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.waterGoalMl) private var goalMl = 2000
    @AppStorage(Setting.waterUnit) private var unit = WaterUnit.ml
    @AppStorage(Setting.waterReminders) private var reminders = RemindersMode.off
    @AppStorage(Setting.waterInterval) private var interval = 2
    @AppStorage(Setting.waterTimes) private var times = "540,780,1020"
    @State private var customAmount = 0
    @State private var alertsAreOff = false

    var body: some View {
        let today = drinks.filter { $0.dayString == selection.today.string }
        CardForm {
            Section {
                let total = today.reduce(0) { $0 + $1.ml }
                GoalBar(
                    title: "Today", symbol: Feature.water.symbol, value: unit.amount(fromMl: total),
                    goal: unit.amount(fromMl: goalMl), unit: unit.rawValue
                )
                .listRowBackground(WaterSurface(amount: total, goal: goalMl))
                HStack(spacing: 4) {
                    ForEach(unit.quickAmounts, id: \.self) { amount in
                        Button { log(amount) } label: {
                            Text("+\(amount)").frame(maxWidth: .infinity)
                        }
                        .accessibilityLabel("Add \(amount) \(unit.rawValue)")
                    }
                }
                .buttonStyle(.quiet)
                // Four next to each other have no room for large text.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                HStack(spacing: 8) {
                    AmountField("Other amount", value: $customAmount, unit: unit.rawValue)
                    Button("Add") {
                        log(customAmount)
                        customAmount = 0
                    }
                    .buttonStyle(.quiet)
                    .disabled(customAmount == 0)
                }
            }
            if !today.isEmpty {
                Section("Today") {
                    ForEach(today) { drink in
                        // In large text, the amount goes below the time.
                        let line = size.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
                        HStack {
                            line {
                                Text(drink.createdAt.formatted(date: .omitted, time: .shortened))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(unit.amount(fromMl: drink.ml)) \(unit.rawValue)").foregroundStyle(Color.muted)
                            }
                            RemoveButton {
                                Haptics.play(.warning)
                                context.delete(drink)
                                context.saveNow()
                            }
                        }
                        // A time that breaks in two can't be read.
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    }
                }
            }
            Section("Goal") {
                AmountField("Daily goal", value: Binding(
                    get: { unit.amount(fromMl: goalMl) },
                    set: { goalMl = unit.ml(from: $0) }
                ), unit: unit.rawValue)
                Picker("Unit", selection: $unit) {
                    Text("Milliliters").tag(WaterUnit.ml)
                    Text("Ounces").tag(WaterUnit.oz)
                }
                Toggle("Show on the To Do page", isOn: $showsWater)
            }
            Section {
                Picker("Reminders", selection: $reminders) {
                    Text("Off").tag(RemindersMode.off)
                    Text("Every few hours").tag(RemindersMode.interval)
                    Text("At set times").tag(RemindersMode.custom)
                }
                switch reminders {
                case .off: EmptyView()
                case .interval:
                    Picker("Remind every", selection: $interval) {
                        ForEach([1, 2, 3, 4, 6], id: \.self) { Text(TimeText.duration($0 * 60)).tag($0) }
                    }
                case .custom: TimesEditor(times: $times.numbers)
                }
            } footer: {
                if alertsAreOff && reminders != .off {
                    AlertsOffNote()
                } else {
                    Text("Reminders come between your wake and sleep times, and stop for the day once you reach your goal.")
                }
            }
        }
        .onChange(of: reminders) { _, new in
            guard new != .off else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        .onChange(of: "\(reminders)\(interval)\(times)\(goalMl)") { Notifications.reschedule(from: context) }
    }

    private func log(_ amount: Int) {
        context.logWater(ml: unit.ml(from: amount), on: selection.today)
    }
}

extension ModelContext {
    @MainActor
    func logWater(ml: Int, on day: DayKey) {
        guard ml > 0 else { return }
        Haptics.play(.tap)
        insert(WaterDrink(ml: ml, day: day))
        // Someone who logs water wants to see how far they are.
        UserDefaults.standard.set(true, forKey: Setting.showsWater)
        saveNow()
    }
}

struct AlertsOffNote: View {
    var body: some View {
        Text("Notifications are off for Displini, so these won't appear. You can turn them on in Settings.")
    }
}
