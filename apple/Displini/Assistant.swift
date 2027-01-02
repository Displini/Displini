import DispliniKit
import Foundation
import SwiftData

struct ChatMessage: Identifiable {
    let id = UUID()
    let date = Date()
    let isFromPerson: Bool
    var text: String
    var proposals: [AssistantProposal] = []
    /// Proposals the person accepted.
    var accepted: Set<UUID> = []

    var openProposals: [AssistantProposal] { proposals.filter { !accepted.contains($0.id) } }
    var hasOpenProposals: Bool { !openProposals.isEmpty }
}

/// Answers questions and proposes changes to the planner. Nothing changes until the person accepts it.
///
/// The ready-made questions are worked out here, so they are exact and work on every device. Only free
/// questions need the language model.
@MainActor
@Observable
final class Assistant {
    private(set) var messages: [ChatMessage] = [] {
        didSet {
            guard messages.count > oldValue.count, messages.last?.isFromPerson == true else { return }
            UserDefaults.standard.set(DayKey(Date()).ordinal, forKey: Setting.assistantAskedOn)
        }
    }
    private(set) var isThinking = false
    @ObservationIgnored private let model = OnDeviceModel()
    /// Goes up when the conversation is cleared, so an answer that arrives later is dropped.
    @ObservationIgnored private var conversation = 0
    /// What "it" and "and tomorrow?" are about.
    @ObservationIgnored private var memory = AssistantMemory()
    /// Named in this conversation. The Work tracker can keep it for good.
    @ObservationIgnored private var payday: DayKey?

    /// What it offers by itself.
    private(set) var ideas: [DayIdea] = []
    /// What is left today, for the top of the AI tab.
    private(set) var today = TodayCount()
    /// Goes up when an idea was chosen on another tab, so the app shows the answer.
    private(set) var requestsToShow = 0

    struct TodayCount: Equatable {
        var left = 0
        var freeMinutes = 0
    }

    var availability: OnDeviceModel.Availability { model.availability }

    /// Forgets the conversation. The model itself remembers nothing between questions.
    func clear() {
        conversation += 1
        messages = []
        memory = AssistantMemory()
        payday = nil
    }

    /// Puts away what was said on an earlier day, unless the person was still talking a moment ago.
    func startDay() {
        guard !isThinking, let last = messages.last?.date, DayKey(last) != DayKey(Date()), last.timeIntervalSinceNow < -1800
        else { return }
        clear()
    }

    // MARK: Ideas

    /// Works out what is worth offering now. It reads the whole planner, so not on every redraw.
    func refresh(calendar: CalendarStore, context: ModelContext) {
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        let now = planner.now
        let clash = planner.nextClash().map { DayIdea(.clash($0.day, $0.first.title, $0.second.title)) }
        ideas = [clash].compactMap(\.self) + planner.read(question: "", selected: now.day).ideas(usual: planner.usual(on: now.day))
        let day = planner.day(now.day)
        today = TodayCount(
            left: day.entries.filter { $0.taskID != nil && !$0.isDone }.count,
            freeMinutes: day.freeTime(now: now).reduce(0) { $0 + $1.end - $1.start }
        )
    }

    func carryOut(_ idea: DayIdea, calendar: CalendarStore, context: ModelContext) {
        guard !isThinking else { return }
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        let day = planner.now.day
        messages.append(ChatMessage(isFromPerson: true, text: idea.request))
        var maker = ProposalMaker(snapshot: planner.read(question: "", selected: day)) { planner.day($0) }
        let ready = ReadyAnswers(now: planner.now, isDutch: false, clock: TimeText.clock)
        switch idea.kind {
        case .clash: solveClash(with: &maker, planner: planner)
        case .planToday: planDay(day, with: &maker, planner: planner, isDutch: false)
        case .prepareTomorrow: planDay(day.adding(days: 1), with: &maker, planner: planner, isDutch: false)
        case .makeRoom:
            maker.makeRoom(on: day)
            memory.showed(.makeRoom, titles: maker.proposals.map(\.title))
            answer(ready.makeRoom(on: planner.day(day), proposals: maker.proposals), maker.proposals)
        case .usual:
            maker.addUsual(planner.usual(on: day), on: day)
            memory.talkedAbout(maker.proposals.map(\.title))
            answer(maker.proposals.isEmpty
                   ? String(localized: "Today has no room left for that.")
                   : String(localized: "You often do this on this day of the week. Shall I plan it?"), maker.proposals)
        }
    }

    /// The same from another tab.
    func show(_ idea: DayIdea, calendar: CalendarStore, context: ModelContext) {
        carryOut(idea, calendar: calendar, context: context)
        requestsToShow += 1
    }

    private func solveClash(with maker: inout ProposalMaker, planner: AssistantSnapshot) {
        guard let clash = planner.nextClash() else { return answer(String(localized: "Nothing is at the same time anymore.")) }
        let items = [clash.first, clash.second]
        let free = items.compactMap { item in clash.freeStarts[item.id].map { (item.title, $0) } }
        maker.solveClash(on: clash.day, titles: items.map(\.title), freeStarts: Dictionary(free) { first, _ in first })
        memory.talkedAbout(maker.proposals.map(\.title))
        let what = String(localized: "\(clash.day.title(today: planner.now.day)): \(clash.first.title) and \(clash.second.title) are at the same time.")
        let advice = maker.proposals.first.map { String(localized: "\($0.title) can best move. Shall I do that?") }
            ?? String(localized: "I can't move these myself. Open that day on the To Do page and tap the triangle to change one of them, or to take the day off.")
        answer("\(what) \(advice)", maker.proposals)
    }

    /// Says how the day could look, with a time for what is open.
    private func planDay(_ day: DayKey, with maker: inout ProposalMaker, planner: AssistantSnapshot, isDutch: Bool) {
        let planned = maker.planDay(day, usual: planner.usual(on: day))
        let ready = ReadyAnswers(now: planner.now, isDutch: isDutch, clock: TimeText.clock)
        memory.talkedAbout(maker.proposals.map(\.title))
        answer(ready.plan(for: planner.day(planned), proposals: maker.proposals), maker.proposals)
    }

    // MARK: Free questions

    func ask(_ question: String, on day: DayKey, calendar: CalendarStore, context: ModelContext) async {
        guard !isThinking else { return }
        let history = Self.history(messages)
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        var snapshot = planner.read(question: question, about: memory.things, selected: day)
        if let payday, snapshot.payday == nil, payday >= snapshot.now.day { snapshot.payday = payday }
        // A question in between doesn't make a suggestion go away, but "yes" is only about the last thing said.
        let isAnswering = messages.last?.hasOpenProposals ?? false
        let pending = messages.suffix(8).last(where: \.hasOpenProposals)?.openProposals ?? []
        messages.append(ChatMessage(isFromPerson: true, text: question))
        if hearPayday(question, snapshot: snapshot, planner: planner) { return }
        let clear = OnDeviceModel.clearReply(to: question, about: snapshot, pending: pending, memory: memory, isAnswering: isAnswering)
        guard availability == .ready || clear != nil else { return addTyped(question, snapshot: snapshot, planner: planner) }

        isThinking = true
        let asked = conversation
        defer { isThinking = false }
        var answerID: UUID?

        func show(_ text: String, _ proposals: [AssistantProposal] = []) {
            guard asked == conversation else { return }
            if let index = messages.firstIndex(where: { $0.id == answerID }) {
                messages[index].text = text
                messages[index].proposals = proposals
            } else {
                let message = ChatMessage(isFromPerson: false, text: text, proposals: proposals)
                answerID = message.id
                messages.append(message)
            }
        }

        do {
            let reply = try await model.answer(question, about: snapshot, history: history, pending: pending, memory: memory, isAnswering: isAnswering) {
                show($0)
            }
            guard asked == conversation else { return }
            var maker = ProposalMaker(snapshot: snapshot) { planner.day($0) }
            let isDutch = OnDeviceModel.isDutch(question)
            let spokenDays = SpokenTime(question, today: snapshot.now.day).days
            let ready = ReadyAnswers(now: snapshot.now, isDutch: isDutch, clock: TimeText.clock)
            switch reply {
            case .text(let text):
                if ReadyAnswers.smallTalk(question) == nil { memory.chatted() }
                show(text)
            case .left:
                let days = (spokenDays.isEmpty ? [day] : spokenDays).map(planner.day)
                show(days.map { ready.left(on: $0) }.joined(separator: "\n\n"))
                memory.showed(.left, titles: days.flatMap(\.entries).filter { $0.taskID != nil && !$0.isDone }.map(\.title))
            case .next: show(ready.next(in: snapshot))
            case .missed: show(ready.missed(in: snapshot))
            case .wasDone:
                memory.talkedAbout(Self.titles(in: question, snapshot))
                show(ready.wasDone(question, in: snapshot) ?? AssistantWords.explain(.nothing, isDutch))
            case .quietestDay, .busiestDay:
                var isQuietest = false
                if case .quietestDay = reply { isQuietest = true }
                show(ready.compare((0..<7).map { planner.day(snapshot.now.day.adding(days: $0)) }, quietest: isQuietest))
            case .makeRoom:
                let full = planner.day(max(spokenDays.first ?? Self.busiestDay(question, planner) ?? day, snapshot.now.day))
                maker.makeRoom(on: full.day)
                show(ready.makeRoom(on: full, proposals: maker.proposals), maker.proposals)
                memory.showed(.makeRoom, titles: maker.proposals.map(\.title))
            case .help: show(ready.abilities)
            case .accept:
                for proposal in pending { accept(proposal, context: context) }
                show(isDutch ? "Gedaan." : "Done.")
            case .dismiss:
                for index in messages.indices { messages[index].proposals.removeAll(where: pending.contains) }
                show(isDutch ? "Oké, ik laat het zo." : "Okay, I'll leave it as it is.")
            case .planDay:
                planDay(spokenDays.first ?? day, with: &maker, planner: planner, isDutch: isDutch)
            case .review: show(Self.review(planner, isDutch: isDutch))
            case .tracker: show(ready.tracker(question, planner.week, amount: Self.water))
            case .priorities: show(ready.priorities(in: snapshot))
            case .time(let text):
                memory.talkedAbout(Self.titles(in: text, snapshot))
                show(ready.times(of: text, in: snapshot) ?? AssistantWords.explain(.nothing, isDutch))
            case .agenda, .freeTime:
                let spoken = SpokenTime(question, today: snapshot.now.day)
                var isFreeTime = false
                if case .freeTime = reply { isFreeTime = true }
                // "This week" is every day until its end.
                let until = spoken.deadline.map { last in (0...min(max(last.ordinal - snapshot.now.day.ordinal, 0), 6)).map { snapshot.now.day.adding(days: $0) } }
                let days = (spoken.days.isEmpty ? until ?? [day] : spoken.days).map(planner.day)
                show(ready.overview(days, showsFreeTime: isFreeTime, length: spoken.duration, part: spoken.part))
                memory.showed(isFreeTime ? .freeTime : .agenda, titles: days.flatMap(\.entries).map(\.title))
            case .changes(let requests):
                maker.add(requests, question: question, defaultDuration: Setting.newTaskDuration, pending: pending)
                withdraw(pending, replacedBy: maker.proposals)
                if maker.problems.contains(.needsPayday) {
                    memory.waiting = AssistantMemory.Waiting(
                        question: question, requests: requests, pending: pending, defaultDuration: Setting.newTaskDuration
                    )
                }
                memory.talkedAbout(maker.proposals.isEmpty ? maker.problems.compactMap(\.title) : maker.proposals.map(\.title))
                show(Self.describe(maker, ready: ready, isDutch: isDutch), maker.proposals)
            }
        } catch {
            show(Self.explain(error))
        }
    }

    /// Goes on with what waited for a payday, when this is the answer to "Which day do you get paid?".
    private func hearPayday(_ text: String, snapshot: PlannerSnapshot, planner: AssistantSnapshot) -> Bool {
        guard let waiting = memory.waiting else { return false }
        memory.waiting = nil
        guard let day = AssistantMemory.payday(in: text, today: snapshot.now.day) else { return false }
        payday = day
        var known = snapshot
        known.payday = day
        var maker = ProposalMaker(snapshot: known) { planner.day($0) }
        maker.add(waiting.requests, question: waiting.question, defaultDuration: waiting.defaultDuration, pending: waiting.pending)
        withdraw(waiting.pending, replacedBy: maker.proposals)
        memory.talkedAbout(maker.proposals.map(\.title))
        let isDutch = OnDeviceModel.isDutch(waiting.question)
        let ready = ReadyAnswers(now: snapshot.now, isDutch: isDutch, clock: TimeText.clock)
        answer(Self.describe(maker, ready: ready, isDutch: isDutch), maker.proposals)
        return true
    }

    private static func describe(_ maker: ProposalMaker, ready: ReadyAnswers, isDutch: Bool) -> String {
        let reason = maker.proposals.count == 1 ? ready.reason(for: maker.proposals[0]) : nil
        let intro = AssistantWords.intro(maker.proposals, isDutch)
        let first = [reason, intro].compactMap { $0 }.joined(separator: " ")
        return ([first].filter { !$0.isEmpty } + maker.problems.map { AssistantWords.explain($0, isDutch) }).joined(separator: "\n\n")
    }

    /// The titles from the planner that a text names.
    private static func titles(in text: String, _ snapshot: PlannerSnapshot) -> [String] {
        ProposalMaker.names(ProposalMaker.candidates(in: snapshot, for: text), in: text) ? ProposalMaker.candidates(in: snapshot, for: text) : []
    }

    /// For "my week is packed", which names no day.
    private static func busiestDay(_ question: String, _ planner: AssistantSnapshot) -> DayKey? {
        guard question.lowercased().contains("week") else { return nil }
        let days = (0..<7).map { planner.day(planner.now.day.adding(days: $0)) }
        return days.max { $0.plannedMinutes < $1.plannedMinutes }?.day
    }

    /// The earlier messages, the newest last, within what the model can hold.
    private static func history(_ messages: [ChatMessage]) -> [String] {
        var lines: [String] = []
        var room = 1500
        for line in messages.suffix(12).reversed().map(remember) {
            room -= line.count
            guard room >= 0 else { break }
            lines.insert(line, at: 0)
        }
        return lines
    }

    /// Takes an earlier proposal away when a changed one comes in its place, so it can't be accepted twice.
    private func withdraw(_ pending: [AssistantProposal], replacedBy new: [AssistantProposal]) {
        let old = pending.filter { earlier in new.contains { $0.title == earlier.title && $0.change == earlier.change } }
        guard !old.isEmpty else { return }
        for index in messages.indices { messages[index].proposals.removeAll(where: old.contains) }
    }

    /// Without a model, a line such as "Dentist tomorrow 14:00" can still become a task.
    private func addTyped(_ text: String, snapshot: PlannerSnapshot, planner: AssistantSnapshot) {
        guard !text.contains("?") else {
            return answer(String(localized: "I can't answer free questions on this device, because they need Apple Intelligence. Try one of the buttons below, or type something to plan, like \u{201C}Dentist tomorrow 14:00\u{201D}."))
        }
        var maker = ProposalMaker(snapshot: snapshot) { planner.day($0) }
        maker.addTyped(text, defaultDuration: Setting.newTaskDuration)
        memory.talkedAbout(maker.proposals.map(\.title))
        if maker.problems.contains(.needsPayday) {
            let title = maker.typedTitle(text)
            memory.waiting = AssistantMemory.Waiting(
                question: text, requests: [AssistantRequest(kind: .addTask, title: title)], pending: [], defaultDuration: Setting.newTaskDuration
            )
        }
        if !maker.problems.isEmpty || maker.proposals.first?.deadline != nil {
            let isDutch = OnDeviceModel.isDutch(text)
            let ready = ReadyAnswers(now: snapshot.now, isDutch: isDutch, clock: TimeText.clock)
            return answer(Self.describe(maker, ready: ready, isDutch: isDutch), maker.proposals)
        }
        answer(maker.proposals.first?.day == nil
               ? String(localized: "Shall I add this to your reminders?")
               : String(localized: "Shall I plan this?"), maker.proposals)
    }

    /// One line about an earlier message, so the person can say "make it an hour later".
    private static func remember(_ message: ChatMessage) -> String {
        var line = "\(message.isFromPerson ? "Person" : "You"): \(message.text.prefix(300))"
        for proposal in message.proposals {
            let when = [proposal.day?.string, proposal.start.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }]
            let state = message.accepted.contains(proposal.id) ? "accepted" : "not accepted yet"
            line += " [suggested: \(proposal.title) \(when.compactMap { $0 }.joined(separator: " ")), \(state)]"
        }
        return line
    }

    // MARK: Ready-made questions

    private static func review(_ planner: AssistantSnapshot, isDutch: Bool) -> String {
        ReadyAnswers(now: planner.now, isDutch: isDutch, clock: TimeText.clock).review(planner.week, amount: water)
    }

    /// Milliliters in the person's own unit.
    private static func water(_ ml: Int) -> String {
        let unit = WaterUnit(rawValue: UserDefaults.standard.string(forKey: Setting.waterUnit) ?? "") ?? .ml
        return "\(unit.amount(fromMl: ml)) \(unit.rawValue)"
    }

    func lookBack(calendar: CalendarStore, context: ModelContext) {
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "How was my week?")))
        answer(Self.review(AssistantSnapshot(calendar: calendar, context: context), isDutch: false))
    }

    /// Everything that is still open, in the free time of the day, with pauses.
    func planDay(_ day: DayKey, calendar: CalendarStore, context: ModelContext) {
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "Plan my day")))
        var maker = ProposalMaker(snapshot: planner.read(question: "", selected: day)) { planner.day($0) }
        planDay(day, with: &maker, planner: planner, isDutch: false)
    }

    /// Puts open reminders into the day's free time.
    func planReminders(on day: DayKey, calendar: CalendarStore, context: ModelContext) {
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        plan(planner.reminders, on: day, planner: planner, question: String(localized: "Plan my reminders"),
             none: String(localized: "There is nothing to plan. You have no open reminders."),
             full: String(localized: "This day has no room left for your reminders."),
             some: planner.reminders.contains(where: \.isImportant)
                ? String(localized: "Your reminders fit into your free time like this. Important ones go first.")
                : String(localized: "Your reminders fit into your free time like this."))
    }

    /// Moves unfinished tasks from earlier days to today.
    func planMissed(calendar: CalendarStore, context: ModelContext) {
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        plan(planner.missed, on: DayKey(Date()), planner: planner, question: String(localized: "What did I miss?"),
             none: String(localized: "You're up to date. Nothing is left from earlier days."),
             full: String(localized: "Today has no room left for your missed tasks."),
             some: String(localized: "These tasks from earlier days still fit into today."))
    }

    private func plan(
        _ entries: [PlannerSnapshot.Entry], on day: DayKey, planner: AssistantSnapshot,
        question: String, none: String, full: String, some: String
    ) {
        messages.append(ChatMessage(isFromPerson: true, text: question))
        var maker = ProposalMaker(snapshot: planner.read(question: "", selected: day)) { planner.day($0) }
        let planned = maker.planSoon(entries, on: day, limit: 5)
        let fits = planned == max(day, planner.now.day)
            ? some : String(localized: "Today has no room left, but tomorrow does. It fits like this.")
        let others = entries.count - maker.proposals.count
        let rest = maker.proposals.count < 5 && others > 0
            ? " " + String(localized: "There is no room for everything. Still without a time: \(others).") : ""
        answer(entries.isEmpty ? none : maker.proposals.isEmpty ? full : fits + rest, maker.proposals)
    }

    func tellWhatIsLeft(calendar: CalendarStore, context: ModelContext) {
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "What is left today?")))
        let day = AssistantSnapshot(calendar: calendar, context: context).day(DayKey(Date()))
        let now = TimeText.minute(of: Date())
        // A task stays until it is done. An event or a work day is over when its time is.
        // Something from a calendar that takes all day, such as a holiday, is not something to do.
        let entries = day.entries.filter { $0.source != .event || $0.start != nil }
        let left = entries.filter { entry in
            !entry.isDone && (entry.taskID != nil || entry.start.map { $0 + entry.duration > now } ?? true)
        }
        guard !left.isEmpty else {
            return answer(entries.isEmpty
                          ? String(localized: "Nothing is planned for today.")
                          : String(localized: "Nothing is left. You're done for today."))
        }
        let lines = left.map { entry in "• \(entry.start.map { "\(TimeText.clock($0))  " } ?? "")\(entry.title)" }
        answer(([String(localized: "This is still open today:")] + lines).joined(separator: "\n"))
    }

    func tellFreeTime(on day: DayKey, calendar: CalendarStore, context: ModelContext) {
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "When am I free?")))
        let today = DayKey(Date())
        let now = WallTime(day: today, minute: TimeText.minute(of: Date()))
        let free = AssistantSnapshot(calendar: calendar, context: context).day(max(day, today)).freeTime(now: now, minimum: 30)
        let name = day <= today
            ? String(localized: "today") : day.date().formatted(.dateTime.weekday(.wide).day().month())
        guard !free.isEmpty else { return answer(String(localized: "You have no free half hour left \(name).")) }
        let lines = free.map { span in
            "• \(TimeText.clock(span.start)) – \(TimeText.clock(span.end)) (\(TimeText.duration(span.end - span.start)))"
        }
        answer(([String(localized: "You are free \(name):")] + lines).joined(separator: "\n"))
    }

    // MARK: Accepting

    func accept(_ proposal: AssistantProposal, context: ModelContext) {
        guard let index = messages.firstIndex(where: { $0.proposals.contains(proposal) }),
              !messages[index].accepted.contains(proposal.id) else { return }
        messages[index].accepted.insert(proposal.id)

        if case .water(let ml) = proposal.change {
            context.logWater(ml: ml, on: DayKey(Date()))
            return
        }
        if case .add(let steps, let repeats) = proposal.change {
            let task = PlannerTask(title: proposal.title, day: proposal.day)
            task.emoji = proposal.emoji
            task.startMinute = proposal.start
            task.durationMinutes = proposal.duration
            task.checklist = steps.map { ChecklistItem(text: $0) }
            task.repeatRule = repeats
            context.insert(task)
        } else {
            guard let id = proposal.taskID,
                  let task = try? context.fetch(FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.id == id })).first
            else { return replaceGone(index) }
            change(task, proposal, in: context)
        }
        Haptics.play(proposal.isDelete ? .warning : .success)
        context.saveNow()
    }

    private func change(_ task: PlannerTask, _ proposal: AssistantProposal, in context: ModelContext) {
        switch proposal.change {
        case .schedule, .move:
            guard let day = proposal.day else { return }
            // One day of a repeating task moves alone.
            if task.repeatRule != nil, case .move(_, let from) = proposal.change {
                let copy = task.detachedCopy(on: from, start: proposal.start ?? 0)
                copy.day = day
                copy.startMinute = proposal.start
                context.insert(copy, withPhotosOf: task)
            } else {
                task.day = day
                task.startMinute = proposal.start
            }
        case .finish:
            task.setCompleted(true, on: proposal.day)
        case .delete:
            if task.repeatRule != nil, let day = proposal.day {
                context.skip(task, on: day) { self.takeBack(proposal) }
            } else {
                context.deleteWithUndo(task, title: task.title) { self.takeBack(proposal) }
            }
        case .add, .water: break
        }
    }

    /// After Undo, so the chat no longer says that it is done.
    private func takeBack(_ proposal: AssistantProposal) {
        guard let index = messages.firstIndex(where: { $0.accepted.contains(proposal.id) }) else { return }
        messages[index].accepted.remove(proposal.id)
    }

    /// The task was deleted after the assistant proposed the change.
    private func replaceGone(_ index: Int) {
        messages[index].text += "\n\n" + String(localized: "That task is no longer in your planner.")
    }

    // MARK: Words

    private func answer(_ text: String, _ proposals: [AssistantProposal] = []) {
        messages.append(ChatMessage(isFromPerson: false, text: text, proposals: proposals))
    }

    private static func explain(_ error: any Error) -> String {
        switch error as? OnDeviceModel.Failure {
        case .declined: String(localized: "I can't help with that. Try asking it in a different way.")
        case .unsupportedLanguage: String(localized: "I don't know this language yet. Try English or Dutch.")
        case .simulator: String(localized: "Apple's AI doesn't work in this simulator. Try this question on a real device or in the Mac app.")
        case .busy: String(localized: "I'm busy right now. Try again in a moment.")
        case .other, nil: String(localized: "Something went wrong with that answer. Try again, or ask it in a shorter way.")
        }
    }
}

extension AssistantProposal {
    var isDelete: Bool {
        if case .delete = change { true } else { false }
    }
}
