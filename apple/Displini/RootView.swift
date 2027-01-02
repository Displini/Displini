import DispliniKit
import EventKit
import SwiftData
import SwiftUI

/// What the task editor was opened for.
enum EditorRequest: Identifiable {
    case newTask(day: DayKey, startMinute: Int)
    /// Like a new task, from the Calendar tab.
    case newEvent(day: DayKey, startMinute: Int)
    case newReminder
    /// `day` is the day a repeating task was opened from.
    case edit(PlannerTask, day: DayKey?)
    /// Opens a reminder to give it a day.
    case schedule(PlannerTask)

    var isScheduling: Bool {
        if case .schedule = self { true } else { false }
    }

    var id: String {
        switch self {
        case .newTask: "task"
        case .newEvent: "event"
        case .newReminder: "reminder"
        case .edit(let task, _), .schedule(let task): task.id.uuidString
        }
    }
}

extension EnvironmentValues {
    /// Whether the pages next to the one on screen are built already.
    @Entry var buildsAhead = true
}

/// The day on screen, shared by the To Do and Calendar tabs.
@MainActor
@Observable
final class DaySelection {
    var day = DayKey(Date())
    private(set) var today = DayKey(Date())
    /// Where a swipe over the day's page is, between two days: 0.5 more than a day's number is halfway to the next one.
    /// Nil when nobody swipes. The row of days moves along with it.
    var swipedTo: Double?
    /// How often the app came on screen. Today's timeline fills up each time.
    private(set) var openings = 1
    private var filledFor = 0
    @ObservationIgnored private var isAway = false
    /// Whether the timeline moves. Building another page then would make it stutter.
    @ObservationIgnored var isScrolling = false

    /// The emojis of what a day announces, such as a birthday, for the days that are scrolled past them.
    var announced: [DayKey: [String]] = [:]

    /// Waits until the timeline is still, also a moment after it stopped.
    func waitUntilStill() async throws {
        repeat {
            while isScrolling { try await Task.sleep(for: .seconds(0.2)) }
            try await Task.sleep(for: .seconds(0.4))
        } while isScrolling
    }

    func leave() { isAway = true }

    func returnToApp() {
        guard isAway else { return }
        isAway = false
        openings += 1
    }

    /// True until the timeline did so.
    var willFill: Bool { filledFor != openings }

    func startFilling() { filledFor = openings }

    /// Moves along at midnight, but only for someone who was looking at today.
    func refreshToday() {
        let current = DayKey(Date())
        guard current != today else { return }
        if day == today { day = current }
        today = current
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = DaySelection()
    @State private var calendar = CalendarStore()
    @State private var steps = StepCounter()
    @State private var assistant = Assistant()
    @State private var section = AppSection.toDo
    @State private var editor: EditorRequest?
    @State private var openedFeature: Feature?
    @State private var isSearching = false
    @State private var isTyping = false
    @State private var barHeight = 0.0
    @State private var keyboardHeight = 0.0
    #if os(macOS)
    @State private var showsSettings = false
    #endif
    #if os(iOS)
    @State private var pagePosition = ScrollPosition(id: AppSection.toDo)
    @State private var isSwiping = false
    /// The pages that exist. The one on screen comes first, and the others follow one by one, because building them
    /// all at once makes the app stand still.
    @State private var built: Set<AppSection> = []
    /// Whether the days next to the one on To Do are built as well.
    @State private var buildsAhead = false
    @Environment(\.isCoveredByLogo) private var isCovered
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Setting.appearance) private var appearance = Appearance.system
    @AppStorage(Setting.firstWeekday) private var firstWeekday = 0

    var body: some View {
        pages
            .environment(\.bottomBarHeight, isTyping ? keyboardHeight : barHeight)
            .background(Color("Page"))
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    UndoBar()
                    // Makes room for the keyboard.
                    if !isTyping {
                        BottomBar(section: animatedSection, onAdd: add, onReselect: reselect)
                            .onGeometryChange(for: Double.self) { $0.size.height } action: { barHeight = $0 }
                    }
                }
            }
            .onChange(of: section) {
                hideKeyboard()
                Haptics.play(.selection)
                if section == .assistant { assistant.startDay() }
                if section == .assistant || section == .toDo { assistant.refresh(calendar: calendar, context: context) }
            }
            .onChange(of: assistant.requestsToShow) { animatedSection.wrappedValue = .assistant }
            .onChange(of: selection.day) { Haptics.play(.selection) }
        #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                keyboardHeight = Self.coveredHeight(note)
                isTyping = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isTyping = false
            }
        #endif
            // Sheets stay above the environment. One below it would not get the day or the calendar, and crash.
            .sheet(item: $editor) { TaskEditor(request: $0) }
            .sheet(item: $openedFeature) {
                FeatureSheet(feature: $0).presentationDetents($0 == .water ? [.medium, .large] : [.large])
            }
            .sheet(isPresented: $isSearching) { SearchSheet() }
        #if os(macOS)
            .sheet(isPresented: $showsSettings) { SettingsSheet() }
        #endif
            .modifier(WelcomeSheet())
            .environment(\.openSearch) { isSearching = true }
            .environment(\.showTab, show)
            .environment(selection)
            .environment(calendar)
            .checksMail()
            .followsCloudSync()
            .environment(steps)
            .environment(assistant)
        #if os(macOS)
            .focusedSceneValue(\.menuActions, MenuActions(
                add: add,
                addTitle: section.newTitle,
                show: { animatedSection.wrappedValue = $0 },
                search: { isSearching = true },
                moveDay: { days in
                    withAnimation(.move) {
                        selection.day = days.map { selection.day.adding(days: $0) } ?? selection.today
                    }
                },
                openSettings: { showsSettings = true }
            ))
        #endif
            .monospacedDigit()
            .calmsMotion()
            // The darker shade, because this also colors the text of buttons.
            .tint(Color.brandText)
            .environment(\.calendar, .planner(firstWeekday: firstWeekday))
            .preferredColorScheme(appearance.colorScheme)
            .onOpenURL(perform: open)
            .onChange(of: scenePhase, initial: true) {
                // Also brings settings to the widgets, such as the accent colour and the water goal.
                if scenePhase == .background {
                    WidgetUpdates.write(from: context)
                    selection.leave()
                }
                guard scenePhase == .active else { return }
                WidgetUpdates.carryOutChanges(in: context)
                SharedItems.add(to: context)
                selection.refreshToday()
                selection.returnToApp()
                calendar.refresh()
                ReminderStore.shared.forgetFinished()
                ReminderStore.shared.refresh()
                // Takes over what changed in the Reminders app. Only the next alerts fit on the device,
                // so opening the app also tops them up.
                context.saveNow()
                Task {
                    await steps.refresh(context)
                    await HealthStore.shared.refresh(context)
                }
            }
            .task(id: scenePhase) {
                while scenePhase == .active, !Task.isCancelled {
                    WeatherStore.shared.refresh()
                    try? await Task.sleep(for: WeatherStore.shared.pause)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                selection.refreshToday()
            }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: RunLoop.main)) { _ in
                calendar.refresh()
                ReminderStore.shared.refresh()
                context.saveNow()
            }
    }

    /// On iPhone and iPad the tabs lie next to each other, so a swipe moves between them.
    @ViewBuilder
    private var pages: some View {
        #if os(iOS)
        // Not a paged TabView: that crashes when an iPad rotates, because each page has its own navigation bar.
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(AppSection.allCases, id: \.self) { item in
                    ZStack { if item == section || built.contains(item) { page(item) } }
                        .frame(maxHeight: .infinity)
                        .containerRelativeFrame(.horizontal)
                        .accessibilityHidden(item != section)
                        .environment(\.isPageShown, item == section)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        // Otherwise the next page peeks out beside the notch when an iPhone lies on its side.
        .ignoresSafeArea(.container, edges: .horizontal)
        .scrollPosition($pagePosition)
        .environment(\.buildsAhead, buildsAhead)
        .onScrollPhaseChange { _, phase in
            isSwiping = phase == .interacting || phase == .decelerating
            // The next page is coming into view.
            if isSwiping { built = Set(AppSection.allCases) }
        }
        .task(id: isCovered) {
            guard !isCovered, !buildsAhead else { return }
            // After the timeline filled up.
            guard (try? await Task.sleep(for: .seconds(2.5))) != nil else { return }
            for item in AppSection.allCases where !built.contains(item) {
                guard (try? await selection.waitUntilStill()) != nil else { return }
                built.insert(item)
            }
            guard (try? await selection.waitUntilStill()) != nil else { return }
            buildsAhead = true
        }
        .onScrollGeometryChange(for: Int.self) { geometry in
            Int((geometry.contentOffset.x / max(1, geometry.containerSize.width)).rounded())
        } action: { _, index in
            // Only a swipe picks the tab. A tap already did, and turning the device must not.
            if isSwiping, AppSection.allCases.indices.contains(index) { section = AppSection.allCases[index] }
        }
        .onChange(of: section, initial: true) { old, new in
            // Doesn't slide past a page that is still empty.
            let all = AppSection.allCases
            let ends = [old, new].compactMap(all.firstIndex(of:)).sorted()
            let isWhole = ends.count == 2 && all[ends[0]...ends[1]].allSatisfy { [old, new].contains($0) || built.contains($0) }
            built.formUnion([old, new])
            guard old != new else { return }
            guard !isSwiping else { return }
            withAnimation(reduceMotion || !isWhole ? nil : .move) { pagePosition.scrollTo(id: section) }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { _ in pagePosition.scrollTo(id: section) }
        #else
        page(section)
            .id(section)
            .transition(.opacity)
        #endif
    }

    @ViewBuilder
    private func page(_ section: AppSection) -> some View {
        switch section {
        case .reminders: RemindersView(editor: $editor)
        case .toDo: PlannerView(editor: $editor)
        case .calendar: CalendarView(editor: $editor) { animatedSection.wrappedValue = .toDo }
        case .assistant: AssistantView(assistant: assistant)
        }
    }

    private var animatedSection: Binding<AppSection> {
        $section.animation(reduceMotion ? nil : .move)
    }

    private func hideKeyboard() {
        #if os(iOS)
        guard isTyping else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }

    #if os(iOS)
    /// How much of the pages the keyboard covers. Pages in a scroll view don't make room for it by themselves.
    private static func coveredHeight(_ note: Notification) -> Double {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let window = windows.first else { return 0 }
        let top = window.convert(frame, from: window.screen.coordinateSpace).minY
        return max(0, window.bounds.maxY - top - window.safeAreaInsets.bottom)
    }
    #endif

    /// Comes from a tap on a widget.
    private func open(_ url: URL) {
        // What someone is typing stays open.
        guard let link = WidgetLink(url), editor == nil, openedFeature == nil, !isSearching else { return }
        section = switch link {
        case .reminders, .addReminder: .reminders
        case .calendar: .calendar
        case .assistant: .assistant
        default: .toDo
        }
        selection.refreshToday()
        selection.day = selection.today
        switch link {
        case .today, .reminders, .calendar, .assistant: break
        case .add, .addReminder: add()
        case .water: openedFeature = .water
        case .food: openedFeature = .food
        case .medication: openedFeature = .medication
        case .cycle: openedFeature = .cycle
        case .journal: openedFeature = .journal
        }
    }

    private func show(_ tab: AppSection, day: DayKey?) {
        animatedSection.wrappedValue = tab
        if let day { withAnimation(.move) { selection.day = day } }
    }

    private func add() {
        Haptics.play(.tap)
        guard section != .reminders else {
            editor = .newReminder
            return
        }
        let start = context.suggestedStart(on: selection.day, duration: Setting.newTaskDuration)
        editor = section == .calendar
            ? .newEvent(day: selection.day, startMinute: start) : .newTask(day: selection.day, startMinute: start)
    }

    /// A tap on the tab that is already open goes back to today.
    private func reselect() {
        guard section == .toDo || section == .calendar, selection.day != selection.today else { return }
        withAnimation(.move) { selection.day = selection.today }
    }
}
