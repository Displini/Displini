import DispliniKit
import Foundation

// Asks the language model questions about a made-up planner, and checks what it proposes.
// Usage: swift run AssistantCheck [times] [new | fresh]

typealias Entry = PlannerSnapshot.Entry

/// A Monday, at 9:10.
let today = DayKey(year: 2027, month: 3, day: 8)
let now = WallTime(day: today, minute: 550)

func task(_ title: String, _ emoji: String, _ day: DayKey?, _ start: Int?, _ duration: Int, done: Bool = false, important: Bool = false) -> Entry {
    Entry(source: .task(UUID()), title: title, emoji: emoji, day: day, start: start, duration: duration, isDone: done, isImportant: important)
}
func event(_ title: String, _ day: DayKey, _ start: Int, _ duration: Int) -> Entry {
    Entry(source: .event, title: title, day: day, start: start, duration: duration)
}

let planned: [Int: [Entry]] = [
    0: [
        task("Morning run", "🏃", today, 450, 30, done: true), event("Team standup", today, 570, 30),
        task("Write proposal", "📝", today, 600, 90, important: true), task("Groceries", "🛒", today, 1020, 45),
    ],
    1: [task("Gym", "🏋️", today.adding(days: 1), 1080, 60), event("Client call", today.adding(days: 1), 660, 60)],
    3: [task("Piano lesson", "🎹", today.adding(days: 3), 960, 45)],
    4: [event("Dinner with Anna", today.adding(days: 4), 1140, 120)],
]
let dentist = task("Dentist", "🦷", today.adding(days: 23), 630, 30)

@MainActor func day(_ key: DayKey) -> PlannerSnapshot.Day {
    PlannerSnapshot.Day(day: key, wake: 420, bedtime: 1380, entries: planned[key.ordinal - today.ordinal] ?? [])
}

@MainActor func snapshot(for question: String) -> PlannerSnapshot {
    let words = PlannerSnapshot.searchWords(in: question)
    return PlannerSnapshot(
        now: now, selected: today, days: (0..<7).map { day(today.adding(days: $0)) },
        reminders: [task("Call the bank", "🏦", nil, nil, 15, important: true), task("Buy birthday card", "🎂", nil, nil, 20)],
        missed: [task("Pay invoice", "💶", today.adding(days: -3), 600, 15)],
        found: PlannerSnapshot.matches(dentist.title, words: words) ? [dentist] : [],
        facts: [
            "Tasks in the last 7 days: 14 of 20 done", "Water: 500 ml today, goal 2000 ml, average 1400 ml a day this week",
            "Steps: 4200 today, goal 10000, average 7300 steps a day this week",
            "Sleep plan today: up at 07:00, to bed at 23:00",
        ]
    )
}

@MainActor func ready(_ question: String) -> ReadyAnswers {
    ReadyAnswers(now: now, isDutch: OnDeviceModel.isDutch(question)) { String(format: "%02d:%02d", $0 / 60, $0 % 60) }
}

let week: ReadyAnswers.Week = {
    var week = ReadyAnswers.Week()
    (week.planned, week.done) = (20, 14)
    week.steps = .init(average: 7300, goal: 10000, today: 4200)
    week.water = .init(average: 1400, goal: 2000, today: 500)
    return week
}()

struct Check {
    let question: String
    var history: [String] = []
    var pending: [AssistantProposal] = []
    /// What was talked about before.
    var memory = AssistantMemory()
    /// Words of which the answer needs at least one.
    var says: [String] = []
    /// What the proposals must look like, or nil when it doesn't matter.
    var proposes: (([AssistantProposal]) -> Bool)?
}

func none(_ made: [AssistantProposal]) -> Bool { made.isEmpty }
func one(_ made: [AssistantProposal], _ test: (AssistantProposal) -> Bool) -> Bool { made.count == 1 && test(made[0]) }
func isAdd(_ proposal: AssistantProposal) -> Bool { if case .add = proposal.change { true } else { false } }
func isMove(_ proposal: AssistantProposal) -> Bool { if case .move = proposal.change { true } else { false } }
func repeats(_ proposal: AssistantProposal) -> RepeatRule? { if case .add(_, let rule) = proposal.change { rule } else { nil } }

let checks = [
    Check(question: "What do I have tomorrow?", says: ["gym", "client"], proposes: none),
    Check(question: "Wat staat er morgen op de planning?", says: ["gym", "client"], proposes: none),
    Check(question: "When is my dentist appointment?", says: ["31", "10:30"], proposes: none),
    Check(question: "Do I have time for a two hour walk on Wednesday?", says: ["yes", "free", "time"]),
    Check(question: "How much water did I drink today?", says: ["500"], proposes: none),
    Check(question: "How was my week?", says: ["14", "7300", "7,300", "1400", "1,400"], proposes: none),
    Check(question: "Hoe was mijn week?", says: ["14", "7300", "7.300", "1400", "1.400"], proposes: none),
    Check(question: "Give me a tip to sleep better", says: ["bed", "sleep", "screen", "caffeine"], proposes: none),
    Check(question: "What is the capital of Australia?", says: ["canberra"], proposes: none),
    Check(question: "Thanks!", proposes: none),
    Check(question: "Plan a haircut tomorrow at 3pm", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 1) && $0.start == 900 } }),
    Check(question: "Zet vrijdag om 10 uur een afspraak met de garage in mijn planning",
          proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 4) && $0.start == 600 } }),
    Check(question: "Remind me to renew my passport", proposes: { one($0) { isAdd($0) && $0.day == nil } }),
    Check(question: "Move the gym to Wednesday", proposes: { one($0) { isMove($0) && $0.day == today.adding(days: 2) && $0.start == 1080 } }),
    Check(question: "Verplaats boodschappen naar morgen", proposes: { one($0) { isMove($0) && $0.title == "Groceries" && $0.day == today.adding(days: 1) } }),
    Check(question: "Can you do the groceries an hour later?", proposes: { one($0) { isMove($0) && $0.day == today && $0.start == 1080 } }),
    Check(question: "I finished the proposal", proposes: { one($0) { if case .finish = $0.change { $0.title == "Write proposal" } else { false } } }),
    Check(question: "Delete the piano lesson", proposes: { one($0) { $0.title == "Piano lesson" && !isMove($0) && !isAdd($0) } }),
    Check(question: "Ik heb net twee glazen water gedronken", proposes: { one($0) { $0.change == .water(ml: 500) } }),
    Check(question: "Add 10 minutes of meditation every day at 8:00", proposes: { one($0) { repeats($0) == .daily && $0.start == 480 && $0.duration == 10 } }),
    Check(question: "Help me plan my day", proposes: { made in made.contains { $0.title == "Call the bank" } && made.allSatisfy { $0.overlaps == nil } }),
    Check(question: "Break down cleaning the garage into steps and plan it on Saturday", proposes: { made in
        made.contains { if case .add(let steps, _) = $0.change { steps.count >= 2 && $0.day == today.adding(days: 5) } else { false } }
    }),
    Check(question: "Move the client call to Thursday", proposes: none),
    Check(question: "Make it an hour later", history: [
        "Person: Plan a haircut tomorrow at 14:00", "You: Shall I plan this? [suggested: Haircut 2027-03-09 14:00, not accepted yet]",
    ], pending: [
        AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: today.adding(days: 1), start: 840, duration: 45),
    ], proposes: { one($0) { $0.title == "Haircut" && $0.start == 900 && $0.day == today.adding(days: 1) } }),
    // Not in the examples of the prompt, to see whether it also works for other words.
    Check(question: "I need to study, do laundry and cook tonight", proposes: { $0.count == 3 && $0.allSatisfy { $0.day == today && ($0.start ?? 0) >= 1080 } }),
    Check(question: "Schrap de pianoles maar", proposes: { one($0) { $0.title == "Piano lesson" && !isMove($0) && !isAdd($0) } }),
    Check(question: "Is Thursday busy?", says: ["piano"], proposes: none),
    Check(question: "What should I do first today?", says: ["proposal"], proposes: none),
    Check(question: "Wanneer heb ik vrijdag tijd?", says: ["19:00", "21:00"], proposes: none),
    Check(question: "Ik ben klaar met de boodschappen", proposes: { one($0) { if case .finish = $0.change { $0.title == "Groceries" } else { false } } }),
    Check(question: "Coffee with Tom next week Tuesday 10am", proposes: { one($0) { isAdd($0) && $0.start == 600 && $0.day == today.adding(days: 8) } }),
    Check(question: "Vergeet niet de planten water te geven", proposes: { one($0) { isAdd($0) } }),
    Check(question: "Ik voel me gestrest, heb je een tip?", proposes: none),
    Check(question: "Hoeveel stappen heb ik vandaag gezet?", says: ["4200", "4.200"], proposes: none),
    Check(question: "What's the difference between a virus and a bacterium?", says: ["cell", "living"], proposes: none),
    Check(question: "Cancel my yoga class", proposes: none),
    Check(question: "Ik heb de badkamer schoongemaakt", proposes: none),
    Check(question: "Afspraak kapper volgende week dinsdag 11:00", proposes: { one($0) { $0.start == 660 && $0.day == today.adding(days: 8) } }),
    Check(question: "Plan an evening walk every day", proposes: { one($0) { repeats($0) == .daily && ($0.start ?? 0) >= 1080 } }),
    Check(question: "Who wrote Romeo and Juliet?", says: ["shakespeare"], proposes: none),
    Check(question: "Hoe kook ik een ei?", says: ["minuten", "water"], proposes: none),
    Check(question: "How can I focus better at work?", proposes: none),
    Check(question: "What time is my piano lesson?", says: ["16:00", "4:00"], proposes: none),
    Check(question: "Met wie eet ik vrijdag?", says: ["Anna"], proposes: none),
    Check(question: "Do I still have something important to do?", says: ["proposal", "bank"], proposes: none),
    Check(question: "Have I reached my step goal?", says: ["4200", "4,200", "10000", "10,000"], proposes: none),
    Check(question: "Ik heb de was opgevouwen", proposes: none),
    Check(question: "I bought the birthday card", proposes: { one($0) { if case .finish = $0.change { $0.title == "Buy birthday card" } else { false } } }),
    Check(question: "Wat is een gezond ontbijt?", proposes: none),
    Check(question: "Can you move my run to tonight?", proposes: none),
]

/// Written after the assistant was finished with the list above, to see how it does with words it was not made for.
let newChecks = [
    Check(question: "whats on for tmrw", proposes: none),
    Check(question: "Heb ik morgenavond al iets?", says: ["gym"], proposes: none),
    Check(question: "Anything on Friday night?", says: ["Anna"], proposes: none),
    Check(question: "How many tasks are left today?", says: ["proposal", "2", "two"], proposes: none),
    Check(question: "Hoe laat moet ik morgen sporten?", says: ["18:00", "6"], proposes: none),
    Check(question: "Am I free on Saturday afternoon?", says: ["free", "yes", "time"], proposes: none),
    Check(question: "Which day this week is the quietest?", proposes: none),
    Check(question: "Did I go running this morning?", says: ["yes", "run"], proposes: none),
    Check(question: "Dinner with my parents on Sunday at 6", proposes: { one($0) { isAdd($0) && $0.start == 1080 && $0.day == today.adding(days: 6) } }),
    Check(question: "Plan een half uur lezen voor het slapengaan", proposes: { one($0) { isAdd($0) && $0.duration == 30 } }),
    Check(question: "tandarts 14 april half 3", proposes: { one($0) { isAdd($0) && $0.day?.string == "2027-04-14" && $0.start == 870 } }),
    Check(question: "Call mom at quarter past 5", proposes: { one($0) { $0.start == 1035 } }),
    Check(question: "Meeting with Lisa from 13:00 until 14:30 on Wednesday", proposes: { one($0) { $0.start == 780 && $0.duration == 90 && $0.day == today.adding(days: 2) } }),
    Check(question: "Elke zondag mijn oma bellen", proposes: { one($0) { repeats($0) == .weekly && $0.day == today.adding(days: 6) } }),
    Check(question: "Gym on Tuesday and Thursday at 7am", proposes: { $0.count == 2 && $0.allSatisfy { $0.start == 420 } }),
    Check(question: "I want to start running, can you put it in my week?", proposes: { !$0.isEmpty && $0.allSatisfy(isAdd) }),
    Check(question: "Push the proposal back to tomorrow morning", proposes: { one($0) { isMove($0) && $0.title == "Write proposal" && $0.day == today.adding(days: 1) } }),
    Check(question: "Swap the gym to 7pm", proposes: { one($0) { isMove($0) && $0.start == 1140 } }),
    Check(question: "Ik red de boodschappen vandaag niet, doe maar morgen", proposes: { one($0) { isMove($0) && $0.title == "Groceries" && $0.day == today.adding(days: 1) } }),
    Check(question: "Get rid of the gym this week", proposes: { one($0) { $0.title == "Gym" && !isMove($0) && !isAdd($0) } }),
    Check(question: "I don't need to buy a birthday card anymore", proposes: { one($0) { $0.title == "Buy birthday card" && !isAdd($0) && !isMove($0) } }),
    Check(question: "Paid the invoice!", proposes: { one($0) { if case .finish = $0.change { $0.title == "Pay invoice" } else { false } } }),
    Check(question: "Bank gebeld", proposes: { one($0) { if case .finish = $0.change { $0.title == "Call the bank" } else { false } } }),
    Check(question: "Tick off groceries", proposes: { one($0) { if case .finish = $0.change { $0.title == "Groceries" } else { false } } }),
    Check(question: "Just had a big glass of water", proposes: { one($0) { $0.change == .water(ml: 250) } }),
    Check(question: "Zet 750 ml water erbij", proposes: { one($0) { $0.change == .water(ml: 750) } }),
    Check(question: "Ben ik goed bezig met drinken?", says: ["500"], proposes: none),
    Check(question: "Schedule calling the bank for tomorrow at 9", proposes: { one($0) { $0.title == "Call the bank" && $0.start == 540 && $0.day == today.adding(days: 1) } }),
    Check(question: "What can I cook with eggs and spinach?", proposes: none),
    Check(question: "Schrijf een kort berichtje dat ik later kom", proposes: none),
    Check(question: "Translate good luck to Dutch", says: ["succes", "geluk"], proposes: none),
    Check(question: "What is 15% of 80?", says: ["12"], proposes: none),
    Check(question: "Ik ben moe, wat kan ik vandaag schrappen?", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "I have too much to do today, help", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "Who are you?", proposes: none),
    Check(question: "Wat kun je allemaal?", proposes: none),
    Check(question: "Goedemorgen!", proposes: none),
    Check(question: "ok", proposes: none),
    Check(question: "No, on Friday instead", history: [
        "Person: Plan a haircut tomorrow at 14:00", "You: Shall I plan this? [suggested: Haircut 2027-03-09 14:00, not accepted yet]",
    ], pending: [
        AssistantProposal(change: .add(steps: [], repeats: nil), title: "Haircut", emoji: "💇", day: today.adding(days: 1), start: 840, duration: 45),
    ], proposes: { one($0) { $0.title == "Haircut" && $0.start == 840 && $0.day == today.adding(days: 4) } }),
    Check(question: "Maak er 16:00 van", history: [
        "Person: Kapper morgen om 14:00", "You: Zal ik dit plannen? [suggested: Kapper 2027-03-09 14:00, not accepted yet]",
    ], pending: [
        AssistantProposal(change: .add(steps: [], repeats: nil), title: "Kapper", emoji: "💇", day: today.adding(days: 1), start: 840, duration: 45),
    ], proposes: { one($0) { $0.title == "Kapper" && $0.start == 960 && $0.day == today.adding(days: 1) } }),
]

func isFinish(_ proposal: AssistantProposal) -> Bool { if case .finish = proposal.change { true } else { false } }
func isDelete(_ proposal: AssistantProposal) -> Bool { if case .delete = proposal.change { true } else { false } }

/// A conversation about these titles.
func talk(_ titles: String...) -> AssistantMemory {
    var memory = AssistantMemory()
    memory.talkedAbout(titles)
    return memory
}
func isBefore(_ days: Int, _ proposal: AssistantProposal) -> Bool { proposal.day.map { $0 >= today && $0 < today.adding(days: days) } ?? false }

/// The later lists of unseen questions. The assistant has been improved with it since.
let laterChecks = [
    Check(question: "Got any plans for me this Thursday?", says: ["piano"], proposes: none),
    Check(question: "Wat is mijn eerstvolgende afspraak?", says: ["standup"], proposes: none),
    Check(question: "Until what time is the client call tomorrow?", says: ["12:00"], proposes: none),
    Check(question: "Can I squeeze in a nap this afternoon?", says: ["13:00", "yes", "time"], proposes: none),
    Check(question: "Zijn er nog dingen van vorige week blijven liggen?", says: ["invoice"], proposes: none),
    Check(question: "Is there anything on my calendar for the weekend?", says: ["nothing", "no", "free"], proposes: none),
    Check(question: "How long is the gym going to take?", says: ["hour", "60", "19:00"], proposes: none),
    Check(question: "Drinks with colleagues on Thursday, 8ish", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 3) && $0.start == 1200 } }),
    Check(question: "Ouderavond op school, 17 maart om kwart voor 8", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 9) && $0.start == 1185 } }),
    Check(question: "Vrijdag de auto wassen en zaterdag de tuin doen", proposes: { made in
        made.count == 2 && made.contains { $0.day == today.adding(days: 4) } && made.contains { $0.day == today.adding(days: 5) }
    }),
    Check(question: "I have to pick up the kids at 3:15 today", proposes: { one($0) { isAdd($0) && $0.day == today && $0.start == 915 } }),
    Check(question: "Block two hours for deep work on Wednesday morning", proposes: { one($0) {
        isAdd($0) && $0.day == today.adding(days: 2) && $0.duration == 120 && (420...600).contains($0.start ?? 0)
    } }),
    Check(question: "Ik wil twee keer per week zwemmen", proposes: { $0.count == 2 && $0.allSatisfy(isAdd) }),
    Check(question: "Pack for the trip the evening before Saturday", proposes: { $0.count == 1 }),
    Check(question: "Elke werkdag om 7 uur opstaan", proposes: { one($0) { repeats($0) == .weekdays && $0.start == 420 } }),
    Check(question: "I should really not forget to water the plants", proposes: { one($0) { isAdd($0) } }),
    Check(question: "Swap the gym to 7 in the evening", proposes: { one($0) { isMove($0) && $0.title == "Gym" && $0.start == 1140 } }),
    Check(question: "Kan de pianoles een dag later?", proposes: { one($0) { isMove($0) && $0.day == today.adding(days: 4) } }),
    Check(question: "Groceries can wait until Wednesday", proposes: { one($0) { isMove($0) && $0.day == today.adding(days: 2) } }),
    Check(question: "The proposal is finally out the door", proposes: { one($0) { isFinish($0) && $0.title == "Write proposal" } }),
    Check(question: "De factuur is betaald", proposes: { one($0) { isFinish($0) && $0.title == "Pay invoice" } }),
    Check(question: "I'm not going to the gym tomorrow after all", proposes: { one($0) { isDelete($0) && $0.title == "Gym" } }),
    Check(question: "Haal de verjaardagskaart maar van de lijst", proposes: { one($0) { isDelete($0) && $0.title == "Buy birthday card" } }),
    Check(question: "Net een flesje water op", proposes: { one($0) { $0.change == .water(ml: 500) } }),
    Check(question: "What's a good stretch for a sore back?", proposes: none),
    Check(question: "Hoeveel gram suiker zit er in een appel?", says: ["gram"], proposes: none),
    Check(question: "I feel overwhelmed", proposes: none),
    Check(question: "Bedankt, je bent top", proposes: none),
    Check(question: "Give me three ideas for a rainy Sunday", proposes: none),
    Check(question: "Hoe lang moet pasta koken?", says: ["minuten"], proposes: none),
    Check(question: "Run me through my Friday", says: ["Anna"], proposes: none),
    Check(question: "Hoe ziet mijn dag eruit?", says: ["proposal"], proposes: none),
    Check(question: "What's next?", says: ["standup"], proposes: none),
    Check(question: "Heb ik donderdag om 4 uur al wat staan?", says: ["piano"], proposes: none),
    Check(question: "Who am I having dinner with this week?", says: ["Anna"], proposes: none),
    Check(question: "Hoeveel uur heb ik vandaag nog vrij?", says: ["11:30", "uur"], proposes: none),
    Check(question: "Do I have a dentist appointment coming up?", says: ["31"], proposes: none),
    Check(question: "Wat stond er nog open van vrijdag?", says: ["invoice"], proposes: none),
    Check(question: "How many steps to go?", says: ["5800"], proposes: none),
    Check(question: "Mam jarig 22 maart", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 14) } }),
    Check(question: "Put movie night with Lisa on Saturday 20:15", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 5) && $0.start == 1215 } }),
    Check(question: "Ik moet nog een cadeautje kopen voor Tim", proposes: { one($0) { isAdd($0) } }),
    Check(question: "Train to Utrecht leaves tomorrow at ten past 8", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 1) && $0.start == 490 } }),
    Check(question: "Overleg met Joost woensdag van half 2 tot 3", proposes: { one($0) { isAdd($0) && $0.start == 810 && $0.duration == 90 } }),
    Check(question: "Every other thing aside, I want to read 20 minutes daily", proposes: { one($0) { repeats($0) == .daily && $0.duration == 20 } }),
    Check(question: "Maandag en woensdag vroeg sporten", proposes: { $0.count == 2 && $0.allSatisfy(isAdd) }),
    Check(question: "Prep for the client call, 30 min before it", proposes: { $0.count == 1 }),
    Check(question: "Kan ik vanavond nog ergens een uurtje studeren kwijt?", proposes: none),
    Check(question: "Bring the groceries forward to 3", proposes: { one($0) { isMove($0) && $0.title == "Groceries" && $0.start == 900 } }),
    Check(question: "Sporten morgen wordt een uur later", proposes: { one($0) { isMove($0) && $0.title == "Gym" && $0.start == 1140 } }),
    Check(question: "Skip piano this week", proposes: { one($0) { isDelete($0) && $0.title == "Piano lesson" } }),
    Check(question: "Ik ga morgen toch niet sporten", proposes: { one($0) { isDelete($0) && $0.title == "Gym" } }),
    Check(question: "Groceries: check!", proposes: { one($0) { isFinish($0) && $0.title == "Groceries" } }),
    Check(question: "Heb de bank gesproken", proposes: { one($0) { isFinish($0) && $0.title == "Call the bank" } }),
    Check(question: "Two cups of water down", proposes: { one($0) { $0.change == .water(ml: 500) } }),
    Check(question: "What should I wear to a job interview?", proposes: none),
    Check(question: "Wat is het verschil tussen thee en kruidenthee?", says: ["thee"], proposes: none),
    Check(question: "I can't sleep, any ideas?", proposes: none),
    Check(question: "Welterusten", proposes: none),
    Check(question: "How do you say thank you in Spanish?", says: ["gracias"], proposes: none),
    Check(question: "Talk me through tomorrow", says: ["gym", "client"], proposes: none),
    Check(question: "Wat ga ik woensdag doen?", says: ["niets"], proposes: none),
    Check(question: "Is my evening clear tonight?", says: ["free", "yes", "18:00"], proposes: none),
    Check(question: "Hoe laat eet ik met Anna?", says: ["19:00"], proposes: none),
    Check(question: "Have I paid that invoice yet?", says: ["not yet", "open", "no"], proposes: none),
    Check(question: "Wat moet ik deze week echt niet vergeten?", says: ["proposal", "bank"], proposes: none),
    Check(question: "How many appointments do I have on Tuesday?", says: ["2", "two", "client"], proposes: none),
    Check(question: "Heb ik mijn waterdoel gehaald?", says: ["500"], proposes: none),
    Check(question: "Which reminders do I have?", says: ["bank"], proposes: none),
    Check(question: "Parent teacher meeting Wed 7pm", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 2) && $0.start == 1140 } }),
    Check(question: "Donderdagavond pizza eten bij Koen", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 3) && ($0.start ?? 0) >= 1020 } }),
    Check(question: "Need to call the plumber asap", proposes: { one($0) { isAdd($0) } }),
    Check(question: "Fietsband plakken en brood halen", proposes: { $0.count == 2 && $0.allSatisfy(isAdd) }),
    Check(question: "Flight to Rome on the 20th at 6:45", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 12) && $0.start == 405 } }),
    Check(question: "Maak tijd voor een wandeling na het eten", proposes: { one($0) { isAdd($0) && ($0.start ?? 0) >= 1080 } }),
    Check(question: "Take vitamins each morning", proposes: { one($0) { repeats($0) == .daily && ($0.start ?? 9999) < 720 } }),
    Check(question: "Vakantie van 12 tot 19 april", proposes: { !$0.isEmpty && $0.allSatisfy(isAdd) }),
    Check(question: "Let's do piano on Friday this time", proposes: { one($0) { isMove($0) && $0.title == "Piano lesson" && $0.day == today.adding(days: 4) } }),
    Check(question: "De boodschappen doe ik morgen wel", proposes: { one($0) { isMove($0) && $0.title == "Groceries" && $0.day == today.adding(days: 1) } }),
    Check(question: "Start the proposal at 1 instead", proposes: { one($0) { isMove($0) && $0.title == "Write proposal" && $0.start == 780 } }),
    Check(question: "Forget about the gym", proposes: { one($0) { isDelete($0) && $0.title == "Gym" } }),
    Check(question: "Verjaardagskaart is binnen", proposes: { one($0) { isFinish($0) && $0.title == "Buy birthday card" } }),
    Check(question: "Proposal done, finally", proposes: { one($0) { isFinish($0) && $0.title == "Write proposal" } }),
    Check(question: "Nog een glas water genomen", proposes: { one($0) { $0.change == .water(ml: 250) } }),
    Check(question: "Suggest a quick lunch", proposes: none),
    Check(question: "Waarom ben ik altijd zo moe na de lunch?", proposes: none),
    Check(question: "What does procrastination mean?", proposes: none),
    Check(question: "Ik heb een rotdag", proposes: none),
    Check(question: "lol", proposes: none),
    Check(question: "Wat is een goede manier om nee te zeggen?", proposes: none),
    Check(question: "What should I reschedule?", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "My day is quite packed", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "Pff, vandaag is echt propvol, help me", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "Is there anything that could go to another day?", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "I need some breathing space today", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "Waar kan ik vandaag ruimte winnen?", proposes: { one($0) { isMove($0) } }),
    Check(question: "Plan a reminder to buy a present before 4 april", proposes: { one($0) { isAdd($0) && isBefore(27, $0) } }),
    Check(question: "I have to hand in my essay by next Friday", proposes: { one($0) { isAdd($0) && isBefore(5, $0) || isBefore(12, $0) } }),
    Check(question: "Ik moet voor 20 maart mijn paspoort verlengen", proposes: { one($0) { isAdd($0) && isBefore(12, $0) } }),
    Check(question: "De belasting moet uiterlijk 1 april de deur uit", proposes: { one($0) { isAdd($0) && isBefore(25, $0) } }),
    Check(question: "Get the car inspected sometime this month", proposes: { one($0) { isAdd($0) && isBefore(24, $0) } }),
    Check(question: "Book the hotel within a week", proposes: { one($0) { isAdd($0) && isBefore(8, $0) } }),
    Check(question: "Call the landlord before 3pm", proposes: { one($0) { isAdd($0) && $0.day == today && ($0.start ?? 9999) + $0.duration <= 900 } }),
    Check(question: "Buy new shoes when I get paid", proposes: none),
    Check(question: "Als mijn salaris binnen is wil ik een jas kopen", proposes: none),
    Check(question: "Move it to Friday", memory: talk("Gym"), proposes: { one($0) { isMove($0) && $0.title == "Gym" && $0.day == today.adding(days: 4) } }),
    Check(question: "Kan dat ook een uurtje eerder?", memory: talk("Gym"), proposes: { one($0) { isMove($0) && $0.start == 1020 } }),
    Check(question: "Actually, get rid of it", memory: talk("Piano lesson"), proposes: { one($0) { isDelete($0) && $0.title == "Piano lesson" } }),
    Check(question: "Hoe laat was dat ook alweer?", memory: talk("Piano lesson"), says: ["16:00"], proposes: none),
    Check(question: "I already did that one", memory: talk("Groceries"), proposes: { one($0) { isFinish($0) && $0.title == "Groceries" } }),
    Check(question: "Why is that?", history: ["Person: Should I drink coffee before bed?", "You: Better not, it can keep you awake."],
          says: ["caffeine", "sleep", "awake"], proposes: none),
    Check(question: "En hoeveel inwoners heeft het?", history: ["Person: Wat is de hoofdstad van Frankrijk?", "You: De hoofdstad van Frankrijk is Parijs."],
          says: ["miljoen", "2"], proposes: none),
    Check(question: "Give me another one", history: ["Person: Give me a tip to sleep better", "You: Avoid screens in the last hour before bed."], proposes: none),
    Check(question: "Can you say that shorter?", history: ["Person: What is photosynthesis?", "You: It is how plants turn sunlight, water and carbon dioxide into sugar and oxygen."],
          says: ["plant", "light", "sun"], proposes: none),
    Check(question: "There's way too much going on today", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "Ik loop vandaag helemaal vast in mijn planning", proposes: { one($0) { isMove($0) && $0.title == "Groceries" } }),
    Check(question: "Which of my tasks isn't urgent?", says: ["Groceries"]),
    Check(question: "Renew my gym membership, deadline 1 May", proposes: { one($0) { isAdd($0) && $0.day.map { $0 > today && $0 <= DayKey(year: 2027, month: 5, day: 1) } ?? false } }),
    Check(question: "Voor het weekend moet ik nog een keer stofzuigen", proposes: { one($0) { isAdd($0) && isBefore(5, $0) } }),
    Check(question: "After payday I want to order a new phone", proposes: none),
    Check(question: "Oma jarig op 3 mei", proposes: { one($0) { isAdd($0) && $0.start == nil && $0.day == DayKey(year: 2027, month: 5, day: 3) } }),
    Check(question: "Push that one back a week", memory: talk("Gym"), proposes: { one($0) { isMove($0) && $0.title == "Gym" && $0.day == today.adding(days: 8) } }),
    Check(question: "Laat die maar vervallen", memory: talk("Piano lesson"), proposes: { one($0) { isDelete($0) && $0.title == "Piano lesson" } }),
    Check(question: "How long does it last?", memory: talk("Piano lesson"), says: ["16:45"], proposes: none),
    Check(question: "Doe toch maar op zaterdag", memory: talk("Groceries"), proposes: { one($0) { isMove($0) && $0.day == today.adding(days: 5) } }),
    Check(question: "What about for kids?", history: ["Person: How much sleep do adults need?", "You: Most adults need seven to nine hours."],
          says: ["hours", "nine", "ten"], proposes: none),
    Check(question: "Kun je dat uitleggen?", history: ["Person: Waarom is de lucht blauw?", "You: Door de verstrooiing van zonlicht."],
          says: ["licht", "blauw"], proposes: none),
    Check(question: "And in Dutch?", history: ["Person: How do you say good morning in French?", "You: Bonjour."], says: ["goedemorgen"], proposes: none),
    Check(question: "Any other ideas?", history: ["Person: What can I cook with eggs?", "You: You can make an omelette."], proposes: none),
]

/// Not used to improve the assistant yet, so these lists say how it does with words it was not made for.
/// Move them up after using them, and write new ones. In English, because that is what the app's users write.
/// About the planner.
let freshPlanning = [
    Check(question: "I won't have the energy for groceries tonight, can we do that tomorrow?", proposes: { one($0) { isMove($0) && $0.title == "Groceries" && $0.day == today.adding(days: 1) } }),
    Check(question: "Squeeze in a quick walk after lunch", proposes: { one($0) { isAdd($0) && $0.day == today && ($0.start ?? 0) >= 720 } }),
    Check(question: "Coffee with Mark Wednesday half past ten", proposes: { one($0) { isAdd($0) && $0.day == today.adding(days: 2) && $0.start == 630 } }),
    Check(question: "I need two hours for studying this afternoon", proposes: { one($0) { isAdd($0) && $0.day == today && $0.duration == 120 && ($0.start ?? 0) >= 720 } }),
    Check(question: "Water the plants every Sunday", proposes: { one($0) { isAdd($0) && repeats($0) == .weekly && $0.day == today.adding(days: 6) } }),
    Check(question: "The invoice has been paid", proposes: { one($0) { isFinish($0) && $0.title == "Pay invoice" } }),
    Check(question: "Turns out I can't go to the gym tomorrow", proposes: { one($0) { (isDelete($0) || isMove($0)) && $0.title == "Gym" } }),
    Check(question: "Remember that I have to return the library books", proposes: { one($0) { isAdd($0) } }),
    Check(question: "What's on for Thursday?", says: ["Piano"], proposes: none),
    Check(question: "Am I doing anything Friday night?", says: ["Anna"], proposes: none),
    Check(question: "When could I fit in a one hour nap today?", says: ["11:30", "12:00", "13:00", "free"], proposes: none),
    Check(question: "Which day this week would be best for a long hike?", says: ["Saturday", "Sunday", "Wednesday"], proposes: none),
    Check(question: "Have I walked enough today?", says: ["4200", "4,200", "10000", "10,000"], proposes: none),
    Check(question: "I feel behind on everything, where do I begin?", says: ["proposal", "bank", "invoice"]),
    Check(question: "Can you sort out my day for me?", proposes: { made in made.contains { $0.title == "Call the bank" } }),
    Check(question: "Pack for the trip and charge the camera tomorrow evening", proposes: { made in made.count == 2 && made.allSatisfy { isAdd($0) && $0.day == today.adding(days: 1) && ($0.start ?? 0) >= 1020 } }),
    Check(question: "Book a haircut sometime next week", proposes: { one($0) { isAdd($0) && $0.day.map { $0 >= today.adding(days: 7) && $0 <= today.adding(days: 13) } ?? false } }),
    Check(question: "Make it a bit later", memory: talk("Gym"), proposes: { one($0) { isMove($0) && $0.title == "Gym" && ($0.start ?? 0) > 1080 } }),
    Check(question: "Never mind, take it off", memory: talk("Piano lesson"), proposes: { one($0) { isDelete($0) && $0.title == "Piano lesson" } }),
    Check(question: "Is that in the morning or the afternoon?", memory: talk("Piano lesson"), says: ["16:00", "afternoon"], proposes: none),
]

/// About anything else.
let freshTalk = [
    Check(question: "How can I stop procrastinating?", proposes: none),
    Check(question: "What's a healthy snack for the afternoon?", proposes: none),
    Check(question: "How long should I rest between workouts?", says: ["hour", "day"], proposes: none),
    Check(question: "Who painted the Mona Lisa?", says: ["Leonardo", "Vinci"], proposes: none),
    Check(question: "How many minutes are there in a day?", says: ["1440", "1,440"], proposes: none),
    Check(question: "What's 15 percent of 80?", says: ["12"], proposes: none),
    Check(question: "Write a short text to my boss that I'm ill today", says: ["today", "sick", "ill", "unwell"], proposes: none),
    Check(question: "Give me three ideas for a cheap date", proposes: none),
    Check(question: "How do I get a red wine stain out of a shirt?", says: ["salt", "water", "soda", "vinegar", "detergent"], proposes: none),
    Check(question: "What time is it in New York when it's 3pm in Amsterdam?", says: ["9"], proposes: none),
    Check(question: "How long do I boil eggs to keep the yolk soft?", says: ["5", "6", "7", "six", "five"], proposes: none),
    Check(question: "I'm nervous about my presentation tomorrow, any advice?", proposes: none),
    Check(question: "What's the difference between a virus and a bacteria?", says: ["cell", "host", "antibiotic"], proposes: none),
    Check(question: "Suggest a simple morning routine", proposes: none),
    Check(question: "How do I make a monthly budget?", says: ["income", "expense", "spend"], proposes: none),
    Check(question: "What should I cook tonight with chicken and rice?", says: ["chicken"], proposes: none),
    Check(question: "Which planet is closest to the sun?", says: ["Mercury"], proposes: none),
    Check(question: "I can't sleep, what helps?", proposes: none),
    Check(question: "Can you make that even cheaper?", history: ["Person: Give me an idea for a date", "You: Have a picnic in the park with sandwiches and a bottle of wine."], proposes: none),
    Check(question: "Who was he?", history: ["Person: What is the theory of relativity?", "You: It is Albert Einstein's theory about space, time and gravity."],
          says: ["Einstein", "physicist"], proposes: none),
]

/// Below both lists, because this file runs from top to bottom.
let freshChecks = freshPlanning + freshTalk

let model = OnDeviceModel()
guard model.availability == .ready else { fatalError("Apple Intelligence is not ready on this Mac") }
let times = CommandLine.arguments.dropFirst().first.flatMap { Int($0) } ?? 1
var passed = 0
let asked = CommandLine.arguments.contains("fresh") ? freshChecks : CommandLine.arguments.contains("new") ? newChecks + laterChecks : checks
for check in asked {
    for _ in 0..<times {
        let begin = Date()
        var firstText: Double?
        do {
            let state = snapshot(for: check.question)
            var memory = check.memory
            if !check.history.isEmpty, check.pending.isEmpty { memory.chatted() }
            let reply = try await model.answer(check.question, about: state, history: check.history, pending: check.pending, memory: memory) { _ in
                firstText = firstText ?? Date().timeIntervalSince(begin)
            }
            var maker = ProposalMaker(snapshot: state) { key in MainActor.assumeIsolated { day(key) } }
            var message = "(\(reply))"
            var isRightLanguage = true
            switch reply {
            case .text(let text):
                message = text
                // Too short to tell, such as "12".
                isRightLanguage = text.count < 40 || OnDeviceModel.isDutch(text) == OnDeviceModel.isDutch(check.question)
            case .review: message = ready(check.question).review(week) { "\($0) ml" }
            case .tracker: message = ready(check.question).tracker(check.question, week) { "\($0) ml" }
            case .priorities: message = ready(check.question).priorities(in: state)
            case .time(let text): message = ready(check.question).times(of: text, in: state) ?? ""
            case .left: message = ready(check.question).left(on: day(today))
            case .next: message = ready(check.question).next(in: state)
            case .missed: message = ready(check.question).missed(in: state)
            case .wasDone: message = ready(check.question).wasDone(check.question, in: state) ?? ""
            case .quietestDay: message = ready(check.question).compare(state.days, quietest: true)
            case .busiestDay: message = ready(check.question).compare(state.days, quietest: false)
            case .makeRoom:
                maker.makeRoom(on: today)
                message = ready(check.question).makeRoom(on: day(today), proposals: maker.proposals)
            case .help: message = ready(check.question).abilities
            case .accept, .dismiss: break
            case .agenda, .freeTime:
                let spoken = SpokenTime(check.question, today: today)
                var isFreeTime = false
                if case .freeTime = reply { isFreeTime = true }
                message = ready(check.question).overview(
                    (spoken.days.isEmpty ? spoken.deadline.map { last in (0...min(last.ordinal - today.ordinal, 6)).map { today.adding(days: $0) } } ?? [today]
                        : spoken.days).map { day($0) }, showsFreeTime: isFreeTime,
                    length: spoken.duration, part: spoken.part
                )
            case .planDay:
                maker.planDay(today)
                message = ready(check.question).plan(for: day(today), proposals: maker.proposals)
            case .changes(let requests):
                maker.add(requests, question: check.question, defaultDuration: 30, pending: check.pending)
            }
            let says = isRightLanguage
                && (check.says.isEmpty || check.says.contains { message.localizedCaseInsensitiveContains($0) })
            let isGood = says && check.proposes?(maker.proposals) ?? true
            passed += isGood ? 1 : 0
            print("\n\(isGood ? "PASS" : "FAIL") \(check.question)")
            print(String(format: "  %.1f s, first words after %.1f s", Date().timeIntervalSince(begin), firstText ?? 0))
            print("  \(message)")
            for made in maker.proposals {
                print("  made: \(made.change) | \(made.title) | \(made.day?.string ?? "-") | \(made.start.map { "\($0 / 60):\($0 % 60)" } ?? "-") | \(made.duration) min | \(made.overlaps ?? "")")
            }
            if let first = maker.proposals.first, let reason = ready(check.question).reason(for: first) { print("  reason: \(reason)") }
            for problem in maker.problems { print("  problem: \(problem)") }
        } catch {
            print("\nFAIL \(check.question)\n  error: \(error)")
        }
    }
}
print("\n\(passed) of \(asked.count * times) passed. Planner text: \(snapshot(for: "").text().count) characters")
