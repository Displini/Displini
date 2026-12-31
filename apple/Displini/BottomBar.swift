import SwiftUI

enum AppSection: Hashable, CaseIterable {
    case reminders, toDo, calendar, assistant

    var title: LocalizedStringKey {
        switch self {
        case .reminders: "Reminders"
        case .toDo: "To Do"
        case .calendar: "Calendar"
        case .assistant: "AI"
        }
    }

    /// What the + button makes on this page.
    var addTitle: LocalizedStringKey {
        switch self {
        case .reminders: "Add reminder"
        case .calendar: "Add event"
        case .toDo, .assistant: "Add task"
        }
    }

    /// The same for the menu bar of a Mac.
    var newTitle: LocalizedStringKey {
        switch self {
        case .reminders: "New Reminder"
        case .calendar: "New Event"
        case .toDo, .assistant: "New Task"
        }
    }

    var symbol: String {
        switch self {
        case .reminders: "bell"
        case .toDo: "checkmark.square"
        case .calendar: "calendar"
        case .assistant: "sparkles"
        }
    }
}

/// The bar at the bottom with the four sections and the add button in the middle.
struct BottomBar: View {
    @Binding var section: AppSection
    let onAdd: () -> Void
    /// For a tap on the tab that is already open.
    let onReselect: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How often each tab was opened. Its icon bounces when this goes up, so not when the tab is left.
    @State private var openings: [AppSection: Int] = [:]
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var heightClass
    #endif

    /// Lower, for an iPhone on its side.
    private var isLow: Bool {
        #if os(iOS)
        heightClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        HStack(spacing: 4) {
            tab(.reminders)
            tab(.toDo)
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.onBrand)
                    .frame(width: isLow ? 40 : 52, height: isLow ? 40 : 52)
                    .background(Color.brand, in: .circle)
            }
            .buttonStyle(PressButtonStyle(scale: 0.9))
            .accessibilityShowsLargeContentViewer { Label(section.addTitle, systemImage: "plus") }
            #if os(iOS)
            // On a Mac this is in the menu bar.
            .keyboardShortcut("n")
            #endif
            .accessibilityLabel(Text(section.addTitle))
            .accessibilityIdentifier("addButton")
            tab(.calendar)
            tab(.assistant)
        }
        .onChange(of: section) { if !reduceMotion { openings[section, default: 0] += 1 } }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 12)
        .padding(.top, isLow ? 4 : 8)
        .frame(maxWidth: 480)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .frame(maxWidth: .infinity)
        .background(Color("Page"), ignoresSafeAreaEdges: [.bottom, .horizontal])
        .overlay(alignment: .top) {
            Rectangle().fill(Color("Track")).frame(height: 1).ignoresSafeArea(edges: .horizontal)
        }
    }

    private func tab(_ item: AppSection) -> some View {
        let isSelected = item == section
        return Button { if isSelected { onReselect() } else { section = item } } label: {
            VStack(spacing: 4) {
                Image(systemName: item.symbol)
                    .symbolVariant(isSelected ? .fill : .none)
                    .contentTransition(.symbolEffect(.replace))
                    // "calendar" and "sparkles" have no filled version, so on their own they would not change at all.
                    .symbolEffect(.bounce, value: openings[item, default: 0])
                    .font(.title3.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.muted))
                    .frame(height: 24)
                    // Its check mark must not count as "selected".
                    .accessibilityHidden(true)
                if !isLow {
                    Text(item.title)
                        .font(.caption2.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : Color.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, minHeight: isLow ? 44 : 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        // The bar stays small with large text, so holding a tab shows it large.
        .accessibilityShowsLargeContentViewer { Label(item.title, systemImage: item.symbol) }
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
    }
}

extension EnvironmentValues {
    /// The room the bottom bar takes, or the keyboard while someone is typing.
    @Entry var bottomBarHeight = 0.0
}

extension View {
    /// Keeps content clear of the bottom bar. Use it inside a `NavigationStack`, which doesn't pass on
    /// an inset from outside.
    func clearsBottomBar() -> some View { modifier(BottomBarClearance()) }
}

extension View {
    /// Looks like the buttons in a navigation bar, for the page without one.
    @ViewBuilder
    func navigationBarLook() -> some View {
        if #available(iOS 26, macOS 26, *) { glassEffect(.regular.interactive(), in: .circle) } else { self }
    }
}

private struct BottomBarClearance: ViewModifier {
    @Environment(\.bottomBarHeight) private var height

    func body(content: Content) -> some View { content.safeAreaPadding(.bottom, height) }
}
