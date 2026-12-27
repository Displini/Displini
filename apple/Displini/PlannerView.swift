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
    @State private var showsFeatures = false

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
                            DayTitle(day: selection.day).padding(.vertical, 8)
                            Divider()
                            DayView(day: selection.day, editor: $editor)
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        topRow
                        WeekStrip(selection: $selection.day, today: selection.today)
                        Divider()
                        DayView(day: selection.day, editor: $editor)
                    }
                }
            }
            .clearsBottomBar()
            .pageLook()
            .navigationTitle("To Do")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // The top row has the bar's buttons, which leaves more room for the day.
            .toolbar(isWide ? .automatic : .hidden, for: .navigationBar)
            #endif
            .featuresMenu()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if selection.day != selection.today { todayButton }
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
            // The selected day has white text, which the accent colors are too light for.
            .tint(Color.brandDark)
            Spacer()
        }
        .padding()
        .frame(width: 320)
    }

    /// The menu, the day and the way back to today in one row.
    private var topRow: some View {
        DayPickerButton(day: Bindable(selection).day, today: selection.today) { DayTitle(day: selection.day) }
            .accessibilityIdentifier("dayTitle")
            .frame(maxWidth: .infinity)
            // Clear of the buttons on both sides.
            .padding(.horizontal, 60)
            .overlay(alignment: .topLeading) {
                FeaturesButton(isPresented: $showsFeatures)
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .navigationBarLook()
                    .padding(.leading, 12)
            }
            .overlay(alignment: .topTrailing) {
                if selection.day != selection.today {
                    todayButton
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: 48, height: 44)
                        .contentShape(Rectangle())
                        .padding(.trailing, 8)
                }
            }
            .buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .sheet(isPresented: $showsFeatures) { FeaturesView() }
    }

    private var todayButton: some View {
        Button("Today") { withAnimation { selection.day = selection.today } }
    }
}
