import DispliniKit
import Foundation

/// Texts that change each day.
enum DailyText {
    static func prompt(on day: DayKey) -> String { pick(from: prompts, on: day) }
    static func affirmation(on day: DayKey) -> String {
        if let birth = DayKey(UserDefaults.standard.string(forKey: Setting.birthDate) ?? ""),
           birth.month == day.month, birth.day == day.day {
            return String(localized: "Happy birthday! 🎂")
        }
        return pick(from: affirmations, on: day)
    }

    /// Never the same one twice in a row, or the one that is at the top of the day.
    static func encouragement(after last: String?, on day: DayKey) -> String {
        affirmations.filter { $0 != last && $0 != affirmation(on: day) }.randomElement() ?? affirmations[0]
    }

    static func quote(on day: DayKey) -> (text: String, author: String) {
        quotes[day.ordinal % quotes.count]
    }

    private static func pick(from texts: [String], on day: DayKey) -> String {
        texts[day.ordinal % texts.count]
    }

    static var prompts: [String] {
        [
            String(localized: "What are you grateful for today?"),
            String(localized: "What was the highlight of your day?"),
            String(localized: "What challenged you today and how did you handle it?"),
            String(localized: "What did you learn about yourself today?"),
            String(localized: "How did you take care of yourself today?"),
            String(localized: "What made you smile today?"),
            String(localized: "What would you like to improve tomorrow?"),
            String(localized: "What are you looking forward to?"),
            String(localized: "What made you proud today?"),
            String(localized: "How did you show kindness today?"),
        ]
    }

    private static var affirmations: [String] {
        [
            String(localized: "You are capable of amazing things today."),
            String(localized: "Every step forward is progress, no matter how small."),
            String(localized: "You have the strength to overcome any challenge."),
            String(localized: "Today is full of possibilities and opportunities."),
            String(localized: "You are exactly where you need to be right now."),
            String(localized: "Your positive energy creates positive outcomes."),
            String(localized: "You are growing stronger and wiser every day."),
            String(localized: "Believe in yourself - you've got this!"),
            String(localized: "You deserve all the good things coming your way."),
            String(localized: "Your efforts are making a difference."),
            String(localized: "You are worthy of success and happiness."),
            String(localized: "Trust the journey, even when you don't understand it."),
            String(localized: "You are enough, just as you are."),
            String(localized: "Your best is always good enough."),
            String(localized: "Today, you choose peace and positivity."),
            String(localized: "You have unlimited potential within you."),
            String(localized: "Every challenge is an opportunity to grow."),
            String(localized: "You are creating the life you want."),
            String(localized: "Your resilience is your superpower."),
            String(localized: "You radiate confidence and grace."),
        ]
    }

    /// Only quotes with a known source, because many popular ones were never said by the person they are credited to.
    private static let quotes: [(text: String, author: String)] = [
        ("The only way to do great work is to love what you do.", "Steve Jobs"),
        ("Your time is limited, so don't waste it living someone else's life.", "Steve Jobs"),
        ("I learned that courage was not the absence of fear, but the triumph over it.", "Nelson Mandela"),
        ("Do what you can, with what you've got, where you are.", "Bill Widener"),
        ("We are what we repeatedly do. Excellence, then, is not an act but a habit.", "Will Durant"),
        ("A journey of a thousand miles begins beneath one's feet.", "Lao Tzu"),
        ("We suffer more often in imagination than in reality.", "Seneca"),
        ("No great thing is created suddenly.", "Epictetus"),
        ("What stands in the way becomes the way.", "Marcus Aurelius"),
        ("Nothing can be changed until it is faced.", "James Baldwin"),
        ("I am not afraid of storms, for I am learning how to sail my ship.", "Louisa May Alcott"),
        ("It is never too late to be wise.", "Daniel Defoe"),
        // Walden
        ("Our life is frittered away by detail. Simplify, simplify.", "Henry David Thoreau"),
        // Circles
        ("Nothing great was ever achieved without enthusiasm.", "Ralph Waldo Emerson"),
        // Hamlet
        ("This above all: to thine own self be true.", "William Shakespeare"),
        // West India Emancipation speech, 1857
        ("If there is no struggle, there is no progress.", "Frederick Douglass"),
        // Poor Richard's Almanack, 1737
        ("Well done is better than well said.", "Benjamin Franklin"),
        // On the Shortness of Life
        ("It is not that we have a short time to live, but that we waste a lot of it.", "Seneca"),
        // Jane Eyre
        ("I am no bird; and no net ensnares me.", "Charlotte Brontë"),
        // Speech on Labor Day, 1903
        ("Far and away the best prize that life offers is the chance to work hard at work worth doing.",
         "Theodore Roosevelt"),
        // Aeneid, book 5
        ("They can because they think they can.", "Virgil"),
    ]
}
