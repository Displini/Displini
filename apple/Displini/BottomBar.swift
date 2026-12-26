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

    var symbol: String {
        switch self {
        case .reminders: "bell"
        case .toDo: "checkmark.square"
        case .calendar: "calendar"
        case .assistant: "sparkles"
        }
    }
}

/// The floating bar with the four sections and the add button in the middle.
struct BottomBar: View {
    @Binding var section: AppSection
    let onAdd: () -> Void
    @Namespace private var selectedTab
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
                    .foregroundStyle(.black)
                    .frame(width: isLow ? 40 : 52, height: isLow ? 40 : 52)
                    .background(Color.brandGradient, in: .circle)
                    .shadow(color: .brand.opacity(0.45), radius: 9, y: 5)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("n")
            .accessibilityLabel(section == .reminders ? "Add reminder" : "Add task")
            .accessibilityIdentifier("addButton")
            tab(.calendar)
            tab(.assistant)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 12)
        .padding(.vertical, isLow ? 2 : 8)
        .floatingBar()
        .frame(maxWidth: 420)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func tab(_ item: AppSection) -> some View {
        let isSelected = item == section
        return Button { section = item } label: {
            VStack(spacing: 3) {
                Image(systemName: item.symbol)
                    .symbolVariant(isSelected ? .fill : .none)
                    .contentTransition(.symbolEffect(.replace))
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.brandText) : AnyShapeStyle(.secondary))
                    .frame(height: 24)
                if !isLow {
                    Text(item.title)
                        .font(.caption2.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, minHeight: isLow ? 44 : 48)
            .background {
                // Slides to the next tab.
                if isSelected {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.brand.opacity(0.18))
                        .matchedGeometryEffect(id: "selected", in: selectedTab)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension EnvironmentValues {
    /// The room the floating bar takes, or the keyboard while someone is typing.
    @Entry var bottomBarHeight = 0.0
}

extension View {
    /// Keeps content clear of the floating bar. Use it inside a `NavigationStack`, which doesn't pass on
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

private extension View {
    @ViewBuilder
    func floatingBar() -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.ultraThinMaterial, in: .capsule)
                .overlay { Capsule().strokeBorder(.white.opacity(0.3)) }
                .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
        }
    }
}
