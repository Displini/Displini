import DispliniKit
import SwiftUI

/// A month with the days of the period, and the ones that are expected.
struct CycleMonth: View {
    @Environment(\.calendar) private var calendar
    let logs: [DayKey: CycleLog]
    /// Nil while estimates are paused.
    let forecast: CycleForecast?
    let today: DayKey
    let onSelect: (DayKey) -> Void
    /// Counted from this month.
    @State private var offset = 0

    private static let color = Color(hex: Feature.cycle.colorHex)

    var body: some View {
        let month = DayKey(year: today.year, month: today.month, day: 1).adding(months: offset)
        let days = month.monthGrid(calendar: calendar)
        VStack(spacing: 8) {
            HStack {
                Text(month.date().formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                turn("Previous month", "chevron.left", by: -1)
                // The estimate looks three periods ahead.
                turn("Next month", "chevron.right", by: 1).disabled(offset >= 3)
            }
            // Not lazy: that guesses its height, and what is below it would jump.
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                GridRow {
                    ForEach(days.prefix(7), id: \.self) { day in
                        Text(day.date().formatted(.dateTime.weekday(.short)))
                            .font(.caption2)
                            .foregroundStyle(Color.muted)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { week in
                    GridRow {
                        ForEach(days[week..<min(week + 7, days.count)], id: \.self) { day in
                            if day.month == month.month {
                                Button { onSelect(day) } label: { cell(day) }
                                    .buttonStyle(.press)
                                    .disabled(day > today)
                                    .accessibilityLabel(label(day))
                                    .accessibilityIdentifier("cycle-\(day.string)")
                            } else {
                                Color.clear.frame(height: 1)
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func turn(_ title: LocalizedStringKey, _ symbol: String, by months: Int) -> some View {
        Button(title, systemImage: symbol) {
            Haptics.play(.selection)
            offset += months
        }
        .labelStyle(.iconOnly)
        .buttonStyle(RoomyButtonStyle())
        .padding(.horizontal, 8)
    }

    private func isExpected(_ day: DayKey) -> Bool {
        day >= today && !(logs[day]?.isPeriod ?? false) && forecast?.predictsPeriod(on: day, today: today) == true
    }

    private func cell(_ day: DayKey) -> some View {
        let log = logs[day]
        let isPeriod = log?.isPeriod ?? false
        return VStack(spacing: 2) {
            Text(day.day, format: .number)
                .font(.body.weight(day == today ? .bold : .regular))
                .foregroundStyle(isPeriod ? .white : day > today ? Color.muted : .primary)
                .frame(width: 32, height: 32)
                .background {
                    if isPeriod {
                        Circle().fill(Self.color)
                    } else if log?.flow == .spotting {
                        Circle().fill(Self.color.opacity(0.25))
                    } else if isExpected(day) {
                        Circle().strokeBorder(Self.color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
            // Something else was logged too.
            Circle()
                .fill(log?.symptoms.isEmpty == false ? Color.muted : .clear)
                .frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }

    private func label(_ day: DayKey) -> String {
        var parts = [day.date().formatted(date: .complete, time: .omitted)]
        if let log = logs[day] {
            if log.isPeriod { parts.append(String(localized: "Period")) }
            if log.flow == .spotting { parts.append(String(localized: "Spotting")) }
            parts += log.symptoms.keys.sorted().map(CycleSymptom.name)
        }
        if isExpected(day) { parts.append(String(localized: "Period expected")) }
        return parts.joined(separator: ", ")
    }
}
