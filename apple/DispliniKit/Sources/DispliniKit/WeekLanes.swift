import Foundation

/// Where the names in one week of a month stand. What takes several days is one bar, on the same line of each day.
public struct WeekLanes: Equatable, Sendable {
    public struct Bar: Equatable, Sendable {
        public let key: String
        /// The first day it is on, counted from the start of the week.
        public let day: Int
        public let length: Int
        public let lane: Int
    }

    public let bars: [Bar]
    /// For each day, how many have no room. Their number takes the last line.
    public let hidden: [Int]

    /// `days` has the keys of what is on each day, in order. The same key on the next day is the same thing.
    public init(_ days: [[String]], room: Int) {
        var runs: [(key: String, day: Int, length: Int)] = []
        for (day, keys) in days.enumerated() {
            var seen: Set<String> = []
            for key in keys where seen.insert(key).inserted {
                if day > 0, days[day - 1].contains(key) { continue }
                let length = days[day...].prefix { $0.contains(key) }.count
                runs.append((key, day, length))
            }
        }
        // The longest go on top, so that a bar never has to go around something small.
        let ordered = runs.enumerated().sorted {
            ($0.element.length > 1 ? 0 : 1, $0.offset) < ($1.element.length > 1 ? 0 : 1, $1.offset)
        }.map(\.element)

        var taken = days.map { _ in Set<Int>() }
        var placed: [Bar] = []
        for run in ordered {
            let covered = run.day..<(run.day + run.length)
            var lane = 0
            while covered.contains(where: { taken[$0].contains(lane) }) { lane += 1 }
            for day in covered { taken[day].insert(lane) }
            placed.append(Bar(key: run.key, day: run.day, length: run.length, lane: lane))
        }

        let limits = taken.map { ($0.max() ?? -1) < room ? room : room - 1 }
        var hidden = days.map { _ in 0 }
        bars = placed.filter { bar in
            let covered = bar.day..<(bar.day + bar.length)
            if covered.allSatisfy({ bar.lane < limits[$0] }) { return true }
            for day in covered { hidden[day] += 1 }
            return false
        }
        self.hidden = hidden
    }
}
