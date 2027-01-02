import DispliniKit
import SwiftUI

/// The rows of a form for how something repeats: every so many days, weeks, months or years, or some time after it
/// is done.
struct RepeatPicker: View {
    @Binding var selection: RepeatChoice
    /// Its weekday counts as long as no other is picked.
    let firstDay: DayKey
    /// A calendar on the device doesn't know when something is done.
    var allowsAfterDone = true

    var body: some View {
        Picker(selection: $selection.kind.animation(.move)) {
            Text("Never").tag(RepeatChoice.Kind.never)
            Text("Regularly").tag(RepeatChoice.Kind.regular)
            if allowsAfterDone { Text("After it's done").tag(RepeatChoice.Kind.afterDone) }
        } label: {
            FieldLabel("Repeat", symbol: "repeat")
        }
        if selection.kind != .never {
            RepeatWheels(text: Self.text(selection), count: $selection.count, unit: $selection.unit)
        }
        if selection.picksWeekdays {
            WeekdayPicker(selection: Binding(
                get: { selection.weekdays.isEmpty ? [firstDay.weekdayIndex] : selection.weekdays },
                set: { selection.weekdays = $0 }
            ))
        }
    }

    /// Such as "Every 3 months" or "2 weeks after it's done".
    static func text(_ choice: RepeatChoice) -> String {
        let count = choice.count, unit = name(choice.unit, count: count)
        switch choice.kind {
        case .never: return String(localized: "Never")
        case .regular: return count == 1 ? String(localized: "Every \(unit)") : String(localized: "Every \(count) \(unit)")
        case .afterDone: return String(localized: "\(count) \(unit) after it's done")
        }
    }

    static func name(_ unit: RepeatUnit, count: Int) -> String {
        switch unit {
        case .day: count == 1 ? String(localized: "day") : String(localized: "days")
        case .week: count == 1 ? String(localized: "week") : String(localized: "weeks")
        case .month: count == 1 ? String(localized: "month") : String(localized: "months")
        case .year: count == 1 ? String(localized: "year") : String(localized: "years")
        }
    }
}

/// Two wheels for how many days, weeks, months or years, below what they say together.
struct RepeatWheels: View {
    let text: String
    @Binding var count: Int
    @Binding var unit: RepeatUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).accessibilityIdentifier("repeatText")
            HStack(spacing: 0) {
                Picker("Number", selection: $count) {
                    // Also one that was picked before there was a limit.
                    ForEach(1...max(unit.most, count), id: \.self) { Text($0.formatted()).tag($0) }
                }
                .accessibilityIdentifier("repeatCount")
                Picker("Period", selection: $unit.animation(.move)) {
                    ForEach(RepeatUnit.allCases, id: \.self) { Text(RepeatPicker.name($0, count: count)).tag($0) }
                }
                .accessibilityIdentifier("repeatUnit")
            }
            .labelsHidden()
            #if os(iOS)
            .pickerStyle(.wheel)
            .frame(height: 120)
            .clipped()
            #endif
        }
        .padding(.vertical, 4)
    }
}
