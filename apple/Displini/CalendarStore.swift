import CoreLocation
import DispliniKit
import EventKit
import SwiftUI

/// An event from the person's own calendars, on one day.
struct CalendarEntry: Identifiable {
    let id: String
    /// The same on each day of an event that takes several.
    let eventKey: String
    /// Finds the event again in the device's calendars.
    let eventID: String?
    let startDate: Date
    let title: String
    let location: String
    let calendarID: String
    let calendarName: String
    let color: Color
    let isAllDay: Bool
    /// Whether it has a link to a video call, so it can be done anywhere.
    let isOnline: Bool
    /// A birthday or holiday, or nil for any other event.
    let special: SpecialDay?
    /// Minutes after midnight, cut off where the event continues on another day.
    let start: Int
    let end: Int

    var emoji: String? { special?.emoji(title: title) }

    /// A birthday or holiday only tells something.
    var isCheckable: Bool { special == nil }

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

/// An event for one of the connected calendars.
struct NewEvent {
    var title: String
    var notes: String
    var place: TaskPlace?
    var start: Date
    /// For a whole day, any time on the last day.
    var end: Date
    var isAllDay: Bool
    /// Minutes before the start.
    var alerts: [Int]
    var repeats: RepeatChoice
    /// The last day of an event that repeats.
    var repeatEnd: DayKey?
}

/// Reads events from every calendar account on the device, and adds the ones that the person makes for them.
@MainActor
@Observable
final class CalendarStore {
    enum Access { case notAsked, granted, refused }

    private(set) var access = Access.notAsked
    /// Identifiers of the calendars that are turned off.
    private var hidden: Set<String> = []
    /// Shown on the Calendar tab, but not on To Do.
    private var calendarsOffToDo: Set<String> = []
    /// Single events that are not on To Do, with when each one starts, in seconds since 1970.
    private var eventsOffToDo: [String: Double] = [:]
    /// Ticked off on To Do, kept in the same way. The event itself can't be done, so its calendar never knows.
    private var eventsDone: [String: Double] = [:]
    /// Changes when events do, so views that read events are redrawn.
    private var revision = 0
    @ObservationIgnored private var store = EKEventStore()
    /// The status can lag behind the answer that the person just gave.
    @ObservationIgnored private var wasJustGranted = false
    /// What was read before. The calendar has more weeks ready than are on the page, and draws them again with each small
    /// change.
    @ObservationIgnored private var known: (source: [String], entries: [ClosedRange<DayKey>: [DayKey: [CalendarEntry]]]) = ([], [:])

    init() { refresh() }

    func refresh() {
        access = switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: wasJustGranted ? .granted : .notAsked
        default: .refused
        }
        hidden = Set(UserDefaults.standard.stringArray(forKey: Setting.hiddenCalendars) ?? [])
        calendarsOffToDo = Set(UserDefaults.standard.stringArray(forKey: Setting.calendarsOffToDo) ?? [])
        eventsOffToDo = UserDefaults.standard.dictionary(forKey: Setting.eventsOffToDo) as? [String: Double] ?? [:]
        eventsDone = UserDefaults.standard.dictionary(forKey: Setting.eventsDone) as? [String: Double] ?? [:]
        revision += 1
    }

    var accounts: [CalendarAccount] { accounts { _ in true } }

    /// Without calendars that only show events, such as birthdays and holidays.
    var writableAccounts: [CalendarAccount] { accounts(where: \.allowsContentModifications) }

    private func accounts(where isIncluded: (EKCalendar) -> Bool) -> [CalendarAccount] {
        _ = revision
        guard access == .granted else { return [] }
        let groups = Dictionary(grouping: store.calendars(for: .event).filter(isIncluded)) { $0.source?.sourceIdentifier ?? "" }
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

    /// Everything is on To Do until the person takes it off.
    func isOnToDo(_ calendar: CalendarAccount.Item) -> Bool { !calendarsOffToDo.contains(calendar.id) }

    func setOnToDo(_ shown: Bool, _ calendar: CalendarAccount.Item) {
        if shown { calendarsOffToDo.remove(calendar.id) } else { calendarsOffToDo.insert(calendar.id) }
        UserDefaults.standard.set(calendarsOffToDo.sorted(), forKey: Setting.calendarsOffToDo)
    }

    /// Whether its whole calendar is off To Do.
    func isCalendarOffToDo(_ entry: CalendarEntry) -> Bool { calendarsOffToDo.contains(entry.calendarID) }

    func isOnToDo(_ entry: CalendarEntry) -> Bool {
        !calendarsOffToDo.contains(entry.calendarID) && eventsOffToDo[entry.eventKey] == nil
    }

    /// Only this event. A calendar that is off keeps all of its events off.
    func setOnToDo(_ shown: Bool, _ entry: CalendarEntry) {
        eventsOffToDo[entry.eventKey] = shown ? nil : entry.startDate.timeIntervalSince1970
        eventsOffToDo = lastYear(of: eventsOffToDo)
        UserDefaults.standard.set(eventsOffToDo, forKey: Setting.eventsOffToDo)
    }

    /// Otherwise the lists grow for as long as the app is used.
    private func lastYear(of events: [String: Double]) -> [String: Double] {
        let oldest = Date.now.addingTimeInterval(-365 * 24 * 60 * 60).timeIntervalSince1970
        return events.filter { $0.value > oldest }
    }

    /// An event that takes several days is ticked off one day at a time.
    func isDone(_ entry: CalendarEntry) -> Bool { entry.isCheckable && eventsDone[entry.id] != nil }

    func setDone(_ done: Bool, _ entry: CalendarEntry) {
        eventsDone[entry.id] = done ? entry.startDate.timeIntervalSince1970 : nil
        eventsDone = lastYear(of: eventsDone)
        UserDefaults.standard.set(eventsDone, forKey: Setting.eventsDone)
    }

    func connect() {
        store.requestFullAccessToEvents { @Sendable isGranted, _ in
            Task { @MainActor in
                self.wasJustGranted = isGranted
                // One from before the permission keeps saying that there are no calendars.
                if isGranted { self.store = EKEventStore() }
                self.refresh()
            }
        }
    }

    func canAdd(to calendarID: String) -> Bool {
        access == .granted && store.calendar(withIdentifier: calendarID)?.allowsContentModifications == true
    }

    func add(_ new: NewEvent, to calendarID: String) throws {
        guard let calendar = store.calendar(withIdentifier: calendarID) else { throw EKError(.noCalendar) }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = new.title
        event.notes = new.notes.isEmpty ? nil : new.notes
        event.isAllDay = new.isAllDay
        event.startDate = new.start
        event.endDate = new.end
        if let place = new.place {
            let location = EKStructuredLocation(title: place.address.isEmpty ? place.name : "\(place.name), \(place.address)")
            if let latitude = place.latitude, let longitude = place.longitude {
                location.geoLocation = CLLocation(latitude: latitude, longitude: longitude)
            }
            event.structuredLocation = location
        }
        for minutes in new.alerts { event.addAlarm(EKAlarm(relativeOffset: Double(-minutes * 60))) }
        if new.repeats.kind != .never { event.addRecurrenceRule(EKRecurrenceRule(new.repeats, until: new.repeatEnd)) }
        try store.save(event, span: .futureEvents, commit: true)
        // Otherwise the new event would not show.
        if hidden.remove(calendarID) != nil {
            UserDefaults.standard.set(hidden.sorted(), forKey: Setting.hiddenCalendars)
        }
        revision += 1
    }

    /// The event itself, on the day it was opened from when it repeats.
    func event(for entry: CalendarEntry) -> EKEvent? {
        guard access == .granted, let id = entry.eventID else { return nil }
        let predicate = store.predicateForEvents(
            withStart: entry.startDate, end: entry.startDate.addingTimeInterval(60), calendars: nil
        )
        return store.events(matching: predicate).first { $0.eventIdentifier == id && $0.startDate == entry.startDate }
    }

    func entries(on day: DayKey) -> [CalendarEntry] {
        entries(on: [day])[day] ?? []
    }

    /// `days` must be in order, without gaps.
    func entries(on days: [DayKey]) -> [DayKey: [CalendarEntry]] {
        _ = revision
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sampleEvents") { return Self.samples(on: days) }
        #endif
        guard access == .granted, let first = days.first, let last = days.last else { return [:] }
        let source = ["\(revision)", TimeZone.current.identifier] + hidden.sorted()
        if known.source != source || known.entries.count > 100 { known = (source, [:]) }
        if let entries = known.entries[first...last] { return entries }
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
            let key = "event-\(event.eventIdentifier ?? event.title ?? "")-\(start.timeIntervalSince1970)"
            let isOnline = !event.isAllDay && VideoCall.first(
                in: [event.url?.absoluteString, event.location, event.notes].compactMap(\.self).joined(separator: " ")
            ) != nil
            for day in days where day >= firstDay && day <= lastDay {
                result[day, default: []].append(CalendarEntry(
                    id: "\(key)-\(day.string)",
                    eventKey: key,
                    eventID: event.eventIdentifier,
                    startDate: start,
                    title: event.title ?? String(localized: "Untitled event"),
                    location: event.location ?? "",
                    calendarID: event.calendar?.calendarIdentifier ?? "",
                    calendarName: event.calendar?.title ?? "",
                    color: event.calendar?.cgColor.map { Color(cgColor: $0) } ?? .gray,
                    isAllDay: event.isAllDay,
                    isOnline: isOnline,
                    special: SpecialDay(
                        title: event.title ?? "", calendar: event.calendar?.title ?? "", isAllDay: event.isAllDay,
                        isFromContacts: event.calendar?.type == .birthday || event.birthdayContactIdentifier != nil
                    ),
                    start: day == firstDay ? TimeText.minute(of: start) : 0,
                    end: day == DayKey(end) ? TimeText.minute(of: end) : Timeline.minutesPerDay
                ))
            }
        }
        known.entries[first...last] = result
        return result
    }

    #if DEBUG
    /// A birthday and a day off, for a screen test. A simulator has no calendars with those.
    private static func samples(on days: [DayKey]) -> [DayKey: [CalendarEntry]] {
        let today = DayKey(Date())
        guard days.contains(today) else { return [:] }
        return [today: [("Emma's birthday", "Birthdays"), ("Day off", "Home")].map { title, calendar in
            CalendarEntry(
                id: "sample-\(title)", eventKey: "sample-\(title)", eventID: nil, startDate: today.date(), title: title, location: "",
                calendarID: calendar, calendarName: calendar, color: .blue, isAllDay: true, isOnline: false,
                special: SpecialDay(title: title, calendar: calendar, isAllDay: true), start: 0,
                end: Timeline.minutesPerDay
            )
        }]
    }
    #endif
}

private extension Calendar {
    /// Just before the next day, so that an event late on the last day still counts.
    func endOfDay(_ day: DayKey) -> Date { startOfDay(for: day.adding(days: 1).date()).addingTimeInterval(-1) }
}

private extension EKRecurrenceRule {
    /// A calendar can't repeat after something is done, so the editor doesn't offer that for an event.
    convenience init(_ repeats: RepeatChoice, until end: DayKey?) {
        let frequency: EKRecurrenceFrequency = switch repeats.unit {
        case .day: .daily
        case .week: .weekly
        case .month: .monthly
        case .year: .yearly
        }
        let picked = repeats.picksWeekdays ? repeats.weekdays : []
        // Apple counts from Sunday, which is 1.
        let days = picked.compactMap { EKWeekday(rawValue: ($0 + 1) % 7 + 1) }.map { EKRecurrenceDayOfWeek($0) }
        self.init(
            recurrenceWith: frequency, interval: repeats.count,
            daysOfTheWeek: days.isEmpty ? nil : days,
            daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
            end: end.map { EKRecurrenceEnd(end: Calendar.current.endOfDay($0)) }
        )
    }
}
