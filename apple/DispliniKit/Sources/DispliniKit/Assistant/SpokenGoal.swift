import Foundation

/// What someone clearly wants from the assistant, read from fixed words in English and Dutch.
///
/// A small model often takes "Verplaats boodschappen" for a new task, so clear words go before the model.
public enum SpokenGoal: Sendable {
    case move, finish, delete, remind, logWater
    /// About anything, the planner or not.
    case question
    /// How the past days went.
    case review
    /// How to do or feel something, which is not in a planner.
    case advice

    /// Nil when the words leave room for doubt.
    public init?(_ text: String) {
        let words = " " + ProposalMaker.plain(text.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")) + " "
        func has(_ phrases: String...) -> Bool { phrases.contains { words.contains(" \($0) ") } }
        func starts(_ phrases: String...) -> Bool { phrases.contains { words.hasPrefix(" \($0) ") } }

        let isQuestion = text.contains("?") || starts(
            "what", "whats", "when", "how", "where", "which", "who", "why", "is", "are", "do", "does", "did", "am", "should",
            "wat", "wanneer", "hoe", "waar", "welke", "wie", "waarom", "hoeveel", "heb", "ben", "moet"
        )
        // "Can you move the gym?" asks for something, but "When did I move the gym?" doesn't.
        let asksForAction = !isQuestion || starts("can", "could", "would", "will", "please", "kan", "kun", "kunnen", "wil", "zou")
            || starts("move", "delete", "remove", "cancel", "reschedule", "verplaats", "verzet", "verwijder", "schrap", "annuleer")

        if asksForAction || SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1)).shift != nil {
            if has("remind me", "remind us", "dont forget", "dont let me forget", "do not forget", "herinner me", "vergeet niet", "niet vergeten") {
                self = .remind
                return
            }
            if starts("delete", "remove", "cancel", "verwijder", "schrap", "annuleer", "wis")
                || has("you delete", "you remove", "you cancel", "please delete", "please remove", "please cancel")
                || (starts("kan", "kun", "wil", "haal") && has("verwijderen", "schrappen", "annuleren", "weg", "weghalen")) {
                self = .delete
                return
            }
            if starts("move", "reschedule", "postpone", "shift", "verplaats", "verzet", "verschuif")
                || has("you move", "you reschedule", "please move", "please reschedule", "verplaatsen", "verzetten", "verschuiven", "uitstellen")
                || SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1)).shift != nil {
                self = .move
                return
            }
        }
        if !isQuestion {
            if SpokenGoal.isAboutDrinking(text), has("drank", "drunk", "drinking", "log", "gedronken", "dronk", "noteer", "had") {
                self = .logWater
                return
            }
            if has("i finished", "im done with", "i am done with", "i completed", "ive finished", "ive done", "ik ben klaar met", "is klaar", "is done")
                || (starts("ik heb", "ik heb net") && has("gedaan", "afgerond", "afgemaakt")) || starts("finished", "done with", "klaar met") {
                self = .finish
                return
            }
        }
        if has("my week", "mijn week", "last week", "vorige week", "afgelopen week", "past week"), has("how", "hoe", "review", "look back", "terugblik") {
            self = .review
            return
        }
        if has("tip", "tips", "advice", "advies") {
            self = .advice
            return
        }
        guard isQuestion, !asksForAction else { return nil }
        self = .question
    }

    public static func isAboutDrinking(_ text: String) -> Bool {
        SpokenWater.milliliters(in: text) != nil || ProposalMaker.plain(text).split(separator: " ").contains("water")
    }

    /// Whether free time matters for the answer.
    public static func isAboutTime(_ text: String) -> Bool {
        let words = ProposalMaker.plain(text).split(separator: " ").map(String.init)
        return !Set(words).isDisjoint(with: ["time", "free", "busy", "room", "space", "fit", "tijd", "vrij", "druk", "ruimte", "past", "passen", "plek"])
    }
}
