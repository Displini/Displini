import DispliniKit
import SwiftUI

enum TimeText {
    /// A time of day in the person's own 12 or 24 hour style.
    static func clock(_ minute: Int) -> String {
        date(at: minute).formatted(date: .omitted, time: .shortened)
    }

    static func duration(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    /// Uses a fixed day without a clock change, so every minute exists.
    static func date(at minute: Int) -> Date {
        let midnight = Calendar.current.startOfDay(for: DayKey(year: 2026, month: 1, day: 15).date())
        return midnight.addingTimeInterval(Double(minute) * 60)
    }

    /// 23:45 at the latest, so a new task never lands on the wrong day.
    static func nextQuarterHour() -> Int {
        min((minute(of: Date()) / 15 + 1) * 15, Timeline.minutesPerDay - 15)
    }

    static func minute(of date: Date) -> Int {
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (time.hour ?? 0) * 60 + (time.minute ?? 0)
    }
}

extension Color {
    /// Colours carried over from the web app's design system.
    static let taskPalette = ["30C4FF", "DB1DD8", "00CC7A", "FF7A1D", "FF3B5F", "FFD400", "4B1DDB", "C69C6D"]

    init(hex: String) {
        let value = UInt32(hex, radix: 16) ?? 0x30C4FF
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
