import DispliniKit
import SwiftData
import SwiftUI

/// Shows the welcome screens to someone who opens Displini for the first time.
struct WelcomeSheet: ViewModifier {
    @AppStorage(Setting.hasSeenWelcome) private var hasSeen = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { !hasSeen }, set: { if !$0 { hasSeen = true } })) {
            WelcomeView { hasSeen = true }
        }
    }
}

/// Three short steps. Everything in them can be skipped, and changed later.
private struct WelcomeView: View {
    private enum Step: Int, CaseIterable {
        case hello, sleep, extras
    }

    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @AppStorage(Setting.showsWater) private var showsWater = false
    @AppStorage(Setting.showsFood) private var showsFood = false
    @AppStorage(Setting.showsQuote) private var showsQuote = true
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = true
    @State private var step = Step.hello
    @State private var alertAnswer: Bool?
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if step != .hello {
                    Button("Back", systemImage: "chevron.left") { go(to: step.rawValue - 1) }
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                        .buttonStyle(.plain)
                        .padding(.leading, -16)
                }
                dots
                Spacer()
                if step != .extras { Button("Skip", action: onFinish).tint(.primary) }
            }
            .frame(height: 44)
            .padding(.horizontal, 24)
            .padding(.top, 12)

            // The stack keeps two steps from sharing the height while one makes room for the other.
            ZStack {
                switch step {
                case .hello: hello
                case .sleep: SleepView(isWelcome: true).formStyle(.grouped).scrollContentBackground(.hidden)
                case .extras: extras
                }
            }
            .frame(maxHeight: .infinity)

            // Holds on to the step it was drawn for. One tap can arrive twice, which skipped the sleep times.
            Button { [step] in next(after: step) } label: {
                Text(step == .extras ? "Start" : "Continue")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.brand)
            .frame(maxWidth: 420)
            .padding(24)
        }
        .pageLook()
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(Step.allCases, id: \.self) { item in
                Capsule()
                    .fill(item.rawValue <= step.rawValue ? Color.brand : Color("Track"))
                    .frame(width: item == step ? 28 : 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    private var hello: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Welcome to Displini").font(.largeTitle.bold())
                point("checkmark.square", "Plan your day", "See your tasks and your free time on one timeline.")
                point("bell", "Don't forget anything", "Write it down now, and give it a day later.")
                point("heart", "Look after yourself", "Track water, sleep, medication, sport and more in the menu.")
                point(
                    "lock", "Private",
                    CloudSync.isOn
                        ? "Your tasks are kept on your devices and in your own iCloud."
                        : "What you enter stays on this device."
                )
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                // The room it has does not grow with the text.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(Color.brandText)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Color.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var extras: some View {
        CardForm {
            Section("Show on my day") {
                Toggle("Water", isOn: $showsWater)
                Toggle("Food", isOn: $showsFood)
                Toggle("Quote of the day", isOn: $showsQuote)
                Toggle("Daily inspiration", isOn: $showsAffirmation)
            }
            Section {
                if let alertAnswer {
                    Label(alertAnswer ? "Alerts are on" : "Alerts are off", systemImage: alertAnswer ? "bell" : "bell.slash")
                } else {
                    Button("Allow alerts", systemImage: "bell") {
                        Task { alertAnswer = await Notifications.requestPermission() }
                    }
                }
                if calendar.access == .notAsked {
                    Button("Show my Apple Calendar events", systemImage: "calendar") { calendar.connect() }
                } else if calendar.access == .granted {
                    Label("Apple Calendar is connected", systemImage: "calendar")
                }
            } footer: {
                Text("Displini only reads your calendar. It never changes it.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .tint(.primary)
    }

    private func next(after current: Step) {
        Haptics.play(.tap)
        guard current != .extras else {
            Notifications.reschedule(from: context)
            onFinish()
            return
        }
        go(to: current.rawValue + 1)
    }

    private func go(to number: Int) {
        guard let target = Step(rawValue: number) else { return }
        withAnimation(.move) { step = target }
    }
}
