import AuthenticationServices
import DispliniKit
import SwiftData
import SwiftUI

/// Suggestions from email that wait for an answer, soonest first.
@MainActor
@propertyWrapper
struct WaitingSuggestions: DynamicProperty {
    @Query(filter: #Predicate<EventSuggestion> { $0.stateRaw == "waiting" }, sort: \EventSuggestion.dayString)
    private var all: [EventSuggestion]

    init() {}

    var wrappedValue: [EventSuggestion] {
        let today = DayKey(Date()).string
        return all
            .filter { $0.dayString >= today }
            .sorted { ($0.dayString, $0.startMinute ?? -1) < ($1.dayString, $1.startMinute ?? -1) }
    }
}

/// Email accounts, and the events found in them.
struct MailView: View {
    @Environment(\.modelContext) private var context
    @Environment(MailStore.self) private var mail
    @Query(sort: \MailAccount.createdAt) private var accounts: [MailAccount]
    @WaitingSuggestions() private var suggestions
    @State private var connecting: MailServer.Provider?
    @State private var showsProviders = false
    @State private var isSigningIn = false
    @State private var signInProblem: MailError?
    @Environment(\.webAuthenticationSession) private var webSession
    @State private var removing: MailAccount?

    var body: some View {
        CardForm {
            if !accounts.isEmpty { found }
            if !accounts.isEmpty { connected }
            if accounts.isEmpty || showsProviders {
                if GoogleAccount.isReady { google }
                providers
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Events from Email")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $connecting) { ConnectMailView(chosen: $0) }
        .onChange(of: accounts.count) { showsProviders = false }
        .confirmationDialog(
            "Disconnect this account?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { account in
            Button("Disconnect", role: .destructive) { mail.remove(account, context: context) }
        } message: { _ in
            Text("Events you already added stay in your calendar.")
        }
    }

    private var connected: some View {
        Section {
            ForEach(accounts) { account in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.address)
                        if let date = account.lastChecked {
                            Text("Checked \(date.formatted(.relative(presentation: .named)))")
                                .font(.caption)
                                .foregroundStyle(Color.muted)
                        }
                    }
                    Spacer()
                    RemoveButton { removing = account }
                        .accessibilityLabel("Disconnect \(account.address)")
                }
            }
            if !showsProviders {
                Button("Connect Another", systemImage: "plus") { withAnimation { showsProviders = true } }
                    .tint(.primary)
                    .fullSeparator()
            }
        } header: {
            Text("Accounts")
        } footer: {
            if !showsProviders { privacy }
        }
    }

    private var google: some View {
        Section {
            GoogleSignInButton()
        } footer: {
            Text("Finds events in your Gmail and shows your Google calendar. You don't need a password for apps.")
        }
    }

    private var providers: some View {
        Section {
            ForEach(MailServer.Provider.connectable) { provider in
                Button { if provider == .microsoft { signInAtMicrosoft() } else { connecting = provider } } label: {
                    HStack(spacing: 12) {
                        FeatureIcon(symbol: provider.symbol)
                        Text(provider.name)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.muted)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .fullSeparator()
                .accessibilityLabel("Connect \(provider.name)")
                .accessibilityIdentifier("connect-\(provider.rawValue)")
            }
        } header: {
            Text("Connect your email")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let signInProblem { Text(signInProblem.explanation).foregroundStyle(.red) }
                privacy
            }
        }
        .disabled(isSigningIn)
    }

    /// Microsoft has its own page for this, so there is nothing to fill in here.
    private func signInAtMicrosoft() {
        isSigningIn = true
        signInProblem = nil
        Task {
            defer { isSigningIn = false }
            do {
                guard let tokens = try await WebAccount.signIn(MicrosoftAccount.service, with: webSession) else { return }
                try mail.connect(tokens, google: false, context: context)
                Haptics.play(.success)
            } catch {
                signInProblem = error as? MailError ?? .unreachable
            }
        }
    }

    private var privacy: some View {
        Text("""
            Displini reads your inbox on this device to find appointments, reservations and tickets. \
            It never changes your mail, and your mail is not sent to us or anyone else.
            """)
    }

    private var found: some View {
        Section {
            ForEach(suggestions) { SuggestionRow(suggestion: $0) }
            if mail.isChecking {
                HStack(spacing: 10) {
                    ProgressView()
                    if let progress = mail.progress {
                        Text("Reading email \(progress.done + 1) of \(progress.total)").foregroundStyle(Color.muted)
                    } else {
                        Text("Connecting").foregroundStyle(Color.muted)
                    }
                }
            } else {
                Button("Check Now", systemImage: "arrow.clockwise") {
                    Task { await mail.check(context: context) }
                }
                .tint(.primary)
                .fullSeparator()
            }
        } header: {
            Text("Suggestions")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let problem = mail.problem {
                    Text(problem.explanation).foregroundStyle(.red)
                } else if let count = mail.lastCount, !mail.isChecking {
                    Text("Read \(count) new emails, with \(suggestions.count) events waiting for you.")
                } else if suggestions.isEmpty, !mail.isChecking {
                    Text("Nothing new to add.")
                }
                if mail.modelFails {
                    Text("""
                        Apple Intelligence did not answer, so only invitations, online meetings, and clear appointments \
                        with a date and time were found.
                        """)
                } else if !MailReader.hasModel {
                    Text("""
                        Without Apple Intelligence, Displini finds invitations, online meetings, and clear appointments \
                        with a date and time. Turn it on to find more in ordinary emails.
                        """)
                }
            }
        }
    }
}

/// Suggestions from email on the AI tab, or a way to start getting them.
struct MailCard: View {
    @Query private var accounts: [MailAccount]
    @WaitingSuggestions() private var suggestions
    @State private var showsMail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !suggestions.isEmpty {
                Label("Found in your email", systemImage: "envelope").font(.headline)
                ForEach(suggestions.prefix(3)) { SuggestionRow(suggestion: $0) }
                if suggestions.count > 3 {
                    Button("Show all \(suggestions.count)") { showsMail = true }.tint(.primary)
                }
            } else if accounts.isEmpty {
                Label("Find appointments in your email", systemImage: "envelope").font(.headline)
                Text("I can look for appointments, reservations and tickets, and suggest them for your calendar.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
                Button("Connect Email") { showsMail = true }
                    .buttonStyle(.quiet)
            }
        }
        .padding(suggestions.isEmpty && !accounts.isEmpty ? 0 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if !suggestions.isEmpty || accounts.isEmpty { Color.clear.cardBackground() }
        }
        .sheet(isPresented: $showsMail) {
            NavigationStack {
                MailView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showsMail = false } }
                    }
            }
            #if os(macOS)
            .frame(width: 520, height: 640)
            #endif
        }
    }
}

private struct SuggestionRow: View {
    @Environment(\.modelContext) private var context
    @Environment(MailStore.self) private var mail
    @Environment(CalendarStore.self) private var calendar
    let suggestion: EventSuggestion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                EmojiBadge(emoji: suggestion.emoji, color: .accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.title).font(.headline)
                    Text(when).font(.subheadline)
                    if let call = suggestion.call {
                        Label(call.name, systemImage: "video").font(.footnote).foregroundStyle(Color.muted)
                    }
                    if isInCalendar {
                        Text("Already in your calendar").font(.footnote.weight(.semibold))
                    }
                    ClashLabel(titles: clashes)
                    if !suggestion.location.isEmpty {
                        Text(suggestion.location).font(.footnote).foregroundStyle(Color.muted)
                    }
                    // Shows where it came from, so that a strange one is easy to recognize.
                    Text("\(suggestion.sender): \(suggestion.subject)")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                        .lineLimit(2)
                }
            }
            HStack {
                Button("Add") { withAnimation { mail.add(suggestion, context: context) } }
                    .buttonStyle(.brand)
                    .accessibilityLabel("Add \(suggestion.title)")
                Button("Dismiss") { withAnimation { mail.dismiss(suggestion, context: context) } }
                    .buttonStyle(.quiet)
                    .accessibilityLabel("Dismiss \(suggestion.title)")
            }
        }
        .padding(.vertical, 4)
        .fullSeparator()
    }

    private var when: String {
        let date = suggestion.day?.date().formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? ""
        var parts = [date]
        if let start = suggestion.startMinute { parts.append(TimeText.clock(start)) }
        switch suggestion.repeatRule {
        case .daily: parts.append(String(localized: "every day"))
        case .weekdays: parts.append(String(localized: "every weekday"))
        case .weekly: parts.append(String(localized: "every week"))
        case .biweekly: parts.append(String(localized: "every 2 weeks"))
        case .monthly: parts.append(String(localized: "every month"))
        case .yearly: parts.append(String(localized: "every year"))
        case nil: break
        }
        return parts.joined(separator: ", ")
    }

    private var clashes: [String] {
        guard let day = suggestion.day, let start = suggestion.startMinute, !isInCalendar else { return [] }
        return ClashFinder.titles(
            clashingWith: suggestion.title, on: day, start: start, duration: suggestion.durationMinutes,
            isOnline: suggestion.call != nil, in: context, calendar: calendar
        )
    }

    /// Google puts many invitations in the calendar by itself, and that calendar may be connected here.
    private var isInCalendar: Bool {
        guard let day = suggestion.day else { return false }
        return calendar.entries(on: day).contains {
            $0.title.localizedCaseInsensitiveCompare(suggestion.title) == .orderedSame
                && ($0.isAllDay ? nil : $0.start) == suggestion.startMinute
        }
    }
}

private extension View {
    /// Starts the line between rows at the row's edge. By default it starts at the first text, after an icon.
    func fullSeparator() -> some View { alignmentGuide(.listRowSeparatorLeading) { $0[.leading] } }
}

private extension MailServer.Provider {
    /// The ones that work in this version, best known first.
    static var connectable: [Self] {
        // Gmail has its own button then.
        var all = withPassword.filter { $0 != .gmail || !GoogleAccount.isReady }
        if MicrosoftAccount.isReady { all.insert(.microsoft, at: all.count - 3) }
        return all
    }

    var name: String {
        switch self {
        case .gmail: "Gmail"
        case .iCloud: "iCloud"
        case .yahoo: "Yahoo"
        case .ziggo: "Ziggo"
        case .kpn: "KPN"
        case .microsoft: "Outlook"
        case .other: String(localized: "Other Email")
        }
    }

    var symbol: String { self == .iCloud ? "icloud" : self == .other ? "at" : "envelope" }

    /// Where the person makes a password for this app.
    var passwordPage: URL? {
        switch self {
        case .gmail: URL(string: "https://myaccount.google.com/apppasswords")
        case .iCloud: URL(string: "https://account.apple.com")
        case .yahoo: URL(string: "https://login.yahoo.com/account/security")
        case .kpn: URL(string: "https://instellingen.mailencloud.kpn.com")
        case .ziggo, .other, .microsoft: nil
        }
    }

    var passwordName: LocalizedStringKey { usesAppPassword ? "App password" : "Password" }

    var help: LocalizedStringKey {
        switch self {
        case .gmail: """
            Sign in, type Displini as the name and choose Create. Copy the 16 letters and come back here. \
            Google only offers this when 2-Step Verification is on, and not for most work and school accounts.
            """
        case .iCloud: """
            Sign in, open App-Specific Passwords and make one for Displini. Copy it and come back here. \
            Your Apple Account needs two-factor authentication for this.
            """
        case .yahoo: """
            Sign in, choose Create app password and type Displini as the name. Copy it and come back here.
            """
        case .kpn: """
            Only if your mail has moved to KPN Mail en Cloud: open Beheer mailbox, then Geavanceerde instellingen, \
            and set an IMAP/SMTP password. Otherwise use your normal KPN mail password.
            """
        case .ziggo: "Use the password of your Ziggo email address."
        case .other: "Your email provider can tell you the name of its IMAP server if this one does not work."
        case .microsoft: MicrosoftAccount.isReady
            ? "Close this and choose Outlook. You then sign in on Microsoft's own page."
            : "Outlook, Hotmail and Live addresses can't be connected yet."
        }
    }
}

/// Connects one account. The page to make a password on comes first, because most providers need one.
private struct ConnectMailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(MailStore.self) private var mail
    let chosen: MailServer.Provider
    @State private var address = ""
    @State private var password = ""
    /// Empty to use the server that belongs to the address.
    @State private var host = ""
    @State private var isSigningIn = false
    @State private var problem: MailError?

    private var server: MailServer? { MailServer(address: address, chosen: chosen) }
    /// The address decides when it shows who runs the mail, whichever button was chosen.
    private var provider: MailServer.Provider { server?.provider ?? chosen }
    private var canConnect: Bool {
        !isSigningIn && !password.isEmpty && server != nil && provider != .microsoft
    }

    var body: some View {
        NavigationStack {
            CardForm {
                if let page = provider.passwordPage {
                    Section {
                        Link(destination: page) {
                            Label(
                                provider.usesAppPassword ? "Make an App Password" : "Open KPN Mail Settings",
                                systemImage: "arrow.up.right.square"
                            )
                        }
                        .fullSeparator()
                    } footer: {
                        Text(provider.help)
                    }
                }
                Section {
                    TextField("Email address", text: $address)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("mailAddress")
                        #if os(iOS)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        #endif
                    if provider != .microsoft {
                        HStack {
                            SecureField(provider.passwordName, text: $password)
                                .accessibilityIdentifier("mailPassword")
                            if provider.usesAppPassword {
                                PasteButton(payloadType: String.self) { texts in
                                    guard let text = texts.first else { return }
                                    Task { @MainActor in password = text.trimmingCharacters(in: .whitespacesAndNewlines) }
                                }
                                .labelStyle(.titleOnly)
                                .buttonBorderShape(.roundedRectangle(radius: 8))
                                .tint(.brand)
                            }
                        }
                    }
                    if provider == .other {
                        TextField("Mail server", text: $host, prompt: Text(server?.hosts.first ?? "imap.example.com"))
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            #endif
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if problem == .signInRefused, provider.usesAppPassword {
                            Text("This was not accepted. Use an app password here, not your normal password.")
                                .foregroundStyle(.red)
                        } else if let problem {
                            Text(problem.explanation).foregroundStyle(.red)
                        }
                        if provider.passwordPage == nil { Text(provider.help) }
                    }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .disabled(isSigningIn)
            .navigationTitle("Connect \(chosen.name)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSigningIn {
                        ProgressView()
                    } else {
                        Button("Connect", action: connect).disabled(!canConnect)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(width: 460, height: 420)
        #endif
    }

    private func connect() {
        guard let server else { return }
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        isSigningIn = true
        problem = nil
        Task {
            defer { isSigningIn = false }
            do {
                try await mail.connect(
                    server,
                    address: address.trimmingCharacters(in: .whitespacesAndNewlines),
                    hosts: server.provider == .other && !host.isEmpty ? [host] : server.hosts,
                    password: password,
                    context: context
                )
                Haptics.play(.success)
                // Otherwise iOS offers to save it, on top of the suggestions. An app password is only for this app.
                self.password = ""
                dismiss()
            } catch {
                problem = error as? MailError ?? .unreachable
            }
        }
    }
}

extension MailError {
    var explanation: LocalizedStringKey {
        switch self {
        case .signInRefused: "The mail server did not accept this address and password."
        case .unreachable: "The mail server could not be reached. Check your connection and try again."
        case .signInExpired: "You have to sign in again. Connect this account once more."
        case .notPermitted: "Displini didn't get permission. Connect again, and tick the boxes for Gmail and Google Calendar."
        case .passwordMissing: "The password is no longer on this device. Connect this email address again to enter it."
        case .unexpectedAnswer: "Something went wrong while reading your email. Please try again."
        }
    }
}
