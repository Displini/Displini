import DispliniKit
import SwiftData
import SwiftUI

/// Everything about one day.
struct CycleDayEditor: View {
    @Bindable var entry: CycleDay
    let days: [CycleDay]
    let showsOvulation: Bool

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
                Picker("Bleeding", selection: $entry.flowRaw) {
                    Text("None").tag(String?.none)
                    ForEach(CycleFlow.allCases, id: \.self) { Text($0.title).tag(String?.some($0.rawValue)) }
                }
                if showsOvulation || entry.isOvulation { Toggle("Ovulation", isOn: $entry.isOvulation) }
                Picker("Mood", selection: $entry.moodRaw) {
                    Text("None").tag(String?.none)
                    ForEach(CycleMood.all) { Text("\($0.emoji) \($0.name)").tag(String?.some($0.id)) }
                }
            } footer: {
                if isTaken {
                    Text("This day already has an entry. Open that one to change it.")
                } else if entry.isEmpty {
                    Text("Fill in at least one thing to save this.")
                } else if entry.flow == .spotting {
                    Text("Spotting is a little blood outside your period. It doesn't change the estimate.")
                }
            }
            Section("Symptoms") {
                ForEach(CycleSymptom.all) { symptom in
                    Picker(symptom.name, selection: answer(to: symptom.id)) {
                        Text("No").tag(Answer.no)
                        // Only on an entry from before this was asked.
                        if answer(to: symptom.id).wrappedValue == .yes { Text("Yes").tag(Answer.yes) }
                        ForEach(SymptomLevel.allCases, id: \.self) { Text($0.title).tag(Answer.level($0)) }
                    }
                }
            }
            Section("Notes") {
                TextField("Notes", text: $entry.notes, prompt: Text("Add notes").foregroundStyle(Color.muted), axis: .vertical)
                    .lineLimit(2...6).labelsHidden()
            }
        }
    }

    private enum Answer: Hashable {
        case no, yes
        case level(SymptomLevel)
    }

    private func answer(to symptom: String) -> Binding<Answer> {
        Binding(
            get: {
                guard entry.symptoms.contains(symptom) else { return .no }
                return entry.level(of: symptom).map(Answer.level) ?? .yes
            },
            set: {
                switch $0 {
                case .no: entry.setLevel(nil, of: symptom)
                case .yes: break
                case .level(let level): entry.setLevel(level, of: symptom)
                }
            }
        )
    }
}

/// The start or the end of a period.
enum CycleMoment: Identifiable {
    case start
    /// With the first day, which is already logged.
    case end(DayKey)

    var id: String {
        switch self {
        case .start: "start"
        case .end: "end"
        }
    }
}

/// Asks only for a day, which starts at today, so most of the time it is one more tap.
struct CycleMomentSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let moment: CycleMoment
    let today: DayKey
    let entries: [CycleDay]
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            CardForm {
                Section {
                    switch moment {
                    case .start:
                        DatePicker("First day", selection: $date, in: ...today.date(), displayedComponents: .date)
                    case .end(let first):
                        DatePicker("Last day", selection: $date, in: first.date()...today.date(), displayedComponents: .date)
                    }
                } footer: {
                    switch moment {
                    case .start: Text("When it is over, tap \"My period ended\" and Displini fills in the days between.")
                    case .end: Text("The days between become days of your period with medium bleeding. Tap a day in the month to change it.")
                    }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
        .presentationDetents([.medium])
        .onAppear { date = today.date() }
    }

    private var title: LocalizedStringKey {
        switch moment {
        case .start: "My period started"
        case .end: "My period ended"
        }
    }

    private func save() {
        Haptics.play(.success)
        let day = DayKey(date)
        switch moment {
        case .start:
            context.logPeriod(on: [day], in: entries)
        case .end(let first):
            context.logPeriod(on: (0...max(0, day.ordinal - first.ordinal)).map { first.adding(days: $0) }, in: entries)
        }
        dismiss()
    }
}

extension ModelContext {
    /// Days that already say something about blood stay as they are, except for spotting on a single day.
    @MainActor
    func logPeriod(on days: [DayKey], in entries: [CycleDay]) {
        for day in days {
            let entry = entries.first { $0.dayString == day.string } ?? CycleDay(day: day)
            guard entry.flowRaw == nil || (days.count == 1 && !entry.isPeriod) else { continue }
            entry.flowRaw = CycleFlow.medium.rawValue
            if entry.modelContext == nil { insert(entry) }
        }
        saveNow()
    }
}

extension CycleFlow {
    var title: String {
        switch self {
        case .spotting: String(localized: "Spotting")
        case .light: String(localized: "Light")
        case .medium: String(localized: "Medium")
        case .heavy: String(localized: "Heavy")
        }
    }
}

extension SymptomLevel {
    var title: String {
        switch self {
        case .mild: String(localized: "Mild")
        case .moderate: String(localized: "Moderate")
        case .severe: String(localized: "Severe")
        }
    }
}

/// The ids are stored, so they must stay the same. The names can be translated.
struct CycleSymptom: Identifiable {
    let id: String
    let name: String

    static func name(of id: String) -> String { all.first { $0.id == id }?.name ?? id }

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

struct CycleMood: Identifiable {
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
