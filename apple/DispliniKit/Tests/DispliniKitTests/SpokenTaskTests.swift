import Foundation
import Testing
@testable import DispliniKit

/// A Saturday, at 13:00.
private let now = WallTime(day: DayKey(year: 2027, month: 1, day: 2), minute: 13 * 60)
private let today = now.day
private let tomorrow = today.adding(days: 1)

private func read(_ text: String) -> SpokenTask? { SpokenTask(text, now: now, defaultDuration: 30) }

struct SpokenTaskTests {
    @Test(arguments: [
        ("Dentist tomorrow at 3pm", "Dentist", [tomorrow], 900),
        ("remind me to call mom tomorrow at 9", "Call mom", [tomorrow], 540),
        ("Add a task to pay rent on Monday", "Pay rent", [today.adding(days: 2)], nil),
        ("Buy milk", "Buy milk", [], nil),
        ("Buy an evening dress", "Buy an evening dress", [], nil),
        ("Plan the party", "Plan the party", [], nil),
        // Not at 8 in the morning, when it is already 1 o'clock.
        ("Call mom at 8", "Call mom", [today], 1200),
        ("Call the bank at 10", "Call the bank", [tomorrow], 600),
        ("Movie tomorrow evening", "Movie", [tomorrow], 1080),
        ("Yoga Tuesday and Thursday at 7pm", "Yoga", [today.adding(days: 3), today.adding(days: 5)], 1140),
        ("Hand in the report before Friday", "Hand in the report", [today.adding(days: 5)], nil),
        ("Call the bank before 5pm", "Call the bank", [today], 990),
    ] as [(String, String, [DayKey], Int?)])
    func readsALine(_ text: String, _ title: String, _ days: [DayKey], _ start: Int?) {
        let task = read(text)
        #expect(task?.title == title)
        #expect(task?.days == days)
        #expect(task?.start == start)
    }

    @Test func repeats() {
        let pills = read("Vitamins every morning")
        #expect(pills?.repeats == .daily)
        #expect(pills?.start == 480)
        let gym = read("Gym every Monday and Thursday at 6pm")
        #expect(gym?.repeats == .weekly)
        #expect(gym?.days == [today.adding(days: 2)])
        #expect(gym?.weekdays == [0, 3])
    }

    /// Siri can't ask back, so nothing that was said may get lost.
    @Test func keepsWhatItCantPlan() {
        #expect(read("Run 3 times a week")?.title == "Run 3 times a week")
        #expect(read("Buy shoes when I get paid")?.title == "Buy shoes when I get paid")
        #expect(read("Buy shoes when I get paid")?.days == [])
        #expect(read("  ") == nil)
    }
}

struct SpokenReplyTests {
    private let reply = SpokenReply(now: now) { String(format: "%d:%02d", $0 / 60, $0 % 60) }

    private func entry(_ title: String, _ start: Int? = nil, isTask: Bool = true, isDone: Bool = false, isImportant: Bool = false) -> PlannerSnapshot.Entry {
        PlannerSnapshot.Entry(
            source: isTask ? .task(UUID()) : .event, title: title, day: today, start: start, duration: 30,
            isDone: isDone, isImportant: isImportant
        )
    }

    private func day(_ key: DayKey, _ entries: [PlannerSnapshot.Entry]) -> PlannerSnapshot.Day {
        PlannerSnapshot.Day(day: key, wake: 420, bedtime: 1380, entries: entries)
    }

    @Test func confirmsWhatWasAdded() throws {
        #expect(reply.added(try #require(read("Dentist tomorrow at 3pm"))) == "Added Dentist for tomorrow at 15:00.")
        #expect(reply.added(try #require(read("Buy milk"))) == "Added Buy milk to your reminders.")
        #expect(reply.added(try #require(read("Vitamins every morning at 8"))) == "Added Vitamins every day at 8:00, starting today.")
    }

    @Test func tellsWhatIsStillToCome() {
        let entries = [
            entry("Run", 480), entry("Done", 500, isDone: true), entry("Meeting", 540, isTask: false), entry("Dentist", 900),
        ]
        #expect(reply.agenda(of: day(today, entries)) == "You have 2 things left today: Run at 8:00 and Dentist at 15:00.")
        #expect(reply.agenda(of: day(tomorrow, [entry("Meeting", 540, isTask: false)])) == "You have 1 thing tomorrow: Meeting at 9:00.")
        #expect(reply.agenda(of: day(today, [entry("Done", isDone: true)])) == "Nothing is left for today.")
        #expect(reply.agenda(of: day(tomorrow, [])) == "Nothing is planned for tomorrow.")
    }

    @Test func staysShort() {
        let reminders = (1...8).map { entry("R\($0)", isImportant: $0 == 8) }
        #expect(reply.reminders(reminders) == "You have 8 reminders: R8, R1, R2, R3, R4 and 3 more.")
        #expect(reply.reminders([]) == "You have no open reminders.")
    }
}
