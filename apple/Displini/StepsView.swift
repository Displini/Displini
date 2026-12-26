import Charts
import DispliniKit
import SwiftData
import SwiftUI

struct StepsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(DaySelection.self) private var selection
    @Environment(StepCounter.self) private var counter
    @Query private var records: [StepDay]
    @AppStorage(Setting.showsSteps) private var showsSteps = false
    @AppStorage(Setting.stepGoal) private var goal = 10_000
    @State private var extra = 0

    var body: some View {
        let steps = Dictionary(records.map { ($0.dayString, $0.total) }, uniquingKeysWith: max)
        let week = (0..<7).reversed().map { selection.today.adding(days: -$0) }
        Form {
            Section {
                GoalBar(
                    title: "Today", value: steps[selection.today.string] ?? 0, goal: goal,
                    unit: String(localized: "steps"), color: Feature.steps.color
                )
                if counter.access == .notAsked {
                    Button("Count my steps", systemImage: "figure.walk") {
                        Task {
                            await counter.connect(to: context)
                            if counter.access == .granted { showsSteps = true }
                        }
                    }
                    .tint(.primary)
                }
                if counter.access == .refused, let settings {
                    Link("Allow Motion & Fitness in Settings", destination: settings)
                }
            } footer: {
                switch counter.access {
                case .granted: Text("Counted by this iPhone while you carry it.")
                case .notAsked: Text("Your iPhone already counts your steps. Displini only reads them.")
                case .refused: Text("Displini has no access to your steps.")
                case .unavailable: Text("This device doesn't count steps, but you can add them yourself.")
                }
            }
            Section("Last 7 days") {
                Chart {
                    ForEach(week, id: \.self) { day in
                        BarMark(
                            x: .value("Day", day.date(), unit: .day),
                            y: .value("Steps", steps[day.string] ?? 0)
                        )
                        .foregroundStyle(Feature.steps.color.opacity((steps[day.string] ?? 0) >= goal ? 1 : 0.5))
                        .cornerRadius(4)
                    }
                    RuleMark(y: .value("Goal", goal))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                    }
                }
                .frame(height: 180)
                .padding(.vertical, 8)
            }
            Section {
                HStack(spacing: 8) {
                    AmountField("Add steps", value: $extra, unit: String(localized: "steps"))
                    Button("Add") {
                        add(extra)
                        extra = 0
                    }
                    .buttonStyle(.bordered)
                    .disabled(extra == 0)
                    .tint(.primary)
                }
                if let added = records.first(where: { $0.dayString == selection.today.string })?.added, added > 0 {
                    LabeledContent("Added today") {
                        HStack {
                            Text(added, format: .number)
                            RemoveButton {
                                Haptics.play(.warning)
                                context.stepDayToChange(on: selection.today).added = 0
                                context.saveNow()
                            }
                        }
                    }
                }
            } footer: {
                Text("For a walk without your iPhone. These are added to today's count.")
            }
            Section("Goal") {
                AmountField("Daily goal", value: $goal, unit: String(localized: "steps"))
                Toggle("Show on the To Do page", isOn: $showsSteps)
            }
        }
        // Also after coming back from the system's settings.
        .task(id: scenePhase) { await counter.refresh(context) }
    }

    private var settings: URL? {
        #if os(iOS)
        URL(string: UIApplication.openSettingsURLString)
        #else
        nil
        #endif
    }

    private func add(_ steps: Int) {
        Haptics.play(.tap)
        context.stepDayToChange(on: selection.today).added += steps
        showsSteps = true
        context.saveNow()
    }
}
