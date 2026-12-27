#if DEBUG
import DispliniKit
import Foundation

extension WatchPlan {
    /// For UI tests and screenshots, which have no iPhone.
    static var sample: WatchPlan {
        let today = DayKey(Date())
        func item(
            _ title: String, _ emoji: String, _ color: String, _ start: Int?, _ duration: Int = 30,
            isImportant: Bool = false, isCheckable: Bool = true, isDone: Bool = false
        ) -> Item {
            Item(
                id: title, title: title, emoji: emoji, colorHex: color, start: start, duration: duration,
                isImportant: isImportant, isCheckable: isCheckable, isDone: isDone
            )
        }
        return WatchPlan(
            createdAt: Date(),
            days: [
                Day(today, items: [
                    item("Morning run", "🏃", "FF7A1D", 7 * 60, isDone: true),
                    item("School", "🎒", "30C4FF", 9 * 60, 360, isCheckable: false),
                    item("Hand in the biology report", "🧬", "DB1DD8", 16 * 60, 60, isImportant: true),
                    item("Call mom", "📞", "00CC7A", nil),
                ]),
                Day(today.adding(days: 1), items: [item("Dentist", "🦷", "FFD400", 14 * 60)]),
            ],
            accentHex: "30C4FF", usesHaptics: true, handledTicks: []
        )
    }
}
#endif
