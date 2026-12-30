import DispliniKit
import SwiftData
import SwiftUI

/// Finds tasks and calendar events by their name, from a year ago to a year from now.
struct CalendarSearch: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(CalendarStore.self) private var calendar
    @FocusState private var isTyping: Bool
    @State private var search = ""
    @State private var events: [Found] = []
    /// The ones that the calendar page shows too.
    let tasks: [PlannerTask]
    let today: DayKey
    let onOpen: (DayKey) -> Void

    private struct Found: Identifiable {
        let id: String
        let title: String
        let detail: String
        let color: Color
        let day: DayKey
        let start: Int?
    }

    var body: some View {
        let found = search.isBlank ? [] : results
        let coming = found.filter { $0.day >= today }.sorted { ($0.day, $0.start ?? -1) < ($1.day, $1.start ?? -1) }
        let earlier = found.filter { $0.day < today }.sorted { ($0.day, $0.start ?? -1) > ($1.day, $1.start ?? -1) }
        NavigationStack {
            CardList {
                Section {
                    PromptField("Search tasks and events", text: $search)
                        .focused($isTyping)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("calendarSearch")
                }
                if !coming.isEmpty { Section("Coming up") { ForEach(coming) { row($0) } } }
                if !earlier.isEmpty { Section("Earlier") { ForEach(earlier) { row($0) } } }
                if !search.isBlank && found.isEmpty {
                    Section { Text("Nothing found.").foregroundStyle(Color.muted) }
                }
            }
            .pageLook()
            .navigationTitle("Search")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .onAppear {
            events = loadEvents()
            isTyping = true
        }
        #if os(macOS)
        .frame(width: 460, height: 560)
        #endif
    }

    private func row(_ item: Found) -> some View {
        Button {
            Haptics.play(.selection)
            onOpen(item.day)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Circle().fill(item.color).frame(width: 8, height: 8).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                    Text(([item.day.title(today: today)] + [item.start.map(TimeText.clock), item.detail].compactMap(\.self))
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var results: [Found] {
        let words = search.split(separator: " ")
        func matches(_ text: String) -> Bool { words.allSatisfy { text.localizedStandardContains($0) } }
        let found = tasks.filter { matches("\($0.title) \($0.notes)") }.compactMap { task in
            day(of: task).map { day in
                Found(
                    id: task.id.uuidString, title: "\(task.emoji) \(task.title)",
                    detail: task.repeatRule == nil ? "" : String(localized: "Repeats"),
                    color: Color(hex: task.colorHex), day: day, start: task.startMinute
                )
            }
        }
        return found + events.filter { matches("\($0.title) \($0.detail)") }
    }

    /// The next time, or the first one when a repeating task has ended.
    private func day(of task: PlannerTask) -> DayKey? {
        guard task.repeatRule != nil else { return task.day }
        return (0...366).lazy.map { today.adding(days: $0) }.first(where: task.occurs) ?? task.day
    }

    private func loadEvents() -> [Found] {
        let days = (-365...365).map { today.adding(days: $0) }
        let entries = calendar.entries(on: days)
        var seen: Set<String> = []
        return days.flatMap { day in
            (entries[day] ?? []).compactMap { event -> Found? in
                // An event of more days is found once, on its first day.
                let suffix = "-\(day.string)"
                let id = event.id.hasSuffix(suffix) ? String(event.id.dropLast(suffix.count)) : event.id
                guard seen.insert(id).inserted else { return nil }
                return Found(
                    id: id, title: event.emoji.map { "\($0) \(event.title)" } ?? event.title, detail: event.calendarName, color: event.color, day: day,
                    start: event.isAllDay ? nil : event.start
                )
            }
        }
    }
}
