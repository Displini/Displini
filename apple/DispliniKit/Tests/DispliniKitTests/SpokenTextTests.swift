import Testing
@testable import DispliniKit

struct SpokenTextTests {
    @Test func followsTheWordsWhileSomeoneTalks() {
        var spoken = SpokenText()
        spoken.hear("Today", isEnd: false)
        spoken.hear("Today was", isEnd: false)
        spoken.hear("Today was fun.", isEnd: true)
        #expect(spoken.text == "Today was fun.")
    }

    @Test func keepsWhatWasSaidBeforeAPause() {
        var spoken = SpokenText()
        spoken.hear("Today was fun.", isEnd: true)
        spoken.hear("Then", isEnd: false)
        spoken.hear("Then I slept.", isEnd: true)
        spoken.hear("", isEnd: true)
        spoken.hear("Good night", isEnd: false)
        #expect(spoken.text == "Today was fun. Then I slept. Good night")
    }

    @Test func doesNotRepeatWhatComesBackAsAWhole() {
        var spoken = SpokenText()
        spoken.hear("Today was fun", isEnd: true)
        spoken.hear("Today was fun, then I slept", isEnd: false)
        #expect(spoken.text == "Today was fun, then I slept")
    }

    @Test func goesBehindWhatWasWritten() {
        var spoken = SpokenText()
        #expect(spoken.added(to: "Hello") == "Hello")
        spoken.hear("there", isEnd: false)
        #expect(spoken.added(to: "Hello") == "Hello there")
        #expect(spoken.added(to: "Hello\n") == "Hello\nthere")
        #expect(spoken.added(to: "") == "there")
    }
}
