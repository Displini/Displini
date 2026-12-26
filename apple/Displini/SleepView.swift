import DispliniKit
import SwiftData
import SwiftUI

struct SleepView: View {
    @Environment(DaySelection.self) private var selection
    @Trackers() private var trackers
    @AppStorage(SleepTimes.isOnKey) private var isOn = true
    @AppStorage(SleepTimes.wakeKey) private var wake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var bedtime = SleepTimes.defaultSleep
    @State private var editing: SleepSchedule?

    var body: some View {
        let tonight = trackers.sleepPlan(on: selection.today)
        let tomorrow = trackers.sleepPlan(on: selection.today.adding(days: 1))
        let asleep = SleepPlan(wake: tomorrow.wake, bedtime: tonight.bedtime % Timeline.minutesPerDay).minutesAsleep
        CardForm {
            Section("Tonight") {
                LabeledContent("Bedtime", value: TimeText.clock(tonight.bedtime))
                LabeledContent("Wake up", value: TimeText.clock(tomorrow.wake))
                LabeledContent("Time in bed", value: TimeText.duration(asleep))
            }
            Section {
                ForEach(trackers.sleepSchedules) { schedule in
                    Button { editing = schedule } label: { row(schedule) }.buttonStyle(.plain)
                }
                Button("Add Schedule", systemImage: "plus") { editing = SleepSchedule() }.tint(.primary)
            } header: {
                Text("Schedules")
            } footer: {
                Text("Make one for work days and one for the weekend. If two share a day, the first one counts.")
            }
            Section {
                MinutePicker("Wake up", minute: $wake)
                MinutePicker("Sleep", minute: $bedtime)
                Toggle("Show on the timeline", isOn: $isOn)
            } header: {
                Text("Usual times")
            } footer: {
                Text("Used on days without a schedule.")
            }
        }
        .sheet(item: $editing) { SleepScheduleEditor(schedule: $0) }
    }

    private func row(_ schedule: SleepSchedule) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(schedule.name)
            Text("\(TimeText.clock(schedule.bedtime)) – \(TimeText.clock(schedule.wake)) · \(schedule.isActive ? WeekdayPicker.text(schedule.weekdays) : String(localized: "Paused"))")
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct SleepScheduleEditor: View {
    @Bindable var schedule: SleepSchedule
    @State private var alertsAreOff = false

    var body: some View {
        RecordEditor(
            "Sleep Schedule", record: schedule, canSave: !schedule.name.isBlank && !schedule.weekdays.isEmpty
        ) {
            Section {
                TextField("Name, such as Work days", text: $schedule.name).accessibilityIdentifier("sleepName")
                WeekdayPicker(selection: $schedule.weekdays)
                MinutePicker("Wake up", minute: $schedule.wake)
                MinutePicker("Bedtime", minute: $schedule.bedtime)
                Toggle("Remind me to go to bed", isOn: $schedule.hasAlerts)
                Toggle("Active", isOn: $schedule.isActive)
            } footer: {
                if alertsAreOff && schedule.hasAlerts {
                    AlertsOffNote()
                } else {
                    Text("Displini doesn't wake you. Set an alarm in the Clock app for that.")
                }
            }
            routine("Start up routine", minutes: $schedule.startUp, color: $schedule.startUpColorHex,
                    steps: $schedule.startUpSteps)
            routine("Wind down routine", minutes: $schedule.windDown, color: $schedule.windDownColorHex,
                    steps: $schedule.windDownSteps)
        }
        .onChange(of: schedule.hasAlerts) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
    }

    private func routine(
        _ title: LocalizedStringKey,
        minutes: Binding<Int>,
        color: Binding<String>,
        steps: Binding<[ChecklistItem]>
    ) -> some View {
        Section(title) {
            Picker("Length", selection: minutes) {
                Text("None").tag(0)
                ForEach([10, 15, 20, 30, 45, 60, 90], id: \.self) { Text(TimeText.duration($0)).tag($0) }
            }
            if minutes.wrappedValue > 0 {
                PalettePicker("Color", selection: color)
                StepsEditor(steps: steps)
            }
        }
    }
}
