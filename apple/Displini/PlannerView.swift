import DispliniKit
import SwiftData
import SwiftUI

/// The To Do tab: one day at a time.
struct PlannerView: View {
    @Environment(DaySelection.self) private var selection
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @Binding var editor: EditorRequest?

    private var isWide: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }

    var body: some View {
        @Bindable var selection = selection
        NavigationStack {
            Group {
                if isWide {
                    HStack(spacing: 0) {
                        sidebar
                        Divider()
                        VStack(spacing: 0) {
                            DaySummary(day: selection.day)
                            DayView(day: selection.day, editor: $editor)
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        DaySummary(day: selection.day)
                        WeekStrip(selection: $selection.day, today: selection.today)
                        Divider()
                        DayView(day: selection.day, editor: $editor)
                    }
                }
            }
            .clearsBottomBar()
            .background(Color("Page"))
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if selection.day != selection.today {
                        Button("Today") { withAnimation { selection.day = selection.today } }
                    }
                }
            }
        }
    }

    private var sidebar: some View {
        VStack {
            DatePicker(
                "Day",
                selection: Binding(get: { selection.day.date() }, set: { selection.day = DayKey($0) }),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            // The selected day has white text, which the brand blue is too light for.
            .tint(Color(hex: "0077B6"))
            Spacer()
        }
        .padding()
        .frame(width: 320)
    }

    private var title: String {
        selection.day.date().formatted(.dateTime.weekday(.abbreviated).day().month(.wide))
    }
}
