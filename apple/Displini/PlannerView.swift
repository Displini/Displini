import DispliniKit
import SwiftData
import SwiftUI

/// The To Do tab: one day at a time.
struct PlannerView: View {
    @Environment(DaySelection.self) private var selection
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #else
    @Environment(\.calendar) private var weekCalendar
    @State private var width = 960.0
    #endif
    @Binding var editor: EditorRequest?
    @State private var showsFeatures = false

    private var isWide: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        // In a small window the month would leave no room for the day.
        width >= 760
        #endif
    }

    var body: some View {
        @Bindable var selection = selection
        NavigationStack {
            Group {
                if isWide {
                    HStack(spacing: 0) {
                        sidebar.clearsBottomBar()
                        Divider()
                        VStack(spacing: 0) {
                            DayTitle(day: selection.day).padding(.vertical, 8)
                            Divider()
                            dayPage
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        topRow
                        WeekStrip(selection: $selection.day, today: selection.today)
                        Divider()
                        dayPage
                    }
                }
            }
            #if os(macOS)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
            #endif
            .pageLook()
            .navigationTitle("To Do")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            // The top row has the bar's buttons, which leaves more room for the day.
            .toolbar(isWide ? .automatic : .hidden, for: .navigationBar)
            #endif
            .featuresMenu()
        }
    }

    /// On iPhone and iPad a swipe goes to the next day. On a Mac a new day fades in from its top.
    @ViewBuilder
    private var dayPage: some View {
        #if os(iOS)
        DayPager(selection: Bindable(selection).day) { DayView(day: $0, editor: $editor).clearsBottomBar() }
            .overlay(alignment: .bottom) { todayButton }
        #else
        // The stack keeps the old one from pushing it aside.
        ZStack {
            DayView(day: selection.day, editor: $editor)
                .clearsBottomBar()
                .id(selection.day)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
        .animation(.move, value: selection.day)
        .overlay(alignment: .bottom) { todayButton }
        #endif
    }

    /// The way back from another day. The arrow points to where today is.
    private var todayButton: some View {
        let isAway = selection.day != selection.today, isPast = selection.day < selection.today
        return ZStack {
            if isAway {
                Button { selection.day = selection.today } label: {
                    HStack(spacing: 8) {
                        if !isPast { Image(systemName: "chevron.left").font(.footnote) }
                        Text("Today").font(.subheadline.weight(.semibold))
                        if isPast { Image(systemName: "chevron.right").font(.footnote) }
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .cardBackground()
                    .contentShape(.rect)
                }
                .buttonStyle(.press)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityLabel("Back to today")
                .accessibilityIdentifier("backToToday")
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 12)
        .clearsBottomBar()
        .animation(.move, value: isAway)
    }

    @ViewBuilder
    private var sidebar: some View {
        #if os(macOS)
        // The system's month is tiny on a Mac.
        VStack(spacing: 12) {
            HStack {
                Text(selection.day.date().formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button("Previous month", systemImage: "chevron.left") { selection.day = selection.day.adding(months: -1) }
                Button("Next month", systemImage: "chevron.right") { selection.day = selection.day.adding(months: 1) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(RoomyButtonStyle())
            .padding(.leading, 8)
            MonthGrid(
                days: selection.day.monthGrid(calendar: weekCalendar), selected: selection.day, today: selection.today,
                onSelect: { selection.day = $0 }
            )
            Spacer()
        }
        .padding()
        .frame(width: 320)
        #else
        VStack {
            DatePicker(
                "Day",
                selection: Binding(get: { selection.day.date() }, set: { selection.day = DayKey($0) }),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            // The selected day has white text, which the accent colors are too light for.
            .tint(Color.brandCalendar)
            Spacer()
        }
        .padding()
        .frame(width: 320)
        #endif
    }

    /// The menu and the day in one row. The day opens a calendar, which has the way back to today.
    @ViewBuilder
    private var topRow: some View {
        let title = DayPickerButton(day: Bindable(selection).day, today: selection.today) { DayTitle(day: selection.day) }
            .accessibilityIdentifier("dayTitle")
            .frame(maxWidth: .infinity)
        #if os(macOS)
        // Its buttons are in the title bar.
        title.padding(.top, 8)
        #else
        title
            // Clear of the button, and still in the middle.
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
            .buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .sheet(isPresented: $showsFeatures) { FeaturesView() }
        #endif
    }
}
