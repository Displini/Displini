#if os(iOS)
import SwiftUI

/// The calendar's views next to each other, in the order of the bar above them, so a swipe goes to the next one.
struct CalendarViews<Page: View>: View {
    @Binding var mode: CalendarMode
    @ViewBuilder let page: (CalendarMode) -> Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buildsAhead) private var buildsAhead
    @State private var position = ScrollPosition(idType: CalendarMode.self)
    @State private var isSwiping = false
    /// Set at the first swipe, when the views next to this one can't wait.
    @State private var hasMoved = false
    @State private var isHidden = false

    private var all: [CalendarMode] { CalendarMode.inOrder }
    private var shown: Int { place(of: mode) }
    private var isAhead: Bool { buildsAhead || hasMoved }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(all, id: \.self) { item in
                    // The others are empty, until they are next to the view on screen.
                    ZStack {
                        if item == mode || (isAhead && abs(place(of: item) - shown) == 1) { page(item) }
                    }
                    .frame(maxHeight: .infinity)
                    .containerRelativeFrame(.horizontal)
                    .accessibilityHidden(item != mode)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .opacity(isHidden ? 0 : 1)
        // Past the first or last view, a swipe must not open another tab.
        .keepsSwipesFromTabs()
        .onScrollPhaseChange { _, phase, context in
            isSwiping = phase == .interacting || phase == .decelerating
            if isSwiping { hasMoved = true }
            // Another view was picked while they still moved.
            if phase == .idle, number(in: context.geometry) != shown { position.scrollTo(id: mode) }
        }
        .onScrollGeometryChange(for: Int.self) { number(in: $0) } action: { _, number in
            // Only a swipe picks the view here. A tap already did, and turning the device must not.
            guard isSwiping, all.indices.contains(number), all[number] != mode else { return }
            Haptics.play(.selection)
            withAnimation(.move) { mode = all[number] }
        }
        .onChange(of: mode) { old, new in
            guard !isSwiping else { return }
            // Only a neighbor slides in. A view further away fades in.
            if isAhead, !reduceMotion, abs(place(of: new) - place(of: old)) == 1 {
                withAnimation(.move) { position.scrollTo(id: new) }
            } else {
                fade(to: new)
            }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { _ in position.scrollTo(id: mode) }
    }

    private func place(of mode: CalendarMode) -> Int { all.firstIndex(of: mode) ?? 0 }

    private func number(in geometry: ScrollGeometry) -> Int {
        Int((geometry.contentOffset.x / max(1, geometry.containerSize.width)).rounded())
    }

    private func fade(to mode: CalendarMode) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isHidden = true
            position.scrollTo(id: mode)
        }
        Task {
            // The view has to be drawn once before it can fade in.
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.move) { isHidden = false }
        }
    }
}
#endif
