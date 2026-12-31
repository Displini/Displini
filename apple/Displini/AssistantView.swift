import DispliniKit
import SwiftData
import SwiftUI

/// The AI tab.
struct AssistantView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let assistant: Assistant
    @AppStorage(Setting.waterUnit) private var unit = WaterUnit.ml
    @State private var question = ""
    @State private var controlsHeight = 0.0
    @FocusState private var isAsking: Bool

    private static let end = "end"

    private var isReady: Bool { assistant.availability == .ready }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        welcome
                        ForEach(assistant.ideas) { idea in
                            IdeaCard(idea: idea) {
                                withAnimation(.move) { assistant.carryOut(idea, calendar: calendar, context: context) }
                            }
                            .disabled(assistant.isThinking)
                        }
                        MailCard()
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
            .pageLook()
            .navigationTitle("AI Assistant")
            // What was accepted no longer needs an idea.
            .onChange(of: assistant.messages.map(\.accepted.count)) { assistant.refresh(calendar: calendar, context: context) }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .featuresMenu()
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(headline, systemImage: "sparkles").font(.headline)
            Text(status).font(.subheadline).foregroundStyle(Color.muted)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var headline: LocalizedStringKey {
        let today = assistant.today
        guard today.left > 0 else { return "I can help you plan your day." }
        let free = TimeText.duration(today.freeMinutes)
        return today.freeMinutes < 15 ? "\(today.left) left today" : "\(today.left) left today, and \(free) free"
    }

    private func scrollToEnd(_ scroll: ScrollViewProxy) {
        withAnimation(.move) { scroll.scrollTo(Self.end, anchor: .bottom) }
        // Once more when the keyboard or a growing field has settled, because only then the room is known.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(.move) { scroll.scrollTo(Self.end, anchor: .bottom) }
        }
    }

    private var status: LocalizedStringKey {
        switch assistant.availability {
        case .ready:
            CloudSync.isOn
                ? "Ask about your week, or tell me what to plan, move or finish. I work on this device, without a server."
                : "Ask about your week, or tell me what to plan, move or finish. Everything stays on this device."
        case .needsAppleIntelligence:
            "Type what you want to plan. Turn on Apple Intelligence in Settings to ask me anything."
        case .downloading:
            "Type what you want to plan. Apple Intelligence is still getting ready, and then you can ask me anything."
        case .unsupported:
            "Type what you want to plan. Free questions need a device with Apple Intelligence."
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if size.isAccessibilitySize {
                // At this size one button fills the width, so nobody would find the ones beside it.
                Menu("Suggestions") { suggestions }
                    .buttonStyle(.quiet)
                    .disabled(assistant.isThinking)
            } else {
                ScrollView(.horizontal) {
                    HStack { suggestions }
                        .buttonStyle(.quiet)
                        .disabled(assistant.isThinking)
                        .padding(.horizontal)
                }
                .scrollIndicators(.hidden)
            }
            HStack {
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
                .padding(12)
                .background(Color("Card"), in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color("Track")) }
                Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                    .labelStyle(.iconOnly)
                    .font(.title)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                    .buttonStyle(.press)
                    .foregroundStyle(canSend ? AnyShapeStyle(Color.brandText) : AnyShapeStyle(.tertiary))
                    .disabled(!canSend)
            }
            .padding(.horizontal)
        }
        .frame(maxWidth: 640)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color("Page"))
    }

    @ViewBuilder
    private var suggestions: some View {
        Button("What is left today?") {
            assistant.tellWhatIsLeft(calendar: calendar, context: context)
        }
        Button("Plan my reminders") {
            assistant.planReminders(on: selection.day, calendar: calendar, context: context)
        }
        Button("Catch up on missed tasks") {
            assistant.planMissed(calendar: calendar, context: context)
        }
        Button("When am I free?") {
            assistant.tellFreeTime(on: selection.day, calendar: calendar, context: context)
        }
        Button("Help me plan my day") {
            assistant.planDay(selection.day, calendar: calendar, context: context)
        }
        Button("How was my week?") {
            assistant.lookBack(calendar: calendar, context: context)
        }
    }

    /// Short with large text, because a hint can't wrap.
    private var hint: LocalizedStringKey {
        if size.isAccessibilitySize { return isReady ? "Ask" : "Plan" }
        return isReady ? "Ask or plan anything" : "Plan something, like Lunch at 12:30"
    }

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        VStack(alignment: message.isFromPerson ? .trailing : .leading, spacing: 8) {
            MessageText(text: message.text)
                .foregroundStyle(message.isFromPerson ? Color.onBrand : Color.primary)
                .padding(12)
                .background(
                    message.isFromPerson ? AnyShapeStyle(Color.brand) : AnyShapeStyle(Color("Card")),
                    in: .rect(cornerRadius: 12, style: .continuous)
                )
                .textSelection(.enabled)
            ForEach(message.proposals) { proposalCard($0, isAccepted: message.accepted.contains($0.id)) }
            let open = message.proposals.filter { !message.accepted.contains($0.id) && !$0.isDelete }
            if open.count > 1 {
                Button("Accept all \(open.count)") {
                    withAnimation(.move) { for proposal in open { assistant.accept(proposal, context: context) } }
                }
                .buttonStyle(.quiet)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromPerson ? .trailing : .leading)
    }

    private func proposalCard(_ proposal: AssistantProposal, isAccepted: Bool) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(emoji: proposal.emoji, color: .brand)
            VStack(alignment: .leading, spacing: 4) {
                Text(title(proposal)).font(.headline)
                Text(when(proposal)).font(.caption).foregroundStyle(Color.muted)
                if let other = proposal.overlaps {
                    Label("At the same time as \(other)", systemImage: "exclamationmark.triangle")
                        .font(.caption)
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
            } else if proposal.isDelete {
                Button(role: .destructive) { accept(proposal) } label: {
                    Text(label.button).foregroundStyle(Color.red.mix(with: .black, by: colorScheme == .dark ? 0 : 0.2))
                }
                    .buttonStyle(.quiet)
                    .accessibilityLabel("\(label.button) \(title(proposal))")
            } else {
                Button(label.button) { accept(proposal) }
                    .buttonStyle(.brand)
                    .accessibilityLabel("\(label.button) \(title(proposal))")
            }
        }
        .padding(12)
        .cardBackground()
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
