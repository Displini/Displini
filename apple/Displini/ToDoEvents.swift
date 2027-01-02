import DispliniKit
import SwiftUI

extension View {
    /// A long press takes an event off To Do. It can come back through Calendars.
    func canLeaveToDo(_ event: CalendarEntry) -> some View { modifier(ToDoEventMenu(event: event)) }
}

extension CalendarStore {
    /// For a tap on an event on To Do.
    func toggle(_ event: CalendarEntry) {
        let isDone = isDone(event)
        Haptics.play(isDone ? .selection : .success)
        withAnimation(.feedback) { setDone(!isDone, event) }
    }
}

private struct ToDoEventMenu: ViewModifier {
    @Environment(CalendarStore.self) private var store
    let event: CalendarEntry

    func body(content: Content) -> some View {
        content.contextMenu {
            Button("Hide from To Do", systemImage: "eye.slash") {
                Haptics.play(.selection)
                withAnimation(.move) { store.setOnToDo(false, event) }
            }
        }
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
