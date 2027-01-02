import DispliniKit
import SwiftData
import SwiftUI

/// The AI tab. It starts with a few questions. Once something was asked today, it shows how the day stands
/// and one suggestion at a time, with the conversation below.
struct AssistantView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let assistant: Assistant
    @AppStorage(Setting.waterUnit) private var unit = WaterUnit.ml
    @AppStorage(Setting.assistantAskedOn) private var askedOn = 0
    @AppStorage(Setting.ideasSetAside) private var setAside = ""
    @State private var question = ""
    @State private var controlsHeight = 0.0
    /// The answers of which the person wants to pick the suggestions one by one.
    @State private var choosing: Set<UUID> = []
    @FocusState private var isAsking: Bool

    private static let end = "end"

    private var isReady: Bool { assistant.availability == .ready }

    /// Nothing was asked yet today. A conversation that goes on after midnight stays.
    private var isNew: Bool { assistant.messages.isEmpty && askedOn != selection.today.ordinal }

    private var idea: DayIdea? { assistant.ideas.first { !$0.isSetAside(in: setAside, on: selection.today) } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                #if os(iOS)
                PageHeader(sideWidth: 64) {
                    PageTitle(
                        title: String(localized: "AI"),
                        subtitle: CloudSync.isOn
                            ? String(localized: "Works on this device") : String(localized: "Stays on this device")
                    )
                    .accessibilityIdentifier("assistantTitle")
                } actions: {
                    EmptyView()
                }
                #endif
                conversation
            }
            .pageLook()
            .environment(\.hasQuietIcons, true)
            .navigationTitle("AI Assistant")
            // What was accepted no longer needs an idea.
            .onChange(of: assistant.messages.map(\.accepted.count)) { assistant.refresh(calendar: calendar, context: context) }
            .onChange(of: selection.today) { assistant.startDay() }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // The header has the bar's button, next to a larger title.
            .toolbar(.hidden, for: .navigationBar)
            #else
            .featuresMenu()
            #endif
        }
    }

    private var conversation: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isNew {
                        start.transition(.opacity)
                    } else {
                        overview.transition(.opacity)
                    }
                    ForEach(assistant.messages) { message in
                        bubble(message)
                            .id(message.id)
                            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                    if assistant.isThinking && assistant.messages.last?.isFromPerson != false {
                        ProgressView().padding(.leading, 12).accessibilityLabel("Thinking").transition(.opacity)
                    }
                }
                .overlay(alignment: .bottom) { Color.clear.frame(height: 1).id(Self.end) }
                .animation(.move, value: assistant.messages.count)
                .animation(.move, value: assistant.isThinking)
                .padding()
                .padding(.top, 8)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: assistant.messages.count) { scrollToEnd(scroll) }
            // The answer grows while it is written, and the suggestions come last.
            .onChange(of: assistant.isThinking) { scrollToEnd(scroll) }
            // A long question makes the field grow over the last message.
            .onChange(of: controlsHeight) { scrollToEnd(scroll) }
            .onChange(of: isAsking) { if isAsking { scrollToEnd(scroll) } }
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            controls.onGeometryChange(for: Double.self) { $0.size.height } action: { controlsHeight = $0 }
        }
        .clearsBottomBar()
    }

    // MARK: Top of the page

    private func headline(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).foregroundStyle(Color.muted) }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Before the first question of the day.
    private var start: some View {
        VStack(alignment: .leading, spacing: 24) {
            headline(String(localized: "Ask me"), status)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: size.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 12) {
                tile("When am I free?", "calendar") { tellFreeTime() }
                tile("Plan my reminders", "checklist") { planReminders() }
                tile("How was my week?", "chart.bar") { lookBack() }
                tile("What did I miss?", "clock.arrow.circlepath") { planMissed() }
            }
            .disabled(assistant.isThinking)
        }
    }

    private func tile(_ title: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol).font(.title3).foregroundStyle(Color.brandText).accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .cardBackground()
            .contentShape(.rect)
        }
        .buttonStyle(.pressCard)
    }

    /// After it.
    private var overview: some View {
        VStack(alignment: .leading, spacing: 24) {
            let today = assistant.today
            headline(
                today.left > 0 ? String(localized: "\(today.left) left today") : String(localized: "Nothing left today"),
                today.freeMinutes < 15 ? nil : String(localized: "You have \(TimeText.duration(today.freeMinutes)) free.")
            )
            if let idea {
                IdeaCard(idea: idea) {
                    withAnimation(.move) { assistant.carryOut(idea, calendar: calendar, context: context) }
                } onSetAside: {
                    withAnimation(.move) { setAside = idea.settingAside(in: setAside, on: selection.today) }
                }
                .disabled(assistant.isThinking)
                .id(idea.id)
                .transition(.opacity)
            } else {
                MailCard()
            }
        }
    }

    private func scrollToEnd(_ scroll: ScrollViewProxy) {
        guard !assistant.messages.isEmpty else { return }
        withAnimation(.move) { scroll.scrollTo(Self.end, anchor: .bottom) }
        // Once more when the keyboard or a growing field has settled, because only then the room is known.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.move) { scroll.scrollTo(Self.end, anchor: .bottom) }
        }
    }

    private var status: String {
        switch assistant.availability {
        case .ready:
            String(localized: "Pick one, or type what you want to know or plan.")
        case .needsAppleIntelligence:
            String(localized: "Pick one, or type what you want to plan. Turn on Apple Intelligence in Settings to ask me anything.")
        case .downloading:
            String(localized: "Pick one, or type what you want to plan. Apple Intelligence is still getting ready, and then you can ask me anything.")
        case .unsupported:
            String(localized: "Pick one, or type what you want to plan. Free questions need a device with Apple Intelligence.")
        }
    }

    // MARK: Asking

    /// What was just suggested comes first, so then there is nothing else to pick.
    private var showsQuestions: Bool { !isNew && assistant.messages.last?.hasOpenProposals != true }

    private var controls: some View {
        VStack(spacing: 12) {
            if showsQuestions {
                HStack(spacing: 8) {
                    // At a large size one button fills the width, so nobody would find the ones beside it.
                    if !size.isAccessibilitySize {
                        Button("Plan my day", action: planDay)
                        Button("When am I free?", action: tellFreeTime)
                    }
                    Menu {
                        if size.isAccessibilitySize {
                            Button("Plan my day", action: planDay)
                            Button("When am I free?", action: tellFreeTime)
                        }
                        Button("What is left today?") { assistant.tellWhatIsLeft(calendar: calendar, context: context) }
                        Button("Plan my reminders", action: planReminders)
                        Button("What did I miss?", action: planMissed)
                        Button("How was my week?", action: lookBack)
                    } label: {
                        Image(systemName: "ellipsis").frame(minHeight: 20)
                    }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .accessibilityLabel("More questions")
                    Spacer(minLength: 0)
                }
                .buttonStyle(QuestionButtonStyle())
                .disabled(assistant.isThinking)
                .padding(.horizontal)
                .transition(.opacity)
            }
            HStack(alignment: .bottom, spacing: 4) {
                TextField(
                    "Message", text: $question,
                    prompt: Text(hint).foregroundStyle(Color.muted),
                    axis: .vertical
                )
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .focused($isAsking)
                .accessibilityIdentifier("askAssistant")
                .onSubmit(send)
                .padding(.vertical, 14)
                .padding(.leading, 20)
                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(canSend ? Color.onBrand : Color.muted)
                        .frame(width: 38, height: 38)
                        .background(canSend ? Color.brand : Color("Tile"), in: .circle)
                        .frame(width: 50, height: 50)
                        .contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityLabel("Send")
                .disabled(!canSend)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .background { SoftSurface(shape: .rect(cornerRadius: 25, style: .continuous)) }
            .padding(.horizontal)
        }
        .frame(maxWidth: 640)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color("Page"))
        .animation(.move, value: showsQuestions)
    }

    private func planDay() { assistant.planDay(selection.day, calendar: calendar, context: context) }
    private func planReminders() { assistant.planReminders(on: selection.day, calendar: calendar, context: context) }
    private func planMissed() { assistant.planMissed(calendar: calendar, context: context) }
    private func tellFreeTime() { assistant.tellFreeTime(on: selection.day, calendar: calendar, context: context) }
    private func lookBack() { assistant.lookBack(calendar: calendar, context: context) }

    /// Short with large text, because a hint can't wrap.
    private var hint: LocalizedStringKey {
        if size.isAccessibilitySize { return isReady ? "Ask" : "Plan" }
        return isReady ? "Ask or plan anything" : "Plan something, like Lunch at 12:30"
    }

    // MARK: Messages

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        if message.isFromPerson {
            MessageText(text: message.text)
                .foregroundStyle(Color.onBrand)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.brand, in: .rect(
                    topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20,
                    style: .continuous
                ))
                .textSelection(.enabled)
                .padding(.leading, 40)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                MessageText(text: message.text).textSelection(.enabled).padding(.horizontal, 4)
                if !message.proposals.isEmpty { proposals(of: message) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Everything that an answer suggests, on one card with one button. With more than one suggestion they can
    /// also be picked one by one. What would be deleted always has its own button.
    private func proposals(of message: ChatMessage) -> some View {
        let open = message.openProposals
        // Once there are buttons beside the suggestions they stay there, also for the last one.
        let isPicking = message.proposals.count > 1
            && (choosing.contains(message.id) || message.proposals.contains(where: \.isDelete))
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(message.proposals) { proposal in
                proposalRow(
                    proposal, isAccepted: message.accepted.contains(proposal.id), hasButton: isPicking
                )
            }
            if !isPicking, open.count == 1, let proposal = open.first {
                let label = words(proposal)
                Button { accept(proposal) } label: {
                    Text(label.button)
                        .foregroundStyle(proposal.isDelete ? deleteColor : Color.onBrand)
                }
                .buttonStyle(WideButtonStyle(isMain: !proposal.isDelete))
                .accessibilityLabel("\(label.button) \(title(proposal))")
            } else if open.count > 1, !isPicking {
                HStack(spacing: 8) {
                    Button(all(open)) {
                        withAnimation(.move) { for proposal in open { assistant.accept(proposal, context: context) } }
                    }
                    .buttonStyle(WideButtonStyle(isMain: true))
                    Button("Choose") { withAnimation(.move) { _ = choosing.insert(message.id) } }
                        .buttonStyle(WideButtonStyle(isMain: false))
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(16)
        .cardBackground()
    }

    private func all(_ open: [AssistantProposal]) -> String {
        let verbs = Set(open.map { words($0).button })
        guard verbs.count == 1, let verb = verbs.first else { return String(localized: "Accept all \(open.count)") }
        return open.count == 2 ? String(localized: "\(verb) both") : String(localized: "\(verb) all \(open.count)")
    }

    private var deleteColor: Color { Color.red.mix(with: .black, by: colorScheme == .dark ? 0 : 0.2) }

    private func proposalRow(_ proposal: AssistantProposal, isAccepted: Bool, hasButton: Bool) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(emoji: proposal.emoji, color: .brand)
            VStack(alignment: .leading, spacing: 4) {
                Text(title(proposal)).font(.headline)
                Text(when(proposal)).font(.footnote).foregroundStyle(Color.muted)
                if let other = proposal.overlaps {
                    Label("At the same time as \(other)", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                }
                if case .add(let steps, _) = proposal.change {
                    ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                        Text("• \(step)").font(.footnote).foregroundStyle(Color.muted)
                    }
                }
            }
            Spacer(minLength: 0)
            let label = words(proposal)
            if isAccepted {
                Label(label.done, systemImage: "checkmark").font(.footnote).foregroundStyle(Color.muted)
            } else if hasButton {
                Button { accept(proposal) } label: {
                    Text(label.button).foregroundStyle(proposal.isDelete ? deleteColor : .primary)
                }
                .buttonStyle(.quiet)
                .accessibilityLabel("\(label.button) \(title(proposal))")
            }
        }
    }

    private func accept(_ proposal: AssistantProposal) {
        withAnimation(.move) { assistant.accept(proposal, context: context) }
    }

    private func words(_ proposal: AssistantProposal) -> (button: String, done: String) {
        switch proposal.change {
        case .add, .schedule: (String(localized: "Add"), String(localized: "Added"))
        case .move: (String(localized: "Move"), String(localized: "Moved"))
        case .finish: (String(localized: "Done"), String(localized: "Done"))
        case .delete: (String(localized: "Delete"), String(localized: "Deleted"))
        case .water: (String(localized: "Log"), String(localized: "Logged"))
        }
    }

    private func title(_ proposal: AssistantProposal) -> String {
        guard case .water(let ml) = proposal.change else { return proposal.title }
        return String(localized: "\(unit.amount(fromMl: ml)) \(unit.rawValue) of water")
    }

    private func when(_ proposal: AssistantProposal) -> String {
        guard let day = proposal.day else { return String(localized: "Reminder") }
        var parts: [String] = []
        if case .move(_, let from) = proposal.change, from != day {
            parts.append(String(localized: "From \(name(from)) to \(name(day))"))
        } else {
            parts.append(name(day))
        }
        if let start = proposal.start {
            let end = min(start + proposal.duration, Timeline.minutesPerDay)
            parts.append("\(TimeText.clock(start)) – \(TimeText.clock(end))")
        }
        if case .add(_, let repeats?) = proposal.change { parts.append(Self.name(repeats)) }
        return parts.joined(separator: ", ")
    }

    private func name(_ day: DayKey) -> String {
        day == selection.today
            ? String(localized: "Today") : day.date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private static func name(_ rule: RepeatRule) -> String {
        switch rule {
        case .daily: String(localized: "every day")
        case .weekdays: String(localized: "every weekday")
        case .weekly: String(localized: "every week")
        case .biweekly: String(localized: "every 2 weeks")
        case .monthly: String(localized: "every month")
        case .yearly: String(localized: "every year")
        // Neither proposes these, because they need a number of days.
        case .everyDays, .afterDone: String(localized: "repeats")
        }
    }

    private var canSend: Bool {
        !assistant.isThinking && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() {
        guard canSend else { return }
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        question = ""
        isAsking = false
        ask(text)
    }

    private func ask(_ text: String) {
        let day = selection.day
        Task { await assistant.ask(text, on: day, calendar: calendar, context: context) }
    }
}

/// A short question above the text field.
private struct QuestionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background { SoftSurface(shape: .capsule) }
            .contentShape(.capsule)
            .pressed(configuration.isPressed)
    }
}

/// Text in which the lines of a list wrap next to their bullet, not under it.
private struct MessageText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("• ") {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").accessibilityHidden(true)
                        Text(line.dropFirst(2))
                    }
                } else if !line.isEmpty {
                    Text(line)
                } else {
                    Color.clear.frame(width: 1, height: 4)
                }
            }
        }
    }
}
