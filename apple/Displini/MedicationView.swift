import DispliniKit
import SwiftData
import SwiftUI

struct MedicationView: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \Medication.createdAt) private var medications: [Medication]
    @AppStorage(Setting.hidesMedicationInAlerts) private var hidesNames = false
    @State private var editing: Medication?

    var body: some View {
        let today = selection.today
        let planned = medications.filter { !$0.doses(on: today).isEmpty }
        let asNeeded = medications.filter { $0.isAsNeeded && $0.isActive }
        CardForm {
            if !planned.isEmpty {
                Section("Today") {
                    ForEach(planned) { medication in
                        ForEach(medication.doses(on: today), id: \.self) { dose(medication, $0, on: today) }
                    }
                }
            }
            if !asNeeded.isEmpty {
                Section("When needed") {
                    ForEach(asNeeded) { medication in
                        let count = medication.takenCount(on: today)
                        HStack(spacing: 12) {
                            EmojiBadge(emoji: medication.emoji)
                            Text(medication.name)
                            Spacer(minLength: 0)
                            if count > 0 {
                                Text("\(count) today").foregroundStyle(Color.muted)
                                RemoveButton {
                                    if let last = medication.taken.last(where: { $0.hasPrefix(today.string) }) {
                                        medication.taken.set(last, false)
                                    }
                                    context.saveNow()
                                }
                            }
                            Button("Take") {
                                Haptics.play(.success)
                                medication.setTaken(true, TimeText.minute(of: Date()), on: today)
                                context.saveNow()
                            }
                            .buttonStyle(.quiet)
                            .accessibilityLabel("Take \(medication.name)")
                        }
                    }
                }
            }
            Section {
                ForEach(medications) { medication in
                    Button { editing = medication } label: { row(medication) }.buttonStyle(.plain)
                        .swipesToEdit(medication, onEdit: { editing = medication })
                }
                Button("Add Medication", systemImage: "plus") {
                    let medication = Medication(firstDay: today)
                    medication.colorHex = Setting.newItemColor
                    editing = medication
                }
                    .tint(.primary)
                Toggle("Hide names in alerts", isOn: $hidesNames)
            } header: {
                Text("Your medication")
            } footer: {
                Text("Displini helps you remember. Always follow the advice of your doctor or pharmacist.")
            }
        }
        .sheet(item: $editing) { MedicationEditor(medication: $0) }
        .onChange(of: hidesNames) { Notifications.reschedule(from: context) }
    }

    private func dose(_ medication: Medication, _ minute: Int?, on day: DayKey) -> some View {
        let isTaken = medication.isTaken(minute, on: day)
        return HStack(spacing: 12) {
            EmojiBadge(emoji: medication.emoji, isDone: isTaken)
            VStack(alignment: .leading, spacing: 4) {
                Text(medication.name).foregroundStyle(isTaken ? Color.muted : .primary)
                Text([minute.map(TimeText.clock) ?? String(localized: "Any time"), medication.dosage]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            CheckButton(title: medication.name, isDone: isTaken) {
                Haptics.play(isTaken ? .selection : .success)
                withAnimation(.feedback) { medication.setTaken(!isTaken, minute, on: day) }
                context.saveNow()
            }
            // In line with the edge of the other rows.
            .padding(.trailing, -10)
        }
    }

    private func row(_ medication: Medication) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(emoji: medication.emoji, isDone: !medication.isActive)
            VStack(alignment: .leading, spacing: 4) {
                Text(medication.name)
                Text(medication.summary).font(.caption).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

struct MedicationEditor: View {
    private enum Frequency: Hashable {
        case times(Int), anyTime, asNeeded
    }

    @Bindable var medication: Medication
    @Environment(DaySelection.self) private var selection
    @State private var alertsAreOff = false
    @FocusState private var isNaming: Bool
    /// Someone who adds their medication has mostly taken it already that day.
    @State private var isTakenToday = true

    /// What new medication should have been taken by now. Later doses stay open, because they still have to come.
    private var dueDoses: [Int?] {
        guard medication.modelContext == nil else { return [] }
        let now = TimeText.minute(of: Date())
        return medication.doses(on: selection.today).filter { ($0 ?? 0) <= now }
    }

    var body: some View {
        let due = dueDoses
        RecordEditor("Medication", record: medication, canSave: !medication.name.isBlank,
                     wantsAlerts: medication.hasAlerts && !medication.times.isEmpty) {
            guard isTakenToday else { return }
            for dose in due { medication.setTaken(true, dose, on: selection.today) }
        } fields: {
            Section {
                LookRows(
                    prompt: "Name, such as Vitamin D", emojis: ["💊", "💉", "🧴", "🫁", "🩹", "🍵"],
                    name: $medication.name, emoji: $medication.emoji, colorHex: $medication.colorHex,
                    id: "medicationName", focus: $isNaming
                )
                PromptField("Dosage, such as 1000 IU", text: $medication.dosage)
            } footer: {
                if medication.name.isBlank { Text("Fill in a name to save this.") }
            }
            Section {
                Picker("How often", selection: frequency) {
                    Text("Once a day").tag(Frequency.times(1))
                    Text("Twice a day").tag(Frequency.times(2))
                    Text("3 times a day").tag(Frequency.times(3))
                    Text("4 times a day").tag(Frequency.times(4))
                    if medication.times.count > 4 {
                        Text("\(medication.times.count) times a day").tag(Frequency.times(medication.times.count))
                    }
                    Text("Any time of the day").tag(Frequency.anyTime)
                    Text("When needed").tag(Frequency.asNeeded)
                }
                if !medication.isAsNeeded && !medication.times.isEmpty {
                    TimesEditor(times: $medication.times)
                    Toggle("Alerts", isOn: $medication.hasAlerts)
                }
                Toggle("Active", isOn: $medication.isActive)
                if !due.isEmpty { Toggle("Already taken today", isOn: $isTakenToday) }
            } footer: {
                if alertsAreOff && medication.hasAlerts { AlertsOffNote() }
            }
        }
        .onAppear {
            if medication.modelContext == nil, medication.times.isEmpty { medication.times = Self.times(1) }
        }
        .task { alertsAreOff = await Notifications.areRefused() }
        .onChange(of: medication.hasAlerts) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
    }

    private var frequency: Binding<Frequency> {
        Binding(
            get: {
                if medication.isAsNeeded { return .asNeeded }
                return medication.times.isEmpty ? .anyTime : .times(medication.times.count)
            },
            set: { new in
                medication.isAsNeeded = new == .asNeeded
                if case .times(let count) = new { medication.times = Self.times(count) } else { medication.times = [] }
            }
        )
    }

    private static func times(_ count: Int) -> [Int] {
        switch count {
        case 1: [480]
        case 2: [480, 1200]
        case 3: [480, 840, 1200]
        default: [480, 720, 960, 1200]
        }
    }
}

extension Medication {
    /// How much and when.
    @MainActor
    var summary: String {
        let when = if !isActive {
            String(localized: "Paused")
        } else if isAsNeeded {
            String(localized: "When needed")
        } else if times.isEmpty {
            String(localized: "Any time of the day")
        } else {
            times.sorted().map(TimeText.clock).joined(separator: ", ")
        }
        return [dosage, when].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
