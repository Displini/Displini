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
        ("Parent teacher meeting Wed 7pm", "2026-12-30"), ("Kapper vr 14:00", "2027-01-01"), ("Flight to Rome on the 20th at 6:45", "2027-01-20"),
        ("Huur betalen op de 1e", "2027-01-01"), ("Pakket over 3 dagen", "2026-12-30"), ("Taxes 2027-04-01", "2027-04-01"),
        ("Hardlopen vanavond", "2026-12-27"), ("Plan morgenochtend een wandeling", "2026-12-28"),
    ])
    func findsTheDay(text: String, day: String) {
        #expect(read(text).days.map(\.string) == [day])
    }

    @Test(arguments: ["Goede morgen", "I do want to run", "Maybe later", "Buy 2 marmalade", "Read a book", "Clean the 2nd floor", "Do 20 pushups", "I sat down"])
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

    @Test(arguments: [
        ("Tandarts 14 april half 3", 870), ("Call mom at quarter past 5", 1035), ("Bellen om kwart voor 9", 525),
        ("Kapper half een", 750), ("Meeting at half past 10", 630), ("Trein om 10 over 3", 910), ("Overleg 5 voor half 4", 925),
        ("Dinner with my parents on Sunday at 6", 1080), ("Eten met Sam vanavond om 8 uur", 1200), ("Gym tomorrow at five", 1020),
        ("Wekker om 5 uur 's ochtends", 300), ("Breakfast at 8", 480), ("Uit eten om half 7", 1110),
        ("Drinks with colleagues on Thursday, 8ish", 1200), ("Lunch around 1", 780), ("Borrel rond een uur of 9", 1260),
        ("Swap the gym to 7 in the evening", 1140), ("Bring the groceries forward to 3", 900),
    ])
    func readsTimesTheWayPeopleSayThem(text: String, minute: Int) {
        #expect(read(text).times == [minute])
        #expect(read(text).duration == nil)
    }

    @Test(arguments: ["Buy half a melon", "Look at one shop", "Een half 3 liter pak", "Read chapter ten", "Een half uur lezen"])
    func leavesOtherNumbersAlone(text: String) {
        #expect(read(text).times.isEmpty)
    }

    @Test func readsSeveralDays() {
        let gym = read("Gym on Tuesday and Thursday at 7am")
        #expect(gym.days.map(\.string) == ["2026-12-29", "2026-12-31"])
        #expect(gym.listsDays && gym.rest == "Gym")
        #expect(read("Zwemmen op maandag, woensdag en vrijdag").listsDays)
        #expect(!read("Holiday from Tuesday to Thursday").listsDays)
        #expect(read("Yoga on Mondays").repeats == .weekly)
        #expect(read("Hardlopen 3x per week").perWeek == 3)
        #expect(read("Hardlopen 3x per week").repeats == .weekly)
        #expect(read("I want to start running, can you put it in my week?").perWeek == 3)
    }

    @Test func readsAHoliday() {
        let holiday = read("Vakantie van 12 tot 19 april")
        #expect(holiday.days.map(\.string) == ["2027-04-12", "2027-04-19"])
        #expect(holiday.times.isEmpty && !holiday.listsDays)
    }

    @Test func readsShiftedDays() {
        #expect(read("Kan de pianoles een dag later?").dayShift == 1)
        #expect(read("Two weeks earlier").dayShift == -14)
        #expect(read("Pack the evening before Saturday").days.map(\.string) == ["2027-01-01"])
        #expect(read("Block two hours for deep work").duration == 120)
        #expect(!read("Elke werkdag om 7 uur opstaan").isVague)
    }

    @Test(arguments: [
        ("Buy a present before 4 feb", "2027-02-03"), ("Buy a present by 4 February", "2027-02-04"), ("Cadeau kopen voor 4 februari", "2027-02-03"),
        ("Uiterlijk vrijdag de huur betalen", "2027-01-01"), ("Ik moet voor zaterdag de auto wassen", "2027-01-01"),
        ("Return the parcel within 2 weeks", "2027-01-10"), ("Taxes before the end of the month", "2026-12-31"), ("Send it before Friday", "2026-12-31"),
        ("Clean the car this week", "2026-12-27"), ("Buy gifts before the weekend", "2026-12-27"),
    ])
    func readsADeadline(text: String, day: String) {
        #expect(read(text).deadline?.string == day)
        #expect(read(text).days.isEmpty)
    }

    @Test(arguments: ["Plan hardlopen en strijken voor zaterdag", "Tafel reserveren voor 4 februari om 19:00", "Call mom before dinner", "Remind me by email"])
    func findsNoDeadline(text: String) {
        #expect(read(text).deadline == nil)
    }

    @Test(arguments: [
        "Buy a present when I get paid", "I need to buy a present before 4 feb when I get loan", "Schoenen kopen als ik mijn salaris krijg",
        "Cadeau kopen na mijn loon", "Pay it as soon as my salary comes in", "Nieuwe jas zodra mijn loon binnen is", "New shoes after payday",
    ])
    func hearsPayday(text: String) {
        #expect(read(text).isAfterPayday)
    }

    @Test func readsALatestTime() {
        #expect(read("Call the bank before 5pm").latest == 1020)
        #expect(read("Call the bank before 5pm").times.isEmpty)
        #expect(read("Ik moet voor 12:00 bellen").latest == 720)
        #expect(read("When do I get paid?").isAfterPayday == false)
    }

    @Test func readsMomentsOfTheDay() {
        #expect(read("Read before bed").isBeforeBed)
        #expect(read("Plan een half uur lezen voor het slapengaan").duration == 30)
        #expect(read("Gym after work").part?.start == 1050)
        #expect(read("whats on for tmrw").days == [tomorrow])
    }

    @Test func keepsTheTitle() {
        #expect(read("Dentist tomorrow at 14:00 for 45 minutes").rest == "Dentist")
        #expect(read("Morgen om 14:00 tandarts").rest == "tandarts")
        #expect(read("Call mom on Friday").rest == "Call mom")
    }

    @Test(arguments: [
        ("Meditate every day at 8:00", RepeatRule.daily), ("Elke maandag voetbal", .weekly), ("Pay rent monthly", .monthly),
        ("Stand-up every weekday", .weekdays), ("Dagelijks lezen", .daily),
        ("Clean the car every 2 weeks", .biweekly), ("Om de week op vrijdag oma bellen", .biweekly), ("Swim every other week on Mondays", .biweekly),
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

    @Test(arguments: [
        ("whats on for tmrw", SpokenGoal.agenda), ("Heb ik morgenavond al iets?", .agenda), ("Anything on Friday night?", .agenda),
        ("How many tasks are left today?", .left), ("Wat moet ik vandaag nog doen?", .left), ("Did I go running this morning?", .wasDone),
        ("Heb ik de bank al gebeld?", .wasDone), ("Heb ik vrijdag piano?", .question), ("Which day this week is the quietest?", .quietestDay),
        ("Welke dag is het drukst?", .busiestDay), ("I have too much to do today, help", .makeRoom),
        ("Ik ben moe, wat kan ik vandaag schrappen?", .makeRoom), ("Wat kun je allemaal?", .help), ("What can you do?", .help),
        ("I want to start running, can you put it in my week?", .add), ("Plan an evening walk every day", .add), ("Help me plan my day", .planDay),
        ("Plan mijn dag", .planDay), ("Add milk to my list", .remind), ("Ik red de boodschappen vandaag niet, doe maar morgen", .move),
        ("I don't need to buy a birthday card anymore", .delete), ("Get rid of the gym this week", .delete), ("Yoga gaat niet door", .delete),
        ("Paid the invoice!", .finish), ("Bank gebeld", .finish), ("Tick off groceries", .finish), ("Zet 750 ml water erbij", .logWater),
        ("Translate good luck to Dutch", .advice), ("Schrijf een kort berichtje dat ik later kom", .advice),
        ("Ben ik goed bezig met drinken?", .tracker), ("What can I cook with eggs and spinach?", .question),
        ("Can I squeeze in a nap this afternoon?", .freeTime), ("Zijn er nog dingen van vorige week blijven liggen?", .missed),
        ("What did I miss?", .missed), ("How long is the gym going to take?", .time), ("Swap the gym to 7 in the evening", .move),
        ("Kan de pianoles een dag later?", .move), ("Groceries can wait until Wednesday", .move), ("Give me three ideas for a rainy Sunday", .advice),
        ("Haal de verjaardagskaart maar van de lijst", .delete), ("Hoe ziet mijn dag eruit?", .agenda), ("What's next?", .next),
        ("Wat stond er nog open van vrijdag?", .missed), ("How many steps to go?", .tracker), ("Bring the groceries forward to 3", .move),
        ("Every other thing aside, I want to read 20 minutes daily", .add), ("Skip piano this week", .delete),
        ("Ik ga morgen toch niet sporten", .delete), ("Groceries: check!", .finish), ("Heb de bank gesproken", .finish),
        ("De boodschappen doe ik morgen wel", .move), ("Let's do piano on Friday this time", .move), ("Proposal done, finally", .finish),
        ("Is my evening clear tonight?", .freeTime), ("Wat moet ik deze week echt niet vergeten?", .priorities), ("Heb ik mijn waterdoel gehaald?", .tracker),
        ("Kan ik vanavond nog ergens een uurtje studeren kwijt?", .freeTime), ("Run me through my Friday", .agenda),
    ])
    func findsMoreGoals(text: String, goal: SpokenGoal) {
        #expect(SpokenGoal(text) == goal)
    }

    @Test(arguments: [
        ("No, on Friday instead", SpokenGoal.Response.change), ("Maak er 16:00 van", .change), ("Can you make it 45 minutes?", .change),
        ("Liever morgenochtend", .change), ("ja graag", .yes), ("OK", .yes), ("Nee, laat maar", .no),
    ])
    func hearsAnAnswerToASuggestion(text: String, response: SpokenGoal.Response) {
        #expect(SpokenGoal.response(text) == response)
    }

    @Test(arguments: ["Dentist tomorrow 14:00", "What do I have on Friday?", "Thanks!", "Plan yoga on Friday instead", "Every Friday"])
    func hearsNoAnswerInSomethingElse(text: String) {
        #expect(SpokenGoal.response(text) == nil)
    }

    @Test(arguments: [
        "What should I reschedule?", "My day is quite packed", "Wat zou ik kunnen verzetten?", "Mijn dag zit behoorlijk vol", "Today is really busy",
        "Is there anything that could go to another day?", "I need some breathing space today", "Waar kan ik vandaag ruimte winnen?",
        "There's way too much going on today", "Ik loop vandaag helemaal vast in mijn planning", "Which of my tasks isn't urgent?",
        "Welke taken kan ik beter verplaatsen?", "What can I move to another day?", "My week is packed",
    ])
    func hearsThatADayIsFull(text: String) {
        #expect(SpokenGoal(text) == .makeRoom)
    }

    @Test(arguments: ["Is Thursday busy?", "My day is not that full", "What time should I move the gym?", "Fill the car today", "Buy a full pack of paper tomorrow"])
    func hearsNoFullDay(text: String) {
        #expect(SpokenGoal(text) != .makeRoom)
    }

    @Test func hearsWhenSomethingIsDone() {
        #expect(SpokenGoal.soundsDone("I bought the birthday card"))
        #expect(SpokenGoal.soundsDone("I just called the bank"))
        #expect(!SpokenGoal.soundsDone("I need to call the bank"))
        #expect(!SpokenGoal.soundsDone("Did I call the bank?"))
    }

    @Test(arguments: ["Dentist tomorrow 14:00", "Thanks!", "Water the plants", "Ik heb vrijdag een feest gepland", "Ik heb morgen een gesprek", "Buy a bottle of wine"])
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

    @Test func tellsOnlyAboutThePartThatWasNamed() {
        let evening = TimeSpan(start: 1080, end: 1380), morning = TimeSpan(start: 480, end: 720)
        #expect(answers(isDutch: true).overview([gym], showsFreeTime: false, length: nil, part: evening)
            == "Morgen tussen 18:00 en 23:00 heb je:\n• 18:00  Gym")
        #expect(answers(isDutch: false).overview([gym], showsFreeTime: true, length: nil, part: morning)
            == "Yes, tomorrow between 08:00 and 12:00 is completely free.")
    }

    @Test func countsWhatIsLeftAndWhatIsDone() {
        let entries = [("Run", true), ("Groceries", false), ("Read", false)].enumerated().map { index, item in
            PlannerSnapshot.Entry(source: .task(UUID()), title: item.0, day: today, start: 1000 + index * 60, duration: 30, isDone: item.1)
        }
        let day = PlannerSnapshot.Day(day: today, wake: 420, bedtime: 1380, entries: entries)
        #expect(answers(isDutch: false).left(on: day) == "You have 2 tasks left today:\n• 17:40  Groceries\n• 18:40  Read")
        #expect(answers(isDutch: true).left(on: empty) == "Je hebt woensdag 30 december geen open taken meer.")
        let state = PlannerSnapshot(now: WallTime(day: today, minute: 605), selected: today, days: [day])
        #expect(answers(isDutch: false).wasDone("Did I go running this morning?", in: state) == "Yes, \u{201C}Run\u{201D} is ticked off.")
        #expect(answers(isDutch: true).wasDone("Heb ik Groceries gedaan?", in: state) == "Nog niet, \u{201C}Groceries\u{201D} staat nog open.")
        #expect(answers(isDutch: false).wasDone("Did I call mom?", in: state) == nil)
    }

    @Test func explainsAFullDayAndADeadline() {
        let groceries = UUID()
        let full = PlannerSnapshot.Day(day: tomorrow, wake: 420, bedtime: 1380, entries: [
            PlannerSnapshot.Entry(source: .task(UUID()), title: "Proposal", day: tomorrow, start: 600, duration: 90, isImportant: true),
            PlannerSnapshot.Entry(source: .task(groceries), title: "Groceries", day: tomorrow, start: 1000, duration: 45),
        ])
        let move = AssistantProposal(change: .move(groceries, from: tomorrow), title: "Groceries", emoji: "🛒", day: today.adding(days: 3), start: 1000, duration: 45)
        #expect(answers(isDutch: false).makeRoom(on: full, proposals: [move])
            == "You have 2 things left tomorrow, 2 hours 15 min in total.\nI would keep \u{201C}Proposal\u{201D}, because that is important.\nThis can best wait. Shall I move it?")
        #expect(answers(isDutch: true).makeRoom(on: empty, proposals: []).hasPrefix("Er staat woensdag 30 december niets meer"))
        let gift = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Gift", emoji: "🎁", day: today.adding(days: 3), start: 600, duration: 30, deadline: today.adding(days: 5), payday: tomorrow)
        #expect(answers(isDutch: false).reason(for: gift)
            == "Wednesday 30 December you have time for it, after you get paid tomorrow. That leaves 2 days to spare.")
        #expect(answers(isDutch: false).reason(for: move) == nil)
    }

    @Test func answersGreetings() {
        #expect(ReadyAnswers.smallTalk("Welterusten!") == "Welterusten, slaap lekker!")
        #expect(ReadyAnswers.smallTalk("Oké") == "Oké!")
        #expect(ReadyAnswers.smallTalk("Thanks for moving the gym") == nil)
    }

    @Test func tellsWhatIsNext() {
        let state = PlannerSnapshot(now: WallTime(day: today, minute: 605), selected: today, days: [empty, gym])
        #expect(answers(isDutch: false).next(in: state) == "Tomorrow:\n• 18:00  Gym")
    }

    @Test func findsTheQuietestDay() {
        #expect(answers(isDutch: false).compare([gym, empty], quietest: true) == "You have nothing planned yet on:\n• Wednesday 30 December")
        #expect(answers(isDutch: true).compare([gym, empty], quietest: false) == "Morgen is de drukste van de komende 7 dagen:\n• 18:00  Gym")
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
            == "Not yet. Today: 4200 steps, of your goal of 10000. 5800 to go.\nAverage this week: 7300 a day.")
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
        #expect(SpokenGoal.isAboutPlanner("What should I wear to a job interview?", titles: ["Gym"]) == false)
        #expect(SpokenGoal.isAboutPlanner("Did I forget anything?", titles: ["Gym"]) == nil)
    }
}

struct AssistantMemoryTests {
    private let haircut = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: tomorrow, start: 840, duration: 45)

    @Test func knowsWhatItIs() {
        var memory = AssistantMemory()
        #expect(memory.followUp("Move it to Friday", pending: [], isAnswering: false) == nil)
        memory.talkedAbout(["Haircut"])
        #expect(memory.followUp("Move it to Friday", pending: [], isAnswering: false) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("Toch liever vrijdag", pending: [], isAnswering: false) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("Make it an hour later", pending: [], isAnswering: false) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("Verwijder die maar", pending: [], isAnswering: false) == .change(.deleteTask, ["Haircut"]))
        #expect(memory.followUp("Done!", pending: [], isAnswering: false) == .change(.finishTask, ["Haircut"]))
        #expect(memory.followUp("Never mind, take it off", pending: [], isAnswering: false) == .change(.deleteTask, ["Haircut"]))
        #expect(memory.followUp("Make it a bit later", pending: [], isAnswering: false) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("Is that in the morning or the afternoon?", pending: [], isAnswering: false) == .time("Haircut"))
        #expect(memory.followUp("Is it possible on Friday?", pending: [], isAnswering: false) != .time("Haircut"))
        #expect(memory.followUp("Laat die maar vervallen", pending: [], isAnswering: false) == .change(.deleteTask, ["Haircut"]))
        #expect(memory.followUp("Push that one back a week", pending: [], isAnswering: false) == .change(.moveTask, ["Haircut"]))
        #expect(SpokenTime("Push that one back a week", today: today).dayShift == 7)
        #expect(SpokenTime("Renew my gym membership, deadline 1 May", today: today).deadline == DayKey(year: 2027, month: 5, day: 1))
        #expect(memory.followUp("How long does it last?", pending: [], isAnswering: false) == .time("Haircut"))
        #expect(memory.followUp("Actually, get rid of it", pending: [], isAnswering: false) == .change(.deleteTask, ["Haircut"]))
        #expect(memory.followUp("I already did that one", pending: [], isAnswering: false) == .change(.finishTask, ["Haircut"]))
        #expect(memory.followUp("Hoe laat was dat ook alweer?", pending: [], isAnswering: false) == .time("Haircut"))
        #expect(memory.followUp("When is it?", pending: [], isAnswering: false) == .time("Haircut"))
        #expect(memory.followUp("Move the gym to Friday", pending: [], isAnswering: false) == nil)
        #expect(memory.followUp("Thanks!", pending: [], isAnswering: false) == nil)
        #expect(memory.followUp("Delete the piano lesson", pending: [], isAnswering: false) == nil)
    }

    @Test func goesOnWithAChat() {
        var memory = AssistantMemory()
        #expect(!memory.continuesChat("Why is that?"))
        memory.chatted()
        for text in ["Why is that?", "Give me another one", "Can you say that shorter?", "Kun je dat uitleggen?"] { #expect(memory.continuesChat(text)) }
        #expect(!memory.continuesChat("Dentist tomorrow 14:00"))
        #expect(!memory.continuesChat("Call the bank"))
        memory.talkedAbout(["Gym"])
        #expect(!memory.continuesChat("Why is that?"))
    }

    @Test func answersSuggestions() {
        var memory = AssistantMemory()
        memory.talkedAbout(["Haircut"])
        #expect(memory.followUp("yes", pending: [haircut], isAnswering: true) == .accept)
        #expect(memory.followUp("yes", pending: [haircut], isAnswering: false) == nil)
        #expect(memory.followUp("Delete it", pending: [haircut], isAnswering: false) == .dismiss)
        #expect(memory.followUp("when I get paid", pending: [haircut], isAnswering: true) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("before 4 feb", pending: [haircut], isAnswering: true) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("Another day", pending: [haircut], isAnswering: true) == .change(.moveTask, ["Haircut"]))
    }

    @Test func picksFromAList() {
        var memory = AssistantMemory()
        memory.showed(.agenda, titles: ["Client call", "Gym"])
        #expect(memory.followUp("And Friday?", pending: [], isAnswering: false) == .again(.agenda))
        #expect(memory.followUp("En overmorgen?", pending: [], isAnswering: false) == .again(.agenda))
        #expect(memory.followUp("Delete it", pending: [], isAnswering: false) == nil)
        #expect(memory.followUp("Delete the second one", pending: [], isAnswering: false) == .change(.deleteTask, ["Gym"]))
        #expect(memory.followUp("Verplaats de eerste naar vrijdag", pending: [], isAnswering: false) == .change(.moveTask, ["Client call"]))
        memory.showed(.makeRoom, titles: ["Haircut"])
        #expect(memory.followUp("Liever op vrijdag", pending: [haircut], isAnswering: true) == .change(.moveTask, ["Haircut"]))
        #expect(memory.followUp("And Friday?", pending: [haircut], isAnswering: true) == .again(.makeRoom))
        memory.talkedAbout(["Client call", "Gym"])
        #expect(memory.followUp("Move them to Friday", pending: [], isAnswering: false) == .change(.moveTask, ["Client call", "Gym"]))
    }

    @Test(arguments: [("the 25th", "2027-01-25"), ("I get paid on the 25th", "2027-01-25"), ("25", "2027-01-25"), ("elke 25e", "2027-01-25"), ("Vrijdag", "2027-01-01"), ("28 januari", "2027-01-28")])
    func hearsAPayday(text: String, day: String) {
        #expect(AssistantMemory.payday(in: text, today: today)?.string == day)
    }

    @Test(arguments: ["Dentist on Friday", "I don't know", "What do I have on Friday?"])
    func hearsNoPayday(text: String) {
        #expect(AssistantMemory.payday(in: text, today: today) == nil)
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
        #expect(moved("Can the gym be a day later?")?.day == tomorrow.adding(days: 1))
        #expect(moved("Can the gym be a day later?")?.start == 540)
        #expect(make(AssistantRequest(kind: .moveTask, title: "Gym"), question: "Move the gym").problems == [.needsTime("Gym")])
    }

    @Test func movesAProposalThatWasNotAcceptedYet() {
        let earlier = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: tomorrow, start: 840, duration: 45)
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.add([AssistantRequest(kind: .moveTask, title: "Haircut")], question: "Make it an hour later", defaultDuration: 30, pending: [earlier])
        #expect(maker.proposals.map(\.start) == [900])
        #expect(maker.proposals.first?.change == earlier.change)
    }

    @Test func changesAProposalTheWayItWasSaid() {
        let earlier = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: tomorrow, start: 840, duration: 45)
        func changed(_ question: String, _ proposal: AssistantProposal) -> AssistantProposal? {
            var maker = ProposalMaker(snapshot: snapshot(), load: day)
            maker.add([AssistantRequest(kind: .moveTask, title: "Haircut")], question: question, defaultDuration: 30, pending: [proposal])
            return maker.proposals.first
        }
        #expect(changed("No, on Friday instead", earlier)?.day?.string == "2027-01-01")
        #expect(changed("No, on Friday instead", earlier)?.start == 840)
        #expect(changed("Maak er 16:00 van", earlier)?.start == 960)
        #expect(changed("Make it 60 minutes", earlier)?.duration == 60)
        #expect(changed("Make it 60 minutes", earlier)?.start == 840)
        let reminder = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: nil, start: nil, duration: 45)
        #expect(changed("Doe maar morgen", reminder)?.day == tomorrow)
    }

    @Test func plansOneThingOnSeveralDays() {
        let gym = make(AssistantRequest(kind: .addTask, title: "Swim", minutes: 45), question: "Swim on Tuesday and Thursday at 7am").proposals
        #expect(gym.map { $0.day?.string } == ["2026-12-29", "2026-12-31"])
        #expect(gym.map(\.start) == [420, 420])
        let run = make(AssistantRequest(kind: .addTask, title: "run", minutes: 30), question: "I want to start running, can you put it in my week?").proposals
        #expect(run.map(\.day) == [1, 3, 5].map { today.adding(days: $0) })
        #expect(run.first?.title == "Run")
    }

    @Test func gettingUpIsInTheMorning() {
        let made = make(AssistantRequest(kind: .addTask, title: "Opstaan", minutes: 30), question: "Elke werkdag om 7 uur opstaan").proposals
        #expect(made.first?.start == 420)
        let meditation = make(AssistantRequest(kind: .addTask, title: "Meditation"), question: "Meditate at 8:00").proposals
        #expect(meditation.first?.start == 480)
        #expect(meditation.first?.day == tomorrow)
        let work = make(AssistantRequest(kind: .addTask, title: "Deep work", minutes: 120), question: "Block two hours for deep work on Wednesday morning").proposals
        #expect(work.first?.duration == 120)
        let dentist = make(AssistantRequest(kind: .addTask, title: "Dentist", minutes: 120), question: "Add dentist tomorrow at 10").proposals
        #expect(dentist.first?.duration == 30)
        #expect(work.first?.start == 480)
    }

    @Test func readsEverydayEnglish() {
        func isGoal(_ text: String, _ goal: SpokenGoal) -> Bool { SpokenGoal(text) == goal }
        #expect(isGoal("I won't have the energy for groceries tonight, can we do that tomorrow?", .move))
        #expect(isGoal("The invoice has been paid", .finish))
        #expect(!isGoal("The meeting has been moved", .finish))
        #expect(isGoal("The party has been cancelled", .delete))
        #expect(isGoal("Turns out I can't go to the gym tomorrow", .delete))
        #expect(isGoal("Have I walked enough today?", .tracker))
        #expect(SpokenGoal.isAboutPlanner("What should I cook tonight with chicken and rice?", titles: ["Gym"]) == false)
        #expect(SpokenGoal.isAboutPlanner("What should I do tonight?", titles: ["Gym"]) == true)
        let walk = make(AssistantRequest(kind: .addTask, title: "Quick walk", time: "11:30"), question: "Squeeze in a quick walk after lunch").proposals
        #expect(walk.first?.start == 780)
    }

    @Test func aBirthdayLastsAllDayAndComesBack() {
        let made = make(AssistantRequest(kind: .addTask, title: "Birthday card"), question: "Mam jarig 22 maart").proposals
        #expect(made.map(\.title) == ["Mam jarig"])
        #expect(made.first?.change == .add(steps: [], repeats: .yearly))
        #expect(made.first?.start == nil)
        #expect(made.first?.day?.string == "2027-03-22")
        #expect(!SpokenGoal.isBirthday("Buy a birthday card on Friday"))
    }

    @Test func aHabitStartsTomorrowWhenItsTimeHasPassed() {
        let made = make(AssistantRequest(kind: .addTask, title: "Take vitamins", time: "08:00"), question: "Take vitamins each morning").proposals
        #expect(made.first?.day == tomorrow)
        #expect(make(AssistantRequest(kind: .addTask, title: "Movie night"), question: "Movie night tomorrow at 20:15").proposals.first?.duration == 120)
        #expect(make(AssistantRequest(kind: .addTask, title: "Call plumber", time: "15:00"), question: "Call the plumber asap").proposals.first?.start == 615)
    }

    @Test func plansRightBeforeBed() {
        let made = make(AssistantRequest(kind: .addTask, title: "Lezen", time: "20:00", minutes: 15), question: "Plan een half uur lezen voor het slapengaan").proposals
        #expect(made.map(\.start) == [1350])
        #expect(made.first?.day == today)
    }

    @Test func plansBeforeADeadlineOnAQuietDay() {
        func made(_ question: String, payday: DayKey? = nil, kind: AssistantRequest.Kind = .addReminder) -> ProposalMaker {
            var state = snapshot()
            state.payday = payday
            var maker = ProposalMaker(snapshot: state) { key in
                // Everything is full but 26 and 30 January.
                if key.month == 1, ![26, 30].contains(key.day) {
                    return PlannerSnapshot.Day(day: key, wake: 420, bedtime: 1380, entries: [Entry(source: .event, title: "Work", day: key, start: 540, duration: 480)])
                }
                return self.day(key)
            }
            maker.add([AssistantRequest(kind: kind, title: "Buy a present")], question: question, defaultDuration: 30)
            return maker
        }
        let present = made("Remind me to buy a present before 4 feb").proposals
        #expect(present.map { $0.day?.string } == ["2027-01-26"])
        #expect(present.first?.start == 600)
        #expect(present.first?.deadline?.string == "2027-02-03")
        let paid = "I need to buy a present before 4 feb when I get loan"
        #expect(made(paid).problems == [.needsPayday])
        #expect(made(paid, payday: DayKey(year: 2027, month: 1, day: 28)).proposals.map { $0.day?.string } == ["2027-01-30"])
        let late = made(paid, payday: DayKey(year: 2027, month: 2, day: 20))
        #expect(late.problems == [.paydayTooLate(DayKey(year: 2027, month: 2, day: 20))])
        #expect(late.proposals.count == 1)
    }

    @Test func findsAnotherDayForASuggestion() {
        let deadline = today.adding(days: 3)
        let earlier = AssistantProposal(change: .add(steps: [], repeats: nil), title: "Gift", emoji: "🎁", day: today, start: 900, duration: 30, deadline: deadline)
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.add([AssistantRequest(kind: .moveTask, title: "Gift")], question: "Another day please", defaultDuration: 30, pending: [earlier])
        #expect(maker.proposals.first.map { $0.day != today && ($0.day ?? today) <= deadline } == true)
        #expect(maker.proposals.first?.deadline == deadline)
    }

    @Test func finishesBeforeANamedTime() {
        let made = make(AssistantRequest(kind: .addTask, title: "Call the bank"), question: "Call the bank tomorrow before 11am").proposals
        #expect(made.map(\.start) == [600])
        #expect(made.map(\.day) == [tomorrow])
    }

    @Test func plansADeadlineWithoutAModel() {
        var maker = ProposalMaker(snapshot: snapshot(), load: day)
        maker.addTyped("I need to buy a present before 4 feb", defaultDuration: 30)
        #expect(maker.proposals.first?.title == "Buy a present")
        #expect(maker.proposals.first?.day.map { $0 < DayKey(year: 2027, month: 2, day: 3) } == true)
    }

    @Test func movesOnlyWhatCanWait() {
        let chores = UUID()
        let busy = PlannerSnapshot.Day(day: today, wake: 420, bedtime: 1380, entries: [
            Entry(source: .task(chores), title: "Chores", day: today, start: 540 + 180, duration: 60),
            Entry(source: .task(UUID()), title: "Taxes", day: today, start: 900, duration: 60, isImportant: true),
            Entry(source: .event, title: "Party", day: today, start: 1200, duration: 60),
            Entry(source: .task(UUID()), title: "Run", day: today, start: 430, duration: 30),
        ])
        var maker = ProposalMaker(snapshot: snapshot()) { $0 == today ? busy : self.day($0) }
        maker.makeRoom(on: today)
        #expect(maker.proposals.map(\.change) == [.move(chores, from: today)])
        // Tomorrow already has two hours, and the day after nothing.
        #expect(maker.proposals.first?.day == today.adding(days: 2))
        #expect(maker.proposals.first?.start == 720)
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

    @Test func usesThePersonsOwnLengthInsteadOfAGuess() {
        let made = make(
            AssistantRequest(kind: .addTask, title: "Study", minutes: 120), AssistantRequest(kind: .addTask, title: "Laundry", minutes: 90),
            AssistantRequest(kind: .addTask, title: "Cook", minutes: 180), question: "I need to study, do laundry and cook tonight"
        ).proposals
        #expect(made.map(\.start) == [1080, 1110, 1140])
    }

    @Test(arguments: [("⚠️", "📝"), ("⚠", "📝"), ("", "📝"), ("🚗🔧", "🚗")])
    func choosesOneCalmEmoji(from: String, to: String) {
        #expect(make(AssistantRequest(kind: .addTask, title: "Garage", emoji: from)).proposals.first?.emoji == to)
    }

    @Test func neverPlansTwoIdeasAtOnce() {
        let late = PlannerSnapshot(now: WallTime(day: today, minute: 1220), selected: today, days: [day(today)])
        var maker = ProposalMaker(snapshot: late, load: day)
        let requests = ["Study", "Laundry", "Cook", "Read"].map { AssistantRequest(kind: .addTask, title: $0, minutes: 60) }
        maker.add(requests, question: "I need to study, do laundry, cook and read tonight", defaultDuration: 60)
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

    @Test func plansTomorrowWhenTodayIsFull() {
        let late = PlannerSnapshot(now: WallTime(day: today, minute: 1370), selected: today, days: [day(today), day(tomorrow)])
        var maker = ProposalMaker(snapshot: late, load: day)
        #expect(maker.planSoon(snapshot().reminders, on: today, limit: 5) == tomorrow)
        #expect(maker.proposals.map(\.day) == [tomorrow])
        func added(_ question: String) -> ProposalMaker {
            var maker = ProposalMaker(snapshot: late, load: day)
            maker.add([AssistantRequest(kind: .addTask, title: "Read", minutes: 30)], question: question, defaultDuration: 30)
            return maker
        }
        #expect(added("I want to read").proposals.map(\.day) == [tomorrow])
        #expect(added("I want to read today").problems == [.noRoom("Read")])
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

struct DayIdeasTests {
    private typealias Entry = PlannerSnapshot.Entry

    private func snapshot(minute: Int, today entries: [Entry] = [], missed: [Entry] = [], reminders: [Entry] = []) -> PlannerSnapshot {
        PlannerSnapshot(
            now: WallTime(day: today, minute: minute), selected: today,
            days: (0..<7).map { offset in
                PlannerSnapshot.Day(day: today.adding(days: offset), wake: 420, bedtime: 1380, entries: offset == 0 ? entries : [])
            },
            reminders: reminders, missed: missed
        )
    }

    private func task(_ title: String, day: DayKey? = nil, start: Int? = nil, duration: Int = 30, isDone: Bool = false, isImportant: Bool = false) -> Entry {
        Entry(source: .task(UUID()), title: title, day: day, start: start, duration: duration, isDone: isDone, isImportant: isImportant)
    }

    private func maker(_ snapshot: PlannerSnapshot) -> ProposalMaker {
        ProposalMaker(snapshot: snapshot) { key in snapshot.days.first { $0.day == key } ?? .init(day: key, wake: 420, bedtime: 1380, entries: []) }
    }

    @Test func staysQuietWhenTheDayIsFine() {
        #expect(snapshot(minute: 600).ideas(usual: []).isEmpty)
        #expect(snapshot(minute: 600, today: [task("Gym", day: today, start: 700)]).ideas(usual: []).isEmpty)
    }

    @Test func offersWhatHelps() {
        #expect(snapshot(minute: 600, missed: [task("Report", day: today.adding(days: -1), start: 600)], reminders: [task("Milk")])
            .ideas(usual: []).map(\.kind) == [.planToday(missed: 1, reminders: 1)])
        #expect(snapshot(minute: 1200, reminders: [task("Milk")]).ideas(usual: []).map(\.kind) == [.prepareTomorrow(open: 1)])
        let packed = [task("Report", day: today, start: 615, duration: 400), task("Cleaning", day: today, start: 1020, duration: 340)]
        #expect(snapshot(minute: 600, today: packed).ideas(usual: []).map(\.kind) == [.makeRoom])
        #expect(snapshot(minute: 600).ideas(usual: [task("Groceries")]).map(\.kind) == [.usual(["Groceries"])])
    }

    @Test func knowsWhatSomeoneOftenDoes() {
        func past(_ title: String, _ daysAgo: [Int], start: Int? = nil, isDone: Bool = true) -> [Entry] {
            daysAgo.map { task(title, day: today.adding(days: -$0), start: start, isDone: isDone) }
        }
        var history = past("Groceries", [7, 14, 28], start: 660)
        history += past("Swimming", [7, 14])
        history += past("Laundry", [6, 13, 20])
        history += past("Painting", [7, 14, 21], isDone: false)
        let usual = PlannerSnapshot.usual(in: history, on: today, planned: [])
        #expect(usual.map(\.title) == ["Groceries"])
        #expect(usual.first?.start == 660)
        #expect(PlannerSnapshot.usual(in: history, on: today, planned: ["groceries"]).isEmpty)
    }

    @Test func plansTheDayWithPauses() {
        let state = snapshot(
            minute: 600, today: [task("Lunch", day: today, start: 720, duration: 60)],
            missed: [task("Report", day: today.adding(days: -1), start: 540, duration: 60)],
            reminders: [task("Milk"), task("Taxes", isImportant: true)]
        )
        var made = maker(state)
        #expect(made.planDay(today) == today)
        #expect(made.proposals.map(\.title) == ["Taxes", "Report", "Milk"])
        #expect(made.proposals.map(\.start) == [615, 655, 780])
        #expect(made.proposals.allSatisfy { $0.overlaps == nil })
        let text = ReadyAnswers(now: state.now, isDutch: false) { "\($0)" }.plan(for: state.days[0], proposals: made.proposals)
        #expect(text.hasPrefix("This is how today could look:\n• 615  Taxes (new)\n• 655  Report (new)\n• 720  Lunch\n• 780  Milk (new)"))
    }

    @Test func solvesAClash() {
        let entries = [
            Entry(source: .event, title: "Dentist", day: today, start: 700, duration: 60),
            task("Gym", day: today, start: 720, duration: 60),
        ]
        var sameDay = maker(snapshot(minute: 600, today: entries))
        sameDay.solveClash(on: today, titles: ["Dentist", "Gym"], freeStarts: ["Gym": 765, "Dentist": 780])
        #expect(sameDay.proposals.map(\.title) == ["Gym"])
        #expect(sameDay.proposals.first?.start == 765)
        var otherDay = maker(snapshot(minute: 600, today: entries))
        otherDay.solveClash(on: today, titles: ["Dentist", "Gym"], freeStarts: [:])
        #expect(otherDay.proposals.first?.day == tomorrow)
        #expect(otherDay.proposals.first?.start == 720)
        var fixed = maker(snapshot(minute: 600, today: [entries[0]]))
        fixed.solveClash(on: today, titles: ["Dentist", "Work"], freeStarts: ["Dentist": 780])
        #expect(fixed.proposals.isEmpty)
    }

    @Test func plansTomorrowWhenTodayIsOver() {
        var made = maker(snapshot(minute: 1350, reminders: [task("Milk")]))
        #expect(made.planDay(today) == tomorrow)
        #expect(made.proposals.first?.start == 540)
    }
}
