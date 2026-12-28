/// Keeps a task and the reminder in Apple's Reminders app that it was made from equally done.
///
/// Either one can change while the app is closed. What both were the last time tells which one did.
public enum ReminderLink {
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
