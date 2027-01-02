import Foundation
import Testing
@testable import DispliniKit

private func calendar(_ zone: String, firstWeekday: Int = 2) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    calendar.firstWeekday = firstWeekday
    return calendar
}

struct ReminderLinkTests {
    @Test(arguments: [
        // Nothing changed.
        (false, false, false, ReminderLink.Step.none),
        (true, true, true, .none),
        // One of the two changed.
        (true, false, false, .changeReminder(done: true)),
        (false, true, true, .changeReminder(done: false)),
        (false, true, false, .changeTask(done: true)),
        (true, false, true, .changeTask(done: false)),
        // Both changed, to the same.
        (true, true, false, .remember(done: true)),
        (false, false, true, .remember(done: false)),
    ])
    func followsTheOneThatChanged(task: Bool, reminder: Bool, before: Bool, step: ReminderLink.Step) {
        #expect(ReminderLink.step(taskIsDone: task, reminderIsDone: reminder, wasDone: before) == step)
    }
}

struct FoodTests {
    private let day = DayKey(year: 2026, month: 12, day: 28)

    @Test func stepsBecomeCalories() {
        // 10,000 steps of 72 cm are 7.2 km.
        #expect(WalkingEnergy.calories(steps: 10_000, heightCm: 175, weightKg: 70) == 254)
        #expect(WalkingEnergy.calories(steps: 0, heightCm: 175, weightKg: 70) == 0)
        #expect(WalkingEnergy.calories(steps: 10_000, heightCm: 0, weightKg: 70) == nil)
        #expect(WalkingEnergy.calories(steps: 10_000, heightCm: 175, weightKg: 0) == nil)
    }

    @Test func aMealGoesInTheBreakNextToIt() {
        let (coffee, lunch, tea) = (TimeSpan(start: 630, end: 645), TimeSpan(start: 720, end: 750), TimeSpan(start: 900, end: 915))
        #expect(MealBreak.index(for: 750, in: [coffee, lunch, tea]) == 1)
        #expect(MealBreak.index(for: 735, in: [coffee, lunch, tea]) == 1)
        #expect(MealBreak.index(for: 700, in: [coffee, lunch, tea]) == 1)
        #expect(MealBreak.index(for: 480, in: [coffee, lunch, tea]) == nil)
        #expect(MealBreak.index(for: 1080, in: [coffee, lunch, tea]) == nil)
        #expect(MealBreak.index(for: 750, in: []) == nil)
        // Just as close, so the longer one.
        #expect(MealBreak.index(for: 750, in: [TimeSpan(start: 740, end: 750), lunch]) == 1)
    }

    @Test func aSavedMealLogsTheSameAgain() {
        let bread = Meal(FoodLibrary.foods.first { $0.name == "White bread" }!, kind: .breakfast, day: day)
        bread.setGrams(60)
        let typed = Meal(name: "Something sweet", kind: .breakfast, day: day)
        typed.calories = 120
        let milk = Meal(FoodLibrary.drinks.first { $0.name == "Whole milk" }!, kind: .breakfast, day: day)
        let usual = SavedMeal(name: "Usual", kind: .breakfast, parts: [bread, typed, milk].map { SavedMealPart($0) })
        #expect(usual.calories == bread.calories + 120 + milk.calories)

        let later = DayKey(year: 2026, month: 12, day: 30)
        let again = usual.meals(kind: .lunch, day: later)
        #expect(again.map(\.calories) == [bread.calories, 120, milk.calories])
        #expect(again.allSatisfy { $0.kind == .lunch && $0.dayString == later.string })
        #expect(again.map(\.isDrink) == [false, false, true])
        #expect(again[0].portionGrams == 30 && again[1].portionGrams == 0)

        var part = usual.parts[0]
        part.setGrams(30)
        #expect(part.calories == 80 && part.grams == 30 && part.id == usual.parts[0].id)
    }

    /// The names are what the model answered for real photos.
    @Test func aNameFromAPhotoFindsTheUsualFood() {
        let expected = [
            "egg": "Boiled egg", "milk": "Semi-skimmed milk", "apple": "Apple", "orange": "Orange", "cheese": "Gouda cheese",
            "sausages": "Hot dog sausage", "toast": "Whole wheat bread", "chocolate sprinkles": "Milk chocolate",
            "french fries": "French fries", "hamburger": "Hamburger with bun", "steak": "Beef steak, grilled",
            "beef": "Beef steak, grilled", "beans": "Kidney beans, canned", "salad": "Lettuce", "greens": "Lettuce", "donut": "Glazed doughnut",
            "carrot": "Carrot, raw", "rice": "White rice, cooked", "pasta": "Pasta, cooked", "tea": "Tea, black",
            "coffee": "Coffee, black", "beer": "Beer", "butter": "Butter", "broccoli": "Broccoli, cooked",
            "Roast chicken": "Chicken breast, cooked", "tomatoes": "Tomato", "strawberry": "Strawberries",
            "glass of milk": "Semi-skimmed milk", "potatoes": "Potatoes, boiled", "mashed potatoes": "Mashed potatoes",
        ]
        for (name, food) in expected { #expect(FoodGuess.item(for: name)?.name == food, "\(name)") }
        for name in ["water", "cup of water", "pens", "notebook", "gravy", ""] {
            #expect(FoodGuess.item(for: name) == nil, "\(name)")
        }
        #expect(FoodGuess.isWater("glass of water") && !FoodGuess.isWater("tonic water"))
        #expect(FoodGuess.easyToMiss.count == 4)
    }

    @Test func theTimeDecidesTheUsualMeal() {
        #expect(Meal.Kind.usual(at: 8 * 60) == .breakfast)
        #expect(Meal.Kind.usual(at: 12 * 60 + 30) == .lunch)
        #expect(Meal.Kind.usual(at: 16 * 60) == .snack)
        #expect(Meal.Kind.usual(at: 18 * 60) == .dinner)
        #expect(Meal.Kind.usual(at: 0) == .snack)
    }

    @Test func everyFoodInTheListCanBeRead() {
        #expect(FoodLibrary.foods.count == 147)
        #expect(FoodLibrary.drinks.count == 32)
        let all = FoodLibrary.foods + FoodLibrary.drinks
        #expect(Set(all.map(\.name)).count == all.count)
        for food in all {
            #expect((0...900).contains(food.per100.calories), "\(food.name)")
            #expect(food.per100.protein + food.per100.carbs + food.per100.fat <= 101, "\(food.name)")
            #expect(food.portionGrams > 0 && !food.portionName.isEmpty, "\(food.name)")
        }
    }

    @Test func searchFindsEnglishAndDutchWords() {
        func names(_ query: String) -> [String] {
            FoodSearch.matches(query, in: FoodLibrary.foods + FoodLibrary.drinks) { "\($0.name) \($0.otherNames)" }.map(\.name)
        }
        #expect(names("banan").first == "Banana")
        #expect(names("KIPFILET") == ["Chicken breast, cooked"])
        #expect(names("milk whole").contains("Whole milk"))
        // Whole words come before words that only start the same, and never what has it in the middle.
        #expect(names("ei").first == "Boiled egg")
        #expect(!names("kaas").contains("Peanut butter"))
        #expect(names("xyz").isEmpty)
        #expect(names(" ").count == FoodLibrary.foods.count + FoodLibrary.drinks.count)
    }

    @Test func amountDecidesWhatIsInAMeal() throws {
        let banana = try #require(FoodLibrary.foods.first { $0.name == "Banana" })
        let meal = Meal(banana, kind: .lunch, day: day)
        #expect([meal.grams, meal.calories, meal.carbs] as [Int] == [120, 107, 27])
        meal.setGrams(240)
        #expect([meal.calories, meal.protein] as [Int] == [214, 3])
        meal.setGrams(0)
        #expect(meal.calories == 0)
        meal.setGrams(100)
        #expect(meal.calories == 89)

        let again = meal.copy(kind: .snack, day: day.adding(days: 1))
        #expect([again.grams, again.calories] as [Int] == [100, 89])
        #expect(again.kind == .snack && again.dayString == "2026-12-29")
        again.setGrams(200)
        #expect([again.calories, meal.calories] as [Int] == [178, 89])
    }

    @Test func goalsFollowTheFormula() throws {
        var profile = BodyProfile(
            sex: .male, age: 30, heightCm: 180, weightKg: 80, activity: .moderate, aim: .keep
        )
        // 10 x 80 + 6.25 x 180 - 5 x 30 + 5 = 1780, times 1.55 = 2759.
        let keep = try #require(profile.goals)
        #expect([keep.calories, keep.protein, keep.fat] as [Int] == [2760, 96, 92])
        #expect(abs(keep.protein * 4 + keep.carbs * 4 + keep.fat * 9 - keep.calories) < 15)
        profile.aim = .lose
        #expect(profile.goals?.calories == 2260)
        profile.aim = .gain
        #expect(profile.goals?.calories == 3060)
    }

    @Test func goalsStaySafe() {
        // Uses 1329 kcal, so 500 less would be too little.
        let small = BodyProfile(sex: .female, age: 60, heightCm: 155, weightKg: 60, activity: .sedentary, aim: .lose)
        #expect(small.goals?.calories == 1200)
        // The least that is advised is never more than what the body uses.
        let light = BodyProfile(sex: .unspecified, age: 70, heightCm: 150, weightKg: 50, activity: .sedentary, aim: .lose)
        #expect((light.goals?.calories ?? .max) < 1500)
        var thin = BodyProfile(sex: .female, age: 25, heightCm: 175, weightKg: 50, activity: .light, aim: .lose)
        let losing = thin.goals
        thin.aim = .keep
        #expect(thin.isUnderweight && losing == thin.goals)
        thin.age = 17
        #expect(thin.goals == nil)
        thin.age = 25
        thin.weightKg = 0
        #expect(thin.goals == nil)
    }

    @Test(arguments: [
        ("3017620422003", "3017620422003"), ("3017 6204 22003", "3017620422003"), ("96385074", "96385074"),
        ("3017620422004", nil), ("301762042200", nil), ("", nil), ("abcdefgh", nil),
    ])
    func barcodesAreChecked(text: String, digits: String?) {
        #expect(Barcode.digits(in: text) == digits)
    }

    @Test func drinksAreKeptApart() throws {
        let cola = try #require(FoodLibrary.drinks.first { $0.name == "Cola" })
        let meal = Meal(cola, kind: .snack, day: day)
        #expect(meal.isDrink && meal.copy(kind: .lunch, day: day).isDrink)
        #expect(SavedFood(cola, barcode: "").item.isDrink)
        #expect(FoodLibrary.foods.allSatisfy { !$0.isDrink })

        // Logged before drinks were told apart, or typed in.
        let old = Meal(name: "Orange juice", kind: .breakfast, day: day)
        #expect(old.isDrink)
        old.isDrink = false
        #expect(!old.isDrink)
        #expect(!Meal(name: "Apple", kind: .snack, day: day).isDrink)

        let json = #"{"product": {"product_name": "Ice Tea", "categories_tags": ["en:beverages", "en:teas"], "nutriments": {"energy-kcal_100g": 19}}}"#
        #expect(try #require(OpenFoodFacts.food(from: Data(json.utf8))).isDrink)
    }

    @Test func readsAProduct() throws {
        let food = try #require(OpenFoodFacts.food(from: Data("""
        {"code": "3017620422003", "status": 1, "product": {"product_name": "Nutella", "brands": "Nutella,Ferrero",
        "serving_quantity": "15", "nutriments": {"energy-kcal_100g": 539, "energy-kcal_unit": "kcal",
        "proteins_100g": 6.3, "carbohydrates_100g": "57.5", "fat_100g": 30.9, "salt_100g": null}}}
        """.utf8)))
        #expect(food == FoodItem(
            name: "Nutella", per100: Nutrition(calories: 539, protein: 6.3, carbs: 57.5, fat: 30.9), portionGrams: 15
        ))
    }

    @Test(arguments: [
        #"{"status": 0, "status_verbose": "product not found"}"#,
        #"{"product": {"product_name": "Tea", "nutriments": {}}}"#,
        #"{"product": {"product_name": "", "nutriments": {"energy-kcal_100g": 10}}}"#,
        #"{"product": {"product_name": "Typo", "nutriments": {"energy-kcal_100g": 5390}}}"#,
        "<html></html>",
    ])
    func ignoresAProductWithoutUsableNumbers(json: String) {
        #expect(OpenFoodFacts.food(from: Data(json.utf8)) == nil)
    }

    @Test func fillsInMissingParts() throws {
        // Only kilojoules, no portion, and a brand that isn't in the name.
        let json = #"{"product": {"product_name": "Volle kwark", "brands": "Melkunie", "nutriments": {"energy_100g": 418.4}}}"#
        let food = try #require(OpenFoodFacts.food(from: Data(json.utf8)))
        #expect(food.name == "Melkunie Volle kwark")
        #expect(abs(food.per100.calories - 100) < 0.01)
        #expect(food.portionGrams == 100)
    }
}

struct DayKeyTests {
    @Test func usesTheLocalDayNotTheUTCDay() {
        // 23:30 UTC on the 26th is already the 27th in Amsterdam.
        let date = Date(timeIntervalSince1970: 1_798_327_800)
        #expect(DayKey(date, calendar: calendar("UTC")).string == "2026-12-26")
        #expect(DayKey(date, calendar: calendar("Europe/Amsterdam")).string == "2026-12-27")
    }

    @Test func roundTripsThroughStorage() {
        let day = DayKey(year: 2026, month: 3, day: 9)
        #expect(day.string == "2026-03-09")
        #expect(DayKey(day.string) == day)
        #expect(DayKey("not a day") == nil)
        #expect(DayKey("2026-13-01") == nil)
    }

    @Test func movesAcrossClockChangesAndYears() {
        let amsterdam = calendar("Europe/Amsterdam")
        #expect(DayKey(year: 2026, month: 3, day: 28).adding(days: 1, calendar: amsterdam).string == "2026-03-29")
        #expect(DayKey(year: 2026, month: 3, day: 29).adding(days: 1, calendar: amsterdam).string == "2026-03-30")
        #expect(DayKey(year: 2026, month: 12, day: 31).adding(days: 1, calendar: amsterdam).string == "2027-01-01")
    }

    @Test func weekFollowsTheFirstWeekdaySetting() {
        let saturday = DayKey(year: 2026, month: 12, day: 26)
        let fromMonday = saturday.week(calendar: calendar("UTC", firstWeekday: 2))
        #expect(fromMonday.first?.string == "2026-12-21")
        #expect(fromMonday.last?.string == "2026-12-27")
        #expect(saturday.week(calendar: calendar("UTC", firstWeekday: 1)).first?.string == "2026-12-20")
    }
}

struct TimelineTests {
    private func item(_ start: Int, _ duration: Int, allowsOverlap: Bool = false) -> TimelineItem {
        TimelineItem(id: UUID().uuidString, start: start, duration: duration, allowsOverlap: allowsOverlap)
    }

    @Test func putsFreeTimeOnlyInLongGaps() {
        let rows = Timeline.rows(for: [item(600, 60), item(480, 60), item(720, 30)])
        // 8:00-9:00, one free hour, 10:00-11:00, one free hour, 12:00-12:30
        #expect(rows.map(\.start) == [480, 540, 600, 660, 720])
        #expect(rows.filter { $0.content == .freeTime }.count == 2)

        let close = Timeline.rows(for: [item(480, 60), item(599, 30)])
        #expect(close.map(\.id).count == 3)
        #expect(close[1].content == .shortBreak)
    }

    @Test func marksOverlapsAgainstTheLongestEarlierTask() {
        let long = item(480, 240), short = item(500, 10), later = item(600, 30), after = item(720, 30)
        let rows = Timeline.rows(for: [long, short, later, after])
        #expect(rows.map(\.content).filter { $0 != .shortBreak } == [
            .item(id: long.id, overlapsEarlier: false),
            .item(id: short.id, overlapsEarlier: true),
            .item(id: later.id, overlapsEarlier: true),
            .item(id: after.id, overlapsEarlier: false),
        ])
    }

    @Test func keepsTasksAtTheSameTimeInTheOrderTheyWereAdded() {
        let items = (0..<8).map {
            TimelineItem(id: UUID().uuidString, start: 600, duration: 60 - $0, createdAt: Date(timeIntervalSince1970: Double($0)))
        }
        let expected = items.map { $0.id }
        #expect(Timeline.rows(for: items.shuffled()).map(\.id) == expected)
    }

    @Test func suggestsTheFirstFreeStart() {
        let busy = [item(600, 30), item(660, 60)]
        #expect(Timeline.firstFreeStart(from: 540, duration: 30, among: busy) == 540)
        #expect(Timeline.firstFreeStart(from: 600, duration: 30, among: busy) == 630)
        #expect(Timeline.firstFreeStart(from: 600, duration: 45, among: busy) == 720)
        // Starting inside a task moves to its end.
        #expect(Timeline.firstFreeStart(from: 615, duration: 30, among: busy) == 630)
        // A full evening falls back to the requested time.
        #expect(Timeline.firstFreeStart(from: 1410, duration: 30, among: [item(1400, 40)]) == 1410)
    }

    @Test func draggingSnapsToQuartersAndStaysInTheDay() {
        #expect(Timeline.draggedStart(from: 600, movedBy: 62) == 660)
        #expect(Timeline.draggedStart(from: 600, movedBy: -68) == 525)
        // An odd time stays as it is until the task really moves, and then lands on a quarter.
        #expect(Timeline.draggedStart(from: 605, movedBy: 7) == 605)
        #expect(Timeline.draggedStart(from: 605, movedBy: 8) == 615)
        #expect(Timeline.draggedStart(from: 600, movedBy: -5000) == 0)
        #expect(Timeline.draggedStart(from: 600, movedBy: 5000) == 1425)
    }

    @Test func stepsToTheNextQuarter() {
        #expect(Timeline.stepped(600, later: true) == 615)
        #expect(Timeline.stepped(600, later: false) == 585)
        #expect(Timeline.stepped(605, later: true) == 615)
        #expect(Timeline.stepped(605, later: false) == 600)
        #expect(Timeline.stepped(0, later: false) == 0)
        #expect(Timeline.stepped(1425, later: true) == 1425)
    }

    @Test func movingOneDayTakesItOutOfTheSeries() {
        let first = DayKey("2026-12-26")!, second = DayKey("2026-12-27")!
        let task = PlannerTask(title: "Stretch", day: first)
        task.startMinute = 480
        task.durationMinutes = 45
        task.alertMinutesBefore = 10
        task.notes = "Slowly"
        task.isImportant = true
        task.colorHex = "FF7A1D"
        task.emoji = "🧘"
        task.checklist = [ChecklistItem(text: "Mat"), ChecklistItem(text: "Music")]
        task.repeatRule = .daily
        task.setChecked(true, task.checklist[0], on: second)
        task.setCompleted(true, on: second)

        task.calendarID = UUID()
        let copy = task.detachedCopy(on: second, start: 600)
        #expect(copy.calendarID == task.calendarID)
        #expect(task.occurs(on: first) && !task.occurs(on: second) && task.occurs(on: second.adding(days: 1)))
        #expect(task.startMinute == 480)
        #expect(copy.occurs(on: second) && !copy.occurs(on: first) && copy.repeatRule == nil)
        #expect(copy.startMinute == 600 && copy.durationMinutes == 45 && copy.alertMinutesBefore == 10)
        #expect(copy.notes == "Slowly" && copy.isImportant && copy.colorHex == "FF7A1D" && copy.emoji == "🧘")
        #expect(copy.isCompleted(on: second))
        #expect(copy.checklist.map { copy.isChecked($0, on: second) } == [true, false])
    }

    @Test func lastChecklistItemCompletesTheTask() {
        let first = DayKey("2026-12-26")!, second = DayKey("2026-12-27")!
        let task = PlannerTask(title: "Groceries", day: first)
        task.checklist = [ChecklistItem(text: "Bread"), ChecklistItem(text: "Eggs")]
        #expect(!task.tick(task.checklist[0], true, on: first) && !task.isCompleted(on: first))
        #expect(task.tick(task.checklist[1], true, on: first) && task.isCompleted(on: first))
        #expect(task.tick(task.checklist[1], false, on: first) && !task.isCompleted(on: first))
        // Completed by hand, it stays that way while items are left.
        task.setCompleted(true, on: first)
        task.tick(task.checklist[0], false, on: first)
        #expect(task.isCompleted(on: first))
        // Taking the checklist away changes nothing.
        task.checklist = []
        #expect(!task.followChecklist(wasDone: true, on: first) && task.isCompleted(on: first))

        let daily = PlannerTask(title: "Stretch", day: first)
        daily.repeatRule = .daily
        daily.checklist = [ChecklistItem(text: "Mat")]
        daily.tick(daily.checklist[0], true, on: second)
        #expect(daily.isCompleted(on: second) && !daily.isCompleted(on: first))
    }

    @Test func repeatsAfterItIsDone() {
        // Long ago, so that the day it waits on is today.
        let today = DayKey(Date()), start = DayKey("2026-01-01")!
        let task = PlannerTask(title: "Water the plants", day: start)
        task.checklist = [ChecklistItem(text: "Fern"), ChecklistItem(text: "Cactus")]
        task.setChecked(true, task.checklist[0], on: start)
        task.repeatRule = .afterDone
        task.repeatInterval = 3
        #expect(task.occurs(on: today) && !task.occurs(on: start) && !task.occurs(on: today.adding(days: 1)))
        // What was ticked off comes along to the next day.
        #expect(task.checklist.map { task.isChecked($0, on: today) } == [true, false])
        #expect(task.tick(task.checklist[1], true, on: today) && task.isCompleted(on: today))

        let next = today.adding(days: 3)
        #expect(task.occurs(on: today) && task.occurs(on: next) && !task.occurs(on: today.adding(days: 1)))
        #expect(task.checklist.allSatisfy { task.isChecked($0, on: today) && !task.isChecked($0, on: next) })

        // Moving one day takes it out. The next one counts from there.
        let copy = task.detachedCopy(on: next, start: 600)
        #expect(copy.occurs(on: next) && copy.repeatRule == nil && !task.occurs(on: next))
        #expect(task.occurs(on: next.adding(days: 3)))

        // Picking another day for the next time.
        task.day = today.adding(days: 1)
        #expect(task.schedule?.openDay == next.adding(days: 3))
        task.day = today.adding(days: 10)
        #expect(task.schedule?.openDay == today.adding(days: 10))

        // Without repeating, the open day is what is left.
        task.repeatRule = nil
        #expect(task.day == today.adding(days: 10) && task.completedAt == nil && task.completedDays.isEmpty)
        #expect(!task.checklist.contains { task.isChecked($0, on: nil) })
    }

    @Test func keepsProgressWhenTheRepeatChanges() {
        let today = DayKey(Date()), before = today.adding(days: -1)
        let task = PlannerTask(title: "Stretch", day: before)
        task.checklist = [ChecklistItem(text: "Mat")]
        task.repeatRule = .daily
        task.tick(task.checklist[0], true, on: before)
        task.repeatRule = .afterDone
        task.repeatInterval = 1
        #expect(task.isCompleted(on: before) && task.isChecked(task.checklist[0], on: before))
        #expect(task.occurs(on: today) && !task.isCompleted(on: today) && !task.isChecked(task.checklist[0], on: today))
        task.repeatRule = .daily
        #expect(task.isCompleted(on: before) && task.isChecked(task.checklist[0], on: before))
        #expect(!task.isChecked(task.checklist[0], on: today))
    }

    @Test func stopsAtMidnight() {
        #expect(item(1410, 120).end == 1440)
    }

    @Test func placesWakeAndSleep() {
        let run = item(480, 60), late = item(1400, 20)
        let rows = Timeline.rows(for: [late, run], wake: 420, sleep: 1380)
        #expect(rows.map(\.content) == [
            .wake, .freeTime, .item(id: run.id, overlapsEarlier: false), .freeTime,
            .sleep, .shortBreak, .item(id: late.id, overlapsEarlier: false),
        ])
        // Every row starts where the one before it ended.
        for (row, next) in zip(rows, rows.dropFirst()) { #expect(row.end == next.start) }
        #expect(Timeline.rows(for: [], wake: 420, sleep: 1380).map(\.content) == [.wake, .freeTime, .sleep])
    }

    @Test func wakingDuringATaskAddsNoGap() {
        let night = item(400, 60)
        let rows = Timeline.rows(for: [night], wake: 420)
        #expect(rows.map(\.content) == [.item(id: night.id, overlapsEarlier: false), .wake])
    }

    @Test func reportsProgress() {
        let row = Timeline.rows(for: [item(600, 60)])[0]
        #expect(Timeline.progress(of: row, at: 590) == 0)
        #expect(Timeline.progress(of: row, at: 630) == 0.5)
        #expect(Timeline.progress(of: row, at: 700) == 1)
    }

    @Test func theLineHasOneEndWhenTasksOverlap() {
        let rows = Timeline.rows(
            for: [item(600, 120), item(657, 60), item(660, 30), item(720, 45)], wake: 420, sleep: 1380
        )
        func fills(at minute: Int) -> [Double] {
            let line = Timeline.line(through: rows, at: minute)
            return rows.indices.map(line.fill)
        }
        for minute in stride(from: 0, to: Timeline.minutesPerDay, by: 7) {
            let fills = fills(at: minute)
            #expect(fills.filter { $0 > 0 && $0 < 1 }.count <= 1)
            #expect(fills == fills.sorted(by: >))
        }
        // 11:15: wake up, the gap and the first two tasks are full, and the third is half way.
        #expect(fills(at: 675) == [1, 1, 1, 1, 0.5, 0, 0, 0])
        #expect(Timeline.line(through: rows, at: 675).isMoving)
        // 11:40: the third is over, but the first two are still going on.
        #expect(Timeline.line(through: rows, at: 700) == TimelineLine(index: 4, progress: 1, isMoving: true))
        #expect(Timeline.line(through: rows, at: 300) == TimelineLine(index: -1, progress: 0, isMoving: false))
        #expect(Timeline.line(through: rows, at: 1400) == TimelineLine(index: 7, progress: 1, isMoving: false))
    }

    @Test func theLineStaysInATaskThatGoesOnWhileWakingUp() {
        let rows = Timeline.rows(for: [item(400, 60)], wake: 420)
        #expect(Timeline.line(through: rows, at: 430) == TimelineLine(index: 0, progress: 0.5, isMoving: true))
    }

    private func columns(_ items: [TimelineItem], parent: (String) -> String? = { _ in nil }) -> [[[String]]] {
        Timeline.groups(Timeline.rows(for: items), parent: parent).map { $0.columns.map { $0.map(\.id) } }
    }

    private func named(_ id: String, _ start: Int, _ end: Int) -> TimelineItem {
        TimelineItem(id: id, start: start, duration: end - start)
    }

    @Test func overlappingThingsStandSideBySide() {
        // The one that starts first is on the left, and the break stays with its own work.
        let work = named("work", 480, 930), shift = named("shift", 690, 1140), pause = named("break", 720, 750)
        #expect(columns([shift, pause, work]) { $0 == "break" ? "work" : nil } == [[["work", "break"], ["shift"]]])

        // Free time starts when the last one has ended.
        let groups = Timeline.groups(Timeline.rows(for: [work, shift, pause, named("run", 1320, 1380)]))
        #expect(groups.count == 3)
        #expect(groups[0].row.start == 480 && groups[0].row.end == 1140)
        #expect(groups[1].row.content == .freeTime)
        #expect(groups[1].row.start == 1140 && groups[1].row.end == 1320)
    }

    @Test func sharedCardsStartAtTheirOwnTime() {
        func spots(_ items: [TimelineItem], height: Double = 100) -> [[CardSpot]] {
            let columns = Timeline.groups(Timeline.rows(for: items))[0].columns
            return Timeline.spots(for: columns, heights: columns.map { $0.map { _ in height } }, spacing: 8)
        }
        // Half an hour near the end of a long shift is low in the row, and much shorter.
        let shift = spots([named("shift", 480, 930), named("home", 840, 870)])
        #expect(shift[0][0].top == 0)
        #expect(shift[1][0].top == 120)
        #expect(shift[1][0].height == 100)
        #expect(shift[0][0].height > 250)

        // The same start and end are at the same height in each column.
        let calls = spots([named("1", 540, 720), named("2", 540, 630), named("3", 630, 720)])
        #expect(calls[1][0].top == 0)
        #expect(calls[1][1].top == calls[1][0].height + 8)
        #expect(calls[1][1].top + calls[1][1].height == calls[0][0].height)

        // Without a length it still has room for its texts.
        #expect(spots([named("a", 600, 600), named("b", 600, 600)]).allSatisfy { $0[0].top == 0 && $0[0].height == 100 })
    }

    @Test func timeNowFollowsTheCards() {
        let marks = [480: 0.0, 840: 120, 870: 220, 930: 260]
        #expect(Timeline.height(at: 480, between: marks) == 0)
        #expect(Timeline.height(at: 660, between: marks) == 60)
        #expect(Timeline.height(at: 855, between: marks) == 170)
        #expect(Timeline.height(at: 930, between: marks) == 260)
    }

    @Test func thingsThatFollowEachOtherShareAColumn() {
        // Two calls during work: one below the other, next to it.
        #expect(columns([named("work", 540, 1020), named("a", 600, 630), named("b", 630, 660)])
            == [[["work"], ["a", "b"]]])
        // What starts when something else ends doesn't overlap it.
        #expect(columns([named("a", 600, 630), named("b", 630, 660)]) == [[["a"]], [["b"]]])
        // The same start is always side by side, also without a length.
        #expect(columns([named("a", 600, 600), named("b", 600, 600)]) == [[["a"], ["b"]]])
        // Work with only its break keeps a row for each.
        #expect(columns([named("work", 540, 1020), named("break", 720, 750)]) { $0 == "break" ? "work" : nil }
            == [[["work"]], [["break"]]])
        #expect(columns([]).isEmpty)
    }

    @Test func medicationComesFirstAndSplitsWhatItIsIn() {
        let work = named("work", 480, 1020), run = named("run", 590, 660)
        let dose = { (id: String, start: Int) in TimelineItem(id: id, start: start, duration: 5, isMoment: true) }
        let groups = { (items: [TimelineItem]) in
            Timeline.groups(Timeline.rows(for: items), isMoment: { $0.hasPrefix("dose") })
        }
        // Above what starts at the same time, without taking any of its time.
        let first = groups([work, dose("dose", 480)])
        #expect(first.map(\.id) == ["dose", "work"])
        #expect(first.map(\.row.end) == [480, 1020])
        // In the middle of something, that goes on below it. Things side by side both stop.
        let split = groups([work, run, dose("dose", 600), dose("dose b", 600)])
        #expect(split.map { $0.columns.map { $0.map(\.id) } } == [
            [["work"], ["run"]], [["dose"]], [["dose b"]], [["work#1"], ["run#1"]],
        ])
        #expect(split.map(\.row.start) == [480, 600, 600, 600])
        #expect(split.map(\.row.end) == [600, 600, 600, 1020])
        #expect(split[3].members.map(\.itemID) == ["work", "run"])
        // Nothing is split at its edges.
        #expect(groups([run, dose("dose", 660)]).map(\.id) == ["run", "dose"])
        // Before going to sleep, and after waking up.
        let day = Timeline.rows(for: [dose("a", 420), dose("b", 1380)], wake: 420, sleep: 1380)
        #expect(day.map(\.id) == ["wake", "a", "gap-420", "b", "sleep"])
    }

    @Test func aBreakStaysWithItsWorkAfterASplit() {
        let items = [
            named("work", 480, 720), named("break", 720, 750), named("meeting", 660, 780),
            TimelineItem(id: "dose", start: 690, duration: 5, isMoment: true),
        ]
        let groups = Timeline.groups(
            Timeline.rows(for: items), parent: { $0 == "break" ? "work" : nil }, isMoment: { $0 == "dose" }
        )
        #expect(groups.last?.columns.map { $0.map(\.id) } == [["work#1", "break"], ["meeting#1"]])
    }

    @Test func workStopsForItsBreaks() {
        let lunch = TimeSpan(start: 720, end: 750), tea = TimeSpan(start: 900, end: 910)
        #expect(Timeline.parts(from: 480, to: 930, breaks: [tea, lunch]) == [
            TimeSpan(start: 480, end: 720), TimeSpan(start: 750, end: 900), TimeSpan(start: 910, end: 930),
        ])
        #expect(Timeline.parts(from: 480, to: 930, breaks: []) == [TimeSpan(start: 480, end: 930)])
        // Breaks at the edges leave one part, and one outside the hours doesn't count.
        #expect(Timeline.parts(from: 480, to: 930, breaks: [
            TimeSpan(start: 480, end: 500), TimeSpan(start: 900, end: 930), TimeSpan(start: 1000, end: 1010),
        ]) == [TimeSpan(start: 500, end: 900)])
    }

    @Test func theSameStartIsNoWarning() {
        let same = Timeline.groups(Timeline.rows(for: [item(480, 60), item(480, 60)]))
        #expect(same.count == 1)
        #expect(same[0].members.allSatisfy { $0.content == .item(id: $0.id, overlapsEarlier: false) })
    }

    @Test func theLineStopsAtTheTimeNow() {
        let rows = Timeline.rows(for: [item(480, 60), item(1200, 30)], wake: 420, sleep: 1380)
        // Wake, gap, first, gap, second, gap, sleep. The time now is halfway the gap between the two.
        let line = Timeline.line(through: rows, at: 870)
        let missed = rows.indices.map { line.fill(ofRow: $0, isMissed: $0 == 2) }
        #expect(missed == [1, 1, 0, 0.5, 0, 0, 0])
        // Doing the first one fills its piece. The second one is later, so nothing fills there, done or not.
        #expect(rows.indices.map { line.fill(ofRow: $0, isMissed: false) } == [1, 1, 1, 0.5, 0, 0, 0])
    }
}

struct DayMathTests {
    @Test func knowsTheWeekday() {
        #expect(DayKey(year: 2026, month: 12, day: 28).weekdayIndex == 0)
        #expect(DayKey(year: 2026, month: 12, day: 27).weekdayIndex == 6)
        #expect(DayKey(year: 2024, month: 2, day: 29).weekdayIndex == 3)
        #expect(DayKey(year: 2027, month: 1, day: 1).ordinal - DayKey(year: 2026, month: 1, day: 1).ordinal == 365)
    }

    @Test func monthGridHasWholeWeeks() {
        let grid = DayKey(year: 2026, month: 12, day: 26).monthGrid(calendar: calendar("Europe/Amsterdam"))
        #expect(grid.first?.string == "2026-11-30")
        #expect(grid.last?.string == "2027-01-03")
        #expect(grid.count == 35)
    }

    @Test func movesByMonth() {
        let end = DayKey(year: 2026, month: 12, day: 31)
        #expect(end.adding(months: 2).string == "2027-02-28")
        #expect(end.adding(months: -12).string == "2025-12-31")
        #expect(DayKey(year: 2026, month: 1, day: 5).adding(months: -1).string == "2025-12-05")
    }
}

struct ScheduleTests {
    private func days(_ rule: RepeatRule?, from start: String, count: Int, in range: Int = 800) -> [String] {
        let start = DayKey(start)!
        let schedule = Schedule(start: start, rule: rule)
        return (0..<range).map { start.adding(days: $0) }.filter(schedule.occurs).prefix(count).map(\.string)
    }

    @Test func repeats() {
        #expect(days(nil, from: "2026-12-26", count: 3) == ["2026-12-26"])
        #expect(days(.daily, from: "2026-12-31", count: 2) == ["2026-12-31", "2027-01-01"])
        #expect(days(.weekdays, from: "2026-12-25", count: 3) == ["2026-12-25", "2026-12-28", "2026-12-29"])
        #expect(days(.weekly, from: "2026-12-26", count: 3) == ["2026-12-26", "2027-01-02", "2027-01-09"])
    }

    @Test func repeatsOnPickedWeekdays() {
        // Thursday 2026-12-31 comes first, then every Monday and Thursday.
        let start = DayKey("2026-12-31")!
        func days(_ rule: RepeatRule) -> [String] {
            let schedule = Schedule(start: start, rule: rule, weekdays: [0, 3])
            return (0..<60).map { start.adding(days: $0) }.filter(schedule.occurs).prefix(4).map(\.string)
        }
        #expect(days(.weekly) == ["2026-12-31", "2027-01-04", "2027-01-07", "2027-01-11"])
        #expect(days(.biweekly) == ["2026-12-31", "2027-01-11", "2027-01-14", "2027-01-25"])
        #expect(self.days(.biweekly, from: "2026-12-26", count: 3) == ["2026-12-26", "2027-01-09", "2027-01-23"])
    }

    @Test func repeatsEverySoManyDays() {
        let start = DayKey("2026-12-26")!
        let schedule = Schedule(start: start, rule: .daily, end: DayKey("2027-01-15"), interval: 10)
        let found = (-20..<60).map { start.adding(days: $0) }.filter(schedule.occurs).map(\.string)
        #expect(found == ["2026-12-26", "2027-01-05", "2027-01-15"])
    }

    @Test func repeatsEverySoManyWeeksMonthsAndYears() {
        func next(_ rule: RepeatRule, _ interval: Int, from start: String, weekdays: Set<Int>? = nil) -> [String] {
            let schedule = Schedule(start: DayKey(start)!, rule: rule, weekdays: weekdays, interval: interval)
            var days: [String] = [], day = DayKey(start)!
            while days.count < 3, let found = schedule.next(from: day) {
                days.append(found.string)
                day = found.adding(days: 1)
            }
            return days
        }
        #expect(next(.weekly, 3, from: "2026-12-26") == ["2026-12-26", "2027-01-16", "2027-02-06"])
        // Thursday and Monday, where the weeks count from Monday.
        #expect(next(.weekly, 3, from: "2026-12-31", weekdays: [0, 3]) == ["2026-12-31", "2027-01-18", "2027-01-21"])
        #expect(next(.monthly, 3, from: "2026-11-30") == ["2026-11-30", "2027-02-28", "2027-05-30"])
        #expect(next(.yearly, 5, from: "2028-02-29") == ["2028-02-29", "2033-02-28", "2038-02-28"])
        // Every day between two times agrees.
        let schedule = Schedule(start: DayKey("2026-11-30")!, rule: .monthly, interval: 3)
        let days = (0..<400).map { schedule.start.adding(days: $0) }.filter(schedule.occurs).map(\.string)
        #expect(days == ["2026-11-30", "2027-02-28", "2027-05-30", "2027-08-30", "2027-11-30"])
    }

    @Test func nextSkipsRemovedDaysAndStopsAtTheEnd() {
        let schedule = Schedule(start: DayKey("2027-01-05")!, rule: .yearly, end: DayKey("2037-01-04"),
                                skipped: ["2032-01-05"], interval: 5)
        #expect(schedule.next(from: DayKey("2020-01-01")!)?.string == "2027-01-05")
        #expect(schedule.next(from: DayKey("2027-01-06")!) == nil)
        let done = Schedule(start: DayKey("2027-01-31")!, rule: .afterDone, interval: 1, afterDoneUnit: .month,
                            done: ["2027-01-31"], today: DayKey("2027-02-01")!)
        #expect(done.next(from: DayKey("2027-02-01")!)?.string == "2027-02-28")
    }

    @Test func choosesAnyPeriod() {
        let task = PlannerTask(title: "Dentist", day: DayKey("2027-01-04")!)
        // What older versions stored stays the same when nothing changes, with the days taken out of it.
        for rule in RepeatRule.allCases {
            task.repeatRule = rule
            task.skippedDays = ["2027-01-05"]
            let choice = task.repeats
            task.repeats = choice
            #expect(task.repeatRule == rule && task.repeats == choice && task.skippedDays == ["2027-01-05"])
        }
        task.repeatRule = .biweekly
        var choice = task.repeats
        #expect(choice.unit == .week && choice.count == 2)
        choice.count = 3
        task.repeats = choice
        #expect(task.repeatRule == .weekly && task.repeatInterval == 3 && task.repeats == choice)
        choice.unit = .day
        choice.count = 300
        choice.unit = .year
        #expect(choice.count == 99)
        #expect(RepeatChoice(rule: .weekdays).firstDay(from: DayKey("2027-01-02")!).string == "2027-01-04")
        task.repeatRule = nil
        #expect(task.repeats.kind == .never)
    }

    @Test func waitsUntilItIsDone() {
        let start = DayKey("2027-01-01")!
        func days(done: Set<String> = [], skipped: Set<String> = [], end: String = "", today: String) -> [String] {
            let schedule = Schedule(
                start: start, rule: .afterDone, end: DayKey(end), skipped: skipped, interval: 3, done: done,
                today: DayKey(today)!
            )
            return (-5..<40).map { start.adding(days: $0) }.filter(schedule.occurs).map(\.string)
        }
        #expect(days(today: "2026-12-30") == ["2027-01-01"])
        #expect(days(today: "2027-01-04") == ["2027-01-04"])
        #expect(days(done: ["2027-01-04"], today: "2027-01-04") == ["2027-01-04", "2027-01-07"])
        #expect(days(done: ["2027-01-04"], today: "2027-01-09") == ["2027-01-04", "2027-01-09"])
        #expect(days(skipped: ["2027-01-04"], today: "2027-01-04") == ["2027-01-07"])
        // After the last day nothing is left to do, and what was done stays.
        #expect(days(done: ["2027-01-04"], end: "2027-01-06", today: "2027-01-05") == ["2027-01-04"])
        #expect(days(end: "2027-01-06", today: "2027-01-06") == ["2027-01-06"])
        #expect(days(end: "2027-01-06", today: "2027-01-07") == [])
    }

    @Test func shortMonthsUseTheirLastDay() {
        #expect(days(.monthly, from: "2027-01-31", count: 4) == ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"])
        #expect(days(.yearly, from: "2028-02-29", count: 2) == ["2028-02-29", "2029-02-28"])
    }

    @Test func respectsStartEndAndSkippedDays() {
        let start = DayKey("2026-12-26")!
        let schedule = Schedule(start: start, rule: .daily, end: DayKey("2026-12-29"), skipped: ["2026-12-27"])
        let result = (-2..<6).map { start.adding(days: $0) }.filter(schedule.occurs).map(\.string)
        #expect(result == ["2026-12-26", "2026-12-28", "2026-12-29"])
    }
}

struct ReminderTests {
    private let day = DayKey(year: 2027, month: 1, day: 1)

    @Test func firesBeforeTheTask() {
        let time = Reminder.fireTime(day: day, startMinute: 9 * 60, minutesBefore: 15)
        #expect(time == WallTime(day: day, minute: 8 * 60 + 45))
        #expect((time.components.hour, time.components.minute) == (8, 45))
        #expect(time.components.timeZone == nil)
    }

    @Test func crossesIntoThePreviousDay() {
        let eve = DayKey(year: 2026, month: 12, day: 31)
        #expect(Reminder.fireTime(day: day, startMinute: 10, minutesBefore: 30) == WallTime(day: eve, minute: 1420))
        #expect(Reminder.fireTime(day: day, startMinute: 0, minutesBefore: 1440) == WallTime(day: eve, minute: 0))
        #expect(Reminder.fireTime(day: eve, startMinute: 1470, minutesBefore: 0) == WallTime(day: day, minute: 30))
    }

    @Test func plansTheSoonestAlertsFirst() {
        let daily = AlertSource(id: "daily", schedule: Schedule(start: day, rule: .daily), startMinute: 600,
                                minutesBefore: 0, doneDays: ["2027-01-02"])
        let once = AlertSource(id: "once", schedule: Schedule(start: DayKey("2027-01-03")!), startMinute: 540,
                               minutesBefore: 1440, doneDays: [])
        let past = AlertSource(id: "past", schedule: Schedule(start: day), startMinute: 500,
                               minutesBefore: 0, doneDays: [])
        let alerts = Reminder.nextAlerts(for: [daily, once, past], after: WallTime(day: day, minute: 550), limit: 4)
        #expect(alerts.map(\.id) == ["daily@2027-01-01", "once@2027-01-03", "daily@2027-01-03", "daily@2027-01-04"])
    }

    @Test func aSnoozedAlertComesBackOnce() {
        let now = WallTime(day: day, minute: 1435)
        let until = now.adding(minutes: 10)
        #expect(until == WallTime(day: DayKey("2027-01-02")!, minute: 5))
        let snooze = Snooze(sourceID: "late", day: day.string, startMinute: 1434, until: until)
        func alerts(start: Int = 1434, done: Set<String> = [], after: WallTime? = nil) -> [PlannedAlert] {
            let late = AlertSource(id: "late", schedule: Schedule(start: day, rule: .daily), startMinute: start,
                                   minutesBefore: 0, doneDays: done)
            return Reminder.nextAlerts(for: [late], after: after ?? now, snoozed: [snooze], limit: 2)
        }
        let later = WallTime(day: DayKey("2027-01-02")!, minute: 1434)
        #expect(alerts().map(\.time) == [until, later])
        #expect(alerts().map(\.id) == ["late@2027-01-01", "late@2027-01-02"])
        // Also planned again after midnight, when its day is yesterday.
        #expect(alerts(after: WallTime(day: DayKey("2027-01-02")!, minute: 1)).first?.time == until)
        #expect(alerts(after: until).first?.time == later)
        // Done, or moved to another time, in the meantime.
        #expect(alerts(done: [day.string]).first?.time == later)
        #expect(alerts(start: 600).first?.time == WallTime(day: DayKey("2027-01-02")!, minute: 600))
    }

    @Test func keepsOnlySnoozesThatStillCount() {
        let now = WallTime(day: day, minute: 600)
        func snooze(_ id: String, _ minute: Int) -> Snooze {
            Snooze(sourceID: id, day: day.string, startMinute: 500, until: WallTime(day: day, minute: minute))
        }
        let all = Snooze.adding(
            snooze("a", 660), to: [snooze("a", 610), snooze("b", 620), snooze("gone", 590)], now: now
        )
        #expect(all == [snooze("b", 620), snooze("a", 660)])
    }

    @Test func gathersTheAllDayTasksOfEachDay() {
        let once = PlannerTask(title: "Call the bank", day: day)
        let done = PlannerTask(title: "Done", day: day)
        done.setCompleted(true, on: day)
        let timed = PlannerTask(title: "Dentist", day: day)
        timed.startMinute = 600
        let weekly = PlannerTask(title: "Water the plants", day: day)
        weekly.repeatRule = .weekly
        weekly.isImportant = true
        weekly.setCompleted(true, on: day.adding(days: 7))
        let undated = PlannerTask(title: "Someday")

        let days = Reminder.allDayTasks([once, done, timed, weekly, undated], from: day, limit: 2)
        #expect(days.map(\.day) == [day, day.adding(days: 14)])
        #expect(days.map { $0.tasks.map(\.title) } == [["Water the plants", "Call the bank"], ["Water the plants"]])
    }
}

extension ReminderTests {
    @Test func remindsEveryDayUntilItIsDone() {
        func alerts(done: Set<String>) -> [String] {
            let schedule = Schedule(start: DayKey("2027-01-01")!, rule: .afterDone, interval: 3, done: done,
                                    today: DayKey("2027-01-02")!)
            let source = AlertSource(id: "plants", schedule: schedule, startMinute: 600, minutesBefore: 0, doneDays: done)
            let now = WallTime(day: DayKey("2027-01-02")!, minute: 660)
            return Reminder.nextAlerts(for: [source], after: now, limit: 2).map(\.id)
        }
        #expect(alerts(done: []) == ["plants@2027-01-03", "plants@2027-01-04"])
        #expect(alerts(done: ["2027-01-02"]) == ["plants@2027-01-05", "plants@2027-01-06"])
    }
}

struct RGBTests {
    @Test func readsAndWritesHex() {
        #expect(RGB(hex: "30C4FF")?.hex == "30C4FF")
        #expect(RGB(hex: "00000A")?.hex == "00000A")
        #expect(RGB(hex: "blue") == nil)
        #expect(RGB(hex: "+12345") == nil)
        #expect(RGB(red: 1.2, green: -0.1, blue: 0.5).hex == "FF0080")
    }

    @Test(arguments: ["30C4FF", "FFD400", "FF6B6B", "B08CFF", "4B1DDB", "777777", "E7055D", "2A0A78", "000000", "FFFFFF"])
    func textOnTheCurrentTaskCanBeRead(hex: String) throws {
        let color = try #require(RGB(hex: hex))
        #expect(color.flowShades.count == 4)
        for shade in color.flowShades {
            #expect(shade.contrast(with: color.text) >= 7)
            // The less important text on it.
            #expect(shade.contrast(with: shade.mixed(with: color.text, amount: 0.8)) >= 4.5)
        }
        for isNight in [false, true] {
            let fill = color.fillShades(isNight: isNight)
            for shade in [fill.passed, fill.left] { #expect(shade.contrast(with: isNight ? .white : .black) >= 7) }
        }
    }

    @Test func picksReadableText() {
        #expect(abs(RGB.black.contrast(with: .white) - 21) < 0.01)
        #expect(RGB(hex: "FFD400")?.text == .black)
        #expect(RGB(hex: "4B1DDB")?.text == .white)
    }

    @Test(arguments: ["FFFFFF", "000000", "FFD400", "4B1DDB", "808080", "FF0000"])
    func makesAnyColorReadable(hex: String) throws {
        let color = try #require(RGB(hex: hex))
        let page = try #require(RGB(hex: "F7F7F9")), card = try #require(RGB(hex: "161719"))
        #expect(color.adjusted(towards: .black, contrast: 4.5, on: page).contrast(with: page) >= 4.5)
        #expect(color.adjusted(towards: .white, contrast: 4.5, on: card).contrast(with: card) >= 4.5)
        #expect(color.contrast(with: color.text) >= 4.5)
        // A colour that is readable already stays as it was picked.
        if color.contrast(with: page) >= 4.5 {
            #expect(color.adjusted(towards: .black, contrast: 4.5, on: page) == color)
        }
    }
}

struct CenteredWeekTests {
    @Test func todayStaysInTheMiddle() {
        let today = DayKey(year: 2026, month: 12, day: 26)
        let week = today.week(centeredOn: today)
        #expect(week.map(\.day) == [23, 24, 25, 26, 27, 28, 29])
        #expect(week.allSatisfy { $0.week(centeredOn: today) == week })
        #expect(today.adding(days: 4).week(centeredOn: today).first?.string == "2026-12-30")
        #expect(today.adding(days: -4).week(centeredOn: today).last?.string == "2026-12-22")
    }
}

struct EveningTests {
    @Test(arguments: [(30, 45), (60, 30)])
    func windDownIsWholeAndEndsAtABedtimeAfterMidnight(bedtime: Int, length: Int) {
        let plan = SleepPlan(wake: 480, bedtime: bedtime, windDown: length)
        let windDown = TimelineItem(id: "w", start: plan.windDownStart, duration: length, runsPastMidnight: true)
        let rows = Timeline.rows(for: [windDown], wake: plan.wake, sleep: plan.bedtime)
        #expect(rows.map(\.content) == [.wake, .freeTime, .item(id: "w", overlapsEarlier: false), .sleep])
        #expect(rows[2].end - rows[2].start == length)
        #expect(rows[2].end == rows[3].start)
    }
}

struct HeightTests {
    @Test func longerTasksLookLongerUpToALimit() {
        #expect(Timeline.height(forDuration: 5) == Timeline.height(forDuration: 30))
        #expect(Timeline.height(forDuration: 60) < Timeline.height(forDuration: 90))
        #expect(Timeline.height(forDuration: 90) < Timeline.height(forDuration: 120))
        #expect(Timeline.height(forDuration: 480) == 200)
    }
}

struct LaneTests {
    @Test func overlappingItemsShareTheWidth() {
        let lanes = Timeline.lanes(for: [
            TimelineItem(id: "work", start: 540, duration: 480, allowsOverlap: true),
            TimelineItem(id: "a", start: 540, duration: 60),
            TimelineItem(id: "b", start: 570, duration: 60),
            TimelineItem(id: "c", start: 600, duration: 60),
            TimelineItem(id: "alone", start: 700, duration: 30),
        ])
        #expect(lanes["a"] == TimelineLane(index: 0, count: 2))
        #expect(lanes["b"] == TimelineLane(index: 1, count: 2))
        // Uses the lane that "a" left.
        #expect(lanes["c"] == TimelineLane(index: 0, count: 2))
        #expect(lanes["alone"] == TimelineLane(index: 0, count: 1))
        #expect(lanes["work"] == nil)
    }
}

struct TrackerTests {
    private func day(_ string: String) -> DayKey { DayKey(string)! }

    @Test func weekdaysLimitASchedule() {
        let schedule = Schedule(start: day("2026-12-26"), rule: .daily, weekdays: [0, 2])
        let result = (0..<10).map { day("2026-12-26").adding(days: $0) }.filter(schedule.occurs).map(\.string)
        #expect(result == ["2026-12-28", "2026-12-30", "2027-01-04"])
    }

    @Test func tasksDuringWorkDoNotOverlapIt() {
        let rows = Timeline.rows(for: [
            TimelineItem(id: "work", start: 540, duration: 480, allowsOverlap: true),
            TimelineItem(id: "call", start: 600, duration: 30),
            TimelineItem(id: "email", start: 615, duration: 30),
            TimelineItem(id: "run", start: 1080, duration: 30),
        ])
        #expect(rows.map(\.content) == [
            .item(id: "work", overlapsEarlier: false),
            .item(id: "call", overlapsEarlier: false),
            .item(id: "email", overlapsEarlier: true),
            .freeTime,
            .item(id: "run", overlapsEarlier: false),
        ])
    }

    @Test func bedtimeAfterMidnightEndsTheDay() {
        let plan = SleepPlan(wake: 480, bedtime: 30, windDown: 45)
        #expect(plan.bedtime == 1470)
        #expect(plan.windDownStart == 1425)
        #expect(plan.minutesAsleep == 450)
        let rows = Timeline.rows(for: [], wake: plan.wake, sleep: plan.bedtime)
        #expect(rows.map(\.content) == [.wake, .freeTime, .sleep])
        #expect(SleepPlan(wake: 420, bedtime: 1380).minutesAsleep == 480)
    }

    @Test func nudgesSkipBreaks() {
        let times = Nudges.times(from: 540, until: 1020, every: 60, breaks: [TimeSpan(start: 720, end: 780)])
        #expect(times == [600, 660, 780, 840, 900, 960])
        #expect(Nudges.times(from: 540, until: 1020, every: 0).isEmpty)
        #expect(Nudges.times(from: 1380, until: 1500, every: 30) == [1410])
    }

    @Test func paydays() {
        func paydays(_ frequency: PayFrequency, from first: String) -> [String] {
            (0..<70).map { day(first).adding(days: $0) }
                .filter { frequency.isPayday($0, first: day(first)) }.prefix(3).map(\.string)
        }
        #expect(paydays(.monthly, from: "2027-01-31") == ["2027-01-31", "2027-02-28", "2027-03-31"])
        #expect(paydays(.weekly, from: "2027-01-01") == ["2027-01-01", "2027-01-08", "2027-01-15"])
        #expect(paydays(.triweekly, from: "2027-01-01") == ["2027-01-01", "2027-01-22", "2027-02-12"])
        #expect(!PayFrequency.weekly.isPayday(day("2026-12-25"), first: day("2027-01-01")))
    }

    @Test func waterUnits() {
        #expect(WaterUnit.oz.ml(from: 8) == 237)
        #expect(WaterUnit.oz.amount(fromMl: 237) == 8)
        #expect(WaterUnit.ml.amount(fromMl: 250) == 250)
    }

    @Test func activitiesMakeTheWindDownLonger() {
        let schedule = SleepSchedule()
        schedule.windDown = 30
        #expect(schedule.plan.windDownStart == 1350)
        var reading = RoutineActivity(colorHex: "4B1DDB")
        reading.minutes = 10
        var paused = RoutineActivity(colorHex: "4B1DDB")
        paused.isActive = false
        schedule.windDownActivities = [reading, paused]
        #expect(schedule.plan.windDownStart == 1340)

        let today = day("2026-12-26")
        schedule.setDone(true, reading, on: today)
        #expect(schedule.isDone(reading, on: today))
        #expect(!schedule.isDone(.windDown, on: today))
        #expect(!schedule.isDone(reading, on: today.adding(days: 1)))
    }

    @Test func aTaskCanHaveMoreAlerts() {
        let task = PlannerTask(title: "Dentist", day: day("2026-12-28"))
        task.startMinute = 600
        task.extraAlerts = [60, 15]
        #expect(task.alertSources.isEmpty)
        task.alertMinutesBefore = 15
        #expect(task.alertSources.map(\.minutesBefore) == [15, 60])
        #expect(Set(task.alertSources.map(\.id)).count == 2)
    }
}
