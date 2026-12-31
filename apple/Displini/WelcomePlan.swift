import DispliniKit
import SwiftData
import SwiftUI

/// What the answers of the welcome screens add up to: an ordinary week, and what comes back every day.
struct WelcomePlan: View {
    @Query(sort: \SleepSchedule.createdAt) private var schedules: [SleepSchedule]
    @AppStorage(SleepTimes.wakeKey) private var wake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var bedtime = SleepTimes.defaultSleep
    let answers: WelcomeAnswers
    /// What someone already had, which is part of the plan too.
    let blocks: [WeeklyBlock]
    let medications: [Medication]

    var body: some View {
        let plan = WeekPlan(blocks: allBlocks.map(\.planned)) { awake($0) }
        let everyDay = everyDay
        CardForm {
            Section {} header: {
                StepTitle("calendar.day.timeline.left", "This is your plan", "Made from your answers. You can change everything later.")
            }
            Section("Your week") {
                ForEach(plan.days) { row($0) }
            }
            if !plan.clashes.isEmpty {
                Section {
                    ForEach(plan.clashes) { clash in
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(clash.first.name) and \(clash.second.name) overlap")
                                Text(WeekdayPicker.text(clash.weekdays)).font(.subheadline).foregroundStyle(Color.muted)
                            }
                        } icon: {
                            Image(systemName: "exclamationmark.triangle").foregroundStyle(.primary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("At the same time")
                } footer: {
                    Text("Go back to change a time, or leave it like this.")
                }
            }
            if !everyDay.isEmpty {
                Section("Every day") {
                    ForEach(everyDay) { item in
                        LabeledContent {
                            Text(item.detail)
                        } label: {
                            Label { Text(item.title) } icon: { FeatureIcon(symbol: item.symbol) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func row(_ days: WeekPlan.Days) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(WeekdayPicker.text(days.weekdays)).font(.headline)
            ForEach(days.blocks) { block in
                // Below each other when the text is too large to stand side by side.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(block.name)
                        Spacer(minLength: 12)
                        times(block)
                    }
                    VStack(alignment: .leading) {
                        Text(block.name)
                        times(block)
                    }
                }
            }
            Text("\(TimeText.duration(days.freeMinutes)) for yourself")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func times(_ block: WeekPlan.Block) -> some View {
        Text("\(TimeText.clock(block.start)) – \(TimeText.clock(block.end))").foregroundStyle(Color.muted)
    }

    private var allBlocks: [WeeklyBlock] {
        let known = blocks.filter(\.isActive)
        let new = [Feature.work, .school, .sport].compactMap { feature -> WeeklyBlock? in
            guard answers.used.contains(feature), answers.isComplete(feature), let block = answers.block(for: feature),
                  !blocks.contains(where: { $0.kind == block.kind }) else { return nil }
            return block
        }
        return known + new
    }

    private func awake(_ weekday: Int) -> TimeSpan {
        let schedule = schedules.first { $0.isActive && $0.weekdays.contains(weekday) }
        return TimeSpan(start: schedule?.wake ?? wake, end: schedule?.bedtime ?? bedtime)
    }

    private struct DailyItem: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
    }

    private var everyDay: [DailyItem] {
        var items: [DailyItem] = []
        func add(_ feature: Feature, _ id: String, _ title: String, _ detail: String) {
            items.append(DailyItem(id: id, symbol: feature.symbol, title: title, detail: detail))
        }
        var taken = medications.filter { $0.isActive && !$0.isAsNeeded }
        if medications.isEmpty, answers.used.contains(.medication), answers.isComplete(.medication) {
            taken = [answers.medication]
        }
        for medication in taken {
            add(.medication, medication.id.uuidString, medication.name, medication.times.isEmpty ? String(localized: "Any time") : list(medication.times))
        }
        if uses(.food, Setting.showsFood) {
            if answers.showsBreakfast { add(.food, "breakfast", String(localized: "Breakfast"), TimeText.clock(answers.breakfast)) }
            if answers.showsLunch { add(.food, "lunch", String(localized: "Lunch"), TimeText.clock(answers.lunch)) }
            if answers.showsDinner { add(.food, "dinner", String(localized: "Dinner"), TimeText.clock(answers.dinner)) }
        }
        if uses(.water, Setting.showsWater) {
            let amount = answers.waterUnit.amount(fromMl: answers.waterGoalMl)
            add(.water, "water", String(localized: "Water"), "\(amount.formatted()) \(answers.waterUnit.rawValue)")
        }
        if uses(.steps, Setting.showsSteps) {
            add(.steps, "steps", String(localized: "Steps"), answers.stepGoal.formatted())
        }
        if uses(.journal, Setting.journalReminds), answers.journalReminds {
            add(.journal, "journal", String(localized: "Journal"), list(answers.journalTimes))
        }
        return items
    }

    private func uses(_ feature: Feature, _ setting: String) -> Bool {
        answers.used.contains(feature) || UserDefaults.standard.bool(forKey: setting)
    }

    private func list(_ times: [Int]) -> String {
        times.sorted().map(TimeText.clock).joined(separator: ", ")
    }
}

private extension WeeklyBlock {
    var planned: WeekPlan.Block {
        WeekPlan.Block(id: id, name: name, start: start, end: end, weekdays: Set(weekdays), breaks: breaks)
    }
}
