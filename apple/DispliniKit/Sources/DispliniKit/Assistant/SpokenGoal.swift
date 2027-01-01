import Foundation

/// What someone clearly wants from the assistant, read from fixed words in English and Dutch.
///
/// A small model often takes "Verplaats boodschappen" for a new task, so clear words go before the model.
public enum SpokenGoal: Sendable {
    case move, finish, delete, remind, logWater
    /// What is on the days that were named.
    case agenda
    /// What comes first from now.
    case next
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
    /// How to do or feel something, or a small job such as a translation, which is not in a planner.
    case advice
    case add
    case planDay
    /// What still has to be done on a day.
    case left
    /// What was not finished on earlier days.
    case missed
    /// Whether something was done.
    case wasDone
    case quietestDay, busiestDay
    /// The day is too full.
    case makeRoom
    /// What the assistant can do.
    case help

    /// Nil when the words leave room for doubt.
    public init?(_ text: String) {
        let words = " " + ProposalMaker.plain(text.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")) + " "
        func has(_ phrases: String...) -> Bool { phrases.contains { words.contains(" \($0) ") } }
        func starts(_ phrases: String...) -> Bool { phrases.contains { words.hasPrefix(" \($0) ") } }

        let whole = words.trimmingCharacters(in: .whitespaces)
        if ["help", "who are you", "what are you", "wie ben je", "wie ben jij", "wat ben je", "wat ben jij", "what can you do", "what can you do for me", "what do you do", "what can i ask", "what can i ask you", "how can you help me",
            "wat kun je", "wat kan je", "wat kun jij", "wat kan jij", "wat kun je allemaal", "wat kan je allemaal", "wat kan jij allemaal",
            "wat kun je doen", "wat kan je doen", "wat kun je voor me doen", "wat kan je voor me doen", "wat kan ik vragen",
            "wat kan ik je vragen"].contains(whole) {
            self = .help
            return
        }
        if ["done", "klaar", "gedaan", "finished"].contains(whole) {
            self = .finish
            return
        }
        if Self.wantsRoom(words) {
            self = .makeRoom
            return
        }
        if ["whats next", "what is next", "whats up next", "what comes next", "wat nu", "wat is het volgende", "wat komt er nu", "wat staat er nu op de planning",
            "wat is mijn volgende afspraak", "wat is mijn eerstvolgende afspraak", "whats my next appointment", "what is my next appointment",
            "whats my next task", "what do i have next"].contains(whole) {
            self = .next
            return
        }
        let isShownOpen = has("open") && has("nog", "still")
        if has("did i miss", "have i missed", "heb ik gemist", "gemiste taken", "missed tasks", "overdue", "achterstallig", "achterstallige", "blijven liggen",
               "left over from", "left from", "nog over van")
            || (isShownOpen && has("stond", "bleef", "was", "stayed"))
            || (has("last week", "yesterday", "vorige week", "gisteren") && has("left", "unfinished", "nog open", "niet af", "niet gedaan", "still open")) {
            self = .missed
            return
        }
        if starts("give me", "geef me", "geef mij"), has("idea", "ideas", "idee", "ideeen", "recipe", "recept", "suggestions", "suggesties") {
            self = .advice
            return
        }
        // "Heb de bank gesproken" is "Ik heb" without the "ik".
        let isShortened = starts("heb de", "heb het", "heb een", "heb mijn", "heb net") && !text.contains("?")
        let isQuestion = !isShortened && Self.isQuestion(text)
        // "Can you move the gym?" asks for something, but "When did I move the gym?" doesn't.
        let asksForAction = !isQuestion || starts("can", "could", "would", "will", "please", "kan", "kun", "kunnen", "wil", "zou")
            || has("can we do that", "can we do it", "can i do that", "can i do it", "could we do that", "could i do that")
            || starts("move", "delete", "remove", "cancel", "reschedule", "verplaats", "verzet", "verwijder", "schrap", "annuleer")

        let moment = SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1))
        let isShifted = moment.shift != nil || moment.dayShift != nil
        if asksForAction || isShifted {
            if has("remind me", "remind us", "dont forget", "dont let me forget", "do not forget", "herinner me", "vergeet niet", "niet vergeten") {
                self = .remind
                return
            }
            if has("take it off", "take that off", "take this off", "scrap it", "scrap that", "drop it", "drop that", "has been cancelled", "has been canceled",
                   "has been called off", "was cancelled", "was canceled", "is called off")
                || (!isQuestion && has("cant go to", "cannot go to", "cant come to", "not able to go to", "wont be at", "wont go to", "im not going to the"))
                || starts("delete", "remove", "cancel", "verwijder", "schrap", "annuleer", "wis")
                || has("you delete", "you remove", "you cancel", "please delete", "please remove", "please cancel")
                || (starts("kan", "kun", "wil", "haal") && has("verwijderen", "schrappen", "annuleren", "weg", "weghalen"))
                || (starts("haal", "take", "strike", "gooi") && has("van de lijst", "van mijn lijst", "eraf", "uit mijn agenda", "uit de planning", "uit mijn planning", "off my list", "off the list", "off my planner"))
                || (has("laat") && has("vervallen", "vallen")) || starts("skip") || (starts("sla") && has("over"))
                || (has("toch niet", "not going to", "after all") && has("ik", "i", "im", "we") && has("ga", "gaan", "going", "not"))
                || has("get rid of", "gaat niet door", "is cancelled", "is canceled", "is afgezegd", "no longer need", "no longer have")
                || (has("anymore", "any more") && has("dont need", "dont have", "dont want", "do not need"))
                || (has("niet meer", "geen") && has("hoef", "hoeft")) {
                self = .delete
                return
            }
            if (has("can we do that", "can we do it", "can i do that", "can i do it", "could we do that", "could i do that", "lets do that", "lets do it", "ill do that", "ill do it")
                    && !moment.days.isEmpty)
                || starts("move", "reschedule", "postpone", "shift", "verplaats", "verzet", "verschuif")
                || has("you move", "you reschedule", "please move", "please reschedule", "verplaatsen", "verzetten", "verschuiven", "uitstellen")
                || isShifted || (has("can wait", "kan wachten", "kunnen wachten", "doe ik", "this time", "deze keer") && !moment.days.isEmpty)
                || (starts("change", "switch", "swap", "wijzig", "verander", "wissel") && has("to", "naar") && !(moment.days.isEmpty && moment.times.isEmpty)) {
                self = .move
                return
            }
        }
        if !isQuestion, !starts("plan", "add", "schedule", "voeg"), has("instead", "doe maar", "in plaats van", "lukt niet", "red het niet", "niet halen")
            || (has("red") && has("ik", "we") && has("niet")) || has("wont make", "cant make", "wont manage") || starts("push", "schuif")
            || (starts("bring", "haal") && has("forward", "naar voren")) {
            self = .move
            return
        }
        if !isQuestion, moment.days.count == 1, Self.isBirthday(text) {
            self = .add
            return
        }
        // "I need to buy a present before 4 February."
        if !isQuestion, moment.deadline != nil || moment.isAfterPayday,
           has("need to", "have to", "must", "should", "want to", "gotta", "moet", "moeten", "wil") {
            self = .add
            return
        }
        // "Can you plan a run?" and "I want to run more, can you put it in my week?"
        if has("can you add", "can you plan", "can you put", "can you schedule", "could you add", "could you plan", "could you put", "could you schedule",
               "please add", "please plan", "please schedule") || (has("kun je", "kan je", "wil je") && has("inplannen", "toevoegen"))
            || (!isQuestion && starts("add", "plan", "schedule", "voeg"))
            || (!isQuestion && has("i want to", "i would like to", "id like to", "ik wil") && (moment.repeats != nil || moment.perWeek != nil)) {
            if has("plan my day", "plan my reminders", "plan mijn dag", "plan mijn herinneringen", "plan today", "plan vandaag") && words.split(separator: " ").count < 8 {
                self = .planDay
            } else if has("my list", "the list", "my reminders", "mijn lijst", "mijn lijstje", "de lijst", "mijn herinneringen", "de herinneringen", "mijn boodschappenlijst") {
                self = .remind
            } else {
                self = .add
            }
            return
        }
        if has("help me plan my day", "help me with my day", "help me mijn dag plannen", "help me mijn dag te plannen", "help met mijn dag") {
            self = .planDay
            return
        }
        if !isQuestion {
            let spoken = SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1))
            if starts("zet", "tel", "doe", "log", "noteer"), has("water"), SpokenWater.milliliters(in: text) != nil, spoken.times.isEmpty, spoken.repeats == nil {
                self = .logWater
                return
            }
            if starts("tick off", "check off", "cross off", "mark", "vink", "streep") || whole.hasSuffix(" check") || has("tick off", "afvinken", "as done", "als gedaan", "afstrepen") {
                self = .finish
                return
            }
            if spoken.days.isEmpty, spoken.times.isEmpty, starts("translate", "vertaal", "explain", "leg uit", "calculate", "bereken", "tell me", "vertel", "summarize")
                || (starts("write", "schrijf") && has("message", "berichtje", "bericht", "mail", "email", "poem", "gedicht", "text", "tekst", "card", "caption")) {
                self = .advice
                return
            }
            if SpokenGoal.isAboutDrinking(text), has("drank", "drunk", "drinking", "log", "gedronken", "dronk", "noteer", "had") {
                self = .logWater
                return
            }
            if has("i finished", "im done with", "i am done with", "i completed", "ive finished", "ive done", "ik ben klaar met", "is klaar", "is done")
                || (starts("ik heb", "ik heb net") && has("gedaan", "afgerond", "afgemaakt")) || starts("finished", "done with", "klaar met", "i did", "i just did", "i already did", "did that", "did it")
                || has("al gedaan")
                || (has("has been", "have been") && Self.isDoneWord(whole.split(separator: " ").last.map(String.init) ?? ""))
                || Self.saysItWasDone(words) || Self.isShortReport(words) {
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
        let spoken = SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1))
        let namesDay = !spoken.days.isEmpty || spoken.deadline != nil
        if namesDay, isQuestion, has("squeeze in", "fit in", "room for", "ruimte voor", "plek voor", "past er", "kwijt") || (has("fit") && has("can i")) {
            self = .freeTime
            return
        }
        if (namesDay && starts("anything", "iets", "nog iets") && !words.contains(" for "))
            || ((namesDay || has("my day", "mijn dag")) && (starts("run me through", "walk me through", "show me", "laat zien", "laat me zien")
                || (starts("hoe ziet", "hoe zien") && has("eruit", "uit")) || (starts("what does", "how does", "hows") && has("look", "looking")))) {
            self = .agenda
            return
        }
        guard isQuestion, !asksForAction else { return nil }
        defer { if self == .question, starts("when is", "what time is", "when was", "what time was", "wanneer is", "hoe laat is", "wanneer was", "hoe laat was", "hoe laat begint",
                                                    "what time does", "when do", "wanneer heb", "how long is", "how long does", "how long will", "hoe lang duurt", "until what time", "till what time", "tot hoe laat") { self = .time } }
        if starts("wat", "what"), has("vergeten", "forget") {
            self = .priorities
            return
        }
        if has("should i", "do i", "must i", "can i", "moet ik", "zal ik", "heb ik", "kan ik"),
           has("first", "eerst", "important", "belangrijk", "belangrijks", "belangrijke", "priority", "prioriteit") {
            self = .priorities
            return
        }
        if has("quietest", "least busy", "emptiest", "most free", "rustigste", "rustigst", "minst druk", "minst drukke") {
            self = .quietestDay
            return
        }
        if has("busiest", "most busy", "drukste", "drukst") {
            self = .busiestDay
            return
        }
        if has("tasks", "task", "taken", "to do", "todo", "todos", "doen"), has("left", "still", "remaining", "nog", "open", "over"),
           has("i", "ik", "are", "is", "zijn", "er", "my", "mijn"), !has("how do", "hoe") {
            self = .left
            return
        }
        if has("have i walked", "did i walk", "have i moved", "am i walking", "my walking"), !has("dog", "the gym") {
            self = .tracker
            return
        }
        if has("water", "waterdoel", "drink", "drank", "drunk", "gedronken", "drinken", "drinking", "steps", "step", "stappen", "stappendoel", "calories", "kcal", "calorieen", "eaten", "gegeten", "workouts"),
           has("i", "my", "ik", "mijn", "to go", "te gaan"), has("how much", "how many", "hoeveel", "enough", "genoeg", "goal", "doel", "waterdoel", "stappendoel", "average", "gemiddeld", "gemiddelde", "goed bezig", "on track", "doing well") {
            self = .tracker
            return
        }
        if has("free", "busy", "clear", "vrij", "druk") && (namesDay || has("am i free", "ben ik vrij"))
            || has("have time", "is there time", "heb ik tijd", "tijd heb ik") || (namesDay && has("heb ik") && has("tijd")) {
            self = .freeTime
            return
        }
        if namesDay, starts("what", "whats", "wat"), !has("should", "first", "eerst", "best", "beste", "zou"),
           has("have", "planned", "scheduled", "schedule", "calendar", "whats on", "is on", "happening", "staat", "heb", "gepland", "agenda", "planning", "doen") {
            self = .agenda
            return
        }
        if namesDay, has("anything", "something", "iets", "niets", "nothing", "wat"),
           starts("heb ik", "do i have", "have i got", "is there", "are there", "staat er", "is er") {
            self = .agenda
            return
        }
        let isAhead = spoken.days.contains { $0 > DayKey(year: 2026, month: 1, day: 1) }
        if !isAhead, !has("plan", "planned", "gepland", "move", "moved", "verplaatst", "add", "added", "toegevoegd"),
           starts("did i", "have i", "heb ik", "ben ik") {
            let last = whole.split(separator: " ").last.map(String.init) ?? ""
            // "Heb ik de bank al gebeld?", but not "Heb ik een tandarts?"
            if starts("did i", "have i") || Self.participles.contains(last) || Self.isParticiple(last) || has("klaar", "gedaan") {
                self = .wasDone
                return
            }
        }
        self = .question
    }

    /// By the first word when there is no question mark.
    public static func isQuestion(_ text: String) -> Bool {
        let first = ProposalMaker.plain(text.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")).split(separator: " ").first
        return text.contains("?") || [
            "what", "whats", "when", "how", "where", "which", "who", "why", "is", "are", "do", "does", "did", "am", "should",
            "wat", "wanneer", "hoe", "waar", "welke", "wie", "waarom", "hoeveel", "heb", "ben", "moet",
        ].contains(first.map(String.init) ?? "")
    }

    private static func wantsRoom(_ words: String) -> Bool {
        func has(_ phrases: [String]) -> Bool { phrases.contains { words.contains(" \($0) ") } }
        if has(["too much to do", "too much planned", "too much on my plate", "too many tasks", "te veel te doen", "teveel te doen", "te veel gepland",
                "teveel gepland", "te veel taken", "teveel taken", "too busy today", "te druk vandaag", "day is too full", "day is too busy",
                "dag is te vol", "breathing space", "breathing room", "a breather", "ruimte winnen", "ruimte maken", "ruimte vrijmaken", "wat lucht",
                "lighter day", "rustigere dag", "dag is te druk", "red niet alles", "red het niet allemaal", "cant do it all", "make room",
                "too much going on", "too much on today", "too much today", "too much for one day", "te veel vandaag", "te veel op een dag",
                "te veel op mijn bord", "loop vast", "swamped", "im overwhelmed today"]) { return true }
        // "Ik loop vandaag helemaal vast in mijn planning"
        if has(["loop", "zit"]), has(["vast"]), has(["planning", "agenda", "vandaag", "dag"]) { return true }
        // "Which of my tasks isn't urgent?"
        if has(["what", "which", "wat", "welke"]), has(["isnt urgent", "arent urgent", "not urgent", "least urgent", "can wait", "could wait", "niet dringend",
                "niet urgent", "minst dringend", "minst urgent", "kan wachten", "kunnen wachten", "kan wel wachten"]) { return true }
        // "What should I reschedule?", "Welke taken kan ik beter verzetten?"
        if has(["what", "which", "wat", "welke"]), !has(["what time"]), has(["i", "ik", "we"]), has(["can", "could", "should", "kan", "zou", "moet", "zal"]),
           has(["skip", "cancel", "drop", "postpone", "reschedule", "move", "push", "schrappen", "uitstellen", "verzetten", "overslaan", "afzeggen",
                "verplaatsen", "schuiven", "verschuiven", "doorschuiven"]) { return true }
        // "Is there anything that could go to another day?"
        if has(["anything", "something", "iets", "wat", "what"]), has(["to another day", "to tomorrow", "naar een andere dag", "naar morgen"]),
           has(["go", "wait", "move", "kan", "kunnen", "mag"]) { return true }
        // "My day is quite packed", but not "Is Thursday busy?" or "My day is not that full".
        let opening = words.split(separator: " ").first.map(String.init) ?? ""
        let subjects: Set = [
            "my", "today", "tomorrow", "i", "im", "this", "it", "its", "the", "mijn", "vandaag", "morgen", "ik", "de", "deze", "het", "mn", "pff", "help",
            "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "maandag", "dinsdag", "woensdag", "donderdag", "vrijdag",
            "zaterdag", "zondag",
        ]
        return subjects.contains(opening) && !has(["not", "isnt", "niet", "what", "which", "when", "how", "wat", "welke", "wanneer", "hoe"])
            && has(["day", "dag", "schedule", "planning", "week", "today", "tomorrow", "vandaag", "morgen", "agenda", "evening", "avond", "calendar", "planner"])
            && has(["packed", "jam packed", "full", "too full", "overloaded", "hectic", "busy", "vol", "volgepland", "overvol", "bomvol", "propvol", "druk", "hectisch"])
            && !has(["plan", "add", "full time", "busy with", "druk met", "free", "vrij"])
    }

    /// "Mam jarig 22 maart", but not "Buy a birthday card" or a party.
    public static func isBirthday(_ text: String) -> Bool {
        let words = Set(ProposalMaker.plain(text).split(separator: " ").map(String.init))
        return !words.isDisjoint(with: ["birthday", "bday", "jarig", "verjaardag"])
            && words.isDisjoint(with: ["buy", "kopen", "get", "halen", "party", "feest", "card", "kaart", "gift", "present", "cadeau", "call", "bellen", "bel",
                                       "bake", "bakken", "dinner", "eten", "before", "voor", "plan", "cake", "taart"])
    }

    /// Whether the text names nothing new, such as "delete it" or "when is that?".
    public static func refersBack(_ text: String) -> Bool {
        let spoken = SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1))
        let words = ProposalMaker.plain(spoken.rest).split(separator: " ").map(String.init)
        return words.allSatisfy { small.contains($0) || about.contains($0) }
    }

    /// Words that say what to do with "it".
    private static let about: Set<String> = [
        "never", "mind", "scrap", "forget", "about", "bit", "little", "slightly", "rid", "last", "vervallen", "vallen", "alweer", "was", "again", "weer", "start", "begint", "begin",
        "delete", "remove", "cancel", "verwijder", "verwijderen", "schrap", "schrappen", "annuleer", "wis", "weg", "haal", "skip",
        "drop", "postpone", "done", "finished", "finish", "did", "have", "ve", "heb", "gedaan", "klaar", "af", "vink", "tick",
        "off", "check", "mark", "as", "als", "is", "its", "when", "wanneer", "how", "long", "hoe", "laat", "lang", "duurt",
        "does", "take", "them", "ze", "both", "beide", "allebei", "allemaal", "all", "one", "die", "deze", "hem", "just", "net",
        "already", "al", "reschedule", "bring", "push", "need", "moet", "dont", "don", "t", "anymore", "meer", "hoeft", "hoef",
        "niet", "not", "and", "en", "my", "mijn", "get", "krijg", "day", "dag",
    ]

    /// What someone says about suggestions that wait for an answer.
    public enum Response: Sendable {
        case yes, no
        /// "No, on Friday instead" or "Maak er 16:00 van".
        case change
    }

    /// Nil when the text is about something else. Only means something while there are suggestions.
    public static func response(_ text: String) -> Response? {
        let whole = ProposalMaker.plain(text)
        let yes: Set = [
            "yes", "yes please", "yep", "yeah", "sure", "ok", "okay", "do it", "go ahead", "sounds good", "perfect", "great", "yes do it", "add it",
            "ja", "ja graag", "ja hoor", "ja doe maar", "doe maar", "prima", "goed", "is goed", "top", "ja is goed", "oke", "akkoord", "voeg toe",
        ]
        let no: Set = [
            "no", "nope", "no thanks", "no thank you", "never mind", "nevermind", "forget it", "dont", "leave it", "nee", "nee hoor", "nee dank je",
            "nee bedankt", "laat maar", "toch niet", "hoeft niet", "nee laat maar",
        ]
        if yes.contains(whole) { return .yes }
        if no.contains(whole) { return .no }
        // "Is that in the morning?" asks when it is, and changes nothing.
        if Self.asksAboutIt(text) { return nil }
        let spoken = SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1))
        guard !spoken.days.isEmpty || !spoken.times.isEmpty || spoken.shift != nil || spoken.dayShift != nil || spoken.part != nil || spoken.duration != nil
                || spoken.deadline != nil || spoken.isAfterPayday || spoken.latest != nil || spoken.wantsOther,
              spoken.repeats == nil else { return nil }
        // "What about Friday?" is about the same thing, "What do I have on Friday?" isn't.
        if let goal = SpokenGoal(text), [.agenda, .freeTime, .makeRoom].contains(goal) { return nil }
        // Nothing but a moment and small words, so it can't be a new task.
        return ProposalMaker.plain(spoken.rest).split(separator: " ").allSatisfy { small.contains(String($0)) } ? .change : nil
    }

    /// "Is it in the evening?", but not "Is it possible on Friday?" or "Is Friday better?".
    static func asksAboutIt(_ text: String) -> Bool {
        let words = ProposalMaker.plain(text).split(separator: " ").map(String.init)
        guard words.count > 2, ["is", "was"].contains(words[0]), ["it", "that", "this", "dat", "het"].contains(words[1]) else { return false }
        return Set(words).isDisjoint(with: ["possible", "ok", "okay", "better", "fine", "easier", "mogelijk", "beter", "goed", "handiger"])
    }

    private static func isDoneWord(_ word: String) -> Bool {
        ["paid", "done", "sent", "bought", "made", "written", "cut", "swept", "booked", "built"].contains(word)
            || (word.hasSuffix("ed") && !["planned", "scheduled", "moved", "cancelled", "canceled", "postponed", "delayed", "rescheduled", "changed", "added"].contains(word))
    }

    private static let small: Set<String> = [
        "no", "nee", "nope", "yes", "ja", "ok", "oke", "but", "maar", "instead", "make", "it", "maak", "er", "van", "het", "dan",
        "liever", "toch", "rather", "on", "at", "or", "of", "please", "graag", "can", "could", "you", "kan", "kun", "je", "do",
        "doe", "that", "dat", "this", "dit", "be", "to", "for", "change", "verander", "ook", "sorry", "actually", "eigenlijk",
        "better", "beter", "prefer", "i", "ik", "wil", "would", "let", "lets", "s", "set", "zet", "put", "move", "verplaats",
        "schuif", "verzet", "naar", "then", "een", "a", "the", "de", "what", "how", "about", "nog", "later", "earlier", "eerder",
        "time", "tijd", "in", "op", "om", "wat", "dacht", "tot", "until", "from", "vanaf", "past", "me", "evening", "morning",
        "afternoon", "avond", "ochtend", "middag", "m", "ll", "d", "and", "en", "plan", "schedule", "one", "die", "deze", "is",
        "moet", "needs", "need", "only", "pas", "alleen", "find", "zoek", "pick", "kies",
    ]

    private static let participles: Set<String> = [
        "gebeld", "gedaan", "gekocht", "betaald", "gemaild", "gestuurd", "verstuurd", "opgeruimd", "schoongemaakt", "gewassen", "gemaakt",
        "geschreven", "gelezen", "gesport", "geregeld", "besteld", "opgehaald", "gekookt", "gepoetst", "ingeleverd", "afgerond", "gestofzuigd",
        "gestreken", "gehaald", "weggebracht", "geweest", "klaar",
    ]

    /// "Paid the invoice!" or "Bank gebeld", with no "I" in front.
    private static func isShortReport(_ words: String) -> Bool {
        let parts = words.split(separator: " ").map(String.init)
        guard (2...6).contains(parts.count), !isAhead(words) else { return false }
        let verbs: Set = [
            "paid", "called", "bought", "cleaned", "sent", "emailed", "booked", "washed", "ordered", "cooked", "walked", "did", "went", "made", "wrote",
            "fixed", "ran", "completed", "submitted",
        ]
        // "Proposal done, finally", but not "Get the proposal done".
        if parts.contains(where: ["done", "gedaan", "klaar"].contains), ["get", "getting", "need", "not", "niet", "to", "want", "almost", "bijna", "well", "goed", "with"].allSatisfy({ !parts.contains($0) }) {
            return true
        }
        return verbs.contains(parts[0]) || (parts[0] == "just" && verbs.contains(parts[1])) || (parts[0] != "is" && participles.contains(parts[parts.count - 1]))
    }

    private static func isParticiple(_ word: String) -> Bool {
        word.count > 5 && word.contains("ge") && ["t", "d", "en"].contains { word.hasSuffix($0) }
    }

    /// "Ik heb de badkamer schoongemaakt", but not "Ik heb een feest gepland" or "Ik heb een gesprek".
    private static func saysItWasDone(_ words: String) -> Bool {
        guard words.hasPrefix(" ik heb ") || words.hasPrefix(" heb "), let last = words.split(separator: " ").last,
              !["gepland", "gesprekken", "gegevens"].contains(last), !isAhead(words) else { return false }
        return isParticiple(String(last))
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
        // "What should I cook tonight?" names a moment, but the planner has no answer to it.
        let asked = ProposalMaker.plain(text).split(separator: " ").map(String.init)
        let doing: Set<String> = ["cook", "eat", "wear", "make", "watch", "read", "buy", "say", "bring", "give", "write", "drink", "koken", "eten", "aantrekken", "kijken", "lezen"]
        if asked.count > 3, ["what", "wat"].contains(asked[0]), ["should", "can", "could", "shall", "zal", "kan", "moet"].contains(asked[1]),
           ["i", "we", "ik"].contains(asked[2]), !doing.isDisjoint(with: asked.dropFirst(3)), words.isDisjoint(with: planner) { return false }
        if !words.isDisjoint(with: planner) || ProposalMaker.names(titles, in: text)
            || !SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1)).days.isEmpty { return true }
        // "How do I boil an egg?" asks how something works.
        let first = ProposalMaker.plain(text).split(separator: " ").first.map(String.init) ?? ""
        if ["how", "why", "hoe", "waarom"].contains(first) { return false }
        // So does "What can I cook with eggs?".
        let start = ProposalMaker.plain(text)
        let plans: Set<String> = ["do", "doen", "start", "beginnen", "focus", "next", "finish", "afmaken"]
        if ["what should i ", "wat moet ik ", "wat zal ik "].contains(where: start.hasPrefix), words.isDisjoint(with: plans) { return false }
        if ["what can i ", "what could i ", "where can i ", "wat kan ik ", "waar kan ik "].contains(where: start.hasPrefix) { return false }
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
