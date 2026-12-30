import SwiftData
import SwiftUI

/// Works in stretches with short breaks, and a longer one after four rounds, known as the Pomodoro method.
struct FocusTimer: View {
    private static let roundsUntilLongBreak = 4

    @Environment(\.modelContext) private var context
    @AppStorage(Setting.focusEnd) private var end = 0.0
    @AppStorage(Setting.focusIsBreak) private var isBreak = false
    @AppStorage(Setting.focusLeft) private var left = 0.0
    @AppStorage(Setting.focusRound) private var round = 0
    @AppStorage(Setting.focusMinutes) private var focusMinutes = 25
    @AppStorage(Setting.shortBreakMinutes) private var shortBreak = 5
    @AppStorage(Setting.longBreakMinutes) private var longBreak = 15
    @State private var now = Date()

    private var breakMinutes: Int { round >= Self.roundsUntilLongBreak ? longBreak : shortBreak }

    var body: some View {
        let endDate = Date(timeIntervalSince1970: end)
        Section {
            if endDate > now {
                row {
                    Text(timerInterval: now...endDate, countsDown: true)
                } buttons: {
                    Button("Pause", systemImage: "pause.fill") { pause(until: endDate) }
                    Button("Stop", systemImage: "stop.fill", action: stop)
                }
            } else if left > 0 {
                row {
                    Text(Duration.seconds(left).formatted(.time(pattern: .minuteSecond)))
                } buttons: {
                    Button("Resume", systemImage: "play.fill") { run(seconds: left) }
                    Button("Stop", systemImage: "stop.fill", action: stop)
                }
            } else {
                Button("Focus for \(focusMinutes) minutes", systemImage: "timer") {
                    round = round >= Self.roundsUntilLongBreak ? 1 : round + 1
                    isBreak = false
                    run(seconds: Double(focusMinutes) * 60)
                }
                Button("Take a \(breakMinutes) minute break", systemImage: "cup.and.saucer") {
                    if round >= Self.roundsUntilLongBreak { round = 0 }
                    isBreak = true
                    run(seconds: Double(breakMinutes) * 60)
                }
                DisclosureGroup("Lengths") {
                    lengthPicker("Focus", choices: [15, 20, 25, 30, 40, 45, 50, 60, 90], selection: $focusMinutes)
                    lengthPicker("Short break", choices: [3, 5, 10, 15], selection: $shortBreak)
                    lengthPicker("Long break", choices: [10, 15, 20, 30], selection: $longBreak)
                }
            }
        } header: {
            Text("Focus timer")
        } footer: {
            if round > 0 {
                Text("Round \(round) of \(Self.roundsUntilLongBreak). After the last one, take a longer break.")
            } else {
                Text("Focus, then take a short break. After four rounds, take a longer one.")
            }
        }
        .tint(.primary)
        // Brings the buttons back when the time is up.
        .task(id: end) {
            now = Date()
            guard endDate > now else { return }
            try? await Task.sleep(for: .seconds(endDate.timeIntervalSince(now)))
            now = Date()
        }
    }

    private func row(@ViewBuilder time: () -> some View, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(isBreak ? "Break" : "Focus").font(.headline)
            Spacer()
            time().font(.title2.monospacedDigit()).contentTransition(.numericText(countsDown: true))
            buttons().labelStyle(.iconOnly).buttonStyle(RoomyButtonStyle())
        }
    }

    private func lengthPicker(_ title: LocalizedStringKey, choices: [Int], selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(choices, id: \.self) { Text(TimeText.duration($0)).tag($0) }
        }
    }

    private func run(seconds: Double) {
        Haptics.play(.tap)
        left = 0
        end = Date().addingTimeInterval(seconds).timeIntervalSince1970
        Task {
            _ = await Notifications.requestPermission()
            Notifications.reschedule(from: context)
        }
    }

    private func pause(until endDate: Date) {
        Haptics.play(.tap)
        left = max(endDate.timeIntervalSinceNow, 1)
        end = 0
        Notifications.reschedule(from: context)
    }

    private func stop() {
        Haptics.play(.tap)
        left = 0
        end = 0
        Notifications.reschedule(from: context)
    }
}
