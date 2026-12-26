import DispliniKit
import Foundation
import SwiftData
import UserNotifications

/// Keeps the alerts waiting on this device in step with the tasks.
@MainActor
enum Notifications {
    /// Asks the first time, then returns the earlier answer.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Replaces all waiting alerts with the soonest ones, since the device holds a limited number.
    static func reschedule(from context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let descriptor = FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.alertMinutesBefore != nil })
        let tasks = (try? context.fetch(descriptor)) ?? []
        let tasksByID = Dictionary(tasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let now = WallTime(day: DayKey(Date()), minute: TimeText.minute(of: Date()))

        for alert in Reminder.nextAlerts(for: tasks.compactMap(\.alertSource), after: now) {
            guard let task = tasksByID[alert.sourceID], let start = task.startMinute else { continue }
            let content = UNMutableNotificationContent()
            content.title = "\(task.emoji) \(task.title)"
            content.body = task.alertMinutesBefore == 0
                ? String(localized: "Starts now")
                : String(localized: "Starts at \(TimeText.clock(start))")
            content.sound = .default
            center.add(UNNotificationRequest(
                identifier: alert.id,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: alert.time.components, repeats: false)
            ))
        }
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
