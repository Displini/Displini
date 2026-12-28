import SwiftUI

extension EnvironmentValues {
    /// Whether a card shares its row with another one.
    @Entry var isSideBySide = false
}

/// Cards for things at the same time, next to each other. They share the width when there is room for that.
/// Otherwise the next one looks around the corner, and a swipe brings it closer.
struct SideBySide<Card: View>: View {
    let ids: [String]
    /// Gives the shorter ones the same height as the longest.
    let minHeight: Double
    /// Whether this one is going on now.
    let isCurrent: (String) -> Bool
    @ViewBuilder let card: (String) -> Card

    private let spacing: CGFloat = 8

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: spacing) {
                ForEach(ids, id: \.self) { id in
                    card(id)
                        .environment(\.isSideBySide, true)
                        .frame(minHeight: minHeight)
                        .background {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isCurrent(id) ? Color("Card") : .clear)
                                .strokeBorder(Color("Track"))
                        }
                        .containerRelativeFrame(.horizontal) { width, _ in
                            cardWidth(in: width)
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .keepsSwipesFromTabs()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(ids.count) at the same time")
        .accessibilityIdentifier("sameTime")
    }

    private func cardWidth(in width: CGFloat) -> CGFloat {
        let count = CGFloat(ids.count)
        let share = (width - spacing * (count - 1)) / count
        return share >= 240 ? share : width * 0.82
    }
}
