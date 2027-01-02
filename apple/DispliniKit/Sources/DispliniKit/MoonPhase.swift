import Foundation

/// The four phases that a calendar shows, each on the day it happens.
public enum MoonPhase: Int, CaseIterable, Sendable {
    case new, firstQuarter, full, lastQuarter

    /// Nil on the days between two phases.
    public static func on(_ day: DayKey, calendar: Calendar = .current) -> MoonPhase? {
        let start = calendar.startOfDay(for: day.date(calendar: calendar))
        let end = calendar.startOfDay(for: day.adding(days: 1, calendar: calendar).date(calendar: calendar))
        let before = Int(angle(at: start) / 90), after = Int(angle(at: end) / 90)
        return before == after ? nil : MoonPhase(rawValue: after)
    }

    /// How far the moon is ahead of the sun, from 0 at new moon to 360 degrees.
    /// With the largest terms of Meeus, Astronomical Algorithms, chapter 48, which is right to within an hour or so.
    static func angle(at date: Date) -> Double {
        let centuries = (date.timeIntervalSince1970 / 86400 + 2_440_587.5 - 2_451_545) / 36525
        func radians(_ start: Double, _ perCentury: Double) -> Double {
            (start + perCentury * centuries).truncatingRemainder(dividingBy: 360) * .pi / 180
        }
        let distance = radians(297.8501921, 445267.1114034)
        let sun = radians(357.5291092, 35999.0502909)
        let moon = radians(134.9633964, 477198.8675055)
        let angle = distance * 180 / .pi + 6.289 * sin(moon) - 2.1 * sin(sun) + 1.274 * sin(2 * distance - moon)
            + 0.658 * sin(2 * distance) + 0.214 * sin(2 * moon) + 0.11 * sin(distance)
        let turned = angle.truncatingRemainder(dividingBy: 360)
        return turned < 0 ? turned + 360 : turned
    }
}
