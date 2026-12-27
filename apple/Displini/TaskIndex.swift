import DispliniKit

/// The tasks sorted out by day once, for screens that show many days.
///
/// Going through every task for every day gets slow in a month, once someone has planned for a year.
struct TaskIndex {
    private let once: [String: [PlannerTask]]
    private let repeating: [PlannerTask]

    init(_ tasks: [PlannerTask]) {
        repeating = tasks.filter { $0.repeatRule != nil }
        once = Dictionary(grouping: tasks.filter { $0.repeatRule == nil }, by: \.dayString)
    }

    func on(_ day: DayKey) -> [PlannerTask] {
        (once[day.string] ?? []) + repeating.filter { $0.occurs(on: day) }
    }
}
