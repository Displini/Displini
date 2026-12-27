import Foundation

/// What someone clearly wants from the assistant, read from fixed words in English and Dutch.
///
/// A small model often takes "Verplaats boodschappen" for a new task, so clear words go before the model.
public enum SpokenGoal: Sendable {
    case move, finish, delete, remind, logWater
    /// What is on the days that were named.
    case agenda
    /// When there is time, or whether something fits.
    case freeTime
    /// A number the trackers keep, such as steps.
    case tracker
    /// What to start with, or what is important.
    case priorities
    /// When something is, by its title.
    case time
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
                || (starts("ik heb", "ik heb net") && has("gedaan", "afgerond", "afgemaakt")) || starts("finished", "done with", "klaar met", "i did", "i just did")
                || Self.saysItWasDone(words) {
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
        defer { if self == .question, starts("when is", "what time is", "wanneer is", "hoe laat is", "when do", "wanneer heb") { self = .time } }
        if has("should i", "do i", "must i", "can i", "moet ik", "zal ik", "heb ik", "kan ik"),
           has("first", "eerst", "important", "belangrijk", "belangrijks", "belangrijke", "priority", "prioriteit") {
            self = .priorities
            return
        }
        if has("water", "drink", "drank", "drunk", "gedronken", "steps", "step", "stappen", "stappendoel", "calories", "kcal", "calorieen", "eaten", "gegeten", "workouts"),
           has("i", "my", "ik", "mijn"), has("how much", "how many", "hoeveel", "enough", "genoeg", "goal", "doel", "average", "gemiddeld", "gemiddelde") {
            self = .tracker
            return
        }
        let namesDay = !SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1)).days.isEmpty
        if has("free", "busy", "vrij", "druk") && (namesDay || has("am i free", "ben ik vrij"))
            || has("have time", "is there time", "heb ik tijd", "tijd heb ik") || (namesDay && has("heb ik") && has("tijd")) {
            self = .freeTime
            return
        }
        if namesDay, starts("what", "whats", "wat"), !has("should", "first", "eerst", "best", "beste", "zou"),
           has("have", "planned", "scheduled", "schedule", "calendar", "whats on", "is on", "happening", "staat", "heb", "gepland", "agenda", "planning", "doen") {
            self = .agenda
            return
        }
        self = .question
    }

    /// "Ik heb de badkamer schoongemaakt", but not "Ik heb een feest gepland" or "Ik heb een gesprek".
    private static func saysItWasDone(_ words: String) -> Bool {
        guard words.hasPrefix(" ik heb "), let last = words.split(separator: " ").last,
              !["gepland", "gesprekken", "gegevens"].contains(last), !isAhead(words) else { return false }
        return last.count > 5 && last.contains("ge") && ["t", "d", "en"].contains { last.hasSuffix($0) }
    }

    /// "I bought the card" or "I called the bank". Only worth something when a task has that name.
    public static func soundsDone(_ text: String) -> Bool {
        let words = ProposalMaker.plain(text).split(separator: " ").map(String.init)
        guard words.count > 2, words[0] == "i", !text.contains("?"), !isAhead(text) else { return false }
        let verb = ["just", "already"].contains(words[1]) ? words[2] : words[1]
        let others: Set = ["bought", "made", "wrote", "paid", "sent", "went", "got", "took", "read", "ran", "had", "brought", "cut", "swept"]
        return others.contains(verb) || (verb.hasSuffix("ed") && !["need", "needed", "wanted", "planned"].contains(verb))
    }

    private static func isAhead(_ text: String) -> Bool {
        let today = DayKey(year: 2026, month: 1, day: 1)
        return SpokenTime(text, today: today).days.contains { $0 > today }
    }

    /// Whether a question is about the person's planner, or nil when that is not clear.
    public static func isAboutPlanner(_ text: String, titles: [String]) -> Bool? {
        let words = Set(ProposalMaker.plain(text).split(separator: " ").map(String.init))
        let planner: Set<String> = [
            "planner", "planning", "plans", "planned", "gepland", "schedule", "scheduled", "calendar", "agenda", "task", "tasks",
            "taak", "taken", "reminder", "reminders", "herinnering", "herinneringen", "appointment", "appointments", "afspraak",
            "afspraken", "meeting", "meetings", "vergadering", "busy", "free", "druk", "vrij",
        ]
        if !words.isDisjoint(with: planner) || ProposalMaker.names(titles, in: text)
            || !SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1)).days.isEmpty { return true }
        // "How do I boil an egg?" asks how something works.
        let first = ProposalMaker.plain(text).split(separator: " ").first.map(String.init) ?? ""
        if ["how", "why", "hoe", "waarom"].contains(first) { return false }
        return words.isDisjoint(with: ["i", "im", "my", "me", "we", "our", "ik", "mijn", "mij", "wij", "ons", "onze"]) ? false : nil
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
