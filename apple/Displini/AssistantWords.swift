import DispliniKit
import Foundation

/// What the assistant says about changes, in the language of the question.
enum AssistantWords {
    /// Nil when there is nothing to accept.
    static func intro(_ proposals: [AssistantProposal], _ isDutch: Bool) -> String? {
        guard let first = proposals.first else { return nil }
        let isOne = proposals.count == 1
        switch first.change {
        case .add, .schedule:
            if isOne, first.day == nil { return isDutch ? "Zal ik dit bij je herinneringen zetten?" : "Shall I add this to your reminders?" }
            return isOne ? (isDutch ? "Zal ik dit plannen?" : "Shall I plan this?")
                : (isDutch ? "Dit kan ik voor je plannen." : "I can plan these for you.")
        case .move: return isDutch ? "Zal ik dit verplaatsen?" : "Shall I move this?"
        case .finish: return isDutch ? "Goed bezig! Zal ik dit afvinken?" : "Well done! Shall I tick this off?"
        case .delete: return isDutch ? "Weet je zeker dat dit weg mag?" : "Are you sure you want to delete this?"
        case .water: return isDutch ? "Zal ik dit noteren?" : "Shall I log this?"
        }
    }

    static func planDay(isEmpty: Bool, isTomorrow: Bool, _ isDutch: Bool) -> String {
        if isTomorrow, !isEmpty {
            return isDutch
                ? "Vandaag is er geen ruimte meer. Dit staat nog open en past morgen in je vrije tijd."
                : "Today has no room left. This is still open and fits into your free time tomorrow."
        }
        if isEmpty {
            return isDutch
                ? "Je hebt geen open herinneringen of gemiste taken die nog passen. Vertel me wat je wilt doen, dan zoek ik er tijd voor."
                : "You have no open reminders or missed tasks that still fit. Tell me what you want to do, and I'll find time for it."
        }
        return isDutch
            ? "Dit staat nog open en past in je vrije tijd. Wil je nog iets anders doen? Typ het, dan zoek ik er tijd voor."
            : "This is still open and fits into your free time. Want to do something else too? Type it, and I'll find time for it."
    }

    static func explain(_ problem: ProposalMaker.Problem, _ isDutch: Bool) -> String {
        switch problem {
        case .notFound(let title):
            isDutch ? "Ik kan \u{201C}\(title)\u{201D} niet vinden in je planner." : "I couldn't find \u{201C}\(title)\u{201D} in your planner."
        case .isEvent(let title):
            isDutch
                ? "\u{201C}\(title)\u{201D} komt uit een gekoppelde agenda. Verander het in de app van die agenda."
                : "\u{201C}\(title)\u{201D} comes from a connected calendar, so change it in that calendar's own app."
        case .alreadyPlanned(let title):
            isDutch ? "\u{201C}\(title)\u{201D} staat al in je planner." : "\u{201C}\(title)\u{201D} is already in your planner."
        case .needsTime(let title):
            isDutch
                ? "Waar wil je \u{201C}\(title)\u{201D} naartoe verplaatsen? Noem de titel met een dag of tijd."
                : "Where do you want to move \u{201C}\(title)\u{201D}? Name the title with a day or time."
        case .alreadyDone(let title):
            isDutch ? "\u{201C}\(title)\u{201D} is al klaar." : "\u{201C}\(title)\u{201D} is already done."
        case .noRoom(let title):
            isDutch
                ? "Er is geen ruimte meer voor \u{201C}\(title)\u{201D}. Noem een andere dag, of een tijd om het toch te plannen."
                : "There is no room left for \u{201C}\(title)\u{201D}. Name another day, or a time to plan it anyway."
        case .needsPayday:
            isDutch
                ? "Op welke dag krijg je je geld? Dan plan ik het daarna. Zet je betaaldag aan bij Work, dan hoef ik het niet nog eens te vragen."
                : "Which day do you get paid? Then I'll plan it after that. Turn on your payday in Work, and I won't have to ask again."
        case .paydayTooLate(let day):
            isDutch
                ? "Je geld komt pas op \(day.date().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "nl")))), en dat is te laat. Daarom koos ik een dag ervoor."
                : "You get paid on \(day.date().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en")))), which is too late for this. So I picked a day before it."
        case .nothingToFinish:
            isDutch
                ? "Goed gedaan! Dit staat niet in je planner, dus er is niets om af te vinken."
                : "Well done! It isn't in your planner, so there is nothing to tick off."
        case .nothing:
            isDutch
                ? "Ik weet niet welke taak je bedoelt. Noem de titel, dan regel ik het."
                : "I'm not sure which task you mean. Name its title and I'll take care of it."
        }
    }
}
