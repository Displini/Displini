import DispliniKit
import SwiftData
import SwiftUI

/// Shows the welcome screens to someone who opens Displini for the first time.
struct WelcomeSheet: ViewModifier {
    @AppStorage(Setting.hasSeenWelcome) private var hasSeen = false
    @AppStorage(Setting.welcomeRound) private var round = 0
    @Environment(\.isCoveredByLogo) private var isCovered
    @State private var isShown = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            #if os(iOS)
            // The day would be seen for a moment before the welcome screen is there.
            .overlay {
                if isNeeded { Color("Page").environment(\.colorScheme, .dark).ignoresSafeArea() }
            }
            #endif
            .onChange(of: isNeeded && !isCovered, initial: true) { _, isNeeded in
                // It is just there when the logo goes, and slides away at the end.
                var change = Transaction()
                change.disablesAnimations = isNeeded
                withTransaction(change) { isShown = isNeeded }
            }
            .welcomeCover(isPresented: Binding(get: { isShown }, set: { if !$0 { finish() } })) {
                // Someone who did this before only tries it out.
                WelcomeView(isTrial: hasSeen, pageScheme: colorScheme, onFinish: finish)
            }
    }

    private var isNeeded: Bool { !hasSeen || (TryOut.isOn && round < TryOut.welcomeRound) }

    private func finish() {
        hasSeen = true
        round = TryOut.welcomeRound
    }
}

extension View {
    /// The whole screen on an iPhone and iPad, and a sheet on a Mac, which has no such cover.
    @ViewBuilder
    func welcomeCover(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }
}

private enum WelcomeStep: Hashable {
    case hello, about, times
    /// Asks for work and school, which most people have or don't have.
    case schedule
    case more
    /// Sets up something the person picked.
    case feature(Feature)
    /// Shows what the answers add up to.
    case plan
    /// A look at signing in, which comes later.
    case signIn
}

/// One question on each screen, and only about what someone picks. Then the plan that follows from the answers.
///
/// Settings opens it again, so it may never overwrite or repeat what someone already has.
struct WelcomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \WeeklyBlock.createdAt) private var storedBlocks: [WeeklyBlock]
    @Query(sort: \Medication.createdAt) private var storedMedications: [Medication]
    @Query(sort: \SleepSchedule.createdAt) private var sleepSchedules: [SleepSchedule]
    @State private var step = WelcomeStep.hello
    @State private var answers: WelcomeAnswers
    @State private var isFinished = false
    /// Keeps the page from naming what was just stored while it slides away.
    @State private var keptAtEnd: [Feature]?
    /// Starts like it does for a new person, and stores only what someone doesn't have yet.
    private let isTrial: Bool
    /// Light or dark like the page that opened it.
    private let pageScheme: ColorScheme
    private let onFinish: () -> Void

    init(isTrial: Bool, pageScheme: ColorScheme, onFinish: @escaping () -> Void) {
        self.isTrial = isTrial
        self.pageScheme = pageScheme
        self.onFinish = onFinish
        _answers = State(initialValue: WelcomeAnswers(isTrial: isTrial))
    }

    private var blocks: [WeeklyBlock] { isTrial ? [] : storedBlocks }
    private var medications: [Medication] { isTrial ? [] : storedMedications }

    private var steps: [WelcomeStep] {
        var steps: [WelcomeStep] = [.hello, .about]
        // Several schedules can't be changed with one pair of times.
        if isTrial || sleepSchedules.count < 2 { steps.append(.times) }
        steps.append(.schedule)
        steps += [Feature.work, .school].filter(answers.used.contains).map(WelcomeStep.feature)
        steps.append(.more)
        steps += answers.choices.filter(answers.used.contains).map(WelcomeStep.feature)
        steps.append(.plan)
        if TryOut.isOn { steps.append(.signIn) }
        return steps
    }

    private var isLast: Bool { step == steps.last }

    var body: some View {
        VStack(spacing: 0) {
            if step != .hello { header }
            // The stack keeps two steps from sharing the height while one makes room for the other.
            ZStack {
                page.id(step).transition(.opacity.combined(with: .offset(y: 12)))
            }
            .frame(maxWidth: 460, maxHeight: .infinity)
            buttons
        }
        .frame(maxWidth: .infinity)
        .pageLook()
        // Black like the logo, and then the look someone's device has.
        .environment(\.colorScheme, step == .hello ? .dark : pageScheme)
        .environment(\.pageColorScheme, pageScheme)
        #if os(iOS)
        // The clock would be black on black. A preferred color scheme also reaches Settings, which then stays dark.
        .statusBarHidden(step == .hello)
        #else
        .frame(width: 480, height: 720)
        #endif
        .onAppear {
            if !isTrial, let schedule = sleepSchedules.first { answers.startTimes(from: schedule) }
        }
    }

    private var header: some View {
        let steps = self.steps
        let number = (steps.firstIndex(of: step) ?? 0) + 1
        return HStack {
            Button(action: back) {
                // On the label, or only the arrow itself can be tapped.
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .frame(width: 64, height: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            Spacer()
            ProgressLine(value: number, goal: steps.count, height: 5)
                .frame(width: 140, height: 5)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(number) of \(steps.count)")
            Spacer()
            Button(action: finish) {
                Text("Skip all")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 64, height: 44, alignment: .trailing)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .opacity(isLast ? 0 : 1)
            .disabled(isLast)
            .accessibilityHidden(isLast)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case .hello: WelcomeHello()
        case .about: AboutQuestion(answers: answers)
        case .times: TimesQuestion(answers: answers)
        case .schedule: ScheduleQuestion(answers: answers)
        case .more: MoreQuestion(answers: answers)
        case .feature(let feature): FeatureQuestion(feature: feature, answers: answers, existing: existing(feature))
        case .plan: WelcomePlan(answers: answers, blocks: blocks, medications: medications, kept: keptAnswers)
        case .signIn: SignInPreview()
        }
    }

    /// Each button holds on to the step it was drawn for. One tap can arrive twice, which skipped the next step too.
    private var buttons: some View {
        VStack(spacing: 10) {
            if step == .schedule {
                Button("No, neither") { [step] in
                    answers.used.subtract([.work, .school])
                    next(after: step)
                }
                .buttonStyle(WelcomeButtonStyle(kind: .soft))
            }
            if step == .signIn {
                Button("Continue without an account", action: finish).buttonStyle(WelcomeButtonStyle(kind: .plain))
            } else if step != .schedule || answers.hasSchedule {
                Button(mainTitle) { [step] in
                    if step == .times { answers.hasSetTimes = true }
                    next(after: step)
                }
                .buttonStyle(WelcomeButtonStyle(kind: step == .hello ? .ink : .main))
                .disabled(!canContinue)
            }
            if canSkip {
                Button("Skip") { [step] in skip(step) }.buttonStyle(WelcomeButtonStyle(kind: .plain))
            }
            if step == .hello { LegalLine() }
        }
        .frame(maxWidth: 412)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    private var mainTitle: LocalizedStringKey {
        switch step {
        case .hello: "Get started"
        case .more where !answers.choices.contains(where: answers.used.contains): "Only tasks for now"
        default: isLast ? "Start" : "Continue"
        }
    }

    private var canSkip: Bool {
        switch step {
        case .about, .feature: true
        default: false
        }
    }

    private var canContinue: Bool {
        guard case .feature(let feature) = step else { return true }
        return !existing(feature).isEmpty || answers.isComplete(feature)
    }

    /// The names of what the person already has, which stays as it is.
    private func existing(_ feature: Feature) -> [String] {
        if feature == .medication { return medications.map(\.name) }
        guard let kind = answers.block(for: feature)?.kind else { return [] }
        return blocks.filter { $0.kind == kind }.map(\.name)
    }

    /// What someone has stays as it is, also when a trial doesn't show it.
    private func isKept(_ feature: Feature) -> Bool {
        switch feature {
        case .work, .school, .sport:
            let kind = answers.block(for: feature)?.kind
            return storedBlocks.contains { $0.kind == kind }
        case .medication: return !storedMedications.isEmpty
        // Otherwise the answers start with what someone has, so there is nothing to lose.
        case _ where !isTrial: return false
        // Also when it is turned off: a goal can be set already.
        case .food:
            return isChanged(
                Setting.showsFood, Setting.showsBreakfast, Setting.showsLunch, Setting.showsDinner,
                Setting.breakfastMinute, Setting.lunchMinute, Setting.dinnerMinute
            )
        case .water:
            return isChanged(
                Setting.showsWater, Setting.waterGoalMl, Setting.waterUnit, Setting.waterReminders, Setting.waterInterval
            )
        case .steps: return isChanged(Setting.showsSteps, Setting.stepGoal)
        case .journal: return isChanged(Setting.journalReminds, Setting.journalTimes)
        case .cycle: return ((try? context.fetchCount(FetchDescriptor<CycleDay>())) ?? 0) > 0
        case .sleep:
            let settings = UserDefaults.standard
            return !sleepSchedules.isEmpty
                || settings.integer(forKey: SleepTimes.wakeKey) != SleepTimes.defaultWake
                || settings.integer(forKey: SleepTimes.sleepKey) != SleepTimes.defaultSleep
        }
    }

    /// Whether someone has other values than a new person starts with.
    private func isChanged(_ keys: String...) -> Bool {
        let settings = UserDefaults.standard
        let starts = settings.volatileDomain(forName: UserDefaults.registrationDomain)
        return keys.contains { key in
            (settings.object(forKey: key) as? NSObject) != (starts[key] as? NSObject)
        }
    }

    /// The answers of a trial that are not stored.
    private var keptAnswers: [Feature] {
        if let keptAtEnd { return keptAtEnd }
        guard isTrial else { return [] }
        return Feature.allCases.filter { ($0 == .sleep || answers.used.contains($0)) && isKept($0) }
    }

    private func next(after current: WelcomeStep) {
        guard current == step, let index = steps.firstIndex(of: current) else { return }
        Haptics.play(.tap)
        if index == steps.count - 1 { finish() } else { withAnimation(.move) { step = steps[index + 1] } }
    }

    private func skip(_ current: WelcomeStep) {
        guard current == step else { return }
        if current == .about {
            answers.sex = nil
            answers.birth = nil
        }
        next(after: current)
        // After the move, because this takes the step itself away.
        if case .feature(let feature) = current { answers.used.remove(feature) }
    }

    private func back() {
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        withAnimation(.move) { step = steps[index - 1] }
    }

    /// Also for someone who skips the rest: what they already answered counts.
    private func finish() {
        guard !isFinished else { return }
        keptAtEnd = keptAnswers
        isFinished = true
        if isTrial {
            let settings = UserDefaults.standard
            if isChanged(Setting.bodySex) { answers.sex = nil }
            if isChanged(Setting.birthYear, Setting.birthDate) { answers.birth = nil }
        }
        answers.save(in: context, today: selection.today, keeping: Set(Feature.allCases.filter(isKept)))
        onFinish()
    }
}
