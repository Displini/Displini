import DispliniKit
import SwiftData
import SwiftUI

/// Shows the welcome screens to someone who opens Displini for the first time.
struct WelcomeSheet: ViewModifier {
    @AppStorage(Setting.hasSeenWelcome) private var hasSeen = false
    @AppStorage(Setting.welcomeRound) private var round = 0
    @Environment(\.isCoveredByLogo) private var isCovered

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { isNeeded && !isCovered }, set: { if !$0 { finish() } })) {
            WelcomeView(onFinish: finish)
        }
    }

    private var isNeeded: Bool { !hasSeen || (TryOut.isOn && round < TryOut.welcomeRound) }

    private func finish() {
        hasSeen = true
        round = TryOut.welcomeRound
    }
}

private enum WelcomeStep: Hashable {
    case hello
    /// Asks whether the person uses it, and sets it up.
    case feature(Feature)
    case look, connect
    /// Shows what the answers add up to.
    case plan
    /// A look at signing in, which comes later.
    case signIn
    /// Shows how a tab works.
    case tab(AppSection)

    static let all: [WelcomeStep] = {
        let features: [Feature] = [
            .sleep, .work, .school, .sport, .food, .water, .steps, .medication, .cycle, .journal,
        ]
        // The page the app opens on comes first.
        let tabs: [AppSection] = [.toDo, .reminders, .calendar, .assistant]
        return [.hello] + features.map { WelcomeStep.feature($0) } + [.look, .connect, .plan]
            + (TryOut.isOn ? [.signIn] : []) + tabs.map { WelcomeStep.tab($0) }
    }()
}

/// First a question for each feature, then the plan that follows from the answers, then how each tab works. Everything can be skipped, and changed later.
///
/// Settings opens it again, so it may never overwrite or repeat what someone already has.
struct WelcomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \WeeklyBlock.createdAt) private var blocks: [WeeklyBlock]
    @Query(sort: \Medication.createdAt) private var medications: [Medication]
    @State private var index = 0
    @State private var answers = WelcomeAnswers()
    @State private var isFinished = false
    let onFinish: () -> Void

    private var step: WelcomeStep { WelcomeStep.all[index] }
    private var isLast: Bool { index == WelcomeStep.all.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            // The stack keeps two steps from sharing the height while one makes room for the other.
            ZStack {
                page(step).id(step).transition(.opacity)
            }
            .frame(maxHeight: .infinity)
            if step == .hello { LegalLine() }
            buttons
        }
        .pageLook()
        // A swipe down would throw away the answers.
        .interactiveDismissDisabled(index > 0)
        #if os(macOS)
        .frame(width: 480, height: 640)
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            if index > 0 {
                Button("Back", systemImage: "chevron.left") { go(to: index - 1) }
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
                    .padding(.leading, -16)
            }
            HStack { ProgressLine(value: index + 1, goal: WelcomeStep.all.count) }
                .frame(maxWidth: 200)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(index + 1) of \(WelcomeStep.all.count)")
            Spacer(minLength: 0)
            if !isLast { Button("Skip all", action: finish).tint(.primary) }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    @ViewBuilder
    private func page(_ step: WelcomeStep) -> some View {
        switch step {
        case .hello: WelcomeHello()
        case .feature(.sleep): SleepView(isWelcome: true).formStyle(.grouped)
        case .feature(let feature): FeatureQuestion(feature: feature, answers: answers, existing: existing(feature))
        case .look: LookQuestion()
        case .connect: ConnectQuestion()
        case .plan: WelcomePlan(answers: answers, blocks: blocks, medications: medications)
        case .signIn: SignInPreview()
        case .tab(let section): ScrollView { TabTour(section: section).padding(24) }
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            if case .feature(let feature) = step {
                // Holds on to the step it was drawn for. One tap can arrive twice, which skipped the next step too.
                Button { [index] in
                    answers.used.remove(feature)
                    next(after: index)
                } label: {
                    Text("Skip").frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.quiet)
                .accessibilityHint("For when you don't use this")
            }
            Button { [index, step] in
                if case .feature(let feature) = step { answers.used.insert(feature) }
                next(after: index)
            } label: {
                Text(continueTitle)
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.brand)
            .disabled(!canContinue)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var continueTitle: LocalizedStringKey {
        if step == .signIn { return "Continue without an account" }
        return isLast ? "Start" : "Continue"
    }

    /// The names of what the person already has, which stays as it is.
    private func existing(_ feature: Feature) -> [String] {
        if feature == .medication { return medications.map(\.name) }
        guard let kind = answers.block(for: feature)?.kind else { return [] }
        return blocks.filter { $0.kind == kind }.map(\.name)
    }

    private var canContinue: Bool {
        guard case .feature(let feature) = step else { return true }
        return !existing(feature).isEmpty || answers.isComplete(feature)
    }

    private func next(after current: Int) {
        Haptics.play(.tap)
        if current == WelcomeStep.all.count - 1 { finish() } else { go(to: current + 1) }
    }

    private func go(to number: Int) {
        guard WelcomeStep.all.indices.contains(number) else { return }
        withAnimation(.move) { index = number }
    }

    /// Also for someone who skips the rest: what they already answered counts.
    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        answers.save(in: context, today: selection.today, keeping: Set(Feature.allCases.filter { !existing($0).isEmpty }))
        onFinish()
    }
}

private struct WelcomeHello: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Welcome to Displini").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                InfoPoint("checkmark.square", "Plan your day", "See your tasks and your free time on one timeline.")
                InfoPoint("bell", "Don't forget anything", "Write it down now, and give it a day later.")
                InfoPoint("heart", "Look after yourself", "Track water, sleep, medication, sport and more in the menu.")
                InfoPoint("lock", "Private", CloudSync.isOn ? "Your tasks are kept on your devices and in your own iCloud." : "What you enter stays on your own devices.")
                Text("First a few questions about what you use. Skip what isn't for you. Then you see your own plan, and how each tab works.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Agreeing to the terms and reading about privacy stay two sentences: using the app is no consent to use data.
private struct LegalLine: View {
    private enum Page: String, Identifiable {
        case terms, privacy
        var id: Self { self }
    }

    @State private var page: Page?

    var body: some View {
        // The addresses only tell the two links apart. Nothing is opened outside the app.
        Text("By continuing you agree to the [Terms of Use](displini:terms). [Privacy](displini:privacy) says what happens with your data.")
            .font(.footnote)
            .foregroundStyle(Color.muted)
            .tint(Color.brandText)
            .frame(maxWidth: 420, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .environment(\.openURL, OpenURLAction { url in
                page = url.absoluteString.hasSuffix("terms") ? .terms : .privacy
                return .handled
            })
            .sheet(item: $page) { LegalSheet(showsTerms: $0 == .terms) }
    }
}

private struct LegalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let showsTerms: Bool

    var body: some View {
        NavigationStack {
            Group {
                if showsTerms { TermsView() } else { PrivacyView() }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}

/// A symbol with a name and a line about it.
struct InfoPoint: View {
    private let symbol: String
    private let title: LocalizedStringKey
    private let text: LocalizedStringKey

    init(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) {
        self.symbol = symbol
        self.title = title
        self.text = text
    }

    var body: some View {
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
}
