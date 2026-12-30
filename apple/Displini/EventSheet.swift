import DispliniKit
import EventKit
#if os(iOS)
import EventKitUI
#endif
import SwiftUI

extension View {
    /// Opens an event of a connected calendar, to read, change or delete it.
    func eventSheet(_ event: Binding<CalendarEntry?>) -> some View {
        sheet(item: event) { EventSheet(entry: $0) }
    }
}

private struct EventSheet: View {
    @Environment(CalendarStore.self) private var calendar
    @Environment(\.dismiss) private var dismiss
    let entry: CalendarEntry

    var body: some View {
        #if os(iOS)
        if let event = calendar.event(for: entry) {
            // Apple's own screen, which knows what the person may change in each calendar.
            EventDetails(event: event) {
                calendar.refresh()
                dismiss()
            }
            .ignoresSafeArea()
        } else {
            summary
        }
        #else
        summary.frame(width: 400, height: 320)
        #endif
    }

    private var summary: some View {
        NavigationStack {
            CardForm {
                Section {
                    EventRow(event: entry)
                } footer: {
                    #if os(macOS)
                    Text(entry.link == nil
                        ? "You can change this event in the Calendar app."
                        : "This event is from Google Calendar. You can change it there.")
                    #else
                    Text(entry.link == nil
                        ? "This event was changed or deleted in the meantime."
                        : "This event is from Google Calendar. You can change it there.")
                    #endif
                }
                if let link = entry.link {
                    Section { Link("Open in Google Calendar", destination: link) }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle("Event")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

#if os(iOS)
private struct EventDetails: UIViewControllerRepresentable {
    let event: EKEvent
    let onClose: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let details = EKEventViewController()
        details.event = event
        details.allowsEditing = true
        details.allowsCalendarPreview = true
        details.delegate = context.coordinator
        return UINavigationController(rootViewController: details)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {
        context.coordinator.onClose = onClose
    }

    func makeCoordinator() -> Coordinator { Coordinator(onClose: onClose) }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency EKEventViewDelegate {
        var onClose: () -> Void

        init(onClose: @escaping () -> Void) { self.onClose = onClose }

        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) {
            onClose()
        }
    }
}
#endif
