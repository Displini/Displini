import DispliniKit
import SwiftData
import SwiftUI

// Work, school and sport: things at the same time every week.

struct WorkView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Setting.paydayIsOn) private var paydayIsOn = false
    @AppStorage(Setting.payFrequency) private var payFrequency = PayFrequency.monthly
    @AppStorage(Setting.firstPayday) private var firstPayday = ""
    @State private var editing: WeeklyBlock?

    var body: some View {
        CardForm {
            BlockList(kind: .work, editing: $editing)
            FocusTimer()
            Section {
                Toggle("Show my payday", isOn: $paydayIsOn)
                if paydayIsOn {
                    Picker("Paid", selection: $payFrequency) {
                        Text("Every month").tag(PayFrequency.monthly)
                        Text("Every week").tag(PayFrequency.weekly)
                        Text("Every 2 weeks").tag(PayFrequency.biweekly)
                        Text("Every 3 weeks").tag(PayFrequency.triweekly)
                    }
                    DatePicker("A payday", selection: Binding(
                        get: { (DayKey(firstPayday) ?? DayKey(Date())).date() },
                        set: { firstPayday = DayKey($0).string }
                    ), displayedComponents: .date)
                }
            } header: {
                Text("Salary")
            } footer: {
                if paydayIsOn { Text("Pick any payday. The ones after it appear on your days and calendar.") }
            }
        }
        .sheet(item: $editing) { BlockEditor(block: $0) }
        .onChange(of: paydayIsOn) { if firstPayday.isEmpty { firstPayday = DayKey(Date()).string } }
    }
}

struct SchoolView: View {
    @State private var editing: WeeklyBlock?

    var body: some View {
        CardForm { BlockList(kind: .school, editing: $editing) }
            .sheet(item: $editing) { BlockEditor(block: $0) }
    }
}

struct SportView: View {
    @Environment(DaySelection.self) private var selection
    @Query(filter: #Predicate<WeeklyBlock> { $0.kindRaw == "workout" }) private var workouts: [WeeklyBlock]
    @State private var editing: WeeklyBlock?

    var body: some View {
        let week = Set(selection.today.week(calendar: .planner).map(\.string))
        let done = workouts.reduce(0) { $0 + $1.doneDays.filter(week.contains).count }
        let planned = workouts.filter(\.isActive).reduce(0) { $0 + $1.weekdays.count }
        CardForm {
            if !workouts.isEmpty {
                Section {
                    GoalBar(title: "Workouts this week", symbol: Feature.sport.symbol, value: done, goal: max(planned, done), unit: "")
                }
            }
            BlockList(kind: .workout, editing: $editing)
        }
        .sheet(item: $editing) { BlockEditor(block: $0) }
    }
}

/// The screen shows the editor. A sheet on a section closes itself when the section is drawn again.
private struct BlockList: View {
    @Environment(\.modelContext) private var context
    @Environment(DaySelection.self) private var selection
    @Query(sort: \WeeklyBlock.createdAt) private var all: [WeeklyBlock]
    let kind: WeeklyBlock.Kind
    @Binding var editing: WeeklyBlock?

    var body: some View {
        let today = selection.today
        Section {
            ForEach(all.filter { $0.kind == kind }) { block in
                HStack {
                    Button { editing = block } label: { row(block) }.buttonStyle(.plain)
                    if kind == .workout {
                        let isDone = block.doneDays.contains(today.string)
                        Button(isDone ? "Done" : "Done today", systemImage: isDone ? "checkmark" : "circle") {
                            Haptics.play(isDone ? .selection : .success)
                            block.doneDays.set(today.string, !isDone)
                            context.saveNow()
                        }
                        .labelStyle(.titleOnly)
                        .buttonStyle(.quiet)
                        .accessibilityLabel(isDone ? "Mark \(block.name) as not done" : "Mark \(block.name) as done")
                    }
                }
            }
            Button(kind.addTitle, systemImage: "plus") { editing = kind.newBlock(on: today) }.tint(.primary)
        } header: {
            Text(kind.listTitle)
        }
    }

    private func row(_ block: WeeklyBlock) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(emoji: block.emoji, color: Color(hex: block.colorHex), isDone: !block.isActive)
            VStack(alignment: .leading) {
                Text(block.name)
                Group {
                    Text("\(TimeText.clock(block.start)) – \(TimeText.clock(block.end))")
                    Text(block.isActive ? WeekdayPicker.text(block.weekdays) : String(localized: "Paused"))
                }
                .font(.caption)
                .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct BlockEditor: View {
    @Bindable var block: WeeklyBlock
    @State private var alertsAreOff = false

    private var wantsAlerts: Bool {
        block.alertMinutesBefore != nil || block.remindsToStand || block.remindsToRestEyes
    }

    var body: some View {
        RecordEditor(block.kind.title, record: block, canSave: !block.name.isBlank && !block.weekdays.isEmpty) {
            Section {
                PromptField(block.kind.namePrompt, text: $block.name).accessibilityIdentifier("blockName")
                if block.kind == .school {
                    PromptField("Semester, such as Spring 2027", text: $block.detail)
                } else {
                    PromptField("Notes", text: $block.detail)
                }
                EmojiPicker(choices: block.kind.emojis, selection: $block.emoji)
                PalettePicker("Color", selection: $block.colorHex)
            } footer: {
                if block.name.isBlank { Text("Fill in a name to save this.") }
            }
            Section {
                WeekdayPicker(selection: $block.weekdays)
                MinutePicker("Starts", minute: $block.start)
                MinutePicker("Ends", minute: $block.end)
                AlertPicker(selection: $block.alertMinutesBefore)
                Toggle("Active", isOn: $block.isActive)
            } header: {
                Text("Days and times")
            } footer: {
                if block.weekdays.isEmpty {
                    Text("Pick at least one day to save this.")
                } else if alertsAreOff && block.alertMinutesBefore != nil {
                    AlertsOffNote()
                }
            }
            if block.kind != .workout { breaks }
            if block.kind == .work {
                Section {
                    Toggle("Stand up every hour", isOn: $block.remindsToStand)
                    Toggle("Rest your eyes every 20 minutes", isOn: $block.remindsToRestEyes)
                } header: {
                    Text("Reminders during work")
                } footer: {
                    if alertsAreOff && (block.remindsToStand || block.remindsToRestEyes) { AlertsOffNote() }
                }
            }
            Section(block.kind == .workout ? "Exercises" : "Checklist") { StepsEditor(steps: $block.checklist) }
        }
        .task { alertsAreOff = await Notifications.areRefused() }
        .onChange(of: wantsAlerts) { _, new in
            guard new else { return }
            Task { alertsAreOff = await !Notifications.requestPermission() }
        }
    }

    private var breaks: some View {
        Section("Breaks") {
            ForEach(block.breaks.indices, id: \.self) { index in
                HStack {
                    MinutePicker("From", minute: time(\.start, ofBreak: index))
                    MinutePicker("to", minute: time(\.end, ofBreak: index)).fixedSize()
                    RemoveButton { block.breaks.remove(at: index) }
                }
            }
            Button("Add Break", systemImage: "plus") { block.breaks.append(TimeSpan(start: 720, end: 750)) }
                .tint(.primary)
        }
    }

    private func time(_ part: WritableKeyPath<TimeSpan, Int>, ofBreak index: Int) -> Binding<Int> {
        Binding(
            // The row can be read once more after its break was removed.
            get: { block.breaks.indices.contains(index) ? block.breaks[index][keyPath: part] : 0 },
            set: { if block.breaks.indices.contains(index) { block.breaks[index][keyPath: part] = $0 } }
        )
    }
}

private extension WeeklyBlock.Kind {
    var title: LocalizedStringKey {
        switch self {
        case .work: "Work"
        case .school: "School"
        case .workout: "Workout"
        }
    }

    var listTitle: LocalizedStringKey {
        switch self {
        case .work: "Work hours"
        case .school: "School schedule"
        case .workout: "Workouts"
        }
    }

    var addTitle: LocalizedStringKey {
        switch self {
        case .work: "Add Work Hours"
        case .school: "Add Schedule"
        case .workout: "Add Workout"
        }
    }

    var namePrompt: LocalizedStringKey {
        switch self {
        case .work: "Name, such as Office"
        case .school: "Name, such as University"
        case .workout: "Name, such as Leg day"
        }
    }

    var emojis: [String] {
        switch self {
        case .work: ["💼", "💻", "🏢", "🏠", "🛠️", "🩺", "🍳", "🚚"]
        case .school: ["🎓", "📚", "✏️", "🔬", "🧮", "🎨", "🏫", "💻"]
        case .workout: ["🏋️", "🏃", "🚴", "🏊", "🧘", "⚽️", "🎾", "🥊"]
        }
    }

    func newBlock(on day: DayKey) -> WeeklyBlock {
        let block = WeeklyBlock(kind: self, firstDay: day)
        block.emoji = emojis[0]
        switch self {
        case .work:
            block.name = String(localized: "Work")
            block.colorHex = Color.taskPalette[0]
            block.weekdays = [0, 1, 2, 3, 4]
        case .school:
            block.colorHex = Feature.school.colorHex
            (block.start, block.end) = (510, 900)
            block.weekdays = [0, 1, 2, 3, 4]
        case .workout:
            block.colorHex = Feature.sport.colorHex
            (block.start, block.end) = (1080, 1140)
            block.weekdays = [day.weekdayIndex]
        }
        return block
    }
}

/// Works in stretches of 25 minutes with short breaks, known as the Pomodoro method.
private struct FocusTimer: View {
    @Environment(\.modelContext) private var context
    @AppStorage(Setting.focusEnd) private var end = 0.0
    @AppStorage(Setting.focusIsBreak) private var isBreak = false
    @State private var now = Date()

    var body: some View {
        let endDate = Date(timeIntervalSince1970: end)
        Section {
            if endDate > now {
                HStack {
                    Text(isBreak ? "Break" : "Focus").font(.headline)
                    Spacer()
                    Text(timerInterval: now...endDate, countsDown: true)
                        .font(.title2.monospacedDigit())
                    Button("Stop", role: .cancel) { start(minutes: 0, isBreak: false) }.tint(.primary)
                }
            } else {
                Button("Focus for 25 minutes", systemImage: "timer") { start(minutes: 25, isBreak: false) }
                Button("Take a 5 minute break", systemImage: "cup.and.saucer") { start(minutes: 5, isBreak: true) }
            }
        } header: {
            Text("Focus timer")
        } footer: {
            Text("Focus for 25 minutes, then take a short break. After four rounds, take a longer one.")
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

    private func start(minutes: Int, isBreak: Bool) {
        Haptics.play(.tap)
        self.isBreak = isBreak
        end = minutes == 0 ? 0 : Date().addingTimeInterval(Double(minutes) * 60).timeIntervalSince1970
        Task {
            if minutes > 0 { _ = await Notifications.requestPermission() }
            Notifications.reschedule(from: context)
        }
    }
}
