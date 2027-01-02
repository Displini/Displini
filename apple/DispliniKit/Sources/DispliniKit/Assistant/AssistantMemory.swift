import Foundation

/// What the conversation is about, so "move it to Friday" and "and tomorrow?" make sense.
///
/// A small model loses track of this when it has to find it in the earlier messages.
public struct AssistantMemory: Sendable {
    /// A question that waits for the day someone gets paid.
    public struct Waiting: Sendable {
        public let question: String
        public let requests: [AssistantRequest]
        public let pending: [AssistantProposal]
        public let defaultDuration: Int

        public init(question: String, requests: [AssistantRequest], pending: [AssistantProposal], defaultDuration: Int) {
            self.question = question
            self.requests = requests
            self.pending = pending
            self.defaultDuration = defaultDuration
        }
    }

    public enum FollowUp: Hashable, Sendable {
        case accept, dismiss
        case change(AssistantRequest.Kind, [String])
        /// The same question for another day.
        case again(SpokenGoal)
        case time(String)
    }

    /// Titles that were talked about last, in the order the person saw them.
    public private(set) var things: [String] = []
    /// The things are an answer such as "Tomorrow you have", so "it" can be any of them.
    private var isList = false
    private var overview: SpokenGoal?
    public var waiting: Waiting?
    /// The last answer was about anything but the planner.
    private var isChat = false

    public init() {}

    public mutating func chatted() { isChat = true }

    /// "Why is that?" or "give me another one", after such an answer.
    public func continuesChat(_ text: String) -> Bool {
        guard isChat, SpokenTime(text, today: DayKey(year: 2026, month: 1, day: 1)).days.isEmpty else { return false }
        let words = Set(ProposalMaker.plain(text).split(separator: " ").map(String.init))
        let back: Set = [
            "that", "this", "it", "its", "why", "more", "shorter", "longer", "simpler", "example", "examples", "another", "explain", "else",
            "dat", "dit", "het", "die", "waarom", "meer", "korter", "langer", "makkelijker", "voorbeeld", "voorbeelden", "uitleggen", "anders", "nog",
        ]
        return words.count <= 9 && !words.isDisjoint(with: back)
    }

    public mutating func talkedAbout(_ titles: [String]) {
        guard !titles.isEmpty else { return }
        (things, isList, overview, isChat) = (titles, false, nil, false)
    }

    public mutating func showed(_ goal: SpokenGoal, titles: [String]) {
        (things, isList, overview, isChat) = (titles, true, goal, false)
    }

    /// `pending` are suggestions that were not accepted, and `isAnswering` tells that they were the last thing said.
    public func followUp(_ text: String, pending: [AssistantProposal], isAnswering: Bool) -> FollowUp? {
        let response = SpokenGoal.response(text)
        if isAnswering, !pending.isEmpty {
            if response == .yes { return .accept }
            if response == .no { return .dismiss }
        }
        if response == .change {
            // After "Shall I move the groceries?", "on Friday instead" changes that, and "and Friday?" asks about another day.
            let opening = ProposalMaker.plain(text).split(separator: " ").first.map(String.init) ?? ""
            let changesSuggestion = overview == .makeRoom && isAnswering && !pending.isEmpty && !["and", "en", "what", "wat", "hoe"].contains(opening)
            if let overview, !changesSuggestion { return .again(overview) }
            let titles = subjects(of: text)
            return titles.isEmpty ? pending.last.map { .change(.moveTask, [$0.title]) } : .change(.moveTask, titles)
        }
        let titles = subjects(of: text)
        guard !titles.isEmpty else { return nil }
        if SpokenGoal.asksAboutIt(text) { return titles.count == 1 ? .time(titles[0]) : nil }
        switch SpokenGoal(text) {
        case .move: return .change(.moveTask, titles)
        case .finish: return .change(.finishTask, titles)
        case .delete:
            // A suggestion isn't in the planner yet, so there is nothing to delete.
            return pending.contains { titles.contains($0.title) } ? .dismiss : .change(.deleteTask, titles)
        case .time: return titles.count == 1 ? .time(titles[0]) : nil
        default: return nil
        }
    }

    /// The things that "it", "them" or "the second one" stand for.
    private func subjects(of text: String) -> [String] {
        guard !things.isEmpty else { return [] }
        let words = " " + ProposalMaker.plain(text) + " "
        if things.count > 1, !words.contains(" the first of "), !words.contains(" de eerste van ") {
            let places = [("first", 0), ("eerste", 0), ("second", 1), ("tweede", 1), ("third", 2), ("derde", 2), ("last", things.count - 1), ("laatste", things.count - 1)]
            for (word, place) in places where things.indices.contains(place) {
                if ["the", "de", "that", "die"].contains(where: { words.contains(" \($0) \(word) ") }), !words.contains(" \(word) week ") {
                    return [things[place]]
                }
            }
        }
        guard SpokenGoal.refersBack(text) else { return [] }
        if ["them", "ze", "both", "beide", "allebei", "allemaal", "all"].contains(where: { words.contains(" \($0) ") }) { return things }
        return isList && things.count > 1 ? [] : [things[things.count - 1]]
    }

    /// Whether the text says on which day someone gets paid, after the assistant asked.
    public static func payday(in text: String, today: DayKey) -> DayKey? {
        let spoken = SpokenTime(text, today: today)
        let words = ProposalMaker.plain(text).split(separator: " ").map(String.init)
        if spoken.days.count == 1 {
            let isAboutPay = !Set(words).isDisjoint(with: ["paid", "payday", "salary", "pay", "salaris", "loon", "betaald", "uitbetaald"])
            return isAboutPay || (SpokenGoal.refersBack(text) && !SpokenGoal.isQuestion(text)) ? max(spoken.days[0], today) : nil
        }
        // "25" or "elke 25e".
        guard words.count <= 3, let number = words.compactMap({ Int($0.prefix { $0.isNumber }) }).first, (1...31).contains(number) else { return nil }
        return (0..<62).map { today.adding(days: $0) }.first { $0.day == min(number, DayKey.daysIn(month: $0.month, year: $0.year)) }
    }
}
