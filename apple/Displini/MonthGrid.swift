import DispliniKit
import SwiftUI

/// What a day in the month has.
struct DayMarks {
    var dots: [Color] = []
    var count = 0
}

/// A month of days to pick from.
struct MonthGrid: View {
    let days: [DayKey]
    let selected: DayKey
    let today: DayKey
    let onSelect: (DayKey) -> Void
    /// Nil shows only the days.
    var marks: ((DayKey) -> DayMarks)?

    var body: some View {
        // Not lazy: that guesses its height during a fade, and what is below it would jump.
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
                        let marks = marks?(day)
                        Button { onSelect(day) } label: { cell(day, dots: marks?.dots) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                            .accessibilityValue(marks.map { "\($0.count) planned" } ?? "")
                            .accessibilityAddTraits(day == selected ? .isSelected : [])
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func cell(_ day: DayKey, dots: [Color]?) -> some View {
        let isSelected = day == selected
        return VStack(spacing: 4) {
            Text(day.day, format: .number)
                .font(.body.weight(day == today ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color("Page") : day.month == selected.month ? .primary : .muted)
                .frame(width: 32, height: 32)
                .background {
                    Circle().fill(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.clear))
                    Circle().strokeBorder(day == today && !isSelected ? Color.brand : .clear, lineWidth: 2)
                }
            if let dots {
                HStack(spacing: 4) {
                    ForEach(Array(dots.prefix(3).enumerated()), id: \.offset) { _, color in
                        Circle().fill(color).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}
