import SwiftUI

/// One piece of something that is split because medication comes in the middle.
struct CardPiece: Equatable {
    let start: Int
    let end: Int
    /// Only this one has the steps and the note. Once is enough.
    let isFirst: Bool

    var text: String { "\(TimeText.clock(start)) – \(TimeText.clock(end))" }
}

extension EnvironmentValues {
    /// Set when the card shows only a piece.
    @Entry var cardPiece: CardPiece?
    /// Whether a card shares its row with another one.
    @Entry var isSideBySide = false
    /// Whether a sideways swipe on a card goes to the next one.
    @Entry var isInScrollingRow = false
    /// Whether a card is so narrow that its texts go below its icon.
    @Entry var isCompactCard = false
}

/// Where the check mark stands on a card.
struct MarkBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

extension View {
    /// A tap anywhere on a card ticks it off. Once it is done, only a tap on its check mark takes that back, because a
    /// light touch while scrolling would do it unnoticed. It matters most for medication.
    func untickedByMark(isDone: Bool, title: String, action: @escaping () -> Void) -> some View {
        overlayPreferenceValue(MarkBounds.self) { anchor in
            GeometryReader { space in
                if isDone, let anchor {
                    let bounds = space[anchor]
                    Button(action: action) { Color.clear.frame(width: 40, height: 44).contentShape(.rect) }
                        .buttonStyle(.plain)
                        .position(x: bounds.midX, y: bounds.midY)
                        .accessibilityLabel("Mark \(title) as not done")
                }
            }
        }
    }
}

/// The icon, the texts and the check mark of a card.
struct CardLine<Badge: View, Details: View>: View {
    @Environment(\.isCompactCard) private var isCompact
    /// Nil when there is nothing to tick off.
    let isDone: Bool?
    /// The room for the button next to it, which lies on top of a narrow card.
    var buttonWidth = 0.0
    @ViewBuilder let badge: Badge
    @ViewBuilder let details: Details

    var body: some View {
        if isCompact {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    badge
                    Spacer(minLength: 0)
                    mark
                }
                .padding(.trailing, buttonWidth)
                details.frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                badge
                details
                Spacer(minLength: 0)
                mark
            }
        }
    }

    @ViewBuilder
    private var mark: some View {
        if let isDone {
            CheckMark(isDone: isDone).frame(minHeight: CardLayout.badge)
                .anchorPreference(key: MarkBounds.self, value: .bounds) { $0 }
        }
    }
}

/// Cards for things whose times overlap, next to each other. They share the width when there is room for that, with
/// their texts below their icons if need be. Otherwise the next one looks around the corner, and a swipe brings it
/// closer.
struct SideBySide<Card: View>: View {
    /// Things in one column follow each other, from top to bottom.
    let columns: [[String]]
    /// For a column with one card, so it is as high as its neighbors.
    let minHeight: Double
    /// Whether this one is going on now.
    let isCurrent: (String) -> Bool
    @ViewBuilder let card: (String) -> Card

    @State private var width: CGFloat = 0
    /// The least a card needs: its icon, its check mark and a button, or two short words.
    @ScaledMetric private var least: CGFloat = 120

    private let spacing: CGFloat = 8

    var body: some View {
        // Before the width is known, it is most likely a narrow one.
        let isCompact = width == 0 || columnWidth(in: width) < 240
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: spacing) {
                ForEach(columns, id: \.first) { column in
                    VStack(spacing: spacing) {
                        ForEach(column, id: \.self) { id in
                            card(id)
                                .environment(\.isSideBySide, true)
                                .environment(\.isInScrollingRow, scrolls(in: width))
                                .environment(\.isCompactCard, isCompact)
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
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .keepsSwipesFromTabs()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(columns.joined().count) at the same time")
        .accessibilityIdentifier("sameTime")
    }

    private func share(of width: CGFloat) -> CGFloat {
        let count = CGFloat(columns.count)
        return (width - spacing * (count - 1)) / count
    }

    private func scrolls(in width: CGFloat) -> Bool { share(of: width) < least }

    private func columnWidth(in width: CGFloat) -> CGFloat {
        if !scrolls(in: width) { return share(of: width) }
        // Two and a bit, so it's clear that there is more. With large text there is only room for one.
        return width * 0.44 >= least ? width * 0.44 : width * 0.82
    }
}
