import DispliniKit
import SwiftData
import SwiftUI

struct CycleView: View {
    private enum Filter: CaseIterable {
        case all, period, ovulation, symptoms, mood

        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .period: "Period"
            case .ovulation: "Ovulation"
            case .symptoms: "Symptoms"
            case .mood: "Mood"
            }
        }

        func matches(_ day: CycleDay) -> Bool {
            switch self {
            case .all: true
            case .period: day.flowRaw != nil
            case .ovulation: day.isOvulation
            case .symptoms: !day.symptoms.isEmpty
            case .mood: day.moodRaw != nil
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \CycleDay.dayString, order: .reverse) private var days: [CycleDay]
    @State private var filter = Filter.all
    @State private var editing: CycleDay?

    var body: some View {
        let today = selection.today
        let periodDays = days.filter { $0.flowRaw != nil }.compactMap { DayKey($0.dayString) }
        let forecast = CycleForecast(periodDays: periodDays)
        let shown = days.filter(filter.matches)
        CardForm {
            Section {
                if let next = forecast.nextStart, let cycleDay = forecast.cycleDay(on: today) {
                    LabeledContent("Day of your cycle", value: "\(cycleDay)")
                    LabeledContent("Next period expected", value: text(next, from: today))
                    if let ovulation = forecast.nextOvulation, ovulation >= today {
                        LabeledContent("Ovulation expected", value: text(ovulation, from: today))
                    }
                    LabeledContent("Average cycle", value: String(localized: "\(forecast.cycleLength) days"))
                    LabeledContent("Average period", value: String(localized: "\(forecast.periodLength) days"))
                } else {
                    Text("Log the days of your period, and Displini estimates the next one.")
                        .foregroundStyle(Color.muted)
                }
                if !periodDays.contains(today) {
                    Button("Log period today", systemImage: "drop.fill", action: logPeriod).tint(.primary)
                }
                Button("Log a day", systemImage: "plus") { open(today) }.tint(.primary)
                NavigationLink("How this is estimated") { SourcesView() }
            } footer: {
                Text("These are estimates from your entries. Don't use them as birth control or as medical advice.")
            }
            if !days.isEmpty {
                Section("Entries") {
                    Picker("Show", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if shown.isEmpty { Text("No entries").foregroundStyle(Color.muted) }
                    ForEach(shown) { day in
                        Button { editing = day } label: { row(day) }.buttonStyle(.plain)
                            .swipesToEdit(day, onEdit: { editing = day })
                    }
                }
            }
        }
        .sheet(item: $editing) { CycleDayEditor(entry: $0, days: days) }
    }

    /// One entry holds everything about a day.
    private func open(_ day: DayKey) {
        editing = days.first { $0.dayString == day.string } ?? CycleDay(day: day)
    }

    private func logPeriod() {
        let entry = days.first { $0.dayString == selection.today.string } ?? CycleDay(day: selection.today)
        Haptics.play(.success)
        entry.flowRaw = CycleDay.Flow.medium.rawValue
        if entry.modelContext == nil { context.insert(entry) }
        context.saveNow()
    }

    private func text(_ day: DayKey, from today: DayKey) -> String {
        let date = day.date().formatted(.dateTime.day().month())
        let distance = day.ordinal - today.ordinal
        if distance == 0 { return String(localized: "Today") }
        return distance > 0
            ? String(localized: "\(date), in \(distance) days")
            : String(localized: "\(date), \(-distance) days ago")
    }

    private func row(_ day: CycleDay) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(DayKey(day.dayString)?.date().formatted(date: .abbreviated, time: .omitted) ?? day.dayString)
            Text(summary(day)).font(.caption).foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func summary(_ day: CycleDay) -> String {
        var parts: [String] = []
        if let flow = day.flowRaw.flatMap(CycleDay.Flow.init) {
            parts.append("🌸 " + String(localized: "Period") + " (\(flow.title))")
        }
        if day.isOvulation { parts.append("🥚 " + String(localized: "Ovulation")) }
        if let mood = CycleMood.all.first(where: { $0.id == day.moodRaw }) { parts.append("\(mood.emoji) \(mood.name)") }
        parts += CycleSymptom.all.filter { day.symptoms.contains($0.id) }.map(\.name)
        if !day.notes.isEmpty { parts.append(day.notes) }
        return parts.joined(separator: " · ")
    }
}

private struct CycleDayEditor: View {
    @Bindable var entry: CycleDay
    let days: [CycleDay]

    /// Two entries for one day would count it twice.
    private var isTaken: Bool {
        days.contains { $0.dayString == entry.dayString && $0.id != entry.id }
    }

    var body: some View {
        RecordEditor("Cycle", record: entry, canSave: !entry.isEmpty && !isTaken) {
            Section {
                DatePicker("Date", selection: Binding(
                    get: { (DayKey(entry.dayString) ?? DayKey(Date())).date() },
                    set: { entry.dayString = DayKey($0).string }
                ), in: ...Date(), displayedComponents: .date)
                Picker("Period", selection: $entry.flowRaw) {
                    Text("No").tag(String?.none)
                    ForEach(CycleDay.Flow.allCases, id: \.self) { Text($0.title).tag(String?.some($0.rawValue)) }
                }
                Toggle("Ovulation", isOn: $entry.isOvulation)
                Picker("Mood", selection: $entry.moodRaw) {
                    Text("None").tag(String?.none)
                    ForEach(CycleMood.all) { Text("\($0.emoji) \($0.name)").tag(String?.some($0.id)) }
                }
            } footer: {
                if isTaken {
                    Text("This day already has an entry. Open that one to change it.")
                } else if entry.isEmpty {
                    Text("Fill in at least one thing to save this.")
                }
            }
            Section("Symptoms") {
                ForEach(CycleSymptom.all) { symptom in
                    Toggle(symptom.name, isOn: Binding(
                        get: { entry.symptoms.contains(symptom.id) },
                        set: { entry.symptoms.set(symptom.id, $0) }
                    ))
                }
            }
            Section("Notes") {
                TextField("Notes", text: $entry.notes, prompt: Text("Add notes").foregroundStyle(Color.muted), axis: .vertical).lineLimit(2...6).labelsHidden()
            }
        }
    }
}

extension CycleDay.Flow {
    var title: String {
        switch self {
        case .light: String(localized: "Light")
        case .medium: String(localized: "Medium")
        case .heavy: String(localized: "Heavy")
        }
    }
}

/// The ids are stored, so they must stay the same. The names can be translated.
private struct CycleSymptom: Identifiable {
    let id: String
    let name: String

    static var all: [CycleSymptom] {
        [
            CycleSymptom(id: "cramps", name: String(localized: "Cramps")),
            CycleSymptom(id: "bloating", name: String(localized: "Bloating")),
            CycleSymptom(id: "headache", name: String(localized: "Headache")),
            CycleSymptom(id: "fatigue", name: String(localized: "Fatigue")),
            CycleSymptom(id: "moodSwings", name: String(localized: "Mood swings")),
            CycleSymptom(id: "breastTenderness", name: String(localized: "Breast tenderness")),
            CycleSymptom(id: "backPain", name: String(localized: "Back pain")),
            CycleSymptom(id: "nausea", name: String(localized: "Nausea")),
            CycleSymptom(id: "increasedEnergy", name: String(localized: "Increased energy")),
            CycleSymptom(id: "acne", name: String(localized: "Acne")),
            CycleSymptom(id: "foodCravings", name: String(localized: "Food cravings")),
            CycleSymptom(id: "insomnia", name: String(localized: "Insomnia")),
        ]
    }
}

private struct CycleMood: Identifiable {
    let id: String
    let emoji: String
    let name: String

    static var all: [CycleMood] {
        [
            CycleMood(id: "happy", emoji: "😊", name: String(localized: "Happy")),
            CycleMood(id: "sad", emoji: "😢", name: String(localized: "Sad")),
            CycleMood(id: "anxious", emoji: "😰", name: String(localized: "Anxious")),
            CycleMood(id: "calm", emoji: "😌", name: String(localized: "Calm")),
            CycleMood(id: "irritable", emoji: "😠", name: String(localized: "Irritable")),
            CycleMood(id: "energetic", emoji: "⚡️", name: String(localized: "Energetic")),
        ]
    }
}
