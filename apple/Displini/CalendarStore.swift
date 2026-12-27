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

/// An account in the device's settings, such as iCloud or Google, with its calendars.
struct CalendarAccount: Identifiable {
    struct Item: Identifiable {
        let id: String
        let name: String
        let color: Color
    }

    let id: String
    let name: String
    let calendars: [Item]
}

/// Reads events from every calendar account on the device. It never changes them.
@MainActor
@Observable
final class CalendarStore {
    enum Access { case notAsked, granted, refused }

    private(set) var access = Access.notAsked
    /// Identifiers of the calendars that are turned off.
    private var hidden: Set<String> = []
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
        hidden = Set(UserDefaults.standard.stringArray(forKey: Setting.hiddenCalendars) ?? [])
        revision += 1
    }

    var accounts: [CalendarAccount] {
        _ = revision
        guard access == .granted else { return [] }
        let groups = Dictionary(grouping: store.calendars(for: .event)) { $0.source?.sourceIdentifier ?? "" }
        return groups.map { id, calendars in
            let source = calendars.first?.source
            let name = source?.title ?? ""
            return CalendarAccount(
                id: id,
                name: source?.sourceType == .local || name.isEmpty ? String(localized: "On this device") : name,
                calendars: calendars
                    .map { calendar in
                        CalendarAccount.Item(
                            id: calendar.calendarIdentifier, name: calendar.title,
                            color: calendar.cgColor.map { Color(cgColor: $0) } ?? .gray
                        )
                    }
                    .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
            )
        }
        .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    func isShown(_ calendar: CalendarAccount.Item) -> Bool { !hidden.contains(calendar.id) }

    func setShown(_ shown: Bool, _ calendar: CalendarAccount.Item) {
        if shown { hidden.remove(calendar.id) } else { hidden.insert(calendar.id) }
        UserDefaults.standard.set(hidden.sorted(), forKey: Setting.hiddenCalendars)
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
        let shown = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
        guard !shown.isEmpty else { return [:] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: shown)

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
