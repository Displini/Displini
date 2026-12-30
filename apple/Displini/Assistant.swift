import DispliniKit
import Foundation
import SwiftData

struct ChatMessage: Identifiable {
    let id = UUID()
    let isFromPerson: Bool
    var text: String
    var proposals: [AssistantProposal] = []
    /// Proposals the person accepted.
    var accepted: Set<UUID> = []
}

/// Answers questions and proposes changes to the planner. Nothing changes until the person accepts it.
///
/// The ready-made questions are worked out here, so they are exact and work on every device. Only free
/// questions need the language model.
@MainActor
@Observable
final class Assistant {
    private(set) var messages: [ChatMessage] = []
    private(set) var isThinking = false
    @ObservationIgnored private let model = OnDeviceModel()
    /// Goes up when the conversation is cleared, so an answer that arrives later is dropped.
    @ObservationIgnored private var conversation = 0

    var availability: OnDeviceModel.Availability { model.availability }

    /// Forgets the conversation. The model itself remembers nothing between questions.
    func clear() {
        conversation += 1
        messages = []
    }

    // MARK: Free questions

    func ask(_ question: String, on day: DayKey, calendar: CalendarStore, context: ModelContext) async {
        guard !isThinking else { return }
        let history = messages.suffix(6).map(Self.remember)
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        let snapshot = planner.read(question: question, selected: day)
        let pending = messages.last.map { message in message.proposals.filter { !message.accepted.contains($0.id) } } ?? []
        messages.append(ChatMessage(isFromPerson: true, text: question))
        let clear = OnDeviceModel.clearReply(to: question, about: snapshot, pending: pending)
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
            let reply = try await model.answer(question, about: snapshot, history: history, pending: pending) { show($0) }
            var maker = ProposalMaker(snapshot: snapshot) { planner.day($0) }
            let isDutch = OnDeviceModel.isDutch(question)
            let spokenDays = SpokenTime(question, today: snapshot.now.day).days
            let ready = ReadyAnswers(now: snapshot.now, isDutch: isDutch, clock: TimeText.clock)
            switch reply {
            case .text(let text): show(text)
            case .left: show((spokenDays.isEmpty ? [day] : spokenDays).map { ready.left(on: planner.day($0)) }.joined(separator: "\n\n"))
            case .next: show(ready.next(in: snapshot))
            case .missed: show(ready.missed(in: snapshot))
            case .wasDone: show(ready.wasDone(question, in: snapshot) ?? AssistantWords.explain(.nothing, isDutch))
            case .quietestDay, .busiestDay:
                var isQuietest = false
                if case .quietestDay = reply { isQuietest = true }
                show(ready.compare((0..<7).map { planner.day(snapshot.now.day.adding(days: $0)) }, quietest: isQuietest))
            case .makeRoom:
                maker.makeRoom(on: max(spokenDays.first ?? day, snapshot.now.day))
                show(AssistantWords.makeRoom(isEmpty: maker.proposals.isEmpty, isDutch), maker.proposals)
            case .help: show(ready.abilities)
            case .accept:
                for proposal in pending { accept(proposal, context: context) }
                show(isDutch ? "Gedaan." : "Done.")
            case .dismiss:
                for index in messages.indices { messages[index].proposals.removeAll(where: pending.contains) }
                show(isDutch ? "Oké, ik laat het zo." : "Okay, I'll leave it as it is.")
            case .planDay:
                let planned = maker.planSoon(snapshot.missed + snapshot.reminders, on: day, limit: 6)
                show(AssistantWords.planDay(
                    isEmpty: maker.proposals.isEmpty, isTomorrow: planned != max(day, snapshot.now.day), isDutch
                ), maker.proposals)
            case .review: show(Self.review(planner, isDutch: isDutch))
            case .tracker: show(ready.tracker(question, planner.week, amount: Self.water))
            case .priorities: show(ready.priorities(in: snapshot))
            case .time: show(ready.times(of: question, in: snapshot) ?? AssistantWords.explain(.nothing, isDutch))
            case .agenda, .freeTime:
                let spoken = SpokenTime(question, today: snapshot.now.day)
                var isFreeTime = false
                if case .freeTime = reply { isFreeTime = true }
                show(ready.overview(
                    (spoken.days.isEmpty ? [day] : spoken.days).map(planner.day),
                    showsFreeTime: isFreeTime, length: spoken.duration, part: spoken.part
                ))
            case .changes(let requests):
                maker.add(requests, question: question, defaultDuration: Setting.newTaskDuration, pending: pending)
                if asked == conversation { withdraw(pending, replacedBy: maker.proposals) }
                let problems = maker.problems.map { AssistantWords.explain($0, isDutch) }
                let intro = AssistantWords.intro(maker.proposals, isDutch)
                show(([intro].compactMap { $0 } + problems).joined(separator: "\n\n"), maker.proposals)
            }
        } catch {
            show(Self.explain(error))
        }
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

    /// Everything that is still open, in the free time of the day.
    func planDay(_ day: DayKey, calendar: CalendarStore, context: ModelContext) {
        let planner = AssistantSnapshot(calendar: calendar, context: context)
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "Help me plan my day")))
        var maker = ProposalMaker(snapshot: planner.read(question: "", selected: day)) { planner.day($0) }
        let planned = maker.planSoon(planner.missed + planner.reminders, on: day, limit: 6)
        answer(AssistantWords.planDay(
            isEmpty: maker.proposals.isEmpty, isTomorrow: planned != max(day, planner.now.day), false
        ), maker.proposals)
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
        plan(planner.missed, on: DayKey(Date()), planner: planner, question: String(localized: "Catch up on missed tasks"),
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
        answer(entries.isEmpty ? none : maker.proposals.isEmpty ? full : fits, maker.proposals)
    }

    func tellWhatIsLeft(calendar: CalendarStore, context: ModelContext) {
        messages.append(ChatMessage(isFromPerson: true, text: String(localized: "What is left today?")))
        let day = AssistantSnapshot(calendar: calendar, context: context).day(DayKey(Date()))
        let now = TimeText.minute(of: Date())
        // A task stays until it is done. An event or a work day is over when its time is.
        let left = day.entries.filter { entry in
            !entry.isDone && (entry.taskID != nil || entry.start.map { $0 + entry.duration > now } ?? true)
        }
        guard !left.isEmpty else {
            return answer(day.entries.isEmpty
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
                task.skippedDays.append(day.string)
            } else {
                context.deleteWithPhotos(task)
            }
        case .add, .water: break
        }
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
