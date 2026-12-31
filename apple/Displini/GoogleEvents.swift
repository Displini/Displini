import DispliniKit
import Foundation
import SwiftData
import SwiftUI

/// The calendars of the Google accounts that are signed in, with their events. `CalendarStore` shows them.
@MainActor
@Observable
final class GoogleEvents {
    struct Account: Codable, Identifiable {
        let id: UUID
        let address: String
        var calendars: [GoogleCalendar]
    }

    static let shared = GoogleEvents()
    private static let daysBack = 90
    private static let daysAhead = 400
    private static let pause: TimeInterval = 5 * 60
    /// Shows the events right away and without a connection. The system leaves this folder out of backups.
    private static let file = URL.cachesDirectory.appending(path: "GoogleCalendars.json")

    private(set) var accounts: [Account]
    private(set) var problem: MailError?
    @ObservationIgnored private var lastRefresh = Date.distantPast
    @ObservationIgnored private var isRefreshing = false

    private init() {
        accounts = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode([Account].self, from: $0) } ?? []
    }

    func refreshIfNeeded(from context: ModelContext) async {
        if -lastRefresh.timeIntervalSinceNow > Self.pause { await refresh(from: context) }
    }

    func refresh(from context: ModelContext) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        problem = nil
        let today = DayKey(Date())
        for (id, address) in Self.connected(in: context) {
            do {
                let calendars = try await GoogleAccount.calendars(
                    for: id, from: today.adding(days: -Self.daysBack), to: today.adding(days: Self.daysAhead)
                )
                // The person can disconnect while Google answers.
                guard Self.connected(in: context).contains(where: { $0.id == id }) else { continue }
                accounts.removeAll { $0.id == id }
                if let calendars { accounts.append(Account(id: id, address: address, calendars: calendars)) }
            } catch {
                // What was there stays, so that a bad connection doesn't empty the calendar.
                problem = error as? MailError ?? .unreachable
            }
        }
        lastRefresh = Date()
        save()
    }

    func remove(_ id: UUID) {
        accounts.removeAll { $0.id == id }
        save()
    }

    func removeAll() {
        accounts = []
        problem = nil
        save()
    }

    private func save() {
        if accounts.isEmpty {
            try? FileManager.default.removeItem(at: Self.file)
        } else {
            try? JSONEncoder().encode(accounts).write(to: Self.file, options: .atomic)
        }
    }

    private static func connected(in context: ModelContext) -> [(id: UUID, address: String)] {
        let accounts = (try? context.fetch(FetchDescriptor<MailAccount>())) ?? []
        return accounts.filter { $0.host == GmailInbox.host }.map { ($0.id, $0.address) }
    }

    // MARK: For the calendar

    /// Can't be the id of a calendar on the device.
    private static func calendarID(_ calendar: GoogleCalendar, of account: Account) -> String {
        "google:\(account.address):\(calendar.id)"
    }

    var calendarAccounts: [CalendarAccount] {
        accounts.map { account in
            CalendarAccount(id: account.id.uuidString, name: account.address, calendars: account.calendars.map {
                CalendarAccount.Item(id: Self.calendarID($0, of: account), name: $0.name, color: Color(hex: $0.colorHex))
            })
        }
    }

    /// `days` must be in order.
    func entries(on days: [DayKey], hidden: Set<String>) -> [DayKey: [CalendarEntry]] {
        guard let first = days.first, let last = days.last else { return [:] }
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: first.date())
        let to = calendar.startOfDay(for: last.adding(days: 1).date())
        var result: [DayKey: [CalendarEntry]] = [:]
        for account in accounts {
            for source in account.calendars {
                let calendarID = Self.calendarID(source, of: account)
                guard !hidden.contains(calendarID) else { continue }
                for event in source.events where event.start < to && event.end >= from {
                    let firstDay = DayKey(event.start)
                    // An event that ends at midnight does not belong to the next day.
                    let lastDay = max(firstDay, DayKey(event.end.addingTimeInterval(-1)))
                    let key = "\(calendarID)-\(event.id)"
                    for day in days where day >= firstDay && day <= lastDay {
                        result[day, default: []].append(CalendarEntry(
                            id: "\(key)-\(day.string)",
                            eventKey: key,
                            eventID: nil,
                            startDate: event.start,
                            title: event.title.isEmpty ? String(localized: "Untitled event") : event.title,
                            calendarID: calendarID,
                            calendarName: source.name,
                            color: Color(hex: source.colorHex),
                            isAllDay: event.isAllDay,
                            isOnline: event.isOnline,
                            special: SpecialDay(
                                title: event.title, calendar: source.name, isAllDay: event.isAllDay, isFromContacts: false
                            ),
                            start: day == firstDay ? TimeText.minute(of: event.start) : 0,
                            end: day == DayKey(event.end) ? TimeText.minute(of: event.end) : Timeline.minutesPerDay,
                            link: URL(string: event.link)
                        ))
                    }
                }
            }
        }
        return result
    }
}

/// Connects Gmail and Google Calendar in one go.
struct GoogleSignInButton: View {
    @Environment(\.modelContext) private var context
    @Environment(\.webAuthenticationSession) private var session
    @Environment(MailStore.self) private var mail
    @State private var isSigningIn = false
    @State private var problem: MailError?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { signIn() } label: {
                HStack {
                    Text("Sign in with Google")
                    if isSigningIn { ProgressView().controlSize(.small) }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.quiet)
            .disabled(isSigningIn)
            .accessibilityIdentifier("signInWithGoogle")
            if let problem { Text(problem.explanation).font(.footnote).foregroundStyle(.red) }
        }
    }

    private func signIn() {
        isSigningIn = true
        problem = nil
        Task {
            defer { isSigningIn = false }
            do {
                guard let tokens = try await WebAccount.signIn(GoogleAccount.service, with: session) else { return }
                try mail.connect(tokens, google: true, context: context)
                Haptics.play(.success)
            } catch {
                problem = error as? MailError ?? .unreachable
            }
        }
    }
}
