import DispliniKit
import SwiftData
import SwiftUI

/// Where a new event is kept.
enum EventCalendar: Hashable {
    /// In Displini, in one of the person's own calendars or in none.
    case displini(UUID?)
    /// In a connected calendar, by its identifier.
    case device(String)

    /// The one that was used last.
    static var last: EventCalendar {
        let text = UserDefaults.standard.string(forKey: Setting.newEventCalendar) ?? ""
        if text.hasPrefix("device:") { return .device(String(text.dropFirst(7))) }
        return .displini(UUID(uuidString: text))
    }

    func remember() {
        let text = switch self {
        case .displini(let id): id?.uuidString ?? ""
        case .device(let id): "device:\(id)"
        }
        UserDefaults.standard.set(text, forKey: Setting.newEventCalendar)
    }
}

/// Picks the calendar of a new event: one in Displini, or a connected one such as iCloud or Google.
struct EventCalendarPicker: View {
    @Environment(CalendarStore.self) private var store
    @Query(sort: \TaskCalendar.createdAt) private var calendars: [TaskCalendar]
    @Binding var selection: EventCalendar

    var body: some View {
        Section {
            Picker(selection: $selection) {
                Section("Displini") {
                    CalendarLabel(name: String(localized: "Only in Displini"), color: Color(hex: Setting.newItemColor))
                        .tag(EventCalendar.displini(nil))
                    ForEach(calendars) {
                        CalendarLabel(name: $0.name, color: Color(hex: $0.colorHex)).tag(EventCalendar.displini($0.id))
                    }
                }
                ForEach(store.writableAccounts) { account in
                    Section(account.name) {
                        ForEach(account.calendars) {
                            CalendarLabel(name: $0.name, color: $0.color).tag(EventCalendar.device($0.id))
                        }
                    }
                }
            } label: {
                FieldLabel("Calendar", symbol: "tray")
            }
            #if os(iOS)
            // A page of its own, because a menu leaves out the colors.
            .pickerStyle(.navigationLink)
            #endif
            .accessibilityIdentifier("eventCalendar")
            if store.access == .notAsked {
                Button("Connect Calendars", systemImage: "link") { store.connect() }
                    .tint(.primary)
                    .accessibilityIdentifier("connectForEvent")
            }
        } footer: {
            switch selection {
            case .device: Text("This event is saved in your own calendar, so it also shows in your other calendar apps.")
            case .displini: Text("This event is only in Displini. You can tick it off like a task.")
            }
        }
    }
}
