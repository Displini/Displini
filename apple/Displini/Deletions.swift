import DispliniKit
import SwiftData
import SwiftUI

/// What was deleted just now and can still come back.
///
/// It is kept in memory and only for a few seconds, so what someone deletes is really gone after that.
@MainActor
@Observable
final class Deletions {
    static let shared = Deletions()

    struct Entry: Identifiable {
        let id = UUID()
        /// The name of what was deleted, or nil for something private such as medication.
        let title: String?
        let restore: @MainActor (ModelContext) -> Void
    }

    /// The newest last. Deleting more in a row keeps all of them, and each Undo brings one back.
    private(set) var entries: [Entry] = []
    @ObservationIgnored private var expiry: Task<Void, Never>?

    func add(title: String?, restore: @escaping @MainActor (ModelContext) -> Void) {
        withAnimation(.move) { entries.append(Entry(title: title, restore: restore)) }
        startExpiry()
        AccessibilityNotification.Announcement(String(localized: "Deleted. You can undo this at the bottom of the screen.")).post()
    }

    func undo(in context: ModelContext) {
        guard let entry = entries.last else { return }
        Haptics.play(.success)
        withAnimation(.move) {
            entries.removeLast()
            entry.restore(context)
        }
        context.saveNow()
        if entries.isEmpty { expiry?.cancel() } else { startExpiry() }
    }

    func clear() {
        expiry?.cancel()
        entries = []
    }

    private func startExpiry() {
        expiry?.cancel()
        expiry = Task {
            // This clock also runs while the device sleeps.
            try? await Task.sleep(for: .seconds(Self.seconds), clock: .continuous)
            guard !Task.isCancelled else { return }
            withAnimation(.move) { entries = [] }
        }
    }

    private static var seconds: Double {
        #if DEBUG
        // Some tests take longer than that for one tap.
        let chosen = UserDefaults.standard.double(forKey: "undoSeconds")
        if chosen > 0 { return chosen }
        #endif
        // Finding the button takes longer without seeing or touching the screen.
        #if os(iOS)
        let needsTime = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
        #else
        let needsTime = NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled
        #endif
        return needsTime ? 30 : 8
    }
}

extension ModelContext {
    /// Deletes something with its photos, and offers to undo that. Save right after.
    ///
    /// `onUndo` puts back what is kept outside the database.
    @MainActor
    func deleteWithUndo(
        _ record: some StoredModel, title: String? = nil, onUndo: @escaping @MainActor () -> Void = {}
    ) {
        let id = record.id
        // Saving breaks the link with a reminder when its task is gone.
        let link = ReminderStore.shared.link(of: id)
        let copy = deleteKeepingCopy(record)
        Deletions.shared.add(title: title) { context in
            copy.restore(in: context)
            if let link { ReminderStore.shared.restore(link, of: id) }
            onUndo()
        }
    }

    /// Takes one day out of a repeating task, and offers to undo that. Save right after.
    @MainActor
    func skip(_ task: PlannerTask, on day: DayKey, onUndo: @escaping @MainActor () -> Void = {}) {
        task.skippedDays.append(day.string)
        // By its id, because the task itself can be deleted and put back in the meantime.
        let id = task.id
        Deletions.shared.add(title: task.title) { context in
            context.task(id)?.skippedDays.removeAll { $0 == day.string }
            onUndo()
        }
    }

    /// Ends a repeating task before a day, and offers to undo that. Save right after.
    @MainActor
    func end(_ task: PlannerTask, before day: DayKey) {
        let id = task.id
        let oldEnd = task.repeatEndString
        task.repeatEndString = day.adding(days: -1).string
        Deletions.shared.add(title: task.title) { context in
            context.task(id)?.repeatEndString = oldEnd
        }
    }

    private func task(_ id: UUID) -> PlannerTask? {
        try? fetch(FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.id == id })).first
    }
}

extension View {
    /// Shows Undo at the bottom after something was deleted. Each sheet needs its own, because it covers the one below.
    func offersUndo() -> some View { overlay(alignment: .bottom) { UndoBar() } }
}

/// Says what was deleted, with a button that brings it back.
struct UndoBar: View {
    @Environment(\.modelContext) private var context

    var body: some View {
        let last = Deletions.shared.entries.last
        ZStack {
            if let last {
                HStack(spacing: 12) {
                    Group {
                        if let title = last.title { Text("Deleted \u{201C}\(title)\u{201D}") } else { Text("Deleted") }
                    }
                    .font(.subheadline)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button { Deletions.shared.undo(in: context) } label: {
                        Text("Undo")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.brandText)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 48)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.press)
                    .accessibilityIdentifier("undoDelete")
                }
                .padding(.leading, 16)
                .cardBackground()
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .frame(maxWidth: 448)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .accessibilityElement(children: .contain)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .calmsMotion()
    }
}
