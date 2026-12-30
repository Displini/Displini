import DispliniKit
import SwiftData
import SwiftUI

/// Reads the connected inboxes and keeps what could go in the calendar.
@MainActor
@Observable
final class MailStore {
    private(set) var isChecking = false
    private(set) var problem: MailError?
    /// How many of the new emails have been read, while checking.
    private(set) var progress: (done: Int, total: Int)?
    /// How many emails the last check read.
    private(set) var lastCount: Int?
    /// Whether the device says it has a model that then doesn't answer.
    private(set) var modelFails = false

    /// How far back a new account is read.
    private static let daysBack = 30
    private static let messagesAtOnce = 300
    private static let pause: TimeInterval = 30 * 60

    // MARK: Accounts

    /// Signs in once before keeping the account, so that a wrong password shows right away.
    func connect(
        _ server: MailServer, address: String, hosts: [String], password: String, context: ModelContext
    ) async throws {
        let password = server.cleaned(password: password)
        let host = try await Self.signIn(hosts: hosts, names: server.userNames, password: password)

        try keep(secret: password, address: address, host: host, context: context)
    }

    /// Keeps an account that signed in on the page of Google or Microsoft.
    func connect(_ tokens: WebSignIn.Tokens, google: Bool, context: ModelContext) throws {
        guard let refresh = tokens.refresh else { throw MailError.unexpectedAnswer }
        if google, tokens.scopes.isDisjoint(with: [GmailInbox.scope, GoogleCalendar.scope]) {
            throw MailError.notPermitted
        }
        try keep(
            secret: refresh, address: tokens.address ?? (google ? "Google" : "Outlook"),
            host: google ? GmailInbox.host : MicrosoftInbox.host, context: context
        )
        if google { Task { await GoogleEvents.shared.refresh(from: context) } }
    }

    private func keep(secret: String, address: String, host: String, context: ModelContext) throws {
        // A Microsoft account can have a Gmail address, and is then another inbox than that Gmail.
        let known = try? context.fetch(FetchDescriptor<MailAccount>()).first {
            $0.address.localizedCaseInsensitiveCompare(address) == .orderedSame
                && ($0.host == MicrosoftInbox.host) == (host == MicrosoftInbox.host)
        }
        let account = known ?? MailAccount(address: address, host: host)
        account.host = host
        guard MailPassword.save(secret, for: account.id) else { throw MailError.unexpectedAnswer }
        if known == nil { context.insert(account) }
        try context.save()
        Task { await check(context: context) }
    }

    /// Returns the first server that accepts the password.
    private static func signIn(hosts: [String], names: [String], password: String) async throws -> String {
        var problem = MailError.unreachable
        for host in hosts {
            do {
                let client = IMAPClient(transport: try await open(host: host))
                do {
                    try await client.signIn(names: names, password: password)
                } catch {
                    await client.signOut()
                    throw error
                }
                await client.signOut()
                return host
            } catch {
                // A refusal says more than another server that can't be reached.
                if problem != .signInRefused { problem = error as? MailError ?? .unreachable }
            }
        }
        throw problem
    }

    func remove(_ account: MailAccount, context: ModelContext) {
        if account.host == GmailInbox.host {
            GoogleAccount.revoke(for: account.id)
            GoogleEvents.shared.remove(account.id)
        }
        MailPassword.delete(for: account.id)
        let id = account.id
        let suggestions = try? context.fetch(FetchDescriptor<EventSuggestion>(predicate: #Predicate { $0.accountID == id }))
        for suggestion in suggestions ?? [] { context.delete(suggestion) }
        context.delete(account)
        context.saveNow()
        problem = nil
    }

    // MARK: Reading

    /// Checks inboxes that were not checked in the last half hour.
    func checkIfNeeded(context: ModelContext) async {
        let accounts = (try? context.fetch(FetchDescriptor<MailAccount>())) ?? []
        let isDue = accounts.contains { -($0.lastChecked ?? .distantPast).timeIntervalSinceNow > Self.pause }
        if isDue { await check(context: context) }
    }

    func check(context: ModelContext) async {
        guard !isChecking else { return }
        isChecking = true
        defer {
            isChecking = false
            progress = nil
        }
        problem = nil
        lastCount = nil
        let accounts = (try? context.fetch(FetchDescriptor<MailAccount>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        for id in accounts.map(\.id) {
            do {
                try await read(id, context: context)
            } catch {
                problem = error as? MailError ?? .unreachable
            }
        }
    }

    private func read(_ id: UUID, context: ModelContext) async throws {
        guard let account = Self.account(id, in: context) else { return }
        if account.host == MicrosoftInbox.host {
            try await readNewMessages(try await MicrosoftAccount.inbox(for: id), accountID: id, context: context)
            return
        }
        if account.host == GmailInbox.host {
            if let inbox = try await GoogleAccount.inbox(for: id) {
                try await readNewMessages(inbox, accountID: id, context: context)
            } else if let account = Self.account(id, in: context) {
                account.lastChecked = Date()
                try context.save()
            }
            return
        }
        guard let server = MailServer(address: account.address) else { return }
        guard let password = MailPassword.read(for: id) else { throw MailError.passwordMissing }
        let client = IMAPClient(transport: try await Self.open(host: account.host))
        do {
            try await client.signIn(names: server.userNames, password: password)
            try await readNewMessages(client, accountID: id, context: context)
        } catch {
            await client.close()
            throw error
        }
        await client.close()
    }

    private func readNewMessages(_ inbox: any MailInbox, accountID: UUID, context: ModelContext) async throws {
        let validity = try await inbox.validity()
        let hasModel = await MailReader.modelAnswers()
        modelFails = MailReader.hasModel && !hasModel
        // The account can be removed during every wait, so it is looked up again after each one.
        guard let account = Self.account(accountID, in: context) else { return }
        if account.inboxValidity != validity || (hasModel && !account.usedModel) {
            account.inboxValidity = validity
            account.lastMessageID = 0
        }
        account.usedModel = hasModel

        let start = account.lastMessageID
        var count = 0
        let since = DayKey(Date()).adding(days: -Self.daysBack)
        let references = try await inbox.references(after: start, since: since)
        let newest = references.suffix(Self.messagesAtOnce)
        for (index, reference) in newest.enumerated() {
            progress = (index, newest.count)
            let message = try await inbox.message(reference)
            // Gmail gives the last one again.
            if let position = message?.position, position <= start { continue }
            count += 1
            var events: [MailEvent] = []
            if let message {
                events = await MailReader.events(in: message.content, received: message.received, usesModel: hasModel)
            }
            guard let account = Self.account(accountID, in: context) else { return }
            if let message { keep(events, from: message.content, accountID: accountID, context: context) }
            // Saved after each message, so that closing the app loses nothing.
            account.lastMessageID = max(account.lastMessageID, message?.position ?? reference.position)
            try context.save()
        }
        guard let account = Self.account(accountID, in: context) else { return }
        account.lastChecked = Date()
        lastCount = (lastCount ?? 0) + count
        try context.save()
    }

    private func keep(_ events: [MailEvent], from message: MailMessage, accountID: UUID, context: ModelContext) {
        let today = DayKey(Date())
        for event in events.compactMap({ $0.upcoming(from: today) }) {
            let known = (try? context.fetch(FetchDescriptor<EventSuggestion>())) ?? []
            if known.contains(where: { $0.matches(event, sender: message.sender) }) { continue }
            let moved = known.first {
                $0.state == .waiting && !event.invitationID.isEmpty && $0.invitationID == event.invitationID
            }
            if let moved {
                moved.apply(event)
            } else {
                context.insert(EventSuggestion(
                    event, accountID: accountID, sender: message.sender, subject: message.subject
                ))
            }
        }
    }

    private static func account(_ id: UUID, in context: ModelContext) -> MailAccount? {
        try? context.fetch(FetchDescriptor<MailAccount>(predicate: #Predicate { $0.id == id })).first
    }

    private static func open(host: String) async throws -> any MailTransport {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sampleMail") {
            return SampleMailServer(messages: SampleMailServer.inbox(on: DayKey(Date()).adding(days: 1)))
        }
        #endif
        return try await MailConnection.open(host: host)
    }

    // MARK: Choosing

    /// Puts a suggestion on its day. This is the only way anything from an email gets there.
    func add(_ suggestion: EventSuggestion, context: ModelContext) {
        guard suggestion.state == .waiting, let day = suggestion.day else { return }
        let task = PlannerTask(title: suggestion.title, day: day)
        task.emoji = suggestion.emoji
        task.startMinute = suggestion.startMinute
        task.durationMinutes = suggestion.durationMinutes
        task.repeatRule = suggestion.repeatRule
        task.repeatEndString = suggestion.repeatEndString
        task.place = TaskPlace(name: suggestion.location)
        task.notes = [suggestion.callLink, String(localized: "From an email by \(suggestion.sender): \(suggestion.subject)")]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        context.insert(task)
        suggestion.state = .added
        context.saveNow()
        Haptics.play(.success)
    }

    func dismiss(_ suggestion: EventSuggestion, context: ModelContext) {
        suggestion.state = .dismissed
        context.saveNow()
        Haptics.play(.tap)
    }
}

extension View {
    /// Checks for new mail when the app opens, and shares the store with the screens inside.
    func checksMail() -> some View { modifier(ChecksMail()) }
}

private struct ChecksMail: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var mail = MailStore()

    func body(content: Content) -> some View {
        content
            .environment(mail)
            .onChange(of: scenePhase, initial: true) {
                guard scenePhase == .active else { return }
                Task { await mail.checkIfNeeded(context: context) }
                Task { await GoogleEvents.shared.refreshIfNeeded(from: context) }
            }
    }
}
