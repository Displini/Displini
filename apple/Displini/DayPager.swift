#if os(iOS)
import DispliniKit
import SwiftUI

/// The days next to each other, so a swipe goes to the next or previous one. It always stops at a whole day.
struct DayPager<Page: View>: View {
    @Binding var selection: DayKey
    @ViewBuilder let page: (DayKey) -> Page

    /// The day the pages are built around, and how often that was done.
    @State private var build: Build
    /// The day on screen. It is the picked one, except for a moment after another one is picked.
    @State private var shown: DayKey
    @State private var isHidden = false

    private struct Build: Hashable {
        let anchor: DayKey
        var number = 0
    }

    init(selection: Binding<DayKey>, @ViewBuilder page: @escaping (DayKey) -> Page) {
        _selection = selection
        self.page = page
        _build = State(initialValue: Build(anchor: selection.wrappedValue))
        _shown = State(initialValue: selection.wrappedValue)
    }

    var body: some View {
        DayPages(anchor: build.anchor, shown: $shown, page: page)
            .id(build)
            .opacity(isHidden ? 0 : 1)
            .onChange(of: shown) { if selection != shown { selection = shown } }
            .onChange(of: selection) {
                guard selection != shown else { return }
                // Only a neighbor slides in. A day further away fades in.
                let isNeighbor = abs(selection.ordinal - shown.ordinal) == 1
                if isNeighbor, abs(selection.ordinal - build.anchor.ordinal) <= DayPages<Page>.reach {
                    shown = selection
                } else {
                    jumpToSelection()
                }
            }
    }

    /// Builds the pages again around the picked day. Nothing may slide, or the old and the new day are seen together.
    private func jumpToSelection() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isHidden = true
            build = Build(anchor: selection, number: build.number + 1)
            shown = selection
        }
        Task {
            // The new day has to be drawn once before it can fade in.
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.move) { isHidden = false }
        }
    }
}

private struct DayPages<Page: View>: View {
    static var reach: Int { 60 }

    let anchor: DayKey
    @Binding var shown: DayKey
    let page: (DayKey) -> Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The page's number, counted from `anchor`.
    @State private var position = ScrollPosition(id: 0)
    @State private var isSwiping = false

    /// Set at the first swipe, when the days next to this one can't wait.
    @State private var hasMoved = false
    /// The days that were on screen, so that one that slides away doesn't go blank.
    @State private var seen: Set<Int> = [0]
    @Environment(\.buildsAhead) private var buildsAhead
    @Environment(DaySelection.self) private var selection

    private var isAhead: Bool { buildsAhead || hasMoved }

    private var index: Int { shown.ordinal - anchor.ordinal }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(-Self.reach...Self.reach, id: \.self) { number in
                    // The others are empty, until they are next to the day on screen.
                    ZStack { if abs(number - index) <= 1, isAhead || number == index || seen.contains(number) { page(anchor.adding(days: number)) } }
                        .frame(maxHeight: .infinity)
                        .containerRelativeFrame(.horizontal)
                        .accessibilityHidden(number != index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .onScrollPhaseChange { _, phase, context in
            isSwiping = phase == .interacting || phase == .decelerating
            if isSwiping {
                hasMoved = true
            } else if selection.swipedTo != nil {
                // The page can come to rest a moment before the day follows.
                let number = number(in: context.geometry)
                if phase == .idle, abs(number) <= Self.reach { shown = anchor.adding(days: number) }
                selection.swipedTo = nil
            }
            // Another day was picked while the pages still moved.
            if phase == .idle, number(in: context.geometry) != index { position.scrollTo(id: index) }
        }
        .onScrollGeometryChange(for: Double.self) { place(in: $0) } action: { _, place in
            if isSwiping { selection.swipedTo = Double(anchor.ordinal) + place }
        }
        .onDisappear { selection.swipedTo = nil }
        .onScrollGeometryChange(for: Int.self) { number(in: $0) } action: { _, number in
            // Only a swipe picks the day. Picking one scrolls here by itself.
            if isSwiping, abs(number) <= Self.reach { shown = anchor.adding(days: number) }
        }
        .onChange(of: shown) {
            seen.insert(index)
            guard !isSwiping else { return }
            withAnimation(reduceMotion ? nil : .turning) { position.scrollTo(id: index) }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { _ in position.scrollTo(id: index) }
    }

    private func number(in geometry: ScrollGeometry) -> Int { Int(place(in: geometry).rounded()) }

    /// The same with the part of a page that a swipe has moved.
    private func place(in geometry: ScrollGeometry) -> Double {
        geometry.contentOffset.x / max(1, geometry.containerSize.width) - Double(Self.reach)
    }
}
#endif
