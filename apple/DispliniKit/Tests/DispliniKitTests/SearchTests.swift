import Testing
@testable import DispliniKit

struct SearchTests {
    @Test func findsEveryWordInAnyOrder() {
        let query = SearchQuery("  cafe  lunch ")
        #expect(query.words == ["cafe", "lunch"])
        #expect(query.matches(["Lunch with Sam", "At Café Zuid"]))
        #expect(!query.matches(["Lunch with Sam"]))
        #expect(!query.matches([]))
    }

    @Test func findsNothingWithoutWords() {
        #expect(SearchQuery(" \n").isEmpty)
        #expect(!SearchQuery("").matches(["Lunch"]))
        #expect(!SearchQuery("").startsWords(of: "Food"))
    }

    @Test func findsPagesByTheStartOfAWord() {
        #expect(SearchQuery("foo").startsWords(of: "Food Calories"))
        #expect(SearchQuery("cal food").startsWords(of: "Food Calories"))
        #expect(!SearchQuery("ood").startsWords(of: "Food Calories"))
    }

    @Test func showsTheTextAroundTheWord() {
        let text = "Bring the blue folder,\nask about the insurance, and call the garage before five"
        #expect(SearchQuery("insurance").excerpt(of: text, around: 12) == "…about the insurance, and call…")
        #expect(SearchQuery("bring").excerpt(of: text, around: 10) == "Bring the blue…")
        #expect(SearchQuery("five").excerpt(of: text, around: 8) == "…before five")
        #expect(SearchQuery("dentist").excerpt(of: text) == nil)
        #expect(SearchQuery("lunch").excerpt(of: "Lunch") == "Lunch")
    }

    @Test func showsARepeatingTaskOnItsNextDay() {
        let today = DayKey(year: 2027, month: 1, day: 6)
        let task = PlannerTask(title: "Water plants", day: DayKey(year: 2026, month: 12, day: 1))
        #expect(task.searchDay(today: today) == DayKey(year: 2026, month: 12, day: 1))
        task.repeatRule = .weekly
        // 1 December 2026 is a Tuesday.
        #expect(task.searchDay(today: today) == DayKey(year: 2027, month: 1, day: 12))
        task.repeatEndString = "2026-12-20"
        #expect(task.searchDay(today: today) == DayKey(year: 2026, month: 12, day: 15))
        #expect(PlannerTask(title: "Buy milk").searchDay(today: today) == nil)
    }
}
