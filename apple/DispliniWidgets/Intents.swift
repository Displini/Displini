import AppIntents
import DispliniKit
import Foundation
import WidgetKit

/// Ticks something off, or takes that back. The app carries it out the next time it opens.
struct SetDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark as Done"
    static let isDiscoverable = false

    @Parameter(title: "Item") var entryID: String
    @Parameter(title: "Day") var day: String
    @Parameter(title: "Done") var isDone: Bool

    init() {}

    init(entryID: String, day: String, isDone: Bool) {
        self.entryID = entryID
        self.day = day
        self.isDone = isDone
    }

    func perform() async throws -> some IntentResult {
        try WidgetStore.shared?.add(WidgetChange(action: .setDone(isDone, entryID: entryID, day: day)))
        // The system only redraws the widget that was tapped.
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Logs a glass of water, for today.
struct DrinkIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let isDiscoverable = false

    @Parameter(title: "Milliliters") var ml: Int

    init() {}

    init(ml: Int) { self.ml = ml }

    func perform() async throws -> some IntentResult {
        try WidgetStore.shared?.add(WidgetChange(action: .drink(ml: ml, day: DayKey(Date()).string)))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
