import Foundation

/// Finds the break someone eats in, so that a day doesn't show a break and a meal for the same half hour.
public enum MealBreak {
    /// People fill in a break and a meal time on different pages, so they rarely match to the minute.
    static let reach = 45

    /// The break that is closest to a meal time, or nil when none is near. Of two that are as close, the longest.
    public static func index(for meal: Int, in breaks: [TimeSpan]) -> Int? {
        breaks.indices.filter { distance(meal, breaks[$0]) <= reach }.min { one, other in
            let (near, far) = (distance(meal, breaks[one]), distance(meal, breaks[other]))
            return near == far ? length(breaks[one]) > length(breaks[other]) : near < far
        }
    }

    private static func distance(_ minute: Int, _ span: TimeSpan) -> Int { max(0, span.start - minute, minute - span.end) }
    private static func length(_ span: TimeSpan) -> Int { span.end - span.start }
}
