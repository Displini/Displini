import DispliniKit
import SwiftUI

/// What a day in the month has.
struct DayMarks {
    /// Tasks and events, by time, with what takes the whole day first.
    var items: [AgendaItem] = []
    var count = 0
    var clashes = false
}

/// Reads what the days of a week have. A new one means that something changed, so while the page only scrolls, the weeks
/// on it are not drawn again.
@MainActor
final class MonthSource {
    let marks: ([DayKey]) -> [DayMarks]

    init(marks: @escaping ([DayKey]) -> [DayMarks]) { self.marks = marks }
}

/// The first day of the month on the page. It changes while the page scrolls, so only the title reads it.
@MainActor
@Observable
final class ShownMonth {
    var first: DayKey

    init(_ day: DayKey) { first = day.startOfMonth }
}

extension DayKey {
    var startOfMonth: DayKey { DayKey(year: year, month: month, day: 1) }
}

extension EnvironmentValues {
    /// Days of other months are grey.
    @Entry fileprivate var shownMonth: DayKey?
}

/// Weeks that fill the page, with the names of what is on each day. They scroll on to the next and previous months, and
/// a tap on a day opens it below its week.
struct MonthPage<Details: View>: View {
    @Environment(\.calendar) private var calendar
    @Binding var selection: DayKey
    let today: DayKey
    let shown: ShownMonth
    let source: MonthSource
    let showsMoon: Bool
    @ViewBuilder let details: (DayKey) -> Details

    var body: some View {
        VStack(spacing: 0) {
            weekdays
            GeometryReader { space in
                if space.size.height > 0 {
                    MonthWeeks(
                        selection: $selection, today: today, size: space.size, calendar: calendar, shown: shown,
                        source: source, showsMoon: showsMoon, details: details
                    )
                    .id(calendar.firstWeekday)
                }
            }
        }
        .keepsSwipesFromTabs()
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(today.week(calendar: calendar), id: \.self) { day in
                Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                    .textCase(.uppercase)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(
                        day == today ? Color.brandText : calendar.isDateInWeekend(day.date()) ? Color.muted : .primary
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }
}

/// The weeks below each other. Only those on the page exist, at the place that `WeekScroll` gives them.
private struct MonthWeeks<Details: View>: View {
    /// Where the page is. It changes with each frame, and nothing is drawn from it.
    private final class Place {
        var y = 0.0
        /// The height of the weeks that `y` was measured with.
        var weekHeight = 0.0
        /// Where the page was sent. Until it is there, it still reports where it was.
        var awaited: Double?
        /// Only then the page may pick another day. It is also ready while another tab is on screen.
        var wasMovedByHand = false
    }

    @Binding var selection: DayKey
    let today: DayKey
    let size: CGSize
    let calendar: Calendar
    let shown: ShownMonth
    let source: MonthSource
    let showsMoon: Bool
    let details: (DayKey) -> Details

    /// The day around which the weeks are counted.
    @State private var anchor: DayKey
    @State private var position: ScrollPosition
    @State private var first: Int
    /// The weeks that a scroll by itself passes. They stay until it is there.
    @State private var passing: ClosedRange<Int>?
    @State private var openDay: DayKey?
    @State private var panelHeight = 0.0
    /// The day that this page picked itself, so it doesn't have to go there.
    @State private var ownPick: DayKey?
    @State private var place = Place()
    @State private var isMoving = false
    /// Whether another month came up since the finger went down.
    @State private var passedMonth = false

    init(
        selection: Binding<DayKey>, today: DayKey, size: CGSize, calendar: Calendar, shown: ShownMonth,
        source: MonthSource, showsMoon: Bool, details: @escaping (DayKey) -> Details
    ) {
        _selection = selection
        self.today = today
        self.size = size
        self.calendar = calendar
        self.shown = shown
        self.source = source
        self.showsMoon = showsMoon
        self.details = details
        let height = Self.weekHeight(in: size)
        let layout = WeekScroll(anchor: today, weekHeight: height, calendar: calendar)
        let start = layout.start(for: selection.wrappedValue, rows: Int(size.height / height))
        _anchor = State(initialValue: today)
        _first = State(initialValue: start)
        _position = State(initialValue: ScrollPosition(y: layout.top(of: start)))
    }

    /// Five weeks fill the page. On an iPhone on its side they would be too low, so there it has fewer.
    private static func weekHeight(in size: CGSize) -> Double { max(72, size.height / 5) }

    private var height: Double { Self.weekHeight(in: size) }
    private var rows: Int { Int(size.height / height) }

    private var layout: WeekScroll {
        var layout = WeekScroll(anchor: anchor, weekHeight: height, calendar: calendar)
        layout.openWeek = openDay.map { layout.week(of: $0) }
        layout.panelHeight = panelHeight
        return layout
    }

    private var weeks: ClosedRange<Int> {
        let onPage = max(0, first - 1)...min(WeekScroll.count - 1, first + rows + 2)
        guard let passing else { return onPage }
        return min(onPage.lowerBound, passing.lowerBound)...max(onPage.upperBound, passing.upperBound)
    }

    var body: some View {
        let layout = layout
        ScrollView {
            ZStack(alignment: .topLeading) {
                Color.clear.frame(maxWidth: .infinity).frame(height: layout.totalHeight)
                ForEach(weeks, id: \.self) { week in
                    let days = layout.days(of: week)
                    MonthWeek(
                        days: days, selected: days.contains(selection) ? selection : nil, today: today,
                        width: size.width / 7, height: height, showsMoon: showsMoon, source: source, onOpen: open
                    )
                    .equatable()
                    .offset(y: layout.top(of: week))
                }
                if let openDay {
                    let week = layout.week(of: openDay)
                    panel(for: openDay)
                        .id(week)
                        .offset(y: layout.top(of: week) + height)
                        .transition(.opacity)
                }
            }
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .environment(\.shownMonth, shown.first)
        .overlay(alignment: .top) { monthName }
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
            moved(to: y)
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting { place.wasMovedByHand = true }
            withAnimation(.feedback) {
                isMoving = phase == .interacting || phase == .decelerating
                if !isMoving { passedMonth = false }
            }
        }
        // The same place would be weeks away with another height. This also happens while the app opens.
        .onChange(of: size) { settle() }
        .onChange(of: selection) {
            defer { ownPick = nil }
            if selection != ownPick { go(to: selection) }
        }
        .onAppear {
            settle()
            shown.first = layout.month(at: place.y)
        }
        .task(id: size) {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { place.awaited = nil }
        }
        .task(id: shown.first) { await pickShownMonth() }
    }

    /// Puts the first week back at the top, for the height that the weeks have now.
    private func settle() {
        let y = layout.top(of: first)
        place.weekHeight = height
        place.awaited = y
        place.y = y
        position.scrollTo(y: y)
    }

    private func moved(to y: Double) {
        guard place.weekHeight == height else { return }
        if let awaited = place.awaited {
            guard isMoving || abs(y - awaited) < 2 else { return }
            place.awaited = nil
        }
        place.y = y
        let layout = layout, week = layout.week(at: y), month = layout.month(at: y)
        if week != first { first = week }
        if month != shown.first {
            shown.first = month
            if isMoving { withAnimation(.feedback) { passedMonth = true } }
        }
    }

    /// A moment after the page came to another month, the rest of the app goes along, such as the + button.
    private func pickShownMonth() async {
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        #if os(iOS)
        guard place.wasMovedByHand || first == 0 else { return }
        #endif
        // A tap on the clock of an iPhone goes to the very top, which is 20 years back.
        if first == 0, selection != today {
            go(to: today)
            return
        }
        let month = shown.first
        guard selection.startOfMonth != month, openDay == nil || openDay != selection || !isInSight(selection) else { return }
        let day = today.startOfMonth == month ? today : month
        ownPick = day
        selection = day
    }

    private func isInSight(_ day: DayKey) -> Bool {
        let top = layout.top(of: layout.week(of: day))
        return top + height > place.y && top < place.y + size.height
    }

    private func go(to day: DayKey) {
        openDay = nil
        panelHeight = 0
        let layout = layout, start = layout.start(for: day, rows: rows)
        // Further away, it would only be a blur.
        guard abs(start - first) <= 10 else {
            position.scrollTo(y: layout.top(of: start))
            return
        }
        passing = max(0, min(first, start) - 1)...min(WeekScroll.count - 1, max(first, start) + rows + 1)
        withAnimation(.move) { position.scrollTo(y: layout.top(of: start)) }
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            passing = nil
        }
    }

    private func open(_ day: DayKey) {
        Haptics.play(.selection)
        if openDay == day {
            withAnimation(.move) {
                openDay = nil
                panelHeight = 0
            }
            return
        }
        if selection != day {
            ownPick = day
            selection = day
        }
        withAnimation(.move) {
            openDay = day
            if panelHeight > 0 { reveal() }
        }
    }

    private func reveal() {
        // On another day than today, the button that goes back covers the bottom of the page.
        let y = layout.revealing(from: place.y, viewport: size.height - (openDay == today ? 0 : 64))
        if abs(y - place.y) > 1 { position.scrollTo(y: y) }
    }

    /// What is on the open day. The weeks below it make room once its height is known.
    private func panel(for day: DayKey) -> some View {
        details(day)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
            .padding(12)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height in
                withAnimation(.move) {
                    panelHeight = height
                    reveal()
                }
            }
            .frame(height: panelHeight, alignment: .top)
            .background(Color("Track").opacity(0.6))
            .clipped()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("openDay")
    }

    /// Large, because the title is far from the finger.
    @ViewBuilder
    private var monthName: some View {
        if isMoving, passedMonth {
            Text(shown.first.date().formatted(.dateTime.month(.wide).year()))
                .font(.title2.weight(.semibold))
                .contentTransition(.identity)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background { SoftSurface(shape: .capsule) }
                .padding(.top, 12)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .transition(.opacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// One week of the month page.
private struct MonthWeek: View, Equatable {
    @Environment(\.calendar) private var calendar
    @ScaledMetric(relativeTo: .caption2) private var lineHeight = 17.0
    let days: [DayKey]
    let selected: DayKey?
    let today: DayKey
    let width: Double
    let height: Double
    let showsMoon: Bool
    let source: MonthSource
    let onOpen: (DayKey) -> Void

    private let numberHeight = 24.0

    nonisolated static func == (one: MonthWeek, other: MonthWeek) -> Bool {
        one.days == other.days && one.selected == other.selected && one.today == other.today && one.width == other.width
            && one.height == other.height && one.showsMoon == other.showsMoon && one.source === other.source
    }

    var body: some View {
        week.dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func isWeekend(_ day: DayKey) -> Bool { calendar.isDateInWeekend(day.date()) }

    /// The days, with the names on top of them, so that what takes several days is one bar.
    private var week: some View {
        let marks = source.marks(days)
        let room = max(1, Int((height - numberHeight - 4) / lineHeight))
        let keys = zip(days, marks).map { day, marks in marks.items.map { $0.monthKey(on: day) } }
        let long = zip(days, marks).flatMap { day, marks in
            marks.items.filter(isLong).map { $0.monthKey(on: day) }
        }
        let lanes = WeekLanes(keys, room: room, long: Set(long))
        return HStack(spacing: 0) {
            ForEach(Array(zip(days, marks)), id: \.0) { button($0, marks: $1) }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(lanes.bars.enumerated()), id: \.offset) { _, bar in
                    if let index = keys[bar.day].firstIndex(of: bar.key) {
                        name(marks[bar.day].items[index], on: days[bar.day], days: bar.length, lines: bar.lines)
                            .frame(
                                width: width * Double(bar.length), height: lineHeight * Double(bar.lines), alignment: .leading
                            )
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

    private func button(_ day: DayKey, marks: DayMarks) -> some View {
        Button { onOpen(day) } label: { cell(day, clashes: marks.clashes) }
            .buttonStyle(.plain)
            .accessibilityLabel(day.date().formatted(date: .complete, time: .omitted))
            .accessibilityValue(marks.clashes ? "\(marks.count) planned, some at the same time" : "\(marks.count) planned")
            .accessibilityHint("Shows or hides what is on this day")
            .accessibilityAddTraits(day == selected ? .isSelected : [])
    }

    private func cell(_ day: DayKey, clashes: Bool) -> some View {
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

    /// Whether the day so many days earlier is in another month.
    private func startsMonth(_ day: DayKey, after distance: Int) -> Bool { day.day <= distance }

    private func isFirstOfWeek(_ day: DayKey) -> Bool { day == days.first }

    private func top(of day: DayKey, clashes: Bool) -> some View {
        let phase = showsMoon ? MoonPhase.on(day) : nil
        let hasMark = clashes || phase != nil
        // An iPhone has room for two of the three: the week, a mark and the day, which is wide with its month.
        let isNarrow = width < 70, isWide = day.day == 1
        return HStack(spacing: 0) {
            if isFirstOfWeek(day), !(isNarrow && hasMark && isWide) {
                let letter = isNarrow && (hasMark || isWide) ? "" : "W"
                Text("\(letter)\(calendar.component(.weekOfYear, from: day.date()))")
                    .font(.caption2)
                    .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            if clashes {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange)
            } else if let phase {
                Image(systemName: phase.symbol).font(.system(size: 11)).foregroundStyle(Color.muted)
            }
            DayNumber(day: day, today: today, isSelected: day == selected)
                .layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 2)
        .frame(height: numberHeight)
    }

    private func label(_ item: AgendaItem, isBar: Bool) -> String {
        isBar && !item.emoji.isEmpty && !item.isTask ? "\(item.emoji) \(item.title)" : item.title
    }

    /// Whether a name needs a second line, by about how wide its letters are.
    /// One word needs a place where its language can split it.
    private func isLong(_ item: AgendaItem) -> Bool {
        let text = label(item, isBar: item.start == nil)
        return (item.title.contains(" ") || item.title.withHyphens != item.title) && Double(text.count) * 6 * lineHeight / 17 + (item.isTask ? 15 : 8) > width
    }

    /// A soft bar for the whole day or several days, and text in its color for something with a time.
    /// A task has a small circle in front, which is filled once it is done.
    private func name(_ item: AgendaItem, on day: DayKey, days: Int, lines: Int) -> some View {
        let isDone = item.isDone(on: day)
        let isBar = item.start == nil || days > 1
        let height = lineHeight * Double(lines) - 2
        return HStack(alignment: lines > 1 ? .top : .center, spacing: 3) {
            if item.isTask {
                Circle()
                    .strokeBorder(item.color.readable, lineWidth: 1.5)
                    .background(isDone ? item.color.readable : .clear, in: .circle)
                    .frame(width: 8, height: 8)
                    .padding(.top, lines > 1 ? 3 : 0)
            }
            Text(lines > 1 ? label(item, isBar: isBar).withHyphens : label(item, isBar: isBar))
                .font(.caption2.weight(isBar ? .semibold : .medium))
                .strikethrough(isDone)
                .foregroundStyle(isDone ? Color.muted : item.isTask ? .primary : item.color.readable)
                .lineLimit(lines)
                // Fades out at the edge, because three dots would take the room of two letters.
                .fixedSize(horizontal: lines == 1, vertical: lines == 1)
        }
        .padding(.leading, isBar ? 5 : 4)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
        .mask {
            HStack(spacing: 0) {
                Rectangle()
                if lines == 1 {
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 8)
                }
            }
        }
        .background { if isBar {
                RoundedRectangle(cornerRadius: min(height / 2, 8), style: .continuous)
                    .fill(SoftTint(color: item.color, isFaint: isDone))
            } }
        .padding(.horizontal, isBar ? 2 : 0)
    }
}

/// Apart from its week, because only this changes when another month comes on the page.
private struct DayNumber: View {
    @Environment(\.shownMonth) private var shownMonth
    let day: DayKey
    let today: DayKey
    let isSelected: Bool

    var body: some View {
        Text(day.day == 1 ? day.date().formatted(.dateTime.day().month(.abbreviated)) : day.day.formatted())
            .font(.footnote.weight(day == today || day.day == 1 ? .bold : .medium))
            .foregroundStyle(day == today ? Color.onBrand : day.startOfMonth == shownMonth ? .primary : .muted)
            .padding(.horizontal, 4)
            .frame(minWidth: 22, minHeight: 22)
            .background(day == today ? Color.brand : isSelected ? Color("Track") : .clear, in: .capsule)
    }
}

private extension AgendaItem {
    /// The same on each day of an event that takes several. A task that repeats is another one each day.
    func monthKey(on day: DayKey) -> String {
        if case .event(let event) = content { event.eventKey } else { "\(id)|\(day.string)" }
    }
}

private extension String {
    /// Never changes, which the compiler can't know of this type.
    private nonisolated(unsafe) static let hyphenation: CFLocale? = Locale.preferredLanguages.lazy
        .map { Locale(identifier: $0) as CFLocale }.first { CFStringIsHyphenationAvailableForLocale($0) }

    /// With soft hyphens in long words. They only show where a line really ends.
    var withHyphens: String {
        guard let locale = Self.hyphenation else { return self }
        return split(separator: " ", omittingEmptySubsequences: false).map { part in
            guard part.count > 7 else { return String(part) }
            let word = NSMutableString(string: String(part))
            var end = word.length
            while true {
                let place = CFStringGetHyphenationLocationBeforeIndex(
                    word as CFString, end, CFRange(location: 0, length: word.length), 0, locale, nil
                )
                guard place != kCFNotFound, place > 1, place < end else { break }
                word.insert("\u{AD}", at: place)
                end = place
            }
            return word as String
        }
        .joined(separator: " ")
    }
}

extension MoonPhase {
    var symbol: String {
        switch self {
        case .new: "moonphase.new.moon"
        case .firstQuarter: "moonphase.first.quarter"
        case .full: "moonphase.full.moon"
        case .lastQuarter: "moonphase.last.quarter"
        }
    }
}
