import DispliniKit
import SwiftUI

/// What a day in the month has.
struct DayMarks {
    /// Tasks and events, by time, with what takes the whole day first.
    var items: [AgendaItem] = []
    /// One for each tracker. Their names would fill every day.
    var dots: [Color] = []
    var count = 0
    var clashes = false
}

/// A month of days to pick from.
struct MonthGrid: View {
    @Environment(\.calendar) private var calendar
    let days: [DayKey]
    let selected: DayKey
    let today: DayKey
    let onSelect: (DayKey) -> Void
    /// Nil shows only the days, without names and the number of the week.
    var marks: ((DayKey) -> DayMarks)?

    var body: some View {
        // Not lazy: that guesses its height during a fade, and what is below it would jump.
        Grid(horizontalSpacing: marks == nil ? 4 : 2, verticalSpacing: 4) {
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
                        Button { onSelect(day) } label: {
                            if let marks { fullCell(day, marks: marks) } else { cell(day) }
                        }
                            .buttonStyle(.press)
                            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
                            .accessibilityValue(marks.map { $0.clashes ? "\($0.count) planned, some at the same time" : "\($0.count) planned" } ?? "")
                            .accessibilityAddTraits(day == selected ? .isSelected : [])
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func cell(_ day: DayKey) -> some View {
        number(day, size: 32)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
    }

    private func number(_ day: DayKey, size: Double) -> some View {
        let isSelected = day == selected
        return Text(day.day, format: .number)
            .font((size < 32 ? Font.footnote : .body).weight(day == today ? .semibold : .regular))
            .foregroundStyle(isSelected ? Color("Page") : day.month == selected.month ? .primary : .muted)
            .frame(width: size, height: size)
            .background {
                Circle().fill(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.clear))
                Circle().strokeBorder(day == today && !isSelected ? Color.brand : .clear, lineWidth: 2)
            }
    }

    /// The names of what is on the day, as many as fit.
    private func fullCell(_ day: DayKey, marks: DayMarks) -> some View {
        let items = marks.items
        let shown = items.count > 3 ? Array(items.prefix(2)) : items
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                if (day.ordinal - (days.first?.ordinal ?? 0)) % 7 == 0 {
                    Text(calendar.component(.weekOfYear, from: day.date()), format: .number)
                        .font(.caption2)
                        .foregroundStyle(Color.muted)
                        .padding(.leading, 2)
                }
                Spacer(minLength: 0)
                if marks.clashes {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)).foregroundStyle(.orange)
                }
                HStack(spacing: 2) {
                    ForEach(Array(marks.dots.prefix(marks.clashes ? 0 : 2).enumerated()), id: \.offset) { _, color in
                        Circle().fill(color).frame(width: 4, height: 4)
                    }
                }
                number(day, size: 24)
            }
            ForEach(shown) { name($0, on: day) }
            if items.count > shown.count {
                Text(verbatim: "+\(items.count - shown.count)")
                    .font(.caption2)
                    .foregroundStyle(Color.muted)
                    .padding(.leading, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(2)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
        .background(
            Color("Track").opacity(calendar.isDateInWeekend(day.date()) ? 0.45 : 0.15), in: .rect(cornerRadius: 6)
        )
        .opacity(day.month == selected.month ? 1 : 0.7)
        .contentShape(Rectangle())
    }

    /// Filled for the whole day, and with a bar in front for something with a time.
    private func name(_ item: AgendaItem, on day: DayKey) -> some View {
        let isDone = item.isDone(on: day)
        return Text(item.title)
            .font(.caption2)
            .strikethrough(isDone)
            .foregroundStyle(isDone ? Color.muted : .primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.leading, item.start == nil ? 3 : 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(item.color.opacity(item.start == nil ? 0.4 : 0), in: .rect(cornerRadius: 4))
            .overlay(alignment: .leading) {
                if item.start != nil { Capsule().fill(item.color).frame(width: 3).padding(.vertical, 1) }
            }
    }
}
