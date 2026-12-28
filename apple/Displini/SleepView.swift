import DispliniKit
import SwiftData
import SwiftUI

struct SleepView: View {
    @Environment(\.modelContext) private var context
    @Trackers() private var trackers
    @AppStorage(SleepTimes.isOnKey) private var isOn = true
    @AppStorage(SleepTimes.wakeKey) private var wake = SleepTimes.defaultWake
    @AppStorage(SleepTimes.sleepKey) private var bedtime = SleepTimes.defaultSleep
    @State private var editing: SleepSchedule?
    /// In the welcome screens, which leave out what can wait.
    var isWelcome = false

    var body: some View {
        let schedules = trackers.sleepSchedules
        let coveredDays = Set(schedules.filter(\.isActive).flatMap(\.weekdays))
        CardForm {
            if isWelcome {
                Section {} header: {
                    Text("When does your day start and end?")
                } footer: {
                    Text("Your timeline runs between these times. Start up and wind down are optional.")
                }
            }
            // Most people have one, which needs no list and no extra screen.
            if schedules.count == 1, let schedule = schedules.first {
                SleepScheduleFields(schedule: schedule, isOnlyOne: true, showsIcons: !isWelcome)
            }
            Section {
                if schedules.count > 1 {
                    ForEach(schedules) { schedule in
                        Button { editing = schedule } label: { row(schedule) }.buttonStyle(.plain)
                    }
                }
                Button("Add Schedule for Other Days", systemImage: "plus") { addSchedule(coveredDays) }.tint(.primary)
            } header: {
                if schedules.count > 1 { Text("Schedules") }
            } footer: {
                Text("Such as other times for the weekend. Each day follows one schedule.")
            }
            if schedules.count > 1 { SleepIcons() }
            if coveredDays.count < 7 {
                Section("Days without a schedule") {
                    MinutePicker("Wake up", minute: $wake)
                    MinutePicker("Bedtime", minute: $bedtime)
                }
            }
            if !isWelcome {
                Section {
                    Toggle("Show on the timeline", isOn: $isOn)
                } footer: {
                    Text("Displini doesn't wake you. Set an alarm in the Clock app for that.")
                }
            }
        }
        .onAppear(perform: startWithOneSchedule)
        .onDisappear {
            // Return after the last step leaves an empty one.
            for schedule in trackers.sleepSchedules {
                if schedule.startUpSteps.contains(where: \.text.isBlank) { schedule.startUpSteps.removeAll(where: \.text.isBlank) }
                if schedule.windDownSteps.contains(where: \.text.isBlank) { schedule.windDownSteps.removeAll(where: \.text.isBlank) }
            }
            context.saveNow()
        }
        .sheet(item: $editing) { SleepScheduleEditor(schedule: $0) }
    }

    /// Turns the usual times into a schedule, so its days and routines can be set right here.
    private func startWithOneSchedule() {
        guard trackers.sleepSchedules.isEmpty else { return }
        let schedule = SleepSchedule()
        schedule.wake = wake
        schedule.bedtime = bedtime
        context.insert(schedule)
        context.saveNow()
    }

    private func addSchedule(_ coveredDays: Set<Int>) {
        let schedule = SleepSchedule()
        let freeDays = (0..<7).filter { !coveredDays.contains($0) }
        schedule.weekdays = freeDays.isEmpty ? [5, 6] : freeDays
        editing = schedule
    }

    private func row(_ schedule: SleepSchedule) -> some View {
        let days = schedule.weekdays.isEmpty ? String(localized: "No days") : WeekdayPicker.text(schedule.weekdays)
        let times = "\(TimeText.clock(schedule.bedtime)) – \(TimeText.clock(schedule.wake))"
        // Without a name the days are the title already.
        let status: String? = if !schedule.isActive {
            String(localized: "Paused")
        } else {
            schedule.name.isBlank ? nil : days
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text(schedule.name.isBlank ? days : schedule.name)
            Text([times, status].compactMap(\.self).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct SleepScheduleEditor: View {
    @Environment(\.modelContext) private var context
    let schedule: SleepSchedule

    var body: some View {
        RecordEditor("Sleep Schedule", record: schedule, onSave: { schedule.takeDays(in: context) }) {
            SleepScheduleFields(schedule: schedule, isOnlyOne: false)
        }
    }
}

private extension SleepSchedule {
    /// A day follows one schedule, so the days picked here leave the others.
    @MainActor
    func takeDays(in context: ModelContext) {
        guard isActive else { return }
        for other in (try? context.fetch(FetchDescriptor<SleepSchedule>())) ?? [] where other.id != id && other.isActive {
            other.weekdays.removeAll { weekdays.contains($0) }
        }
    }
}

/// The icons on the timeline, the same for every schedule.
private struct SleepIcons: View {
    @AppStorage(SleepTimes.wakeEmojiKey) private var wake = SleepTimes.defaultWakeEmoji
    @AppStorage(SleepTimes.sleepEmojiKey) private var sleep = SleepTimes.defaultSleepEmoji

    var body: some View {
        Section("Icons on the timeline") {
            EmojiPicker(
                title: "Wake up", choices: ["☀️", "🌅", "🌞", "⏰", "🐓", "☕", "👋", "💪"], selection: $wake
            )
            EmojiPicker(
                title: "Sleep", choices: ["🌙", "😴", "🛌", "🛏️", "💤", "🌜", "🌃", "🦉"], selection: $sleep
            )
        }
    }
}

private struct SleepScheduleFields: View {
    @Environment(\.modelContext) private var context
    @Bindable var schedule: SleepSchedule
    let isOnlyOne: Bool
    var showsIcons = false
    @State private var alertsAreOff = false

    var body: some View {
        Section {
            if !isOnlyOne {
                PromptField("Name (optional)", text: $schedule.name).accessibilityIdentifier("sleepName")
            }
            WeekdayPicker(selection: $schedule.weekdays)
            MinutePicker("Wake up", minute: $schedule.wake)
            MinutePicker("Bedtime", minute: $schedule.bedtime)
            LabeledContent("Time in bed", value: TimeText.duration(schedule.plan.minutesAsleep))
            Toggle("Remind me to go to bed", isOn: $schedule.hasAlerts)
            if !isOnlyOne { Toggle("Active", isOn: $schedule.isActive) }
        } footer: {
            if alertsAreOff && schedule.hasAlerts {
                AlertsOffNote()
            } else if schedule.weekdays.isEmpty {
                Text("Pick the days this is for.")
            } else if !isOnlyOne {
                Text("Days you pick here are taken from your other schedules.")
            }
        }
        .onChange(of: schedule.hasAlerts) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
        // A new one takes its days when it is saved.
        .onChange(of: schedule.weekdays) { if schedule.modelContext != nil { schedule.takeDays(in: context) } }
        .onChange(of: schedule.isActive) { if schedule.modelContext != nil { schedule.takeDays(in: context) } }
        if showsIcons { SleepIcons() }
        routine("Start up", symbol: "sunrise", footer: "Time to get ready, right after you wake up.", minutes: $schedule.startUp,
                color: $schedule.startUpColorHex, steps: $schedule.startUpSteps)
        routine("Wind down", symbol: "moon", footer: "Right before you go to bed.", minutes: $schedule.windDown,
                color: $schedule.windDownColorHex, steps: $schedule.windDownSteps)
    }

    private func routine(
        _ title: LocalizedStringKey,
        symbol: String,
        footer: LocalizedStringKey,
        minutes: Binding<Int>,
        color: Binding<String>,
        steps: Binding<[ChecklistItem]>
    ) -> some View {
        Section {
            Picker(selection: minutes) {
                Text("Off").tag(0)
                ForEach([10, 15, 20, 30, 45, 60, 90], id: \.self) { Text(TimeText.duration($0)).tag($0) }
            } label: {
                FieldLabel(title, symbol: symbol)
            }
            if minutes.wrappedValue > 0 {
                PalettePicker("Color", selection: color)
                StepsEditor(steps: steps)
            }
        } footer: {
            Text(footer)
        }
    }
}
