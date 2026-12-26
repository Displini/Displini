import DispliniKit
import SwiftData
import SwiftUI

/// The AI tab.
struct AssistantView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let assistant: Assistant
    @State private var question = ""
    @FocusState private var isAsking: Bool

    private var isReady: Bool { assistant.availability == .ready }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        welcome
                        ForEach(assistant.messages) { message in
                            bubble(message)
                                .id(message.id)
                                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        }
                        if assistant.isThinking {
                            ProgressView().padding(.leading, 12).accessibilityLabel("Thinking").transition(.opacity)
                        }
                    }
                    .animation(.smooth(duration: 0.3), value: assistant.messages.count)
                    .animation(.smooth(duration: 0.3), value: assistant.isThinking)
                    .padding()
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: assistant.messages.count) {
                    withAnimation { scroll.scrollTo(assistant.messages.last?.id, anchor: .bottom) }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom, spacing: 0) { controls }
            .clearsBottomBar()
            .pageLook()
            .navigationTitle("AI Assistant")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("I can help you plan your day.", systemImage: "sparkles").font(.headline)
            Text(status).font(.subheadline).foregroundStyle(Color.muted)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var status: LocalizedStringKey {
        switch assistant.availability {
        case .ready:
            "Tell me what you want to do and I'll suggest times. Everything stays on this device."
        case .needsAppleIntelligence:
            "Turn on Apple Intelligence in Settings to chat with me. I can already plan your reminders without it."
        case .downloading:
            "Apple Intelligence is still getting ready on this device. I can already plan your reminders."
        case .unsupported:
            "Chatting needs a device with Apple Intelligence. I can plan your reminders on this one."
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal) {
                HStack {
                    chip("Plan my reminders", symbol: "bell") {
                        assistant.planReminders(on: selection.day, events: events, context: context)
                    }
                    if isReady {
                        chip("Help me plan my day", symbol: "calendar") { ask(String(localized: "Help me plan my day")) }
                        chip("What is left today?", symbol: "checklist") { ask(String(localized: "What is left today?")) }
                        chip("Plan a workout", symbol: "figure.run") { ask(String(localized: "Plan a workout")) }
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            if isReady {
                HStack {
                    TextField("Ask me anything", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.plain)
                        .focused($isAsking)
                        .onSubmit(send)
                        .padding(12)
                        .background(Color("Card"), in: .rect(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color("Track")) }
                    Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                        .labelStyle(.iconOnly)
                        .font(.title)
                        .buttonStyle(.plain)
                        .foregroundStyle(canSend ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.tertiary))
                        .disabled(!canSend)
                }
                .padding(.horizontal)
            }
        }
        .frame(maxWidth: 640)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color("Page"))
    }

    private func chip(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .buttonStyle(.quiet)
            .disabled(assistant.isThinking)
    }

    @ViewBuilder
    private func bubble(_ message: ChatMessage) -> some View {
        VStack(alignment: message.isFromPerson ? .trailing : .leading, spacing: 8) {
            Text(message.text)
                .foregroundStyle(message.isFromPerson ? Color.black : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    message.isFromPerson ? AnyShapeStyle(Color.brand) : AnyShapeStyle(Color("Card")),
                    in: .rect(cornerRadius: 12, style: .continuous)
                )
                .textSelection(.enabled)
            ForEach(message.suggestions) { suggestionCard($0) }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromPerson ? .trailing : .leading)
    }

    private func suggestionCard(_ suggestion: TaskSuggestion) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(emoji: suggestion.emoji, color: .brand)
            VStack(alignment: .leading, spacing: 4) {
                Text(suggestion.title).font(.headline)
                Text(when(suggestion)).font(.caption).foregroundStyle(Color.muted)
                ForEach(Array(suggestion.steps.enumerated()), id: \.offset) { _, step in
                    Text("• \(step)").font(.footnote).foregroundStyle(Color.muted)
                }
            }
            Spacer(minLength: 0)
            if suggestion.isAdded {
                Label("Added", systemImage: "checkmark").font(.footnote).foregroundStyle(Color.muted)
            } else {
                Button("Add") { withAnimation { assistant.add(suggestion, context: context) } }
                    .buttonStyle(.brand)
                    .accessibilityLabel("Add \(suggestion.title)")
            }
        }
        .padding(12)
        .cardBackground()
    }

    private func when(_ suggestion: TaskSuggestion) -> String {
        let end = min(suggestion.start + suggestion.duration, Timeline.minutesPerDay)
        let time = "\(TimeText.clock(suggestion.start)) – \(TimeText.clock(end))"
        guard suggestion.day != selection.today else { return time }
        return "\(suggestion.day.date().formatted(.dateTime.weekday(.wide).day().month())), \(time)"
    }

    private var events: [CalendarEntry] { calendar.entries(on: selection.day) }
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
        let day = selection.day, events = events
        Task { await assistant.ask(text, on: day, events: events, context: context) }
    }
}
