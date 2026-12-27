import DispliniKit
import SwiftData
import SwiftUI

struct JournalView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: [SortDescriptor(\JournalEntry.dayString, order: .reverse), SortDescriptor(\JournalEntry.minute, order: .reverse)])
    private var entries: [JournalEntry]
    @AppStorage(Setting.journalReminds) private var reminds = false
    @AppStorage(Setting.journalTimes) private var times = "1200"
    @AppStorage(Setting.journalDays) private var days = "0,1,2,3,4,5,6"
    @State private var search = ""
    @State private var mood: String?
    @State private var tag: String?
    @State private var onDate: Date?
    @State private var editing: JournalEntry?
    @State private var alertsAreOff = false

    var body: some View {
        let shown = entries.filter(matches)
        CardForm {
            Section {
                Text(DailyText.prompt(on: selection.today)).font(.headline)
                Button("New Entry", systemImage: "square.and.pencil") {
                    editing = JournalEntry(day: selection.today, minute: TimeText.minute(of: Date()))
                }
                .tint(.primary)
            }
            if !entries.isEmpty {
                Section {
                    LabeledContent("Entries written", value: entries.count.formatted())
                    LabeledContent("Days in a row", value: daysInARow.formatted())
                }
                Section { filters }
                Section("Entries") {
                    if shown.isEmpty { Text("No entries match.").foregroundStyle(Color.muted) }
                    ForEach(shown) { entry in
                        Button { editing = entry } label: { row(entry) }.buttonStyle(.plain)
                    }
                }
            }
            Section {
                Toggle("Remind me to write", isOn: $reminds)
                if reminds {
                    WeekdayPicker(selection: $days.numbers)
                    TimesEditor(times: $times.numbers)
                }
            } header: {
                Text("Reminders")
            } footer: {
                if alertsAreOff && reminds { AlertsOffNote() }
            }
        }
        .sheet(item: $editing) { JournalEditor(entry: $0) }
        .onChange(of: reminds) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        .onChange(of: "\(reminds)\(times)\(days)") { Notifications.reschedule(from: context) }
    }

    /// Up to today, or up to yesterday while nothing is written today.
    private var daysInARow: Int {
        let written = Set(entries.map(\.dayString))
        var day = selection.today
        if !written.contains(day.string) { day = day.adding(days: -1) }
        var count = 0
        while written.contains(day.string) {
            count += 1
            day = day.adding(days: -1)
        }
        return count
    }

    @ViewBuilder
    private var filters: some View {
        PromptField("Search entries", text: $search)
        Picker("Mood", selection: $mood) {
            Text("All moods").tag(String?.none)
            ForEach(JournalMood.all) { Text("\($0.emoji) \($0.name)").tag(String?.some($0.id)) }
        }
        let tags = Set(entries.flatMap(\.tags)).sorted()
        if !tags.isEmpty {
            Picker("Tag", selection: $tag) {
                Text("All tags").tag(String?.none)
                ForEach(tags, id: \.self) { Text($0).tag(String?.some($0)) }
            }
        }
        Toggle("One day", isOn: Binding(get: { onDate != nil }, set: { onDate = $0 ? Date() : nil }))
        if let date = onDate {
            DatePicker("Date", selection: Binding(get: { date }, set: { onDate = $0 }), displayedComponents: .date)
        }
    }

    private func matches(_ entry: JournalEntry) -> Bool {
        (search.isBlank || [entry.title, entry.text].contains { $0.localizedCaseInsensitiveContains(search) })
            && (mood == nil || entry.moodRaw == mood)
            && (tag == nil || entry.tags.contains(tag ?? ""))
            && (onDate == nil || entry.dayString == onDate.map { DayKey($0).string })
    }

    private func row(_ entry: JournalEntry) -> some View {
        let emoji = JournalMood.all.first { $0.id == entry.moodRaw }?.emoji
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.title.isBlank ? String(localized: "Untitled") : entry.title).font(.headline)
                Spacer()
                if let emoji { Text(emoji) }
            }
            Text(entry.text).font(.subheadline).lineLimit(2)
            Text(([
                DayKey(entry.dayString)?.date().formatted(date: .abbreviated, time: .omitted) ?? "",
                TimeText.clock(entry.minute),
            ] + entry.tags.map { "#\($0)" }).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct JournalEditor: View {
    @Bindable var entry: JournalEntry
    @State private var tags: String

    private static let usualTags = [
        String(localized: "Gratitude"), String(localized: "Goals"),
        String(localized: "Insights"), String(localized: "Learning"),
    ]

    init(entry: JournalEntry) {
        self.entry = entry
        _tags = State(initialValue: entry.tags.joined(separator: ", "))
    }

    var body: some View {
        RecordEditor("Journal Entry", record: entry, canSave: !(entry.title.isBlank && entry.text.isBlank)) {
            Section {
                PromptField("Title", text: $entry.title).accessibilityIdentifier("journalTitle")
                PromptField("Write your thoughts here", text: $entry.text, axis: .vertical).lineLimit(6...20)
                    .accessibilityIdentifier("journalText")
            } footer: {
                if entry.title.isBlank && entry.text.isBlank { Text("Write a title or some text to save this.") }
            }
            if entry.text.isEmpty {
                Section("Need an idea?") {
                    ForEach(DailyText.prompts, id: \.self) { prompt in
                        Button(prompt) { entry.title = prompt }.tint(.primary)
                    }
                }
            }
            Section {
                Picker("Mood", selection: $entry.moodRaw) {
                    Text("None").tag(String?.none)
                    ForEach(JournalMood.all) { Text("\($0.emoji) \($0.name)").tag(String?.some($0.id)) }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(Self.usualTags, id: \.self, content: tagButton)
                }
                PromptField("Tags, with commas between them", text: $tags)
                    .onChange(of: tags) {
                        entry.tags = tags.split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                    }
                DatePicker("Date", selection: Binding(
                    get: { (DayKey(entry.dayString) ?? DayKey(Date())).date() },
                    set: { entry.dayString = DayKey($0).string }
                ), displayedComponents: .date)
                MinutePicker("Time", minute: $entry.minute)
            }
        }
    }

    private func tagButton(_ tag: String) -> some View {
        let isOn = entry.tags.contains(tag)
        return Button {
            Haptics.play(.selection)
            tags = (isOn ? entry.tags.filter { $0 != tag } : entry.tags + [tag]).joined(separator: ", ")
        } label: {
            Text(tag)
                .font(.subheadline)
                .foregroundStyle(isOn ? Color.onBrand : Color.primary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isOn ? Color.brand : .clear)
                        .strokeBorder(isOn ? .clear : Color("Track"))
                }
                .padding(.vertical, 4)
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The ids are stored, so they must stay the same. The names can be translated.
private struct JournalMood: Identifiable {
    let id: String
    let emoji: String
    let name: String

    static var all: [JournalMood] {
        [
            JournalMood(id: "happy", emoji: "😊", name: String(localized: "Happy")),
            JournalMood(id: "excited", emoji: "🤩", name: String(localized: "Excited")),
            JournalMood(id: "curious", emoji: "🤔", name: String(localized: "Curious")),
            JournalMood(id: "calm", emoji: "😌", name: String(localized: "Calm")),
            JournalMood(id: "sad", emoji: "😔", name: String(localized: "Sad")),
            JournalMood(id: "anxious", emoji: "😰", name: String(localized: "Anxious")),
            JournalMood(id: "grateful", emoji: "🙏", name: String(localized: "Grateful")),
            JournalMood(id: "motivated", emoji: "💪", name: String(localized: "Motivated")),
        ]
    }
}
