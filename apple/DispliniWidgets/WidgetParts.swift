import AppIntents
import DispliniKit
import SwiftUI
import WidgetKit

extension WidgetColors {
    /// The accent colour that was picked in the app.
    func shade(_ scheme: ColorScheme) -> Shade { scheme == .dark ? dark : light }
}

extension Color {
    init(hex: String) {
        let rgb = RGB(hex: hex) ?? .black
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    static var muted: Color { Color("Muted") }
}

enum ClockText {
    /// A time of day in the person's own 12 or 24 hour style. A bedtime can be past midnight.
    static func text(_ minute: Int, on day: DayKey) -> String {
        let time = minute % DispliniKit.Timeline.minutesPerDay
        let date = Calendar.current.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: day.date())
        return (date ?? day.date()).formatted(date: .omitted, time: .shortened)
    }
}

/// How far something is, as a ring.
struct Ring: View {
    let fraction: Double
    let color: Color
    var width = 5.0

    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(Color("Track"), lineWidth: width)
            if fraction > 0 {
                Circle().inset(by: width / 2).trim(from: 0, to: min(1, fraction))
                    .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
            }
        }
        .accessibilityHidden(true)
    }
}

/// The emoji on its colour, as in the app.
struct Badge: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: WidgetEntry
    var size = 28.0

    var body: some View {
        Group {
            // A tinted home screen has one colour, which would turn an emoji on a circle into a blot.
            if renderingMode != .fullColor {
                Capsule().frame(width: 4, height: size).widgetAccentable()
            } else if entry.emoji.isEmpty {
                Image(systemName: "calendar")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(Color(hex: entry.colorHex))
                    .frame(width: size, height: size)
                    .background(Color(hex: entry.colorHex).opacity(0.18), in: .circle)
            } else {
                Text(entry.emoji)
                    .font(.system(size: size * 0.55))
                    .frame(width: size, height: size)
                    .background(Color(hex: entry.colorHex), in: .circle)
            }
        }
        .opacity(entry.isDone ? 0.45 : 1)
        .accessibilityHidden(true)
    }
}

/// The round mark that ticks something off. It changes at once, before the widget is drawn again.
struct Tick: View {
    let entry: WidgetEntry
    let day: DayKey

    var body: some View {
        Toggle(isOn: entry.isDone, intent: SetDoneIntent(entryID: entry.id, day: day.string, isDone: !entry.isDone)) {
            Text(entry.title)
        }
        .toggleStyle(TickStyle())
        .accessibilityLabel(entry.isDone ? "Mark \(entry.title) as not done" : "Mark \(entry.title) as done")
    }
}

private struct TickStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
            .font(.title3.weight(configuration.isOn ? .regular : .light))
            .foregroundStyle(configuration.isOn ? Color.primary : Color.muted)
            .frame(width: 36, height: 36)
            .contentShape(.rect)
    }
}

extension SummaryEntry {
    /// When something is, in a few words. Nil for a reminder without a day.
    func when(_ item: WidgetEntry, isReminder: Bool = false) -> Text? {
        if isReminder {
            return item.missedDay.flatMap(DayKey.init).map {
                Text("Missed, \($0.date().formatted(.dateTime.day().month(.abbreviated)))")
            }
        }
        guard let start = item.start else { return Text("All day") }
        let clock = ClockText.text(start, on: day)
        if item.isDone { return Text(clock) }
        if item.isGoingOn(at: minute) {
            return Text("Now, until \(ClockText.text(start + item.duration, on: day))")
        }
        return item.isOver(at: minute) && item.isCheckable ? Text("Missed, \(clock)") : Text(clock)
    }
}

extension WidgetFamily {
    var isOnLockScreen: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: true
        default: false
        }
    }
}

struct DayName: View {
    let day: DayKey

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.date(), format: .dateTime.weekday(.wide)).font(.caption).foregroundStyle(Color.muted)
            Text(day.date(), format: .dateTime.day().month(.abbreviated)).font(.headline)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// How much of the day is done.
struct DayRing: View {
    @Environment(\.colorScheme) private var scheme
    let entry: SummaryEntry
    let size: Double

    var body: some View {
        let done = entry.today?.done ?? 0, total = entry.today?.total ?? 0
        Ring(fraction: total > 0 ? Double(done) / Double(total) : 0, color: Color(hex: entry.colors.shade(scheme).fill), width: 4)
            .overlay {
                if total > 0 {
                    Text("\(done)/\(total)").font(.caption2.weight(.semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6).padding(7)
                }
            }
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(done) of \(total) done")
    }
}

struct AddButton: View {
    @Environment(\.colorScheme) private var scheme
    let colors: WidgetColors
    var link = WidgetLink.add

    var body: some View {
        let shade = colors.shade(scheme)
        Link(destination: link.url) {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(hex: shade.onFill))
                .frame(width: 36, height: 36)
                .background(Color(hex: shade.fill), in: .circle)
        }
        .accessibilityLabel(link == .add ? "Add Task" : "Add reminder")
    }
}

/// The first thing to do, large enough for a small widget.
struct NextItem: View {
    let item: WidgetEntry?
    let entry: SummaryEntry
    let emptyText: LocalizedStringKey
    var isReminder = false

    var body: some View {
        if let item {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Badge(entry: item)
                    Spacer(minLength: 0)
                    if item.isCheckable { Tick(entry: item, day: entry.day).padding(.trailing, -6) }
                }
                Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(2).padding(.top, 2)
                entry.when(item, isReminder: isReminder)?
                    .font(.caption).foregroundStyle(Color.muted).lineLimit(1)
            }
        } else {
            Text(emptyText).font(.subheadline).foregroundStyle(Color.muted)
        }
    }
}

/// The same on the lock screen, where nothing can be ticked off.
struct NextLine: View {
    let item: WidgetEntry?
    let entry: SummaryEntry
    let emptyText: LocalizedStringKey
    var isReminder = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let item {
                Text(item.title).font(.headline).lineLimit(2).widgetAccentable()
                entry.when(item, isReminder: isReminder)?
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text(emptyText).font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// As many rows as fit.
struct ItemList: View {
    let items: [WidgetEntry]
    let entry: SummaryEntry
    let most: Int
    let emptyText: LocalizedStringKey
    var isReminder = false

    var body: some View {
        if items.isEmpty {
            Text(emptyText).font(.subheadline).foregroundStyle(Color.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ViewThatFits(in: .vertical) {
                ForEach((1...most).reversed(), id: \.self) { rows(items.prefix($0)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func rows(_ shown: ArraySlice<WidgetEntry>) -> some View {
        VStack(spacing: 4) {
            ForEach(shown) { ItemRow(item: $0, entry: entry, isReminder: isReminder) }
        }
    }
}

private struct ItemRow: View {
    let item: WidgetEntry
    let entry: SummaryEntry
    let isReminder: Bool

    var body: some View {
        HStack(spacing: 8) {
            Badge(entry: item)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? Color.muted : .primary)
                    .lineLimit(1)
                entry.when(item, isReminder: isReminder)?
                    .font(.caption).foregroundStyle(Color.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            if item.isCheckable { Tick(entry: item, day: entry.day).padding(.trailing, -6) }
        }
        .frame(minHeight: 36)
    }
}

/// The name of a widget, with a ring that shows how far something is.
struct RingHeader: View {
    @Environment(\.colorScheme) private var scheme
    let title: LocalizedStringKey
    let symbol: String
    let fraction: Double
    let colors: WidgetColors

    var body: some View {
        HStack(alignment: .top) {
            Text(title).font(.headline)
            Spacer(minLength: 4)
            Ring(fraction: fraction, color: Color(hex: colors.shade(scheme).fill), width: 4)
                .overlay { Image(systemName: symbol).font(.caption).foregroundStyle(Color.muted) }
                .frame(width: 36, height: 36)
        }
    }
}

/// The name of a widget without a ring.
struct SymbolHeader: View {
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer(minLength: 4)
            Image(systemName: symbol).font(.subheadline).foregroundStyle(Color.muted).accessibilityHidden(true)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}
