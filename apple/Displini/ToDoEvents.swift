import DispliniKit
import SwiftUI

/// Opens the choice of events on To Do. Shows nothing on a day without events.
struct ToDoEventsButton: View {
    let day: DayKey
    let shown: Int
    let total: Int
    @State private var isChoosing = false

    var body: some View {
        if total > 0 {
            Button { isChoosing = true } label: {
                Label("Calendar events: \(shown) of \(total)", systemImage: "calendar")
            }
            .buttonStyle(.quiet)
            .padding(.bottom, 16)
            .accessibilityHint("Choose which events show on To Do")
            .accessibilityIdentifier("chooseEvents")
            .sheet(isPresented: $isChoosing) { ToDoEventsSheet(day: day) }
        }
    }
}

private struct ToDoEventsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let day: DayKey

    var body: some View {
        NavigationStack {
            ToDoEventsView(day: day)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        #if os(macOS)
        .frame(width: 460, height: 560)
        #endif
    }
}

/// What of the connected calendars shows on To Do: everything, until the person turns something off.
struct ToDoEventsView: View {
    @Environment(CalendarStore.self) private var store
    let day: DayKey

    var body: some View {
        // Those that take all day come first.
        let events = store.entries(on: day).sorted {
            ($0.isAllDay ? -1 : $0.start, $0.id) < ($1.isAllDay ? -1 : $1.start, $1.id)
        }
        CardForm {
            if !events.isEmpty {
                Section(day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))) {
                    ForEach(events) { event in
                        Toggle(isOn: Binding(get: { store.isOnToDo(event) }, set: { store.setOnToDo($0, event) })) {
                            VStack(alignment: .leading, spacing: 4) {
                                CalendarLabel(name: event.title, color: event.color)
                                Text(event.isAllDay
                                    ? String(localized: "All day")
                                    : "\(TimeText.clock(event.start)) – \(TimeText.clock(event.end))")
                                    .font(.caption)
                                    .foregroundStyle(Color.muted)
                            }
                        }
                        .disabled(store.isCalendarOffToDo(event))
                    }
                }
            }
            Section {
                ForEach(calendars) { calendar in
                    Toggle(isOn: Binding(get: { store.isOnToDo(calendar) }, set: { store.setOnToDo($0, calendar) })) {
                        CalendarLabel(name: calendar.name, color: calendar.color)
                    }
                }
            } header: {
                Text("Calendars")
            } footer: {
                Text("What you turn off here stays on the Calendar tab.")
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Show on To Do")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// Without those that are hidden everywhere.
    private var calendars: [CalendarAccount.Item] {
        store.accounts.flatMap(\.calendars).filter { store.isShown($0) }
    }
}
