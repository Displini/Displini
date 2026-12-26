import SwiftUI

/// When the person's day starts and ends, in minutes after midnight.
enum SleepTimes {
    static let isOnKey = "showsSleepTimes"
    static let wakeKey = "wakeMinute"
    static let sleepKey = "sleepMinute"
    static let defaultWake = 7 * 60
    static let defaultSleep = 23 * 60
}

struct SleepEditor: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SleepTimes.isOnKey) private var isOn = true
    @AppStorage(SleepTimes.wakeKey) private var wake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var sleep = SleepTimes.defaultSleep

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Show on the timeline", isOn: $isOn)
                    DatePicker("Wake up", selection: time($wake), displayedComponents: .hourAndMinute)
                    DatePicker("Sleep", selection: time($sleep), displayedComponents: .hourAndMinute)
                } footer: {
                    Text("These times are the same every day.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Sleep Times")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
        #if os(macOS)
        .frame(width: 380, height: 260)
        #endif
    }

    private func time(_ minute: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { TimeText.date(at: minute.wrappedValue) },
            set: { minute.wrappedValue = TimeText.minute(of: $0) }
        )
    }
}
