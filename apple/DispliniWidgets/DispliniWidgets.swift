import SwiftUI
import WidgetKit

@main
struct DispliniWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        RemindersWidget()
        CalendarWidget()
        AssistantWidget()
        WaterWidget()
        FoodWidget()
        MedicationWidget()
        CycleWidget()
        JournalWidget()
    }
}
