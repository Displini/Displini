import DispliniKit
import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// Opens Search, from any page.
    @Entry var openSearch: @MainActor () -> Void = {}
    /// Goes to a tab, and to a day on it.
    @Entry var showTab: @MainActor (AppSection, DayKey?) -> Void = { _, _ in }
}

/// Opens Search from the top of a page.
struct SearchButton: View {
    @Environment(\.openSearch) private var openSearch

    var body: some View {
        Button("Search", systemImage: "magnifyingglass") {
            Haptics.play(.tap)
            openSearch()
        }
        .tint(.primary)
        .accessibilityIdentifier("searchButton")
    }
}

/// Search by itself, over any tab.
struct SearchSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SearchView(onClose: { dismiss() })
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        .offersUndo()
        #if os(macOS)
        .frame(width: 480, height: 600)
        #endif
    }
}

/// Finds everything in the app by a few words. What is found opens on top, so the results stay for a next look.
struct SearchView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.showTab) private var showTab
    @Environment(CalendarStore.self) private var calendar
    @Environment(DaySelection.self) private var selection
    @FocusState private var isTyping: Bool
    @State private var text = ""
    @State private var sections: [SearchSection] = []
    /// What the results on screen are for. Until then nothing can be said about what there is.
    @State private var searched = SearchQuery("")
    /// The ones that show all they have.
    @State private var expanded: Set<SearchSection.Kind> = []
    @State private var opened: Opened?
    @State private var openedEvent: CalendarEntry?
    /// Closes the whole sheet, also when this is a page in the features menu.
    let onClose: () -> Void

    private static let limit = 5

    private enum Opened: Identifiable {
        case task(PlannerTask, day: DayKey?)
        case journal(JournalEntry)
        case medication(Medication)
        case habit(Habit)
        case block(WeeklyBlock)
        case page(SearchPage)

        var id: String {
            switch self {
            case .task(let task, _): task.id.uuidString
            case .journal(let entry): entry.id.uuidString
            case .medication(let medication): medication.id.uuidString
            case .habit(let habit): habit.id.uuidString
            case .block(let block): block.id.uuidString
            case .page(let page): "\(page)"
            }
        }
    }

    var body: some View {
        let query = SearchQuery(text)
        VStack(spacing: 0) {
            field
            CardList {
                ForEach(sections) { section in
                    Section(section.title) {
                        let isWhole = expanded.contains(section.kind) || section.results.count <= Self.limit + 1
                        ForEach(isWhole ? section.results[...] : section.results.prefix(Self.limit)) { row($0) }
                        if !isWhole {
                            Button("Show all \(section.results.count)", systemImage: "chevron.down") {
                                Haptics.play(.tap)
                                withAnimation(.move) { _ = expanded.insert(section.kind) }
                            }
                            .tint(.primary)
                        }
                    }
                }
                if query.isEmpty {
                    Section {} footer: {
                        Text("Finds your tasks, reminders, events, habits, journal, medication, work, school, sport and food, and the pages of the app.")
                    }
                } else if sections.isEmpty, searched == query {
                    Section { Text("Nothing found.").foregroundStyle(Color.muted) }
                }
            }
            .contentMargins(.top, 12, for: .scrollContent)
            .scrollDismissesKeyboard(.immediately)
        }
        .pageLook()
        .navigationTitle("Search")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear { if text.isEmpty { isTyping = true } }
        .task(id: query) {
            // Not for each letter of someone who types on.
            if !query.isEmpty { guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return } }
            expanded = []
            search(query)
        }
        // What was open can be changed or deleted.
        .onChange(of: opened?.id) { _, id in if id == nil { search(query) } }
        .onChange(of: openedEvent?.id) { _, id in if id == nil { search(query) } }
        .onChange(of: Deletions.shared.entries.count) { search(query) }
        .sheet(item: $opened) { sheet(for: $0) }
        .eventSheet($openedEvent)
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.muted).accessibilityHidden(true)
            PromptField("Search everything", text: $text)
                .focused($isTyping)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
                .accessibilityIdentifier("searchField")
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") {
                    text = ""
                    isTyping = true
                }
                .labelStyle(.iconOnly)
                .buttonStyle(RoomyButtonStyle())
                .foregroundStyle(Color.muted)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background { SoftSurface(shape: .capsule) }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private func row(_ result: SearchResult) -> some View {
        HStack(spacing: 0) {
            Button { open(result) } label: {
                HStack(spacing: 12) {
                    icon(of: result)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.title)
                            .strikethrough(result.isDone)
                            .foregroundStyle(result.isDone ? Color.muted : .primary)
                            .lineLimit(2)
                        ForEach(result.details, id: \.self) {
                            Text($0).font(.caption).foregroundStyle(Color.muted).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(result.isDone ? Text("Done") : Text(verbatim: ""))
            if let tab = result.tab, let day = result.day {
                Button {
                    Haptics.play(.selection)
                    showTab(tab, day)
                    onClose()
                } label: {
                    Image(systemName: "arrow.up.right")
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.press)
                .padding(.trailing, -12)
                .accessibilityLabel("Show the day of \(result.title)")
            }
        }
    }

    @ViewBuilder
    private func icon(of result: SearchResult) -> some View {
        switch result.icon {
        case .emoji(let emoji):
            EmojiBadge(emoji: emoji, color: result.color, isDone: result.isDone)
        case .symbol(let symbol):
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(result.color.readable)
                .frame(width: CardLayout.badge, height: CardLayout.badge)
                .background(SoftTint(color: result.color), in: .circle)
                .opacity(result.isDone ? 0.45 : 1)
                .accessibilityHidden(true)
        }
    }

    private func search(_ query: SearchQuery) {
        sections = AppSearch(context: context, calendar: calendar, today: selection.today).sections(for: query)
        searched = query
    }

    private func open(_ result: SearchResult) {
        isTyping = false
        Haptics.play(.selection)
        switch result.target {
        case .task(let id, let day):
            opened = first(#Predicate<PlannerTask> { $0.id == id }).map { .task($0, day: day) }
        case .journal(let id):
            opened = first(#Predicate<JournalEntry> { $0.id == id }).map { .journal($0) }
        case .medication(let id):
            opened = first(#Predicate<Medication> { $0.id == id }).map { .medication($0) }
        case .habit(let id):
            opened = first(#Predicate<Habit> { $0.id == id }).map { .habit($0) }
        case .block(let id):
            opened = first(#Predicate<WeeklyBlock> { $0.id == id }).map { .block($0) }
        case .event(let event):
            openedEvent = event
        case .food(let day):
            selection.day = day
            opened = .page(.feature(.food))
        case .page(let page):
            opened = .page(page)
        case .deviceReminder:
            showTab(.reminders, nil)
            onClose()
        }
    }

    private func first<Model: PersistentModel>(_ predicate: Predicate<Model>) -> Model? {
        try? context.fetch(FetchDescriptor(predicate: predicate)).first
    }

    @ViewBuilder
    private func sheet(for opened: Opened) -> some View {
        switch opened {
        case .task(let task, let day): TaskEditor(request: .edit(task, day: day))
        case .journal(let entry): JournalEditor(entry: entry)
        case .medication(let medication): MedicationEditor(medication: medication)
        case .habit(let habit): HabitSheet(habit: habit, day: selection.today)
        case .block(let block): BlockEditor(block: block)
        case .page(.feature(let feature)): FeatureSheet(feature: feature)
        case .page(.habits): PageSheet { HabitsView() }
        case .page(.mail): PageSheet { MailView() }
        case .page(.statistics): PageSheet { StatisticsView() }
        case .page(.settings): PageSheet { SettingsView() }
        }
    }
}

/// A page from the features menu by itself.
private struct PageSheet<Page: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let page: Page

    var body: some View {
        NavigationStack {
            page.toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}
