import DispliniKit
import EventKit
import SwiftData
import SwiftUI

/// A reminder from Apple's Reminders app.
struct DeviceReminder: Identifiable, Sendable {
    let id: String
    let title: String
    let notes: String
    let listID: String
    let listName: String
    let listColor: Color
    let day: DayKey?
    /// Minutes after midnight, or nil for a reminder without a time.
    let minute: Int?
    let isImportant: Bool
    let isRepeating: Bool
    var isDone = false

    init(_ reminder: EKReminder) {
        id = reminder.calendarItemIdentifier
        title = reminder.title ?? String(localized: "Untitled reminder")
        notes = reminder.notes ?? ""
        listID = reminder.calendar?.calendarIdentifier ?? ""
        listName = reminder.calendar?.title ?? ""
        listColor = reminder.calendar?.cgColor.map { Color(cgColor: $0) } ?? .gray
        let due = reminder.dueDateComponents
        let date = due.flatMap { ($0.calendar ?? Calendar(identifier: .gregorian)).date(from: $0) }
        day = date.map { DayKey($0) }
        minute = due?.hour == nil ? nil : date.map { TimeText.minute(of: $0) }
        // Apple counts from 1 (highest) to 9 (lowest), with 0 for none.
        isImportant = (1...4).contains(reminder.priority)
        isRepeating = reminder.hasRecurrenceRules
    }
}

/// A list in the Reminders app.
struct ReminderList: Identifiable {
    let id: String
    let name: String
    let color: Color
}

/// Reads the reminders in Apple's Reminders app, and ticks them off there.
///
/// It changes nothing else about them, and never deletes one.
@MainActor
@Observable
final class ReminderStore {
    static let shared = ReminderStore()

    enum Access { case notAsked, granted, refused }

    private(set) var access = Access.notAsked
    private var open: [DeviceReminder] = []
    /// Ticked off just now. They stay on screen, so a mistake can be undone.
    private var finished: [DeviceReminder] = []
    /// By the identifier of the task that stands in for the reminder.
    private var links: [UUID: ReminderLink] = [:]
    /// Identifiers of the lists that are turned off.
    private var hidden: Set<String> = []
    /// Changes when lists do, so views that read them are redrawn.
    private var revision = 0
    @ObservationIgnored private let store = EKEventStore()
    /// Tells the newest answer from older ones that arrive later.
    @ObservationIgnored private var fetches = 0

    func refresh() {
        let current: Access = switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: .granted
        case .notDetermined: .notAsked
        default: .refused
        }
        if access != current { access = current }
        hidden = Set(UserDefaults.standard.stringArray(forKey: Setting.hiddenReminderLists) ?? [])
        links = UserDefaults.standard.data(forKey: Setting.reminderLinks)
            .flatMap { try? JSONDecoder().decode([UUID: ReminderLink].self, from: $0) } ?? [:]
        revision += 1
        guard access == .granted else {
            open = []
            finished = []
            return
        }
        fetches += 1
        let fetch = fetches
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        store.fetchReminders(matching: predicate) { @Sendable found in
            let reminders = (found ?? []).map { DeviceReminder($0) }
            Task { @MainActor in
                guard fetch == self.fetches else { return }
                self.open = reminders
            }
        }
    }

    /// `action` runs once the person has answered.
    func connect(then action: @escaping @MainActor () -> Void) {
        store.requestFullAccessToReminders { @Sendable _, _ in
            Task { @MainActor in
                self.refresh()
                action()
            }
        }
    }

    // MARK: Lists

    var lists: [ReminderList] {
        _ = revision
        guard access == .granted else { return [] }
        return store.calendars(for: .reminder)
            .map { list in
                ReminderList(
                    id: list.calendarIdentifier, name: list.title,
                    color: list.cgColor.map { Color(cgColor: $0) } ?? .gray
                )
            }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    func isShown(_ list: ReminderList) -> Bool { !hidden.contains(list.id) }

    func setShown(_ shown: Bool, _ list: ReminderList) {
        if shown { hidden.remove(list.id) } else { hidden.insert(list.id) }
        UserDefaults.standard.set(hidden.sorted(), forKey: Setting.hiddenReminderLists)
    }

    // MARK: Reminders

    /// The first due first, and those without a day last.
    var shown: [DeviceReminder] {
        let done = Set(finished.map(\.id))
        let linked = Set(links.values.map(\.reminderID))
        return (open.filter { !done.contains($0.id) } + finished)
            .filter { !linked.contains($0.id) && !hidden.contains($0.listID) }
            .sorted {
                ($0.day?.string ?? "~", $0.minute ?? -1, $0.title, $0.id)
                    < ($1.day?.string ?? "~", $1.minute ?? -1, $1.title, $1.id)
            }
    }

    func forgetFinished() { finished = [] }

    /// Returns false when the reminder can't be changed, such as one in a list that someone else shares.
    func setDone(_ done: Bool, _ reminder: DeviceReminder) -> Bool {
        guard setDone(done, id: reminder.id) else { return false }
        finished.removeAll { $0.id == reminder.id }
        if done {
            var copy = reminder
            copy.isDone = true
            finished.append(copy)
        }
        refresh()
        return true
    }

    private func setDone(_ done: Bool, id: String) -> Bool {
        guard let item = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        item.isCompleted = done
        do {
            try store.save(item, commit: true)
            return true
        } catch {
            item.reset()
            return false
        }
    }

    /// Makes a task that stands in for the reminder. It has no day yet. Save right after.
    func makeTask(from reminder: DeviceReminder, in context: ModelContext) -> PlannerTask {
        let task = PlannerTask(title: reminder.title)
        task.notes = reminder.notes
        task.isImportant = reminder.isImportant
        task.colorHex = UserDefaults.standard.string(forKey: Setting.newTaskColor) ?? task.colorHex
        context.insert(task)
        var updated = links
        updated[task.id] = ReminderLink(reminderID: reminder.id)
        setLinks(updated)
        return task
    }

    /// Makes linked tasks and their reminders equally done. Call it after saving.
    func sync(_ context: ModelContext) {
        guard access == .granted, !links.isEmpty else { return }
        let ids = Array(links.keys)
        let descriptor = FetchDescriptor<PlannerTask>(predicate: #Predicate { ids.contains($0.id) })
        guard let tasks = try? context.fetch(descriptor) else { return }
        // The reminder of a deleted task shows up again.
        let existing = Set(tasks.map(\.id))
        var updated = links.filter { existing.contains($0.key) }
        // A task that was given a repeat is done one day at a time, which a reminder can't follow.
        for task in tasks where task.repeatRule == nil {
            guard let link = updated[task.id],
                  let item = store.calendarItem(withIdentifier: link.reminderID) as? EKReminder
            else { continue }
            let step = ReminderLink.step(
                taskIsDone: task.completedAt != nil, reminderIsDone: item.isCompleted, wasDone: link.wasDone
            )
            switch step {
            case .none: break
            case .changeReminder(let done):
                if setDone(done, id: link.reminderID) { updated[task.id]?.wasDone = done }
            case .changeTask(let done):
                task.setCompleted(done, on: nil)
                updated[task.id]?.wasDone = done
            case .remember(let done):
                updated[task.id]?.wasDone = done
            }
        }
        if context.hasChanges { try? context.save() }
        setLinks(updated)
    }

    func link(of taskID: UUID) -> ReminderLink? { links[taskID] }

    /// For a deleted task that is put back. Call it before saving.
    func restore(_ link: ReminderLink, of taskID: UUID) {
        var updated = links
        updated[taskID] = link
        setLinks(updated)
    }

    private func setLinks(_ new: [UUID: ReminderLink]) {
        guard new != links else { return }
        links = new
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: Setting.reminderLinks)
    }
}
