import DispliniKit
import Foundation
import WidgetKit

/// The planner at one moment. Without a summary, the app was not opened yet or was closed for a week.
struct SummaryEntry: TimelineEntry {
    let date: Date
    let summary: WidgetSummary?

    var day: DayKey { DayKey(date) }
    var today: WidgetDay? { summary?.day(day) }
    var colors: WidgetColors { summary?.colors ?? .standard }

    var minute: Int {
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (time.hour ?? 0) * 60 + (time.minute ?? 0)
    }
}

struct SummaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> SummaryEntry {
        SummaryEntry(date: Date(), summary: .example)
    }

    func getSnapshot(in context: Context, completion: @escaping (SummaryEntry) -> Void) {
        let summary = WidgetStore.shared?.summary()
        // The gallery shows an example to someone who has nothing planned.
        let isEmpty = summary?.days.first?.entries.isEmpty ?? true
        completion(SummaryEntry(date: Date(), summary: context.isPreview && isEmpty ? .example : summary))
    }

    /// One entry for each moment today at which something starts or ends, and one for the start of tomorrow.
    func getTimeline(in context: Context, completion: @escaping (WidgetKit.Timeline<SummaryEntry>) -> Void) {
        let summary = WidgetStore.shared?.summary()
        let calendar = Calendar.current
        let now = SummaryEntry(date: Date(), summary: summary)
        let turns = (now.today?.turningPoints(after: now.minute) ?? []).compactMap {
            calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: now.date)
        }
        let tomorrow = calendar.startOfDay(for: now.day.adding(days: 1).date())
        let entries = [now] + (turns + [tomorrow]).map { SummaryEntry(date: $0, summary: summary) }
        completion(WidgetKit.Timeline(entries: entries, policy: .atEnd))
    }
}

extension WidgetSummary {
    /// For the widget gallery.
    static var example: WidgetSummary {
        let day = DayKey(Date()).string
        func task(_ title: String, _ emoji: String, _ color: String, _ start: Int?, isDone: Bool = false) -> WidgetEntry {
            WidgetEntry(
                id: title, title: title, emoji: emoji, colorHex: color,
                start: start, duration: 60, isCheckable: true, isDone: isDone
            )
        }
        return WidgetSummary(
            days: [WidgetDay(day: day, entries: [
                task(String(localized: "Morning run"), "🏃", "00CC7A", 0, isDone: true),
                task(String(localized: "Lunch with Sam"), "🥗", "FFD400", 23 * 60),
                task(String(localized: "Read a book"), "📚", "FF7A1D", 23 * 60 + 30),
                task(String(localized: "Buy milk"), "🥛", "30C4FF", nil),
            ])],
            water: WidgetWater(day: day, ml: 1250, goalMl: 2000, unit: .ml),
            colors: .standard
        )
    }
}
