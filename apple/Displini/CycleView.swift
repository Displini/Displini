import DispliniKit
import SwiftData
import SwiftUI

struct CycleView: View {
    private enum Filter: CaseIterable {
        case all, period, ovulation, symptoms, mood

        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .period: "Period"
            case .ovulation: "Ovulation"
            case .symptoms: "Symptoms"
            case .mood: "Mood"
            }
        }

        func matches(_ day: CycleDay) -> Bool {
            switch self {
            case .all: true
            case .period: day.isPeriod
            case .ovulation: day.isOvulation
            case .symptoms: !day.symptoms.isEmpty
            case .mood: day.moodRaw != nil
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \CycleDay.dayString, order: .reverse) private var days: [CycleDay]
    @AppStorage(Setting.cycleSituation) private var situation = CycleSituation.natural
    @AppStorage(Setting.cycleShowsOvulation) private var showsOvulation = false
    @AppStorage(Setting.cycleIsPrivate) private var isPrivate = false
    @AppStorage(Setting.cycleReminds) private var reminds = false
    @AppStorage(Setting.cycleRemindDays) private var remindDays = 2
    @AppStorage(Setting.cycleRemindMinute) private var remindMinute = 9 * 60
    @AppStorage(Setting.cycleNotYetOn) private var notYetOn = 0
    @State private var filter = Filter.all
    @State private var editing: CycleDay?
    @State private var moment: CycleMoment?
    @State private var alertsAreOff = false
    /// What filling in from Apple Health did.
    @State private var healthOutcome: CycleHealthSection.Outcome?

    var body: some View {
        let today = selection.today
        let logs = days.compactMap(\.log)
        let forecast = CycleForecast(periodDays: logs.filter(\.isPeriod).map(\.day))
        CardForm {
            status(forecast, today: today)
            Section {
                CycleMonth(
                    logs: Dictionary(logs.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first }),
                    forecast: situation.hasEstimates ? forecast : nil, today: today, onSelect: tap
                )
            } footer: {
                Text("Tap a day to add it to your period, or to change what you logged. A dashed circle is an expected day.")
            }
            patterns(CyclePattern.find(in: logs))
            Section {
                if !days.isEmpty {
                    NavigationLink("Overview for your doctor") { CycleReportView(logs: logs, today: today) }
                }
                NavigationLink("Good to know") { CycleInfoView() }
            }
            settings
            CycleHealthSection(entries: days, outcome: $healthOutcome)
            entries
        }
        .sheet(item: $editing) {
            CycleDayEditor(entry: $0, days: days, showsOvulation: showsOvulation && situation.canOvulate)
        }
        .sheet(item: $moment) { CycleMomentSheet(moment: $0, today: today, entries: days) }
        // Here and not in its section, which moves out of sight when the page gets longer.
        .alert(
            healthOutcome?.title ?? "", isPresented: Binding(get: { healthOutcome != nil }, set: { if !$0 { healthOutcome = nil } }),
            presenting: healthOutcome
        ) { _ in
            Button("OK") {}
        } message: {
            if let text = $0.message { Text(text) }
        }
        .onChange(of: reminds) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        // The alerts and the widget follow these.
        .onChange(of: "\(reminds)\(remindDays)\(remindMinute)\(situation)") { context.saveNow() }
    }

    // MARK: Now

    private func status(_ forecast: CycleForecast, today: DayKey) -> some View {
        Section {
            if let day = forecast.cycleDay(on: today), situation.hasEstimates {
                LabeledContent("Day of your cycle", value: "\(day)")
                estimate(forecast, today: today)
            } else if !situation.hasEstimates {
                paused
            } else {
                Text("Log the first day of your last period, and Displini estimates the next one.")
                    .foregroundStyle(Color.muted)
            }
            buttons(forecast, today: today)
            NavigationLink("How this is estimated") { SourcesView() }
        } footer: {
            if situation.hasEstimates {
                Text("These are estimates from your entries. Don't use them as birth control or as medical advice.")
            }
        }
    }

    @ViewBuilder
    private func estimate(_ forecast: CycleForecast, today: DayKey) -> some View {
        if let late = forecast.daysLate(on: today) {
            lateNote(late, today: today)
        } else if let range = forecast.nextStartRange, let next = forecast.nextStart {
            LabeledContent("Next period expected", value: text(range))
                .accessibilityIdentifier("nextPeriod")
            if today >= range.lowerBound {
                Text("It can start any day now.").foregroundStyle(Color.muted)
            } else {
                LabeledContent("Most likely", value: text(next, from: today))
            }
            if !forecast.usesOwnCycles {
                Text("This is what is typical, because there is only one period so far. After your next one it is about your own cycle.")
                    .font(.footnote)
                    .foregroundStyle(Color.muted)
            }
            if showsOvulation, situation.canOvulate, let ovulation = forecast.nextOvulation, ovulation >= today {
                LabeledContent("Ovulation, roughly", value: text(ovulation, from: today))
            }
        }
        if forecast.usesOwnCycles {
            LabeledContent("Average cycle", value: String(localized: "\(forecast.cycleLength) days"))
            if let shortest = forecast.recentCycles.min(), let longest = forecast.recentCycles.max(), shortest < longest {
                LabeledContent("Shortest and longest", value: String(localized: "\(shortest) and \(longest) days"))
            }
            LabeledContent("Average period", value: String(localized: "\(forecast.periodLength) days"))
        }
    }

    @ViewBuilder
    private func lateNote(_ late: Int, today: DayKey) -> some View {
        LabeledContent("Later than expected", value: String(localized: "\(late) days"))
            .accessibilityIdentifier("latePeriod")
        if notYetOn != today.ordinal {
            VStack(alignment: .leading, spacing: 12) {
                switch situation {
                case .hormonal:
                    Text("Your contraception can make bleeding lighter, irregular or stop it. If you forgot to use it and could be pregnant, a test can tell.")
                case .perimenopause:
                    Text("In perimenopause it is common that periods come further apart.")
                case .natural, .pregnant, .breastfeeding:
                    Text("This happens, for example with stress, a change in weight or a lot of exercise. If you could be pregnant, a test can tell. After three missed periods in a row, see a doctor.")
                }
                HStack(spacing: 8) {
                    Button("It started") { moment = .start }
                    Button("Not yet") {
                        Haptics.play(.selection)
                        withAnimation(.move) { notYetOn = today.ordinal }
                    }
                }
                .buttonStyle(.quiet)
            }
            .padding(.vertical, 4)
        }
    }

    private var paused: some View {
        VStack(alignment: .leading, spacing: 8) {
            if situation == .pregnant {
                Text("Estimates are paused while you are pregnant.")
                Text("If you lose blood, contact your midwife or doctor right away. Call the emergency number if you lose a lot, have severe pain in your belly or pain in your shoulder, or feel faint.")
                    .foregroundStyle(Color.muted)
                if let url = URL(string: CycleInfo.pregnancyBleeding) { Link("NHS: bleeding in pregnancy", destination: url) }
            } else {
                Text("Estimates are paused while you breastfeed, because periods can stay away or be irregular. Choose \"My own cycle\" below once they are back.")
            }
        }
    }

    @ViewBuilder
    private func buttons(_ forecast: CycleForecast, today: DayKey) -> some View {
        let last = forecast.periods.last
        if situation != .pregnant, forecast.canStart(on: today) {
            Button("My period started", systemImage: "drop.fill") { moment = .start }.tint(.primary)
        }
        if let open = forecast.openPeriod(on: today) {
            Button("My period ended", systemImage: "checkmark.circle") { moment = .end(open.start) }.tint(.primary)
        }
        if let last, (1...2).contains(today.ordinal - last.end.ordinal) {
            Button("Log period today", systemImage: "drop.fill") {
                Haptics.play(.success)
                context.logPeriod(on: [today], in: days)
            }
            .tint(.primary)
        }
        Button("Log symptoms and more", systemImage: "plus") { open(today) }.tint(.primary)
    }

    // MARK: Patterns

    private func patterns(_ found: [CyclePattern]) -> some View {
        Section {
            if found.isEmpty {
                Text("Log your symptoms for two full cycles to see when they usually come.").foregroundStyle(Color.muted)
            }
            ForEach(found, id: \.self) { pattern in
                VStack(alignment: .leading, spacing: 4) {
                    Text(CycleSymptom.name(of: pattern.symptom))
                    Text("\(pattern.text), in \(pattern.cycles) of your last \(pattern.of) cycles")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("What usually comes back")
        }
    }

    // MARK: Settings

    private var settings: some View {
        Group {
            Section {
                Picker("My situation", selection: $situation) {
                    ForEach(CycleSituation.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if situation.canOvulate { Toggle("Show a rough ovulation day", isOn: $showsOvulation) }
                Toggle("Neutral name on To Do", isOn: $isPrivate)
            } header: {
                Text("About you")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    switch situation {
                    case .natural: EmptyView()
                    case .hormonal: Text("The estimate is about when you bleed. Ovulation is left out, because some contraception stops it.")
                    case .pregnant, .breastfeeding: Text("To Do, the widget and reminders show nothing expected.")
                    case .perimenopause: Text("Cycles often vary more now, so the days around the estimate can be wide.")
                    }
                    if isPrivate { Text("To Do and the calendar say \"Note to self\" instead of your period.") }
                }
            }
            if situation.hasEstimates {
                Section {
                    Toggle("Remind me before my period", isOn: $reminds)
                    if reminds {
                        Picker("How long before", selection: $remindDays) {
                            Text("1 day").tag(1)
                            ForEach([2, 3, 5, 7], id: \.self) { Text("\($0) days").tag($0) }
                        }
                        MinutePicker("Time", minute: $remindMinute)
                    }
                } footer: {
                    if reminds {
                        if alertsAreOff {
                            AlertsOffNote()
                        } else {
                            Text("The alert only says \"Displini reminder\", so nobody else can read what it is about.")
                        }
                    }
                }
            }
        }
    }

    // MARK: Entries

    @ViewBuilder
    private var entries: some View {
        let shown = days.filter(filter.matches)
        if !days.isEmpty {
            Section("Entries") {
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if shown.isEmpty { Text("No entries").foregroundStyle(Color.muted) }
                ForEach(shown) { day in
                    Button { editing = day } label: { row(day) }.buttonStyle(.plain)
                        .swipesToEdit(day, onEdit: { editing = day })
                }
            }
        }
    }

    /// One entry holds everything about a day.
    private func open(_ day: DayKey) {
        editing = days.first { $0.dayString == day.string } ?? CycleDay(day: day)
    }

    /// An empty day joins the period with one tap. Anything else opens, so that a tap never takes something away.
    private func tap(_ day: DayKey) {
        if days.contains(where: { $0.dayString == day.string }) {
            open(day)
        } else {
            Haptics.play(.selection)
            context.logPeriod(on: [day], in: days)
        }
    }

    private func text(_ range: ClosedRange<DayKey>) -> String {
        (range.lowerBound.date()..<range.upperBound.date()).formatted(.interval.day().month(.abbreviated))
    }

    private func text(_ day: DayKey, from today: DayKey) -> String {
        let date = day.date().formatted(.dateTime.day().month())
        return switch day.ordinal - today.ordinal {
        case 0: String(localized: "Today")
        case 1: String(localized: "Tomorrow")
        case let distance: String(localized: "\(date), in \(distance) days")
        }
    }

    private func row(_ day: CycleDay) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(DayKey(day.dayString)?.date().formatted(date: .abbreviated, time: .omitted) ?? day.dayString)
            Text(summary(day)).font(.caption).foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func summary(_ day: CycleDay) -> String {
        var parts: [String] = []
        if let flow = day.flow {
            parts.append(flow == .spotting ? "🩸 \(flow.title)" : "🌸 " + String(localized: "Period") + " (\(flow.title))")
        }
        if day.isOvulation { parts.append("🥚 " + String(localized: "Ovulation")) }
        if let mood = CycleMood.all.first(where: { $0.id == day.moodRaw }) { parts.append("\(mood.emoji) \(mood.name)") }
        parts += CycleSymptom.all.filter { day.symptoms.contains($0.id) }.map { symptom in
            day.level(of: symptom.id).map { "\(symptom.name) (\($0.title))" } ?? symptom.name
        }
        if !day.notes.isEmpty { parts.append(day.notes) }
        return parts.joined(separator: " · ")
    }
}

/// Fills in the periods that are in Apple Health. Only when asked, and what it adds can be changed like any other entry.
private struct CycleHealthSection: View {
    enum Outcome {
        case added(Int), nothing, failed

        var title: String {
            switch self {
            case .added(let count): String(localized: "\(count) days added")
            case .nothing: String(localized: "Nothing new was found")
            case .failed: String(localized: "Apple Health could not be opened")
            }
        }

        var message: String? {
            switch self {
            case .added: nil
            case .nothing: String(localized: "If you expected something, tap your picture in the Health app to check what Displini may read.")
            case .failed: String(localized: "Please try again.")
            }
        }
    }

    @Environment(\.modelContext) private var context
    let entries: [CycleDay]
    @Binding var outcome: Outcome?
    @State private var isReading = false

    var body: some View {
        if HealthStore.isAvailable {
            Section {
                Button("Fill in from Apple Health", systemImage: "heart.text.square", action: read)
                    .tint(.primary)
                    .disabled(isReading)
                    .accessibilityIdentifier("cycleFromHealth")
            } footer: {
                Text("Adds the periods of the last two years that you logged in the Health app or another app. Days you already logged here stay as they are.")
            }
        }
    }

    private func read() {
        isReading = true
        Task {
            defer { isReading = false }
            do {
                let found = try await HealthStore.shared.cycleDays()
                var count = 0
                for (day, flow) in found {
                    let entry = entries.first { $0.dayString == day.string } ?? CycleDay(day: day)
                    guard entry.flowRaw == nil else { continue }
                    entry.flowRaw = flow.rawValue
                    if entry.modelContext == nil { context.insert(entry) }
                    count += 1
                }
                if count > 0 { context.saveNow() }
                outcome = count > 0 ? .added(count) : .nothing
            } catch {
                outcome = .failed
            }
        }
    }
}

extension CyclePattern {
    /// Such as "Day 1 to 2" or "2 to 5 days before your period".
    var text: String {
        switch moment {
        case .days(let days) where days.count == 1: String(localized: "On day \(days.lowerBound) of your cycle")
        case .days(let days): String(localized: "On day \(days.lowerBound) to \(days.upperBound) of your cycle")
        case .before(1...1): String(localized: "The day before your period")
        case .before(let days) where days.count == 1: String(localized: "\(days.lowerBound) days before your period")
        case .before(let days): String(localized: "\(days.lowerBound) to \(days.upperBound) days before your period")
        }
    }
}

extension CycleSituation {
    var title: LocalizedStringKey {
        switch self {
        case .natural: "My own cycle"
        case .hormonal: "Hormonal contraception"
        case .pregnant: "Pregnant"
        case .breastfeeding: "Breastfeeding"
        case .perimenopause: "Perimenopause"
        }
    }
}
