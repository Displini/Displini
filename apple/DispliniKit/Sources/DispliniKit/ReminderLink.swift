/// Keeps a task and the reminder in Apple's Reminders app that it was made from equally done.
///
/// Either one can change while the app is closed. What both were the last time tells which one did.
/// A link stays on this device, because the same reminder can have another identifier elsewhere.
public struct ReminderLink: Codable, Equatable, Sendable {
    public var reminderID: String
    /// Whether the two were done when they were last the same.
    public var wasDone = false

    public init(reminderID: String) { self.reminderID = reminderID }

    public enum Step: Equatable, Sendable {
        case none
        case changeReminder(done: Bool)
        case changeTask(done: Bool)
        /// Both changed in the same way.
        case remember(done: Bool)
    }

    public static func step(taskIsDone: Bool, reminderIsDone: Bool, wasDone: Bool) -> Step {
        if taskIsDone == reminderIsDone { return taskIsDone == wasDone ? .none : .remember(done: taskIsDone) }
        return taskIsDone != wasDone ? .changeReminder(done: taskIsDone) : .changeTask(done: reminderIsDone)
    }
}
