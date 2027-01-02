import Foundation
import Testing
@testable import DispliniKit

/// A Monday.
private let today = DayKey(year: 2027, month: 1, day: 4)

struct TypedDetailsTests {
    private func read(_ text: String, minute: Int = 0, ignoring: Set<String> = [], needsDay: Bool = false) -> TypedDetails {
        TypedDetails(text, today: today, minute: minute, ignoring: ignoring, needsDay: needsDay)
    }

    @Test func readsADayAndATime() {
        let typed = read("Dentist tomorrow 3pm")
        #expect(typed.day == today.adding(days: 1))
        #expect(typed.time == 15 * 60)
        #expect(typed.length == nil && typed.repeats == nil)
        #expect(typed.title == "Dentist")
        #expect(typed.ranges == [NSRange(location: 8, length: 8), NSRange(location: 17, length: 3)])
    }

    @Test func readsARepeatAndALength() {
        let typed = read("Gym every Monday 7pm 45 min")
        #expect(typed.repeats == .init(rule: .weekly, weekdays: [0]))
        #expect(typed.day == today && !typed.names(.day))
        #expect(typed.time == 19 * 60)
        #expect(typed.length == 45)
        #expect(typed.title == "Gym")
        // It is already past seven.
        #expect(read("Gym every Monday 7pm", minute: 20 * 60).day == today.adding(days: 7))
    }

    @Test(arguments: [
        ("Lunch Fri", "2027-01-08", "Lunch"), ("Lunch on Friday with Sam", "2027-01-08", "Lunch with Sam"),
        ("Call mom the day after tomorrow", "2027-01-06", "Call mom"), ("Party January 23rd", "2027-01-23", "Party"),
        ("Party 23 Jan", "2027-01-23", "Party"), ("Flight on May 5, 2027", "2027-05-05", "Flight"),
        ("Rent on the 20th", "2027-01-20", "Rent"), ("Taxes in 2 weeks", "2027-01-18", "Taxes"),
        ("Market sat 10am", "2027-01-09", "Market"), ("Review Tuesday next week", "2027-01-12", "Review"),
        ("Tomorrow: call the bank", "2027-01-05", "call the bank"), ("Dentist tomorrow, bring card", "2027-01-05", "Dentist, bring card"),
    ])
    func findsTheDay(text: String, day: String, title: String) {
        #expect(read(text).day?.string == day)
        #expect(read(text).title == title)
    }

    @Test(arguments: [
        ("Run 7am", 420, "Run"), ("Call at 2", 840, "Call"), ("Call 14:30", 870, "Call"), ("Dentist at 15:00", 900, "Dentist"), ("Dentist at 15.00", 900, "Dentist"), ("Dinner at 7 with Sam", 1140, "Dinner with Sam"),
        ("Breakfast at 8", 480, "Breakfast"), ("Lunch at noon", 720, "Lunch"), ("Train at half past 10", 630, "Train"),
        ("Call at quarter to 9", 525, "Call"), ("Call tonight at 8", 1200, "Call"), ("Call tonight", 1080, "Call"),
        ("Walk tomorrow morning", 480, "Walk"), ("Walk at 7 in the evening", 1140, "Walk"), ("Bed 03:00", 180, "Bed"), ("Show 12am", 0, "Show"),
        ("Stretch every morning at 7", 420, "Stretch"), ("Tea 3:30 pm tomorrow", 930, "Tea"),
    ])
    func findsTheTime(text: String, minute: Int, title: String) {
        #expect(read(text).time == minute)
        #expect(read(text).title == title)
    }

    @Test(arguments: [
        ("Meeting 2-4pm", 840, 120), ("Meeting from 14:00 to 16:00", 840, 120), ("Meeting 11-1pm", 660, 120),
        ("Meeting 9:30am - 10am", 570, 30), ("Shift 9:00-5:00", 540, 480),
        ("Gym at 15:00 - 16:00", 900, 60),
    ])
    func readsARange(text: String, start: Int, length: Int) {
        let typed = read(text)
        #expect(typed.time == start)
        #expect(typed.length == length)
        #expect(!typed.title.contains { $0.isNumber })
    }

    @Test(arguments: [
        ("Run for 45 minutes", 45), ("Study 2 hours", 120), ("Study 1.5h", 90), ("Clean 1 hour 15 minutes", 75), ("Nap for half an hour", 30),
        ("Read for an hour", 60), ("Study 1h30", 90),
    ])
    func findsTheLength(text: String, minutes: Int) {
        #expect(read(text).length == minutes)
        #expect(read(text).time == nil)
        #expect(!read(text).title.contains(" "))
    }

    @Test(arguments: [
        ("Gym every Tuesday and Thursday", RepeatRule.weekly, [1, 3]), ("Yoga on Mondays", .weekly, [0]),
        ("Vitamins every day", .daily, []), ("Standup every weekday 9am", .weekdays, []), ("Trash every other Friday", .biweekly, [4]),
        ("Trash every 2 weeks on Friday", .biweekly, [4]), ("Rent every month", .monthly, []), ("Call mom weekly", .weekly, []),
    ])
    func findsTheRepeat(text: String, rule: RepeatRule, weekdays: [Int]) {
        #expect(read(text).repeats == .init(rule: rule, weekdays: weekdays))
    }

    /// The app is in English, but people also type in Dutch.
    @Test(arguments: [
        ("Naar huis 15:00", "Naar huis", nil, 900), ("Naar huis om 15:00", "Naar huis", nil, 900), ("Naar huis 15:00 uur", "Naar huis", nil, 900),
        ("Naar huis om 3 uur", "Naar huis", nil, 900), ("Tandarts morgen om 15.00", "Tandarts", "2027-01-05", 900),
        ("Kapper overmorgen", "Kapper", "2027-01-06", nil), ("Sporten vrijdag 19:00", "Sporten", "2027-01-08", 1140),
        ("Bellen vanavond om 8 uur", "Bellen", "2027-01-04", 1200), ("Lopen morgenochtend", "Lopen", "2027-01-05", 480),
        ("Feest op 5 maart", "Feest", "2027-03-05", nil), ("Overleg dinsdag volgende week", "Overleg", "2027-01-12", nil),
        ("Overleg van 14:00 tot 16:00", "Overleg", nil, 840), ("Zwemmen elke dinsdag en donderdag", "Zwemmen", "2027-01-05", nil),
    ] as [(String, String, String?, Int?)])
    func readsDutch(text: String, title: String, day: String?, minute: Int?) {
        let typed = read(text)
        #expect(typed.title == title)
        #expect(typed.day?.string == day)
        #expect(typed.time == minute)
    }

    @Test(arguments: [
        "Goede morgen", "Verslag voor vrijdag", "Buy 3 eggs", "Pay $12.50", "Read chapter 14", "Run 5 km", "Call 06-12345678", "Version 2.10.3", "Morning run", "Weekly report",
        "I sat down", "Enjoy the sun", "Maybe later", "May I help", "Visit 5 Main Street", "Meet at 5 Main Street", "Finish before Friday",
        "Report by 5pm", "Holiday Tuesday to Thursday", "Friday's list", "Call in 30 minutes", "Play 2-3 songs", "Half a task", "Write plan",
        "Every door", "Order 24 pm batteries", "Water the plants", "",
    ])
    func leavesTitlesAlone(text: String) {
        let typed = read(text)
        #expect(typed.isEmpty)
        #expect(typed.title == text)
    }

    @Test func keepsWordsThatBelongToTheTitle() {
        let typed = read("Friday newsletter tomorrow", ignoring: ["friday"])
        #expect(typed.day == today.adding(days: 1))
        #expect(typed.title == "Friday newsletter")
        let plain = read("Every Monday blues", ignoring: read("Every Monday blues").phrases(of: .repeats))
        let saved = "Friday gym tomorrow at 7 in the evening for 2 hours"
        #expect(read(saved, ignoring: TypedDetails.allPhrases(in: saved, today: today)).title == saved)
        #expect(plain.isEmpty && plain.title == "Every Monday blues")
    }

    @Test func takesWordsOutOfTheTitle() {
        let text = "Dentist tomorrow at 15:00 with Sam"
        var typed = read(text)
        #expect(typed.takeOut(of: text) == "Dentist with Sam")
        #expect(typed.ranges.isEmpty && typed.names(.day) && typed.names(.time))
        // Typing goes on, and what was taken out still counts.
        var next = TypedDetails("Dentist with Sam for 20 min", today: today, after: typed)
        #expect(next.day == today.adding(days: 1) && next.time == 900 && next.length == 20)
        // A new time replaces the old one.
        #expect(TypedDetails("Dentist with Sam 4pm", today: today, after: next).time == 960)
        // Back where it was, and the other one stays out.
        let ignored = next.phrases(of: .day)
        #expect(next.putBack(.day, in: "Dentist with Sam") == "Dentist tomorrow with Sam")
        let kept = TypedDetails("Dentist tomorrow with Sam", today: today, ignoring: ignored, after: next)
        #expect(kept.day == nil && kept.time == 900 && kept.title == "Dentist tomorrow with Sam")
        #expect(TypedDetails("", today: today, after: typed).isEmpty)
    }

    @Test func takesOutOnlyWhatIsReady() {
        var only = read("tomorrow 3pm")
        #expect(only.takeOut(of: "tomorrow 3pm") == nil)
        var range = read("Gym 2-4pm")
        #expect(range.takeOut(of: "Gym 2-4pm") == "Gym")
        #expect(range.putBack(.length, in: "Gym") == "Gym 2-4pm")
        #expect(range.isEmpty)
        #expect(TypedDetails.isUnfinished("Gym at 1") && TypedDetails.isUnfinished("Party Jan 1"))
        #expect(!TypedDetails.isUnfinished("Gym at 15:00") && !TypedDetails.isUnfinished("Gym 3pm"))
    }

    @Test func givesAReminderADayWhenItHasATime() {
        #expect(read("Call 3pm").day == nil)
        #expect(read("Call 3pm", minute: 600, needsDay: true).day == today)
        #expect(read("Call 3pm", minute: 1000, needsDay: true).day == today.adding(days: 1))
        #expect(read("Call for 20 minutes", needsDay: true).day == nil)
    }
}
