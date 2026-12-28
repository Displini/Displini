import SwiftUI

extension EnvironmentValues {
    /// Whether a card shares its row with another one.
    @Entry var isSideBySide = false
}

/// Cards for things whose times overlap, next to each other. They share the width when there is room for that.
/// Otherwise the next one looks around the corner, and a swipe brings it closer.
struct SideBySide<Card: View>: View {
    /// Things in one column follow each other, from top to bottom.
    let columns: [[String]]
    /// For a column with one card, so it is as high as its neighbors.
    let minHeight: Double
    /// Whether this one is going on now.
    let isCurrent: (String) -> Bool
    @ViewBuilder let card: (String) -> Card

    private let spacing: CGFloat = 8

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: spacing) {
                ForEach(columns, id: \.first) { column in
                    VStack(spacing: spacing) {
                        ForEach(column, id: \.self) { id in
                            card(id)
                                .environment(\.isSideBySide, true)
                                .frame(minHeight: column.count == 1 ? minHeight : nil)
                                .background {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isCurrent(id) ? Color("Card") : .clear)
                                        .strokeBorder(Color("Track"))
                                }
                        }
                    }
                    .containerRelativeFrame(.horizontal) { width, _ in
                        columnWidth(in: width)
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
        .accessibilityLabel("\(columns.joined().count) at the same time")
        .accessibilityIdentifier("sameTime")
    }

    private func columnWidth(in width: CGFloat) -> CGFloat {
        let count = CGFloat(columns.count)
        let share = (width - spacing * (count - 1)) / count
        return share >= 240 ? share : width * 0.82
    }
}
