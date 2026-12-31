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
                            week(Array(days[(row * 7)..<(row * 7 + 7)]), width: space.size.width / 7, height: height)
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

    /// The days, with the names on top of them, so that what takes several days is one bar.
    private func week(_ days: [DayKey], width: Double, height: Double) -> some View {
        let marks = days.map { self.marks($0) }
        let room = max(1, Int((height - numberHeight - 4) / lineHeight))
        let keys = zip(days, marks).map { day, marks in marks.items.map { $0.monthKey(on: day) } }
        let lanes = WeekLanes(keys, room: room)
        return HStack(spacing: 0) {
            ForEach(Array(zip(days, marks)), id: \.0) { button($0, marks: $1, height: height) }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(lanes.bars.enumerated()), id: \.offset) { _, bar in
                    if let index = keys[bar.day].firstIndex(of: bar.key) {
                        name(marks[bar.day].items[index], on: days[bar.day], days: bar.length)
                            .frame(width: width * Double(bar.length), height: lineHeight, alignment: .leading)
                            .offset(x: width * Double(bar.day), y: numberHeight + 2 + lineHeight * Double(bar.lane))
                    }
                }
                ForEach(Array(lanes.hidden.enumerated()), id: \.offset) { day, count in
                    if count > 0 {
                        Text(verbatim: "+\(count)")
                            .font(.caption2)
                            .foregroundStyle(Color.muted)
                            .padding(.leading, 5)
                            .frame(height: lineHeight)
                            .offset(x: width * Double(day), y: numberHeight + 2 + lineHeight * Double(room - 1))
                    }
                }
            }
            // A tap goes to the day below it, which also says what is planned.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .clipped()
    }

    private func button(_ day: DayKey, marks: DayMarks, height: Double) -> some View {
        Button { onOpen(day) } label: { cell(day, clashes: marks.clashes, height: height) }
            .buttonStyle(.plain)
            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
            .accessibilityValue(marks.clashes ? "\(marks.count) planned, some at the same time" : "\(marks.count) planned")
            .accessibilityHint("Opens the day")
            .accessibilityAddTraits(day == selected ? .isSelected : [])
    }

    private func cell(_ day: DayKey, clashes: Bool, height: Double) -> some View {
        top(of: day, clashes: clashes)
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
                .font(.footnote.weight(day == today || day.day == 1 ? .bold : .medium))
                .foregroundStyle(day == today ? Color.onBrand : day.month == selected.month ? .primary : .muted)
                .padding(.horizontal, 4)
                .frame(minWidth: 22, minHeight: 22)
                .background(day == today ? Color.brand : day == selected ? Color("Track") : .clear, in: .capsule)
                .layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 2)
        .frame(height: numberHeight)
    }

    /// A soft bar for the whole day or several days, and text in its color for something with a time.
    /// A task has a small circle in front, which is filled once it is done.
    private func name(_ item: AgendaItem, on day: DayKey, days: Int) -> some View {
        let isDone = item.isDone(on: day)
        let isBar = item.start == nil || days > 1
        return HStack(spacing: 3) {
            if item.isTask {
                Circle()
                    .strokeBorder(item.color.readable, lineWidth: 1.5)
                    .background(isDone ? item.color.readable : .clear, in: .circle)
                    .frame(width: 8, height: 8)
            }
            Text(isBar && !item.emoji.isEmpty && !item.isTask ? "\(item.emoji) \(item.title)" : item.title)
                .font(.caption2.weight(isBar ? .semibold : .medium))
                .strikethrough(isDone)
                .foregroundStyle(isDone ? Color.muted : item.isTask ? .primary : item.color.readable)
                .lineLimit(1)
                // Fades out at the edge, because three dots would take the room of two letters.
                .fixedSize()
        }
        .padding(.leading, isBar ? 5 : 4)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: lineHeight - 2, maxHeight: lineHeight - 2, alignment: .leading)
        .mask {
            HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 8)
            }
        }
        .background { if isBar { Capsule().fill(SoftTint(color: item.color, isFaint: isDone)) } }
        .padding(.horizontal, isBar ? 2 : 0)
    }
}

private extension AgendaItem {
    /// The same on each day of an event that takes several. A task that repeats is another one each day.
    func monthKey(on day: DayKey) -> String {
        if case .event(let event) = content { event.eventKey } else { "\(id)|\(day.string)" }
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
