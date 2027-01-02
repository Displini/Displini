import DispliniKit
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
    /// Whether the check mark is a circle behind the texts, as in lists outside To Do, instead of on the icon.
    @Entry var hasCheckCircle = false
}

/// Where the icon with the check mark stands on a card.
struct MarkBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

extension View {
    /// Makes the icon of a card a button of its own that ticks it off or takes that back, for when a tap elsewhere on
    /// the card does something else: a task with more to see opens, and medication that was taken asks first, because a
    /// light touch while scrolling would take it back unnoticed.
    func tickedByIcon(isOn: Bool, isDone: Bool, title: String, action: @escaping () -> Void) -> some View {
        overlayPreferenceValue(MarkBounds.self) { anchor in
            GeometryReader { space in
                if isOn, let anchor {
                    let bounds = space[anchor]
                    Button(action: action) { Color.clear.frame(width: 44, height: 44).contentShape(.rect) }
                        .buttonStyle(.plain)
                        .position(x: bounds.midX, y: bounds.midY)
                        .accessibilityLabel(isDone ? "Mark \(title) as not done" : "Mark \(title) as done")
                }
            }
        }
    }
}

/// The icon and the texts of a card. What is done has a check mark on its icon.
struct CardLine<Badge: View, Details: View>: View {
    @Environment(\.isCompactCard) private var isCompact
    @Environment(\.hasCheckCircle) private var hasCheckCircle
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
                    icon
                    Spacer(minLength: 0)
                    circle
                }
                .padding(.trailing, buttonWidth)
                details.frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                icon
                details
                Spacer(minLength: 0)
                circle
            }
        }
    }

    private var icon: some View {
        badge
            .overlay(alignment: .bottomTrailing) {
                if isDone == true, !hasCheckCircle { IconCheck() }
            }
            .anchorPreference(key: MarkBounds.self, value: .bounds) { hasCheckCircle ? nil : $0 }
    }

    @ViewBuilder
    private var circle: some View {
        if let isDone, hasCheckCircle {
            CheckMark(isDone: isDone).frame(minHeight: CardLayout.badge)
                .anchorPreference(key: MarkBounds.self, value: .bounds) { $0 }
        }
    }
}

/// When a card that shares its row starts and ends, and where it stands. The line and the times next to it follow that.
struct SharedCard: Equatable {
    let start: Int
    let end: Int
    let bounds: Anchor<CGRect>
}

struct SharedCards: PreferenceKey {
    static var defaultValue: [SharedCard] { [] }
    static func reduce(value: inout [SharedCard], nextValue: () -> [SharedCard]) { value += nextValue() }
}

/// Puts each card at the height of its own time. The cards come column by column, from top to bottom.
private struct TimeColumns: Layout {
    let columns: [[TimelineRow]]
    let minHeight: Double
    let spacing: Double

    private func places(_ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var next = 0
        let grouped = columns.map { column in
            defer { next += column.count }
            return Array(sizes[min(next, sizes.count)..<min(next + column.count, sizes.count)])
        }
        // One of the two can be a moment behind while a card comes or goes.
        guard sizes.count == columns.joined().count else { return ([], .zero) }
        let spots = Timeline.spots(
            for: columns, heights: grouped.map { $0.map { Double($0.height) } }, minHeight: minHeight, spacing: spacing
        )
        var frames: [CGRect] = []
        var x: CGFloat = 0
        for (column, spots) in zip(grouped, spots) {
            let width: CGFloat = column.map { $0.width }.max() ?? 0
            for spot in spots {
                frames.append(CGRect(x: x, y: CGFloat(spot.top), width: width, height: CGFloat(spot.height)))
            }
            x += width + CGFloat(spacing)
        }
        return (frames, CGSize(width: max(0, x - CGFloat(spacing)), height: frames.map { $0.maxY }.max() ?? 0))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        places(subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, places(subviews).frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }
}

/// Cards for things whose times overlap, next to each other. They share the width when there is room for that, with
/// their texts below their icons if need be. Otherwise the next one looks around the corner, and a swipe brings it
/// closer.
struct SideBySide<Card: View>: View {
    /// Things in one column follow each other, from top to bottom.
    let columns: [[TimelineRow]]
    /// The least for all of them together.
    let minHeight: Double
    @ViewBuilder let card: (String) -> Card

    @State private var width: CGFloat = 0
    /// The least a card needs: its icon, its check mark and a button, or two short words.
    @ScaledMetric private var least: CGFloat = 120

    private let spacing: CGFloat = 8

    var body: some View {
        // Before the width is known, it is most likely a narrow one.
        let isCompact = width == 0 || columnWidth(in: width) < 240
        ScrollView(.horizontal) {
            TimeColumns(columns: columns, minHeight: minHeight, spacing: spacing) {
                ForEach(columns.flatMap(\.self)) { row in
                    card(row.id)
                        .environment(\.isSideBySide, true)
                        .environment(\.isInScrollingRow, scrolls(in: width))
                        .environment(\.isCompactCard, isCompact)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .restingCardBackground()
                        .containerRelativeFrame(.horizontal) { width, _ in
                            columnWidth(in: width)
                        }
                        .anchorPreference(key: SharedCards.self, value: .bounds) {
                            [SharedCard(start: row.start, end: row.end, bounds: $0)]
                        }
                }
            }
            .scrollTargetLayout()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        // Leaves room for the shadows, unless cards would then slide over the times.
        .scrollClipDisabled(!scrolls(in: width))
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
