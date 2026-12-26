import DispliniKit
import EventKit
import SwiftUI

/// An event from the person's own calendars, on one day.
struct CalendarEntry: Identifiable {
    let id: String
    let title: String
    let calendarName: String
    let color: Color
    let isAllDay: Bool
    /// Minutes after midnight, cut off where the event continues on another day.
    let start: Int
    let end: Int

    var timelineItem: TimelineItem? {
        isAllDay ? nil : TimelineItem(id: id, start: start, duration: end - start)
    }
}

/// Reads events from Apple Calendar. It never changes them.
@MainActor
@Observable
final class CalendarStore {
    enum Access { case notAsked, granted, refused }

    private(set) var access = Access.notAsked
    /// Changes when events do, so views that read events are redrawn.
    private var revision = 0
    @ObservationIgnored private let store = EKEventStore()

    init() { refresh() }

    func refresh() {
        access = switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notAsked
        default: .refused
        }
        revision += 1
    }

    func connect() {
        store.requestFullAccessToEvents { @Sendable _, _ in
            Task { @MainActor in self.refresh() }
        }
    }

    func entries(on day: DayKey) -> [CalendarEntry] {
        entries(on: [day])[day] ?? []
    }

    /// `days` must be in order.
    func entries(on days: [DayKey]) -> [DayKey: [CalendarEntry]] {
        _ = revision
        guard access == .granted, let first = days.first, let last = days.last else { return [:] }
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: first.date())
        let to = calendar.startOfDay(for: last.adding(days: 1).date())
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)

        var result: [DayKey: [CalendarEntry]] = [:]
        for event in store.events(matching: predicate) {
            guard let start = event.startDate, let end = event.endDate else { continue }
            let firstDay = DayKey(start)
            // An event that ends at midnight does not belong to the next day.
            let lastDay = max(firstDay, DayKey(end.addingTimeInterval(-1)))
            for day in days where day >= firstDay && day <= lastDay {
                result[day, default: []].append(CalendarEntry(
                    id: "event-\(event.eventIdentifier ?? event.title ?? "")-\(start.timeIntervalSince1970)-\(day.string)",
                    title: event.title ?? String(localized: "Untitled event"),
                    calendarName: event.calendar?.title ?? "",
                    color: event.calendar?.cgColor.map { Color(cgColor: $0) } ?? .gray,
                    isAllDay: event.isAllDay,
                    start: day == firstDay ? TimeText.minute(of: start) : 0,
                    end: day == DayKey(end) ? TimeText.minute(of: end) : Timeline.minutesPerDay
                ))
            }
        }
        return result
    }
}
