import DispliniKit
import SwiftUI

/// The activity to add to a routine, or to change.
struct ActivityRequest: Identifiable {
    let activity: RoutineActivity
    let routine: SleepSchedule.Routine
    let schedule: SleepSchedule
    var id: UUID { activity.id }
}

/// One activity of a start up or wind down, such as ten minutes of reading.
struct ActivityEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let request: ActivityRequest
    /// Stays the same while the sheet closes after saving.
    @State private var isNew: Bool
    @State private var draft: RoutineActivity
    @State private var confirmsDiscard = false
    @FocusState private var isNaming: Bool
    @State private var confirmsDelete = false

    init(request: ActivityRequest) {
        self.request = request
        _draft = State(initialValue: request.activity)
        let schedule = request.schedule
        let saved = request.routine == .startUp ? schedule.startUpActivities : schedule.windDownActivities
        _isNew = State(initialValue: !saved.contains { $0.id == request.activity.id })
    }

    private var saved: [RoutineActivity] {
        request.routine == .startUp ? request.schedule.startUpActivities : request.schedule.windDownActivities
    }

    private var suggestions: [String] {
        request.routine == .startUp
            ? ["🧘", "🚿", "☕", "🥣", "🏃", "🪥", "👕", "✨"] : ["📖", "🧘", "🛁", "🍵", "🪥", "🎧", "✍️", "✨"]
    }

    var body: some View {
        NavigationStack {
            CardForm {
                Section {
                    LookRows(
                        prompt: "Name", emojis: suggestions, name: $draft.name, emoji: $draft.emoji,
                        colorHex: $draft.colorHex, id: "activityName", focus: $isNaming
                    )
                    Picker("Length", selection: $draft.minutes) {
                        ForEach([5, 10, 15, 20, 30, 45, 60, 90], id: \.self) { Text(TimeText.duration($0)).tag($0) }
                    }
                }
                Section {
                    PromptField("Note", text: $draft.note, axis: .vertical).lineLimit(2...6)
                }
                Section("Steps") { StepsEditor(steps: $draft.steps) }
                if !isNew {
                    Section {
                        Toggle("Active", isOn: $draft.isActive)
                        Button("Delete", role: .destructive) { confirmsDelete = true }
                            .confirmationDialog("Delete this?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    Haptics.play(.warning)
                                    store(saved.filter { $0.id != draft.id })
                                }
                            }
                    }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle(isNew ? "New Activity" : "Edit Activity")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft == request.activity { dismiss() } else { confirmsDiscard = true } }
                        .confirmationDialog(
                            isNew ? "Discard what you filled in?" : "Discard your changes?",
                            isPresented: $confirmsDiscard, titleVisibility: .visible
                        ) {
                            Button("Discard", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(draft.name.isBlank)
                }
            }
        }
        .interactiveDismissDisabled(draft != request.activity)
        #if os(macOS)
        .frame(width: 460, height: 560)
        #endif
    }

    private func save() {
        Haptics.play(.success)
        draft.steps.removeAll(where: \.text.isBlank)
        store(isNew ? saved + [draft] : saved.map { $0.id == draft.id ? draft : $0 })
    }

    private func store(_ activities: [RoutineActivity]) {
        switch request.routine {
        case .startUp: request.schedule.startUpActivities = activities
        case .windDown: request.schedule.windDownActivities = activities
        }
        // A new schedule is only kept once it is saved itself.
        if request.schedule.modelContext != nil { context.saveNow() }
        dismiss()
    }
}
