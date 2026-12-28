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
        // The gallery shows an example, because someone may have nothing planned yet.
        completion(SummaryEntry(date: Date(), summary: context.isPreview ? .example : WidgetStore.shared?.summary()))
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
        let today = DayKey(Date())
        let day = today.string
        func item(
            _ title: String, _ emoji: String, _ color: String, _ start: Int?, isCheckable: Bool = true, isDone: Bool = false
        ) -> WidgetEntry {
            WidgetEntry(
                id: title, title: title, emoji: emoji, colorHex: color,
                start: start, duration: 60, isCheckable: isCheckable, isDone: isDone
            )
        }
        let lunch = item(String(localized: "Lunch with Sam"), "🥗", "FFD400", 22 * 60)
        let book = item(String(localized: "Read a book"), "📚", "FF7A1D", 23 * 60)
        return WidgetSummary(
            days: [WidgetDay(
                day: day,
                entries: [item(String(localized: "Morning run"), "🏃", "00CC7A", 0, isDone: true), lunch, book],
                doses: [
                    item(String(localized: "Vitamin D"), "💊", "00CC7A", 0, isDone: true),
                    item(String(localized: "Iron"), "💊", "FF7A1D", 21 * 60),
                ],
                calendar: [item(String(localized: "Mom's birthday"), "", "FF3B5F", nil, isCheckable: false), lunch, book],
                prompt: String(localized: "What made you smile today?")
            )],
            reminders: [
                item(String(localized: "Buy milk"), "🥛", "30C4FF", nil), item(String(localized: "Call the bank"), "📞", "FFD400", nil),
                item(String(localized: "Book hotel"), "🏨", "FF7A1D", nil),
            ],
            busyDays: [0, 2, 3, 6, 9].map { today.adding(days: $0).string },
            water: WidgetWater(day: day, ml: 1250, goalMl: 2000, unit: .ml),
            food: WidgetFood(day: day, calories: 1280, calorieGoal: 2000, protein: 84, proteinGoal: 150),
            cycle: WidgetCycle(lastStart: today.adding(days: -11).string, nextStart: today.adding(days: 17).string),
            colors: .standard
        )
    }
}
