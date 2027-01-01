import Foundation
import Testing
@testable import DispliniKit

struct CycleTests {
    private func day(_ string: String) -> DayKey { DayKey(string)! }

    /// Periods of four days that start this many days after each other.
    private func forecast(from start: String = "2026-06-01", cycles: [Int]) -> CycleForecast {
        var starts = [day(start)]
        for cycle in cycles { starts.append(starts.last!.adding(days: cycle)) }
        return CycleForecast(periodDays: starts.flatMap { first in (0..<4).map { first.adding(days: $0) } })
    }

    @Test func forecastsTheNextPeriod() {
        let logged = ["2026-10-01", "2026-10-02", "2026-10-04", "2026-10-31", "2026-11-01", "2026-11-02",
                      "2026-11-03", "2026-11-30"].map(day)
        let forecast = CycleForecast(periodDays: logged)
        let today = day("2026-12-26")
        #expect(forecast.periods.map(\.start.string) == ["2026-10-01", "2026-10-31", "2026-11-30"])
        #expect(forecast.periods.map(\.length) == [4, 4, 1])
        #expect(forecast.cycleLength == 30)
        #expect(forecast.periodLength == 4)
        #expect(forecast.nextStart?.string == "2026-12-30")
        #expect(forecast.nextOvulation?.string == "2026-12-16")
        #expect(forecast.predictsPeriod(on: day("2027-01-02"), today: today))
        #expect(!forecast.predictsPeriod(on: day("2027-01-03"), today: today))
        #expect(forecast.predictsPeriod(on: day("2027-01-29"), today: today))
        #expect(forecast.cycleDay(on: today) == 27)
    }

    @Test func forecastWithoutEntries() {
        let empty = CycleForecast(periodDays: [])
        #expect(empty.nextStart == nil)
        #expect(empty.nextStartRange == nil)
        #expect(!empty.predictsPeriod(on: day("2026-12-26"), today: day("2026-12-26")))
        #expect(empty.canStart(on: day("2026-12-26")))
        let one = CycleForecast(periodDays: [day("2026-12-01")])
        #expect(one.nextStart?.string == "2026-12-29")
        #expect(one.periodLength == 5)
        #expect(!one.usesOwnCycles)
        #expect(one.nextStartRange == day("2026-12-22")...day("2027-01-05"))
    }

    @Test func skippedDaysStayInOnePeriod() {
        let forecast = CycleForecast(periodDays: [day("2026-12-01"), day("2026-12-04")])
        #expect(forecast.periods.map(\.length) == [4])
        #expect(forecast.nextStart?.string == "2026-12-29")
    }

    @Test func bloodHalfwayTheCycleChangesNothing() {
        let usual = [day("2026-12-01"), day("2026-12-02")]
        let forecast = CycleForecast(periodDays: usual + [day("2026-12-13"), day("2026-12-14")])
        #expect(forecast.periods.map(\.start.string) == ["2026-12-01"])
        #expect(forecast.nextStart?.string == "2026-12-29")
    }

    @Test func aLongBleedIsOnePeriod() {
        let days = (0..<18).map { day("2026-12-01").adding(days: $0) }
        #expect(CycleForecast(periodDays: days).periods.map(\.length) == [18])
    }

    @Test func longCyclesCount() {
        #expect(forecast(cycles: [70, 74]).cycleLength == 72)
        // A pregnancy is not a cycle.
        #expect(forecast(cycles: [28, 300, 30]).recentCycles == [28, 30])
    }

    @Test func aPeriodThatWasNotLoggedDoesNotCount() {
        #expect(forecast(cycles: [28, 57, 29]).recentCycles == [28, 29])
        #expect(forecast(cycles: [28, 40, 35]).recentCycles == [28, 40, 35])
    }

    @Test func rangeFollowsTheLastCycles() {
        #expect(forecast(cycles: [28, 28, 28]).cycleRange == 26...30)
        #expect(forecast(cycles: [26, 35, 29]).cycleRange == 26...35)
        #expect(forecast(cycles: [30]).cycleRange == 26...34)
        #expect(forecast(cycles: [60, 20, 20, 20, 20, 20, 20]).cycleRange == 18...22)
    }

    @Test func tellsWhenAPeriodIsLate() {
        // The last one starts on 29 June, so 27 July is expected, and 29 July is the latest.
        let forecast = forecast(cycles: [28])
        let steady = self.forecast(cycles: [28, 28])
        #expect(forecast.nextStart?.string == "2026-07-27")
        #expect(steady.nextStart?.string == "2026-08-24")
        #expect(steady.daysLate(on: day("2026-08-26")) == nil)
        #expect(steady.daysLate(on: day("2026-08-27")) == 3)
        // Within the range it moves along with today, and after that nothing is predicted.
        #expect(steady.predictsPeriod(on: day("2026-08-26"), today: day("2026-08-26")))
        #expect(steady.predictsPeriod(on: day("2026-08-29"), today: day("2026-08-26")))
        #expect(!steady.predictsPeriod(on: day("2026-08-27"), today: day("2026-08-27")))
        #expect(!steady.predictsPeriod(on: day("2026-09-21"), today: day("2026-08-27")))
    }

    @Test func aStartCanBeClosed() {
        let started = CycleForecast(periodDays: [day("2026-12-01")])
        #expect(started.openPeriod(on: day("2026-12-01")) == nil)
        #expect(started.openPeriod(on: day("2026-12-05"))?.start.string == "2026-12-01")
        #expect(started.openPeriod(on: day("2026-12-20")) == nil)
        #expect(!started.canStart(on: day("2026-12-10")))
        #expect(started.canStart(on: day("2026-12-16")))
        #expect(!started.canStart(on: day("2026-11-20")))
    }

    @Test func aStartWithoutAnEndDoesNotShortenThePeriod() {
        let days = ["2026-10-01", "2026-10-02", "2026-10-03", "2026-10-04", "2026-10-29", "2026-11-26"].map(day)
        #expect(CycleForecast(periodDays: days).periodLength == 4)
    }

    private func logs(_ cycles: Int, symptoms: [Int: String]) -> [CycleLog] {
        (0...cycles).flatMap { cycle -> [CycleLog] in
            let start = day("2026-06-01").adding(days: cycle * 28)
            return (0..<(cycle == cycles ? 1 : 28)).compactMap { offset in
                let symptom = symptoms[offset + 1]
                guard offset < 4 || symptom != nil else { return nil }
                return CycleLog(
                    day: start.adding(days: offset), flow: offset < 4 ? .medium : nil,
                    symptoms: symptom.map { [$0: .severe] } ?? [:]
                )
            }
        }
    }

    @Test func findsPatterns() {
        let logs = logs(3, symptoms: [1: "cramps", 2: "cramps", 24: "headache", 27: "headache"])
        #expect(CyclePattern.find(in: logs) == [
            CyclePattern(symptom: "cramps", moment: .days(1...2), cycles: 3, of: 3),
            CyclePattern(symptom: "headache", moment: .before(2...5), cycles: 3, of: 3),
        ])
    }

    @Test func oneCycleIsNoPattern() {
        #expect(CyclePattern.find(in: logs(1, symptoms: [1: "cramps"])).isEmpty)
        #expect(!CyclePattern.find(in: logs(2, symptoms: [1: "cramps"])).isEmpty)
        // Only in one of the two.
        let once = logs(2, symptoms: [:]) + [CycleLog(day: day("2026-06-10"), symptoms: ["acne": nil])]
        #expect(CyclePattern.find(in: once).isEmpty)
    }

    @Test func summarizesAYear() {
        var logs = logs(2, symptoms: [1: "cramps", 2: "cramps"])
        logs.append(CycleLog(day: day("2026-06-12"), flow: .spotting, symptoms: ["cramps": nil]))
        logs.append(CycleLog(day: day("2024-06-12"), flow: .heavy, symptoms: ["cramps": .mild]))
        logs[1].flow = .heavy
        let summary = CycleSummary(logs: logs, today: day("2026-07-28"))
        #expect(summary.from.string == "2026-06-01")
        #expect(summary.rows.map(\.start.string) == ["2026-07-27", "2026-06-29", "2026-06-01"])
        #expect(summary.rows.map(\.cycle) == [nil, 28, 28])
        #expect(summary.rows.map(\.length) == [nil, 4, 4])
        #expect(summary.rows.last?.heaviest == .heavy)
        #expect(summary.rows.last?.heavyDays == 1)
        #expect(summary.rows.last?.spottingDays == 1)
        #expect(summary.symptoms == [.init(id: "cramps", days: 6, worst: .severe, severeDays: 5)])
    }

    @Test func readsDaysFromHealth() {
        let first = day("2026-12-01")
        let days = CycleHealthSample.days(from: [
            CycleHealthSample(first: first, last: first.adding(days: 1), flow: .light),
            CycleHealthSample(first: first, last: first, flow: .heavy),
            CycleHealthSample(first: first, last: first, flow: .spotting),
            CycleHealthSample(first: first.adding(days: 5), last: first.adding(days: 5), flow: nil),
            CycleHealthSample(first: first.adding(days: 9), last: first, flow: .light),
        ])
        #expect(days == [first: .heavy, first.adding(days: 1): .light])
    }
}
