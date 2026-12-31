import Foundation
import Testing
@testable import DispliniKit

struct MoonPhaseTests {
    private var amsterdam: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }

    @Test func phasesFallOnTheRightDays() {
        let found = (1...30).compactMap { number in
            MoonPhase.on(DayKey(year: 2026, month: 11, day: number), calendar: amsterdam).map { "\(number) \($0)" }
        }
        #expect(found == ["1 lastQuarter", "9 new", "17 firstQuarter", "24 full"])
    }

    @Test func aYearHasEachPhaseAboutTwelveTimes() {
        let first = DayKey(year: 2027, month: 1, day: 1)
        let found = (0..<365).compactMap { MoonPhase.on(first.adding(days: $0, calendar: amsterdam), calendar: amsterdam) }
        #expect((49...50).contains(found.count))
        // Always in the same order.
        #expect(zip(found, found.dropFirst()).allSatisfy { ($0.rawValue + 1) % 4 == $1.rawValue })
    }
}
