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

/// When something is, in a few words.
struct TimeLine: View {
    let entry: WidgetEntry
    let moment: SummaryEntry

    var body: some View {
        text.font(.caption).foregroundStyle(Color.muted).lineLimit(1)
    }

    private var text: Text {
        guard let start = entry.start else { return Text("All day") }
        let clock = ClockText.text(start, on: moment.day)
        if entry.isDone { return Text(clock) }
        if entry.isGoingOn(at: moment.minute) {
            return Text("Now, until \(ClockText.text(start + entry.duration, on: moment.day))")
        }
        return entry.isOver(at: moment.minute) ? Text("Missed, \(clock)") : Text(clock)
    }
}
