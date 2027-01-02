import Foundation
import Testing
@testable import DispliniKit

struct SharedItemTests {
    @Test func readsAPageFromABrowser() {
        let draft = SharedDraft(text: "Banana bread", link: URL(string: "https://www.example.com/bread"))
        #expect(draft.title == "Banana bread")
        #expect(draft.notes == "https://www.example.com/bread")
        #expect(SharedDraft(text: "", link: URL(string: "https://www.example.com/bread")).title == "example.com")
    }

    @Test func findsALinkInTheText() {
        let draft = SharedDraft(text: "Look at this!\nhttps://example.com/a?b=1.", link: nil)
        #expect(draft.title == "Look at this!")
        #expect(draft.notes.hasSuffix("https://example.com/a?b=1"))
        #expect(WebLink.first(in: "see (https://example.com/a) now")?.absoluteString == "https://example.com/a")
        #expect(WebLink.first(in: "https://en.wikipedia.org/wiki/Bread_(food)")?.absoluteString == "https://en.wikipedia.org/wiki/Bread_(food)")
        #expect(WebLink.first(in: "ftp://example.com") == nil)
    }

    @Test func keepsAllOfALongText() {
        let text = "First line\nand the second"
        #expect(SharedDraft(text: text, link: nil) .title == "First line")
        #expect(SharedDraft(text: text, link: nil).notes == text)
        let long = String(repeating: "word ", count: 60).trimmingCharacters(in: .whitespaces)
        #expect(SharedDraft(text: long, link: nil).title.count <= 121)
        #expect(SharedDraft(text: long, link: nil).notes == long)
    }

    @Test func becomesATask() {
        let day = DayKey(year: 2027, month: 1, day: 3)
        let item = SharedItem(title: "Read this", notes: "https://example.com", day: day)
        #expect(item.task.id == item.id)
        #expect(item.task.day == day)
        #expect(item.task.startMinute == nil)
        #expect(SharedItem(title: "Later", notes: "", day: nil).task.day == nil)
    }
}
