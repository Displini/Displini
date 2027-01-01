import Foundation

/// Where the names in one week of a month stand. What takes several days is one bar, on the same line of each day.
public struct WeekLanes: Equatable, Sendable {
    public struct Bar: Equatable, Sendable {
        public let key: String
        /// The first day it is on, counted from the start of the week.
        public let day: Int
        public let length: Int
        public var lane: Int
        /// A long name takes two lines where its day has room for that.
        public var lines = 1
    }

    public let bars: [Bar]
    /// For each day, how many have no room. Their number takes the last line.
    public let hidden: [Int]

    /// `days` has the keys of what is on each day, in order. The same key on the next day is the same thing.
    /// `long` has the keys of the names that don't fit on one line.
    public init(_ days: [[String]], room: Int, long: Set<String> = []) {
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
        var bars = placed.filter { bar in
            let covered = bar.day..<(bar.day + bar.length)
            if covered.allSatisfy({ bar.lane < limits[$0] }) { return true }
            for day in covered { hidden[day] += 1 }
            return false
        }
        for day in days.indices where hidden[day] == 0 {
            // What takes several days stays where it is. Only what is below that can move.
            let start = bars.filter { $0.length > 1 && ($0.day..<($0.day + $0.length)).contains(day) }.map { $0.lane + 1 }.max() ?? 0
            let own = bars.indices.filter { bars[$0].day == day && bars[$0].length == 1 }.sorted { bars[$0].lane < bars[$1].lane }
            guard own.allSatisfy({ bars[$0].lane >= start }) else { continue }
            var left = room - start - own.count
            var lane = start
            for index in own {
                if left > 0, long.contains(bars[index].key) {
                    bars[index].lines = 2
                    left -= 1
                }
                bars[index].lane = lane
                lane += bars[index].lines
            }
        }
        self.bars = bars
        self.hidden = hidden
    }
}
