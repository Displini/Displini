import DispliniKit
import SwiftUI

/// What the answers of the welcome screens add up to: an ordinary day, with everything someone picked on one line.
struct WelcomePlan: View {
    let answers: WelcomeAnswers
    /// What someone already had, which is part of the plan too.
    let blocks: [WeeklyBlock]
    let medications: [Medication]
    /// What someone has already, so that the answers about it are not stored.
    let kept: [Feature]
    @State private var reached = 0

    var body: some View {
        let plan = WeekPlan(blocks: allBlocks.map(\.planned)) { _ in
            TimeSpan(start: answers.wake, end: answers.bedtime)
        }
        // The fullest day says the most.
        let day = plan.days.max { $0.blocks.count < $1.blocks.count }
        let line = lineItems(on: day)
        let allDay = allDayItems
        WelcomePage("This is your day", text: day.map(summary)) {
            // Above the day, which can be longer than the screen.
            ForEach(plan.clashes) { clash in
                Label {
                    Text("\(clash.first.name) and \(clash.second.name) overlap on \(WeekdayPicker.text(clash.weekdays)). Go back to change a time, or leave it like this.")
                        .foregroundStyle(Color.muted)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
            if !allDay.isEmpty { AllDayRow(items: allDay) }
            DayLine(items: line, reached: reached)
            if let first = kept.first {
                let names = kept.dropFirst().reduce(Text(first.title)) { Text("\($0), \(Text($1.title))") }
                Label {
                    Text("You already have these, so they stay as they are: \(names)")
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.subheadline)
                    .foregroundStyle(Color.muted)
            }
        }
        .task {
            for count in 1...line.count {
                withAnimation(.linear(duration: 0.2)) { reached = count }
                do { try await Task.sleep(for: .seconds(0.2)) } catch { break }
            }
            reached = line.count
        }
    }

    private func summary(_ day: WeekPlan.Days) -> Text {
        let name = DayKey(Date()).week(calendar: .planner).first { $0.weekdayIndex == day.weekdays[0] }?
            .date().formatted(.dateTime.weekday(.wide)) ?? ""
        return Text("An ordinary \(name), with \(TimeText.duration(day.freeMinutes)) for yourself. You can change everything later.")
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

    private func lineItems(on day: WeekPlan.Days?) -> [DayLineItem] {
        var items: [DayLineItem] = []
        for block in allBlocks where day?.blocks.contains(where: { $0.id == block.id }) == true {
            // In parts around the breaks, as on To Do.
            let parts = block.parts
            for part in parts {
                items.append(DayLineItem(
                    id: "\(block.id)@\(part.start)", emoji: block.emoji, title: block.name, start: part.start,
                    end: part.end
                ))
            }
            for pause in zip(parts, parts.dropFirst()).map({ TimeSpan(start: $0.end, end: $1.start) }) {
                items.append(DayLineItem(
                    id: "break-\(block.id)@\(pause.start)", emoji: "☕️", title: String(localized: "Break"),
                    start: pause.start, end: pause.end
                ))
            }
        }
        var taken = medications.filter { $0.isActive && !$0.isAsNeeded }
        if medications.isEmpty, answers.used.contains(.medication) { taken = answers.namedMedications }
        for medication in taken {
            for time in medication.times {
                items.append(DayLineItem(
                    id: "\(medication.id)@\(time)", emoji: medication.emoji, title: medication.name, start: time
                ))
            }
        }
        if answers.used.contains(.food) {
            let meals = [
                (answers.showsBreakfast, "🥣", String(localized: "Breakfast"), answers.breakfast),
                (answers.showsLunch, "🥪", String(localized: "Lunch"), answers.lunch),
                (answers.showsDinner, "🍽️", String(localized: "Dinner"), answers.dinner),
            ]
            for (isOn, emoji, title, minute) in meals where isOn {
                items.append(DayLineItem(id: title, emoji: emoji, title: title, start: minute))
            }
        }
        if answers.used.contains(.journal), answers.journalReminds {
            for time in answers.journalTimes {
                items.append(DayLineItem(
                    id: "journal@\(time)", emoji: "📔", title: String(localized: "Journal"), start: time
                ))
            }
        }
        return [.wake(at: answers.wake)] + items.sorted { $0.start < $1.start } + [.sleep(at: answers.bedtime)]
    }

    private var allDayItems: [AllDayItem] {
        var items: [AllDayItem] = []
        if answers.used.contains(.water) {
            let isMetric = answers.waterUnit == .ml
            let amount = answers.waterUnit.amount(fromMl: answers.waterGoalMl).formatted()
            items.append(AllDayItem(
                id: "water", emoji: "💧", title: String(localized: "Water"),
                detail: isMetric ? "\((Double(answers.waterGoalMl) / 1000).formatted()) l" : "\(amount) oz"
            ))
        }
        if answers.used.contains(.steps) {
            items.append(AllDayItem(
                id: "steps", emoji: "👟", title: String(localized: "Steps"), detail: answers.stepGoal.formatted()
            ))
        }
        return items
    }
}

private extension WeeklyBlock {
    var planned: WeekPlan.Block {
        WeekPlan.Block(id: id, name: name, start: start, end: end, weekdays: Set(weekdays), breaks: breaks)
    }
}
