import DispliniKit
import SwiftData
import SwiftUI

struct JournalView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: [SortDescriptor(\JournalEntry.dayString, order: .reverse), SortDescriptor(\JournalEntry.minute, order: .reverse)])
    private var entries: [JournalEntry]
    @AppStorage(Setting.journalAsks) private var asks = false
    @AppStorage(Setting.journalReminds) private var reminds = false
    @AppStorage(Setting.journalTimes) private var times = "1200"
    @AppStorage(Setting.journalDays) private var days = "0,1,2,3,4,5,6"
    @State private var search = ""
    @State private var mood: String?
    @State private var tag: String?
    @State private var onDate: Date?
    @State private var editing: Request?
    @State private var alertsAreOff = false

    private struct Request: Identifiable {
        let entry: JournalEntry
        /// Whether it starts with talking.
        var talks = false

        var id: UUID { entry.id }
    }

    var body: some View {
        let shown = entries.filter(matches)
        CardForm {
            Section {
                Button("New Entry", systemImage: "square.and.pencil") { write(about: "") }
                    .tint(.primary)
                Button("Tell It", systemImage: "mic") { write(about: "", talks: true) }
                .tint(.primary)
                .accessibilityHint("Starts an entry and writes down what you say")
                if asks {
                    Button { write(about: DailyText.prompt(on: selection.today)) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Question of the day").font(.caption).foregroundStyle(Color.muted)
                            Text(DailyText.prompt(on: selection.today)).font(.headline).multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Starts an entry with this question")
                }
            }
            if !entries.isEmpty {
                Section("Last 7 days") { week }
                Section {
                    LabeledContent("Entries written", value: entries.count.formatted())
                    LabeledContent("Days in a row", value: daysInARow.formatted())
                }
                Section { DisclosureGroup("Search and filter") { filters } }
                if shown.isEmpty { Section { Text("No entries match.").foregroundStyle(Color.muted) } }
                // "2026-12" is the month. The entries are in order already.
                let months = Dictionary(grouping: shown) { String($0.dayString.prefix(7)) }
                ForEach(months.keys.sorted(by: >), id: \.self) { month in
                    Section(DayKey("\(month)-01")?.date().formatted(.dateTime.month(.wide).year()) ?? "") {
                        ForEach(months[month] ?? []) { entry in
                            Button { editing = Request(entry: entry) } label: { row(entry) }.buttonStyle(.plain)
                                .swipesToEdit(entry, onEdit: { editing = Request(entry: entry) }) {
                                    context.deletePhotos(of: entry.id)
                                }
                        }
                    }
                }
            }
            Section { Toggle("Question of the day", isOn: $asks.animation(.move)) }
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
        .sheet(item: $editing) { JournalEditor(entry: $0.entry, startsTalking: $0.talks) }
        .onChange(of: reminds) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        .onChange(of: "\(reminds)\(times)\(days)") { Notifications.reschedule(from: context) }
    }

    private func write(about title: String, talks: Bool = false) {
        let entry = JournalEntry(day: selection.today, minute: TimeText.minute(of: Date()))
        entry.title = title
        editing = Request(entry: entry, talks: talks)
    }

    /// The mood of each day, or a dot for a day with only words.
    private var week: some View {
        let byDay = Dictionary(grouping: entries, by: \.dayString)
        return HStack(spacing: 0) {
            ForEach(-6...0, id: \.self) { offset in
                let day = selection.today.adding(days: offset)
                let written = byDay[day.string] ?? []
                let mood = written.lazy.compactMap { JournalMood.with(id: $0.moodRaw) }.first
                VStack(spacing: 4) {
                    Text(day.date().formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption2)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    ZStack {
                        if let mood {
                            Text(mood.emoji).font(.title3)
                        } else {
                            Circle().fill(written.isEmpty ? Color("Track") : Color.brand).frame(width: 8, height: 8)
                        }
                    }
                    .frame(height: 32)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.date().formatted(.dateTime.weekday(.wide)))
                .accessibilityValue(
                    mood.map { Text($0.name) } ?? (written.isEmpty ? Text("Nothing written") : Text("Written"))
                )
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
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
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(([
                    DayKey(entry.dayString)?.date().formatted(.dateTime.weekday(.wide).day().month()) ?? "",
                    TimeText.clock(entry.minute),
                ]).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.muted)
                if !entry.title.isBlank { Text(entry.title).font(.headline) }
                if !entry.text.isBlank { Text(entry.text).font(.subheadline).lineLimit(3) }
                if let place = entry.place { PlaceLine(place: place).font(.caption) }
                EntryPhotos(entryID: entry.id)
                if !entry.tags.isEmpty {
                    Text(entry.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let mood = JournalMood.with(id: entry.moodRaw) {
                Text(mood.emoji).font(.title2).accessibilityLabel(mood.name)
            }
        }
        .contentShape(Rectangle())
    }
}

/// The photos below an entry in the list. They open in the entry.
private struct EntryPhotos: View {
    @Query private var stored: [TaskPhoto]

    init(entryID: UUID) { _stored = Query(TaskPhoto.of(entryID)) }

    var body: some View {
        if !stored.isEmpty {
            HStack(spacing: 4) {
                ForEach(stored.map(PhotoDraft.init)) { PhotoThumbnail(photo: $0, side: 44) }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stored.count == 1 ? "1 photo" : "\(stored.count) photos")
        }
    }
}

struct JournalEditor: View {
    @Environment(\.modelContext) private var context
    @Bindable var entry: JournalEntry
    let startsTalking: Bool
    @State private var voice = VoiceWriter()
    @State private var photos: [PhotoDraft] = []
    @State private var loadsPhotos = false
    @State private var tags: String
    @Query private var entries: [JournalEntry]

    private static let usualTags = [
        String(localized: "Gratitude"), String(localized: "Goals"),
        String(localized: "Insights"), String(localized: "Learning"),
    ]

    init(entry: JournalEntry, startsTalking: Bool = false) {
        self.entry = entry
        self.startsTalking = startsTalking
        _tags = State(initialValue: entry.tags.joined(separator: ", "))
    }

    var body: some View {
        RecordEditor(
            "Journal Entry", record: entry, canSave: !isEmpty && !loadsPhotos,
            onSave: { context.savePhotos(photos, of: entry.id) },
            onDelete: { context.deletePhotos(of: entry.id) }
        ) {
            Section("How do you feel?") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 4)], spacing: 4) {
                    ForEach(JournalMood.all, content: moodButton)
                }
            }
            Section {
                PromptField("Title", text: $entry.title, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .accessibilityIdentifier("journalTitle")
                PromptField("Write your thoughts here", text: $entry.text, axis: .vertical).lineLimit(8...30)
                    .accessibilityIdentifier("journalText")
                    // Typing in between would be lost, because what is said replaces the text each time.
                    .disabled(voice.isListening)
                VoiceButton(text: $entry.text, voice: voice, startsNow: startsTalking)
                // Only for who wants one. It never replaces a title that the person wrote.
                if hasQuestion {
                    Button("Remove the question", systemImage: "xmark") {
                        Haptics.play(.selection)
                        entry.title = ""
                    }
                    .tint(.primary)
                }
                if entry.title.isBlank || hasQuestion {
                    Button(hasQuestion ? "Another question" : "Add a question", systemImage: "lightbulb") {
                        Haptics.play(.selection)
                        let next = (DailyText.prompts.firstIndex(of: entry.title) ?? -1) + 1
                        entry.title = DailyText.prompts[next % DailyText.prompts.count]
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("journalQuestion")
                }
            } footer: {
                if isEmpty { Text("Write or say something, or add a photo, to save this.") }
            }
            PhotosSection(photos: $photos, isLoading: $loadsPhotos, limit: JournalEntry.photoLimit)
            PlaceSection(place: $entry.place)
            Section("Tags") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(knownTags, id: \.self, content: tagButton)
                }
                PromptField("Tags, with commas between them", text: $tags)
                    .onChange(of: tags) {
                        entry.tags = tags.split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                    }
            }
            Section("When") {
                DatePicker("Date", selection: Binding(
                    get: { (DayKey(entry.dayString) ?? DayKey(Date())).date() },
                    set: { entry.dayString = DayKey($0).string }
                ), displayedComponents: .date)
                MinutePicker("Time", minute: $entry.minute)
            }
        }
        .onAppear { if photos.isEmpty { photos = context.photos(of: entry.id).map(PhotoDraft.init) } }
        // An entry that exists already is saved however the sheet closes.
        .onChange(of: photos) { if entry.modelContext != nil { context.savePhotos(photos, of: entry.id) } }
    }

    private var isEmpty: Bool { entry.title.isBlank && entry.text.isBlank && photos.isEmpty }

    private var hasQuestion: Bool { DailyText.prompts.contains(entry.title) }

    /// The usual ones, and the ones used most in other entries.
    private var knownTags: [String] {
        let counts = Dictionary(grouping: entries.flatMap(\.tags), by: \.self).mapValues(\.count)
        let own = counts.keys.filter { !Self.usualTags.contains($0) }
            .sorted { (counts[$1] ?? 0, $0) < (counts[$0] ?? 0, $1) }
        return Self.usualTags + own.prefix(8)
    }

    private func moodButton(_ mood: JournalMood) -> some View {
        let isOn = entry.moodRaw == mood.id
        return Button {
            Haptics.play(.selection)
            withAnimation(.feedback) { entry.moodRaw = isOn ? nil : mood.id }
        } label: {
            VStack(spacing: 4) {
                Text(mood.emoji).font(.title)
                Text(mood.name)
                    .font(.caption.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? .primary : Color.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isOn ? Color("Track") : .clear)
                    .strokeBorder(isOn ? Color.brand : .clear, lineWidth: 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mood.name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("mood-\(mood.id)")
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

    static func with(id: String?) -> JournalMood? { all.first { $0.id == id } }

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
