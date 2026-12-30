import DispliniKit
import SwiftData
import SwiftUI

/// The link with someone's partner.
enum PartnerLink {
    /// Whether people can really link. Until then the button on To Do is not there.
    static var isReady: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-partnerPreview")
        #else
        false
        #endif
    }

    /// What the partner shares, or nil without one.
    static var partner: PartnerPlan? {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-partnerLinked") ? example : nil
        #else
        nil
        #endif
    }

    #if DEBUG
    /// Only for tests and screenshots.
    private static var example: PartnerPlan {
        let today = DayKey(Date())
        func task(_ title: String, _ emoji: String, _ color: String, in days: Int, at start: Int?) -> PlannerTask {
            let task = PlannerTask(title: title, day: today.adding(days: days))
            task.emoji = emoji
            task.colorHex = color
            task.startMinute = start
            return task
        }
        let run = task("Morning walk", "🚶", "00CC7A", in: 0, at: 8 * 60)
        run.setCompleted(true, on: today)
        return PartnerPlan(name: "Sam", from: today, tasks: [
            run,
            task("Groceries", "🛒", "FFD400", in: 0, at: 17 * 60 + 30),
            task("Call the landlord", "📞", "30C4FF", in: 0, at: nil),
            task("Dentist", "🦷", "FF7A1D", in: 1, at: 10 * 60),
        ])
    }
    #endif
}

/// Opens the partner's tasks from To Do. The view around it shows them, because a toolbar can't.
struct PartnerButton: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button("Partner", systemImage: "person.2") {
            Haptics.play(.tap)
            isPresented = true
        }
        .accessibilityIdentifier("partnerButton")
    }
}

/// The tasks of the partner, or what linking does for someone without one.
struct PartnerView: View {
    @Environment(\.dismiss) private var dismiss
    private let partner = PartnerLink.partner

    var body: some View {
        NavigationStack {
            Group {
                if let partner { PartnerDays(plan: partner) } else { PartnerIntroduction() }
            }
            .pageLook()
            .navigationTitle(partner.map { Text($0.name) } ?? Text("Partner"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}

private struct PartnerIntroduction: View {
    var body: some View {
        CardForm {
            Section {} header: {
                StepTitle(
                    "person.2", "Plan together",
                    "Link with your partner to see each other's tasks for the coming week."
                )
            }
            Section {
                InfoPoint("eye", "Only to look at", "You see each other's tasks, but can't change them.")
                InfoPoint("hand.raised", "You decide what they see", "Hide a task or a whole calendar at any time.")
                InfoPoint(
                    "lock", "Never shared",
                    "Medication, cycle, food, sleep, sport and journal, and the notes, places and photos of a task."
                )
            }
            Section { NavigationLink("What you share") { PartnerSharingView() } }
        }
        .formStyle(.grouped)
    }
}

private struct PartnerDays: View {
    @Environment(DaySelection.self) private var selection
    let plan: PartnerPlan

    /// A plan from yesterday still has a day that is over.
    private var days: [(key: DayKey, items: [WatchPlan.Item])] {
        plan.days.compactMap { day in DayKey(day.key).map { ($0, day.items) } }.filter { $0.key >= selection.today }
    }

    var body: some View {
        CardList {
            ForEach(days, id: \.key) { day in
                Section(day.key.title(today: selection.today)) {
                    if day.items.isEmpty { Text("Nothing planned").foregroundStyle(Color.muted) }
                    ForEach(day.items) { PartnerRow(item: $0) }
                }
            }
            Section {
                NavigationLink("What you share") { PartnerSharingView() }
            } footer: {
                Text("Updated \(plan.updatedAt, format: .dateTime.weekday().hour().minute())")
            }
        }
    }
}

private struct PartnerRow: View {
    let item: WatchPlan.Item

    private var time: String {
        guard let start = item.start else { return String(localized: "All day") }
        return "\(TimeText.clock(start)) – \(TimeText.clock((start + item.duration) % Timeline.minutesPerDay))"
    }

    var body: some View {
        HStack(spacing: 12) {
            EmojiBadge(
                emoji: item.emoji, color: Color(hex: item.colorHex), isDone: item.isDone, isFlagged: item.isImportant
            )
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? Color.muted : .primary)
                Text(time).font(.subheadline).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            if item.isDone {
                Image(systemName: "checkmark").foregroundStyle(Color.muted).accessibilityLabel("Done")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// What the partner gets to see, with a switch for everything in the coming week.
struct PartnerSharingView: View {
    @Environment(DaySelection.self) private var selection
    @Query(sort: \PlannerTask.createdAt) private var tasks: [PlannerTask]
    @Query(sort: \TaskCalendar.createdAt) private var calendars: [TaskCalendar]
    @AppStorage(Setting.sharesHours) private var sharesHours = false
    @AppStorage(Setting.hiddenFromPartner) private var hiddenText = ""

    private var hidden: Set<UUID> { PartnerSharing.ids(in: hiddenText) }

    private var comingUp: [PlannerTask] {
        let days = (0..<PartnerPlan.dayCount).map { selection.today.adding(days: $0) }
        return tasks.compactMap { task in days.first(where: task.occurs).map { (task, $0) } }
            .sorted { ($0.1, $0.0.startMinute ?? .max) < ($1.1, $1.0.startMinute ?? .max) }
            .map(\.0)
    }

    var body: some View {
        CardForm {
            Section {
                Toggle("Work and school hours", isOn: $sharesHours)
            } footer: {
                Text("Your partner never sees your medication, cycle, food, sleep, sport or journal.")
            }
            if !calendars.isEmpty {
                Section("Calendars") {
                    ForEach(calendars) { Toggle($0.name, isOn: isShared($0.id)) }
                }
            }
            Section {
                if comingUp.isEmpty { Text("Nothing planned").foregroundStyle(Color.muted) }
                ForEach(comingUp) { task in
                    let isCalendarHidden = task.calendarID.map(hidden.contains) ?? false
                    Toggle(isOn: isCalendarHidden ? .constant(false) : isShared(task.id)) {
                        Text("\(task.emoji) \(task.title)")
                    }
                    .disabled(isCalendarHidden)
                }
            } header: {
                Text("Tasks in the next 7 days")
            } footer: {
                Text("A new task is shared until you turn it off here. Its notes, place, photos and checklist never are.")
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("What You Share")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func isShared(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { !hidden.contains(id) },
            set: { hiddenText = PartnerSharing.text(for: $0 ? hidden.subtracting([id]) : hidden.union([id])) }
        )
    }
}

/// The ids of what is hidden, stored as text because `@AppStorage` can't hold a set.
enum PartnerSharing {
    static func ids(in text: String) -> Set<UUID> { Set(text.split(separator: ",").compactMap { UUID(uuidString: String($0)) }) }
    static func text(for ids: Set<UUID>) -> String { ids.map(\.uuidString).sorted().joined(separator: ",") }
}
