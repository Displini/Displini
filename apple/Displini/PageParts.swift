import DispliniKit
import SwiftUI

/// The top of a page: the menu, a large title in the middle and the page's own buttons.
/// It takes the place of the navigation bar. On a Mac, the buttons stay in the window's title bar.
#if os(iOS)
struct PageHeader<Title: View, Actions: View>: View {
    /// The room for the buttons, on both sides so that the title stays in the middle.
    let sideWidth: Double
    @ViewBuilder let title: Title
    @ViewBuilder let actions: Actions
    @State private var showsFeatures = false

    var body: some View {
        title
            .frame(maxWidth: .infinity)
            .padding(.horizontal, sideWidth)
            .overlay(alignment: .topLeading) {
                FeaturesButton(isPresented: $showsFeatures)
                    .buttonStyle(HeaderButtonStyle())
                    .navigationBarLook()
                    .padding(.leading, 12)
            }
            .overlay(alignment: .topTrailing) {
                if Actions.self != EmptyView.self {
                    HStack(spacing: 0) { actions }
                        .buttonStyle(HeaderButtonStyle())
                        .background { SoftSurface(shape: .capsule) }
                        .padding(.trailing, 12)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .sheet(isPresented: $showsFeatures) { FeaturesView() }
    }
}
#endif

/// An icon in the top of a page.
struct HeaderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HeaderIcon { configuration.label }.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// The same for a menu, which takes no button style.
struct HeaderIcon<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .labelStyle(.iconOnly)
            .font(.title3)
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }
}

/// A large name with a line below it.
struct PageTitle: View {
    let title: String
    let subtitle: String
    /// Whether it opens something. The arrow hangs beside the name, which stays in the middle.
    var showsArrow = false

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.title.weight(.semibold))
                .padding(.horizontal, showsArrow ? 18 : 0)
                .overlay(alignment: .trailing) {
                    if showsArrow {
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Color.muted)
                    }
                }
            Text(subtitle).font(.footnote).foregroundStyle(Color.muted)
        }
        // Two names that fade into each other can't be read.
        .contentTransition(.identity)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(minHeight: 44)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One of a few views, in a round bar with a soft button that slides to the picked one.
struct ViewSwitch<Choice: Hashable>: View {
    struct Option {
        let choice: Choice
        let title: LocalizedStringKey
        var count: Int?
    }

    @Environment(\.colorScheme) private var colorScheme
    @Binding var selection: Choice
    let options: [Option]
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.choice) { option in
                let isPicked = option.choice == selection
                Button {
                    guard !isPicked else { return }
                    Haptics.play(.selection)
                    withAnimation(.move) { selection = option.choice }
                } label: {
                    HStack(spacing: 6) {
                        Text(option.title).foregroundStyle(isPicked ? .primary : Color.muted)
                        if let count = option.count { Text(count, format: .number).foregroundStyle(isPicked ? .primary : Color.muted) }
                    }
                    .font(.footnote.weight(isPicked ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background {
                        if isPicked {
                            SoftSurface(shape: .capsule)
                                // At night a card is darker than the bar, and the choice has to stand out.
                                .overlay { Capsule().fill(.white.opacity(colorScheme == .dark ? 0.16 : 0)) }
                                .matchedGeometryEffect(id: "picked", in: space)
                        }
                    }
                    // Easy to hit, although it looks lower.
                    .padding(.vertical, 5)
                    .contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityLabel(option.count.map { Text("\(Text(option.title)) (\($0))") } ?? Text(option.title))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .background { Capsule().fill(Color("Tile")).padding(.vertical, 2) }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
    }
}

/// A big day number, with the name of the day and how far away it is.
struct DayHeading: View {
    let day: DayKey
    let today: DayKey

    var body: some View {
        let away = day.ordinal - today.ordinal
        HStack(spacing: 12) {
            Text(day.day, format: .number)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(away == 0 ? Color.brandText : Color.primary)
            VStack(alignment: .leading, spacing: 0) {
                Text(day.date().formatted(.dateTime.weekday(.wide))).font(.headline).foregroundStyle(Color.primary)
                Text(detail(away: away)).font(.caption).foregroundStyle(Color.muted)
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }

    private func detail(away: Int) -> String {
        let relative = RelativeDateTimeFormatter()
        relative.dateTimeStyle = .named
        let distance = relative.localizedString(from: DateComponents(day: away))
        return "\(day.date().formatted(.dateTime.month(.wide).year())) · \(distance)"
    }
}

/// The way back from another day. The arrow points to where today is.
struct BackToToday: View {
    let isAway: Bool
    let isPast: Bool
    /// Off between two arrows.
    var showsArrow = true
    let action: () -> Void

    var body: some View {
        ZStack {
            if isAway {
                Button(action: action) {
                    HStack(spacing: 8) {
                        if showsArrow, !isPast { Image(systemName: "chevron.left").font(.footnote) }
                        Text("Today").font(.subheadline.weight(.semibold))
                        if showsArrow, isPast { Image(systemName: "chevron.right").font(.footnote) }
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
}

extension Color {
    /// For words in this color. Mixed with the text color, because a light color can't be read on a white page.
    var readable: Color { mix(with: .primary, by: 0.55) }
}

/// A soft version of a color, for behind words in that color.
struct SoftTint: ShapeStyle {
    let color: Color
    /// Such as something that is done.
    var isFaint = false

    func resolve(in environment: EnvironmentValues) -> Color {
        color.opacity((environment.colorScheme == .dark ? 0.36 : 0.18) * (isFaint ? 0.5 : 1))
    }
}
