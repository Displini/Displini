import DispliniKit
import Foundation
import UserNotifications

/// Keeps the alerts waiting on this device in step with the tasks.
@MainActor
enum Notifications {
    /// Asks the first time, then returns the earlier answer.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func update(for task: PlannerTask) {
        cancel(task.id)
        guard !task.isCompleted,
              let day = task.day,
              let start = task.startMinute,
              let minutesBefore = task.alertMinutesBefore
        else { return }

        let fireTime = Reminder.fireTime(day: day, startMinute: start, minutesBefore: minutesBefore)
        let trigger = UNCalendarNotificationTrigger(dateMatching: fireTime, repeats: false)
        // Nil means the time has already passed.
        guard trigger.nextTriggerDate() != nil else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(task.emoji) \(task.title)"
        content.body = minutesBefore == 0
            ? String(localized: "Starts now")
            : String(localized: "Starts at \(TimeText.clock(start))")
        content.sound = .default

        let request = UNNotificationRequest(identifier: task.id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { print("Could not schedule an alert: \(error)") }
        }
    }

    static func cancel(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }
}

/// Shows alerts while the app is open, which the system hides by default.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func register() {
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
