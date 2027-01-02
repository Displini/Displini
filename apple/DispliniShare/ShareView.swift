import DispliniKit
import SwiftUI

/// Asks what to call it and when to do it.
struct ShareView: View {
    private enum When: Hashable {
        case later, today, tomorrow, otherDay
    }

    let load: () async -> SharedDraft
    let onCancel: () -> Void
    let onSaved: () -> Void

    @State private var draft: SharedDraft?
    @State private var when = When.later
    @State private var date = Date()
    @State private var failed = false
    @State private var isSaved = false

    private var title: String { draft?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    private var day: DayKey? {
        let today = DayKey(Date())
        return switch when {
        case .later: nil
        case .today: today
        case .tomorrow: today.adding(days: 1)
        case .otherDay: DayKey(date)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let text = Binding($draft) { form(text) } else { ProgressView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color("Page"))
            .navigationTitle("Add to Displini")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(title.isEmpty || isSaved).accessibilityIdentifier("addShared")
                }
            }
        }
        .tint(.primary)
        .task { if draft == nil { draft = await load() } }
        .alert("This wasn't saved", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try again, or add it in Displini itself.")
        }
    }

    private func form(_ text: Binding<SharedDraft>) -> some View {
        Form {
            Group {
                Section {
                    TextField("Title", text: text.title, prompt: Text("Title").foregroundStyle(Color("Muted")), axis: .vertical)
                        .font(.headline)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("sharedTitle")
                    TextField("Notes", text: text.notes, prompt: Text("Add notes").foregroundStyle(Color("Muted")), axis: .vertical)
                        .font(.subheadline)
                        .foregroundStyle(Color("Muted"))
                        .lineLimit(1...6)
                }
                Section("When") {
                    Picker("When", selection: $when) {
                        Text("No day yet").tag(When.later)
                        Text("Today").tag(When.today)
                        Text("Tomorrow").tag(When.tomorrow)
                        Text("Another day").tag(When.otherDay)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    if when == .otherDay {
                        DatePicker("Date", selection: $date, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                    }
                }
            }
            .listRowBackground(Color("Card"))
        }
        .scrollContentBackground(.hidden)
    }

    private func save() {
        guard let draft, !title.isEmpty, !isSaved else { return }
        do {
            try SharedInbox.add(SharedItem(title: title, notes: draft.notes, day: day))
            isSaved = true
            onSaved()
        } catch {
            failed = true
        }
    }
}
