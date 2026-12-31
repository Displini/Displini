import DispliniKit
import SwiftUI

/// What a day in the month has.
struct DayMarks {
    /// Tasks and events, by time, with what takes the whole day first.
    var items: [AgendaItem] = []
    var count = 0
    var clashes = false
}

/// A month that fills the page, with the names of what is on each day.
struct MonthPage: View {
    @Environment(\.calendar) private var calendar
    @ScaledMetric(relativeTo: .caption2) private var lineHeight = 17.0
    let days: [DayKey]
    /// Decides which month this is.
    let selected: DayKey
    let today: DayKey
    let onOpen: (DayKey) -> Void
    let marks: (DayKey) -> DayMarks

    private let numberHeight = 24.0

    var body: some View {
        VStack(spacing: 0) {
            weekdays
            GeometryReader { space in
                let rows = max(1, days.count / 7)
                // On an iPhone on its side the weeks would be too low, so there the page scrolls.
                let height = max(72, space.size.height / Double(rows))
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<rows, id: \.self) { row in
                            HStack(spacing: 0) {
                                ForEach(days[(row * 7)..<(row * 7 + 7)], id: \.self) { button($0, height: height) }
                            }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(days.prefix(7), id: \.self) { day in
                Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                    .textCase(.uppercase)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(
                        day.weekdayIndex == today.weekdayIndex ? Color.brandText : isWeekend(day) ? Color.muted : .primary
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .accessibilityHidden(true)
    }

    private func isWeekend(_ day: DayKey) -> Bool { calendar.isDateInWeekend(day.date()) }

    private func button(_ day: DayKey, height: Double) -> some View {
        let marks = marks(day)
        return Button { onOpen(day) } label: { cell(day, marks: marks, height: height) }
            .buttonStyle(.plain)
            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
            .accessibilityValue(marks.clashes ? "\(marks.count) planned, some at the same time" : "\(marks.count) planned")
            .accessibilityHint("Opens the day")
            .accessibilityAddTraits(day == selected ? .isSelected : [])
    }

    private func cell(_ day: DayKey, marks: DayMarks, height: Double) -> some View {
        let room = max(1, Int((height - numberHeight - 4) / lineHeight))
        let shown = marks.items.count > room ? Array(marks.items.prefix(room - 1)) : marks.items
        return VStack(alignment: .leading, spacing: 0) {
            top(of: day, clashes: marks.clashes)
            ForEach(shown) { name($0, on: day) }
            if marks.items.count > shown.count {
                Text(verbatim: "+\(marks.items.count - shown.count)")
                    .font(.caption2)
                    .foregroundStyle(Color.muted)
                    .padding(.leading, 3)
                    .frame(height: lineHeight)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(isWeekend(day) ? Color("Track").opacity(0.4) : .clear)
        .overlay(alignment: .top) { line(isThick: startsMonth(day, after: 7)).frame(height: startsMonth(day, after: 7) ? 2 : 0.5) }
        .overlay(alignment: .leading) {
            // The first day of a week has the edge of the page.
            if !isFirstOfWeek(day) {
                line(isThick: startsMonth(day, after: 1)).frame(width: startsMonth(day, after: 1) ? 2 : 0.5)
            }
        }
        .clipped()
        .contentShape(Rectangle())
    }

    private func line(isThick: Bool) -> some View {
        Rectangle().fill(isThick ? Color.muted.opacity(0.7) : Color("Track"))
    }

    /// Whether the day so many days earlier is on the page and in another month.
    private func startsMonth(_ day: DayKey, after distance: Int) -> Bool {
        let earlier = day.adding(days: -distance)
        return earlier >= (days.first ?? day) && earlier.month != day.month
    }

    private func isFirstOfWeek(_ day: DayKey) -> Bool { (day.ordinal - (days.first?.ordinal ?? 0)) % 7 == 0 }

    private func top(of day: DayKey, clashes: Bool) -> some View {
        HStack(spacing: 2) {
            if isFirstOfWeek(day) {
                Text("W\(calendar.component(.weekOfYear, from: day.date()))").font(.caption2).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            if clashes {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange)
            } else if let phase = MoonPhase.on(day) {
                Image(systemName: phase.symbol).font(.system(size: 11)).foregroundStyle(Color.muted)
            }
            Text(day.day == 1 ? day.date().formatted(.dateTime.day().month(.abbreviated)) : day.day.formatted())
                .font(.footnote.weight(day == today || day.day == 1 ? .semibold : .regular))
                .foregroundStyle(day == today ? Color.brandText : day.month == selected.month ? .primary : .muted)
                .padding(.horizontal, 3)
                .background(day == selected ? Color("Track") : .clear, in: .rect(cornerRadius: 5))
                .layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 2)
        .frame(height: numberHeight)
    }

    /// A filled pill for the whole day, and text in its color for something with a time.
    private func name(_ item: AgendaItem, on day: DayKey) -> some View {
        let isDone = item.isDone(on: day)
        let isAllDay = item.start == nil
        return Text(item.title)
            .font(.caption2)
            .strikethrough(isDone)
            // Mixed with the text color, because a light color can't be read on a white page.
            .foregroundStyle(isDone ? Color.muted : isAllDay ? .primary : item.color.mix(with: .primary, by: 0.4))
            .lineLimit(1)
            // Cut off at the edge, because three dots would take the room of two letters.
            .fixedSize()
            .padding(.leading, isAllDay ? 5 : 3)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .frame(height: lineHeight - 2)
            .background(isAllDay ? item.color.opacity(isDone ? 0.15 : 0.4) : .clear)
            .clipShape(.rect(cornerRadius: isAllDay ? 7 : 0))
            .padding(.horizontal, isAllDay ? 1 : 0)
            .padding(.bottom, 2)
    }
}

private extension MoonPhase {
    var symbol: String {
        switch self {
        case .new: "moonphase.new.moon"
        case .firstQuarter: "moonphase.first.quarter"
        case .full: "moonphase.full.moon"
        case .lastQuarter: "moonphase.last.quarter"
        }
    }
}
