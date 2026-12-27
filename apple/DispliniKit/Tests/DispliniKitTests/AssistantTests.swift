import Foundation
import Testing
@testable import DispliniKit

/// A Sunday.
private let today = DayKey(year: 2026, month: 12, day: 27)
private let tomorrow = today.adding(days: 1)

struct SpokenTimeTests {
    private func read(_ text: String) -> SpokenTime { SpokenTime(text, today: today) }

    @Test(arguments: [
        ("Dentist tomorrow at 14:00", "2026-12-28"), ("Tandarts morgen om 14:00", "2026-12-28"),
        ("Sporten overmorgen", "2026-12-29"), ("Call mom the day after tomorrow", "2026-12-29"),
        ("Gym on Friday", "2027-01-01"), ("Boodschappen vrijdagmiddag", "2027-01-01"),
        ("Church sunday", "2027-01-03"), ("Wat deed ik afgelopen maandag", "2026-12-21"),
        ("Verjaardag 5 januari", "2027-01-05"), ("Party on January 5th", "2027-01-05"),
        ("Pakket over 3 dagen", "2026-12-30"), ("Taxes 2027-04-01", "2027-04-01"),
        ("Hardlopen vanavond", "2026-12-27"), ("Plan morgenochtend een wandeling", "2026-12-28"),
    ])
    func findsTheDay(text: String, day: String) {
        #expect(read(text).days.map(\.string) == [day])
    }

    @Test(arguments: ["Goede morgen", "I do want to run", "Maybe later", "Buy 2 marmalade", "Read a book"])
    func findsNoDay(text: String) {
        #expect(read(text).days.isEmpty)
    }

    @Test(arguments: [
        ("Dentist tomorrow at 14:00", 840), ("Tandarts om 3 uur", 900), ("Lunch at 12", 720), ("Run 7am", 420),
        ("Dinner 6:30 pm", 1110), ("Vergadering 14.30", 870), ("Bellen 03:00", 180), ("Meet at noon", 720),
        ("Overleg 15u", 900), ("Call at 2", 840),
    ])
    func findsTheTime(text: String, minute: Int) {
        #expect(read(text).times == [minute])
    }

    @Test(arguments: ["Buy 3 eggs", "Pay €12.50", "Read chapter 14", "Run 5 km", "Call 06-12345678", "Version 2.10.3"])
    func findsNoTime(text: String) {
        #expect(read(text).times.isEmpty)
        #expect(read(text).duration == nil)
        #expect(read(text).rest == text)
    }

    @Test(arguments: [
        ("Run for 45 minutes", 45), ("Sporten 1,5 uur lang", 90), ("Study 2 hours", 120), ("Wandelen een half uur", 30),
        ("Work out an hour and a half", 90), ("Clean 1 hour 15 minutes", 75),
    ])
    func findsTheLength(text: String, minutes: Int) {
        #expect(read(text).duration == minutes)
        #expect(read(text).times.isEmpty)
    }

    @Test(arguments: ["Meeting 14:00-16:00", "Meeting from 2pm to 4pm", "Meeting van 14 tot 16 uur", "Meeting from 2 to 4 pm"])
    func findsARange(text: String) {
        let spoken = read(text)
        #expect(spoken.times == [840])
        #expect(spoken.duration == 120)
        #expect(spoken.rest == "Meeting")
    }

    @Test func keepsTheTitle() {
        #expect(read("Dentist tomorrow at 14:00 for 45 minutes").rest == "Dentist")
        #expect(read("Morgen om 14:00 tandarts").rest == "tandarts")
        #expect(read("Call mom on Friday").rest == "Call mom")
    }

    @Test(arguments: [
        ("Meditate every day at 8:00", RepeatRule.daily), ("Elke maandag voetbal", .weekly), ("Pay rent monthly", .monthly),
        ("Stand-up every weekday", .weekdays), ("Dagelijks lezen", .daily),
    ])
    func findsRepeats(text: String, rule: RepeatRule) {
        #expect(read(text).repeats == rule)
    }

    @Test func findsWeekendsAndWeeks() {
        #expect(read("Coffee next week Tuesday 10am").days.map(\.string) == ["2026-12-29"])
        #expect(read("Kapper dinsdag volgende week").days.map(\.string) == ["2026-12-29"])
        #expect(read("Hike next weekend").days.map(\.string) == ["2027-01-09"])
        #expect(read("Clean this weekend").days.map(\.string) == ["2027-01-02"])
        #expect(read("Start volgende week").days.map(\.string) == ["2026-12-28"])
    }

    @Test func keepsTheOrderOfDays() {
        #expect(read("Move gym from tomorrow to friday").days.map(\.string) == ["2026-12-28", "2027-01-01"])
    }
}

struct SpokenGoalTests {
    @Test(arguments: [
        ("Verplaats boodschappen naar morgen", SpokenGoal.move), ("Can you do the groceries an hour later?", .move),
        ("Make it an hour later", .move), ("Can you move my run to tonight?", .move), ("Schrap de pianoles maar", .delete),
        ("Delete the piano lesson", .delete), ("Kun je de vergadering verwijderen?", .delete),
        ("Ik ben klaar met de boodschappen", .finish), ("I finished the proposal", .finish), ("I'm done with the laundry", .finish),
        ("Vergeet niet de planten water te geven", .remind), ("Remind me to cancel the gym", .remind),
        ("Ik heb net twee glazen water gedronken", .logWater), ("How much water did I drink today?", .tracker),
        ("How was my week?", .review), ("Hoe was mijn week?", .review), ("Give me a tip to sleep better", .advice),
        ("When did I move the gym?", .question), ("What do I have tomorrow", .agenda),
        ("Wat staat er morgen op de planning?", .agenda), ("What should I do first today?", .priorities), ("Have I reached my step goal?", .tracker),
        ("Do I still have something important to do?", .priorities), ("When is my dentist appointment?", .time),
        ("Is Thursday busy?", .freeTime), ("Wanneer heb ik vrijdag tijd?", .freeTime),
        ("Do I have time for a two hour walk on Wednesday?", .freeTime), ("Hoeveel stappen heb ik vandaag gezet?", .tracker),
        ("Ik heb de badkamer schoongemaakt", .finish), ("Ik heb gestofzuigd", .finish), ("Ik heb de was opgevouwen", .finish),
    ])
    func findsClearGoals(text: String, goal: SpokenGoal) {
        #expect(SpokenGoal(text) == goal)
    }

    @Test func hearsWhenSomethingIsDone() {
        #expect(SpokenGoal.soundsDone("I bought the birthday card"))
        #expect(SpokenGoal.soundsDone("I just called the bank"))
        #expect(!SpokenGoal.soundsDone("I need to call the bank"))
        #expect(!SpokenGoal.soundsDone("Did I call the bank?"))
    }

    @Test(arguments: ["Dentist tomorrow 14:00", "Thanks!", "Water the plants", "Help me plan my day", "Ik heb vrijdag een feest gepland", "Ik heb morgen een gesprek", "Buy a bottle of wine"])
    func leavesTheRestToTheModel(text: String) {
        #expect(SpokenGoal(text) == nil)
    }
}

struct ReadyAnswersTests {
    private let gym = PlannerSnapshot.Day(day: tomorrow, wake: 420, bedtime: 1380, entries: [
        PlannerSnapshot.Entry(source: .event, title: "Gym", day: tomorrow, start: 1080, duration: 60),
    ])
    private let empty = PlannerSnapshot.Day(day: today.adding(days: 3), wake: 420, bedtime: 1380, entries: [])

    private func answers(isDutch: Bool) -> ReadyAnswers {
        ReadyAnswers(now: WallTime(day: today, minute: 605), isDutch: isDutch, clock: PlannerSnapshot.clock)
    }

    @Test func tellsWhatIsOnADay() {
        #expect(answers(isDutch: true).overview([gym], showsFreeTime: false, length: nil) == "Morgen heb je:\n• 18:00  Gym")
        #expect(answers(isDutch: false).overview([empty], showsFreeTime: false, length: nil) == "Wednesday 30 December, you have nothing planned.")
    }

    @Test func tellsWhenSomethingFits() {
        let text = answers(isDutch: false).overview([gym], showsFreeTime: true, length: 5 * 60)
        #expect(text == "Tomorrow, you have time:\n• 07:00 – 18:00\nAlready planned:\n• 18:00  Gym")
        #expect(answers(isDutch: true).overview([empty], showsFreeTime: true, length: nil) == "Ja, woensdag 30 december is helemaal vrij.")
    }

    @Test func reviewsTheWeek() {
        var week = ReadyAnswers.Week()
        #expect(answers(isDutch: false).review(week) { "\($0) ml" }.hasPrefix("I don't see anything"))
        (week.planned, week.done) = (20, 18)
        week.water = .init(average: 1000, goal: 2000, today: 500)
        let text = answers(isDutch: false).review(week) { "\($0) ml" }
        #expect(text.contains("18 of 20 tasks done"))
        #expect(text.contains("1000 ml of water a day on average"))
        #expect(text.hasSuffix("Tip: have a glass of water with every meal."))
    }

    @Test func tellsHowFarATrackerIs() {
        var week = ReadyAnswers.Week()
        week.steps = .init(average: 7300, goal: 10000, today: 4200)
        #expect(answers(isDutch: false).tracker("Have I reached my step goal?", week) { "\($0) ml" }
            == "Today: 4200 steps, of your goal of 10000. 5800 to go.\nAverage this week: 7300 a day.")
        #expect(answers(isDutch: true).tracker("Hoeveel water heb ik gedronken?", week) { "\($0) ml" }
            == "Je hebt de afgelopen 7 dagen geen water bijgehouden.")
    }

    @Test func tellsWhatToStartWithAndWhen() {
        let bank = PlannerSnapshot.Entry(source: .task(UUID()), title: "Call the bank", day: nil, start: nil, duration: 15, isImportant: true)
        let state = PlannerSnapshot(now: WallTime(day: today, minute: 605), selected: today, days: [gym], reminders: [bank])
        #expect(answers(isDutch: false).priorities(in: state) == "Start with what is important:\n• Call the bank (reminder)")
        #expect(answers(isDutch: false).times(of: "What time is the gym?", in: state) == "Gym: Tomorrow, 18:00 – 19:00")
        #expect(answers(isDutch: false).times(of: "When is the piano lesson?", in: state) == nil)
    }

    @Test func knowsWhenAQuestionIsAboutThePlanner() {
        #expect(SpokenGoal.isAboutPlanner("What is the capital of Australia?", titles: ["Gym"]) == false)
        #expect(SpokenGoal.isAboutPlanner("What time is the gym?", titles: ["Gym"]) == true)
        #expect(SpokenGoal.isAboutPlanner("How do I learn faster?", titles: ["Gym"]) == false)
        #expect(SpokenGoal.isAboutPlanner("Did I forget anything?", titles: ["Gym"]) == nil)
    }
}

struct ProposalTests {
    private typealias Entry = PlannerSnapshot.Entry
    private let gym = UUID(), milk = UUID(), report = UUID()

    /// Now is 10:05 on Sunday. The gym is tomorrow at 9:00, after an event at 8:00.
    private func snapshot() -> PlannerSnapshot {
        PlannerSnapshot(
            now: WallTime(day: today, minute: 605), selected: today,
            days: (0..<7).map { day(today.adding(days: $0)) },
            reminders: [Entry(source: .task(milk), title: "Buy milk", emoji: "🥛", day: nil, start: nil, duration: 15)],
            missed: [Entry(source: .task(report), title: "Write report", day: today.adding(days: -2), start: 540, duration: 60)]
        )
    }

    private func day(_ key: DayKey) -> PlannerSnapshot.Day {
        let entries = key != tomorrow ? [] : [
            Entry(source: .event, title: "Team call", day: key, start: 480, duration: 60),
            Entry(source: .task(gym), title: "Gym", emoji: "🏋️", day: key, start: 540, duration: 60),
        ]
        return PlannerSnapshot.Day(day: key, wake: 420, bedtime: 1380, entries: entries)
    }

    private func make(_ requests: AssistantRequest..., question: String = "") -> ProposalMaker {
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.add(requests, question: question, defaultDuration: 30)
        return maker
    }

    @Test func correctsTheDayAndTimeFromTheQuestion() {
        let made = make(
            AssistantRequest(kind: .addTask, title: "Dentist", day: "2026-12-30", time: "03:00"),
            question: "Dentist tomorrow at 3pm"
        ).proposals
        #expect(made.map(\.day) == [tomorrow])
        #expect(made.map(\.start) == [900])
    }

    @Test func keepsANamedTimeAndTellsAboutTheOverlap() {
        let made = make(AssistantRequest(kind: .addTask, title: "Dentist", day: tomorrow.string, time: "09:30"),
                        question: "Dentist tomorrow 9:30").proposals
        #expect(made.first?.start == 570)
        #expect(made.first?.overlaps == "Gym")
    }

    @Test func movesAnInventedTimeToFreeTime() {
        let made = make(
            AssistantRequest(kind: .addTask, title: "Read", day: tomorrow.string, time: "09:00", minutes: 30),
            AssistantRequest(kind: .addTask, title: "Walk", day: tomorrow.string, time: "09:00", minutes: 30),
            question: "Plan reading and a walk tomorrow"
        ).proposals
        #expect(made.map(\.start) == [600, 630])
        #expect(made.allSatisfy { $0.overlaps == nil })
    }

    @Test func neverPlansInThePast() {
        let made = make(AssistantRequest(kind: .addTask, title: "Read", day: "2020-01-01", time: "08:00")).proposals
        #expect(made.first?.day == today)
        #expect(made.first?.start == 615)
    }

    @Test func usesAReminderInsteadOfCopyingIt() {
        let made = make(AssistantRequest(kind: .addTask, title: "buy milk!", day: today.string, time: "12:00")).proposals
        #expect(made.first?.change == .schedule(milk))
        #expect(made.first?.duration == 15)
    }

    @Test func movesATask() {
        let friday = "2027-01-01"
        let made = make(AssistantRequest(kind: .moveTask, title: "gym"), question: "Move the gym to friday").proposals
        #expect(made.first?.change == .move(gym, from: tomorrow))
        #expect(made.first?.day?.string == friday)
        #expect(made.first?.start == 540)
    }

    @Test func movesATaskWithinItsDay() {
        let made = make(AssistantRequest(kind: .moveTask, title: "Gym"), question: "Gym at 15:00 instead").proposals
        #expect(made.first?.day == tomorrow)
        #expect(made.first?.start == 900)
    }

    @Test func finishesAndDeletes() {
        let made = make(
            AssistantRequest(kind: .finishTask, title: "report"), AssistantRequest(kind: .deleteTask, title: "Gym")
        ).proposals
        #expect(made.map(\.change) == [.finish(report), .delete(gym)])
    }

    private func moved(_ question: String) -> AssistantProposal? {
        make(AssistantRequest(kind: .moveTask, title: "Gym"), question: question).proposals.first
    }

    @Test func readsWhereATaskGoes() {
        #expect(moved("Gym an hour later")?.start == 600)
        #expect(moved("Sporten een half uur eerder")?.start == 510)
        #expect(moved("Move the gym from 9:00 to 11:00")?.start == 660)
        #expect(moved("Move the gym from tomorrow to friday")?.day?.string == "2027-01-01")
        #expect(moved("Move the gym") == nil)
        #expect(make(AssistantRequest(kind: .moveTask, title: "Gym"), question: "Move the gym").problems == [.needsTime("Gym")])
    }

    @Test func movesAProposalThatWasNotAcceptedYet() {
        let earlier = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: tomorrow, start: 840, duration: 45)
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.add([AssistantRequest(kind: .moveTask, title: "Haircut")], question: "Make it an hour later", defaultDuration: 30, pending: [earlier])
        #expect(maker.proposals.map(\.start) == [900])
        #expect(maker.proposals.first?.change == earlier.change)
    }

    @Test func aReminderWithATimeIsATask() {
        let made = make(AssistantRequest(kind: .addReminder, title: "Call mom"), question: "Remind me to call mom tomorrow at 5").proposals
        #expect(made.first?.day == tomorrow)
        #expect(made.first?.start == 1020)
        #expect(make(AssistantRequest(kind: .addReminder, title: "Call mom"), question: "Remind me to call mom").proposals.first?.day == nil)
    }

    @Test func offersTheTitlesThatWereNamed() {
        #expect(ProposalMaker.candidates(in: snapshot(), for: "Move the gym to friday") == ["Gym"])
        #expect(ProposalMaker.candidates(in: snapshot(), for: "Schrap het reportage") == ["Write report"])
        #expect(ProposalMaker.candidates(in: snapshot(), for: "Verplaats sporten") == ["Team call", "Gym", "Write report", "Buy milk"])
    }

    @Test func staysInTheNamedPartOfTheDay() {
        let made = make(
            AssistantRequest(kind: .addTask, title: "Study", time: "09:00"), AssistantRequest(kind: .addTask, title: "Cook", time: "18:00"),
            question: "I need to study and cook tonight"
        ).proposals
        #expect(made.map(\.day) == [today, today])
        #expect(made.map(\.start) == [1080, 1110])
        #expect(moved("Move the gym to friday afternoon")?.start == 780)
    }

    @Test func aLongIdeaStillStaysInTheEvening() {
        let made = make(
            AssistantRequest(kind: .addTask, title: "Study", minutes: 120), AssistantRequest(kind: .addTask, title: "Laundry", minutes: 90),
            AssistantRequest(kind: .addTask, title: "Cook", minutes: 180), question: "I need to study, do laundry and cook tonight"
        ).proposals
        #expect(made.map(\.start) == [1080, 1140, 1200])
    }

    @Test(arguments: [("⚠️", "📝"), ("⚠", "📝"), ("", "📝"), ("🚗🔧", "🚗")])
    func choosesOneCalmEmoji(from: String, to: String) {
        #expect(make(AssistantRequest(kind: .addTask, title: "Garage", emoji: from)).proposals.first?.emoji == to)
    }

    @Test func neverPlansTwoIdeasAtOnce() {
        let late = PlannerSnapshot(now: WallTime(day: today, minute: 1220), selected: today, days: [day(today)])
        var maker = ProposalMaker(snapshot: late, load: day)
        let requests = ["Study", "Laundry", "Cook", "Read"].map { AssistantRequest(kind: .addTask, title: $0, minutes: 60) }
        maker.add(requests, question: "I need to study, do laundry, cook and read tonight", defaultDuration: 30)
        // From 20:30 until bed at 23:00.
        #expect(maker.proposals.map(\.start) == [1230, 1290, 1350])
        #expect(maker.proposals.map(\.duration) == [60, 60, 30])
        #expect(maker.proposals.allSatisfy { $0.overlaps == nil })
        #expect(maker.problems == [.noRoom("Read")])
    }

    @Test func tellsWhenATaskIsAlreadyDone() {
        let run = Entry(source: .task(UUID()), title: "Morning run", day: today, start: 450, duration: 30, isDone: true)
        let state = PlannerSnapshot(now: WallTime(day: today, minute: 605), selected: today, days: [
            PlannerSnapshot.Day(day: today, wake: 420, bedtime: 1380, entries: [run]), day(tomorrow),
        ])
        #expect(ProposalMaker.candidates(in: state, for: "Move my run to tonight") == ["Morning run"])
        var maker = ProposalMaker(snapshot: state) { key in state.days.first { $0.day == key } ?? self.day(key) }
        maker.add([AssistantRequest(kind: .moveTask, title: "Morning run")], question: "Move my run to tonight", defaultDuration: 30)
        #expect(maker.problems == [.alreadyDone("Morning run")])
    }

    @Test func readsWater() {
        for (text, ml) in [("Ik heb twee glazen water gedronken", 500), ("I drank 0.5 liter", 500), ("a glass", 250), ("300ml", 300), ("Een halve liter", 500)] {
            #expect(SpokenWater.milliliters(in: text) == ml, "\(text)")
        }
        #expect(SpokenWater.milliliters(in: "I drank water") == nil)
    }

    @Test func explainsWhatItCannotChange() {
        let made = make(
            AssistantRequest(kind: .moveTask, title: "Team call"),
            AssistantRequest(kind: .deleteTask, title: "Piano"),
            AssistantRequest(kind: .addReminder, title: "Buy milk")
        )
        #expect(made.proposals.isEmpty)
        #expect(made.problems == [.isEvent("Team call"), .notFound("Piano"), .alreadyPlanned("Buy milk")])
    }

    @Test func plansMissedTasksWithoutAModel() {
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.plan(snapshot().missed + snapshot().reminders, on: tomorrow, limit: 5)
        #expect(maker.proposals.map(\.start) == [420, 600])
        #expect(maker.proposals.first?.change == .move(report, from: today.adding(days: -2)))
    }

    @Test func readsATypedTask() {
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.addTyped("Dentist tomorrow 14:00", defaultDuration: 30)
        maker.addTyped("Call mom at 9", defaultDuration: 30)
        maker.addTyped("Buy stamps", defaultDuration: 30)
        #expect(maker.proposals.map(\.title) == ["Dentist", "Call mom", "Buy stamps"])
        #expect(maker.proposals.map(\.day) == [tomorrow, tomorrow, nil])
        #expect(maker.proposals.map(\.start) == [840, 540, nil])
    }

    @Test func freeTimeStopsAtBedtime() {
        let free = day(tomorrow).freeTime(now: snapshot().now)
        #expect(free == [TimeSpan(start: 420, end: 480), TimeSpan(start: 600, end: 1380)])
    }

    @Test func textStaysShortAndOnOneLine() {
        let entries = (0..<40).map {
            Entry(source: .event, title: "Line\n\(String(repeating: "x", count: 500))", day: today, start: $0 * 30, duration: 30)
        }
        let full = PlannerSnapshot(now: WallTime(day: today, minute: 0), selected: today, days: [
            PlannerSnapshot.Day(day: today, wake: 420, bedtime: 1380, entries: entries),
        ])
        #expect(full.text().count < 2500)
        #expect(!full.text().contains("Line\n"))
        #expect(snapshot().text().contains("Free: 07:00-08:00, 10:00-23:00"))
    }
}
