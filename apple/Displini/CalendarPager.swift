#if os(iOS)
import DispliniKit
import SwiftUI

/// The pages of the calendar next to each other, so a swipe goes to the next or previous day, week or month.
struct CalendarPager<Page: View>: View {
    @Environment(\.calendar) private var calendar
    @Binding var selection: DayKey
    let step: CalendarStep
    /// Gets the selected day for the page that has it, and otherwise the day that a swipe to it would select.
    @ViewBuilder let page: (DayKey) -> Page

    /// The day the pages are built around, and how often that was done.
    @State private var build: Build
    /// The number of the page on screen, counted from the one with that day.
    @State private var shown = 0
    @State private var isHidden = false

    private struct Build: Hashable {
        let anchor: DayKey
        var number = 0
    }

    init(selection: Binding<DayKey>, step: CalendarStep, @ViewBuilder page: @escaping (DayKey) -> Page) {
        _selection = selection
        self.step = step
        self.page = page
        _build = State(initialValue: Build(anchor: selection.wrappedValue))
    }

    private var selectedPage: Int? { step.pages(from: build.anchor, to: selection, calendar: calendar) }

    var body: some View {
        CalendarPages(shown: $shown, onEnd: jumpToSelection) { number in
            page(number == selectedPage ? selection : step.moving(build.anchor, by: number))
        }
        .id(build)
        .opacity(isHidden ? 0 : 1)
        .onChange(of: shown) {
            if selectedPage != shown { selection = step.moving(build.anchor, by: shown) }
        }
        .onChange(of: selection) {
            let picked = selectedPage
            guard picked != shown else { return }
            // Only a neighbor slides in. A page further away fades in.
            if let picked, abs(picked - shown) == 1, abs(picked) < CalendarPages<Page>.reach {
                shown = picked
            } else {
                jumpToSelection()
            }
        }
    }

    /// Builds the pages again around the picked day. Nothing may slide, or the old and the new page are seen together.
    private func jumpToSelection() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isHidden = true
            build = Build(anchor: selection, number: build.number + 1)
            shown = 0
        }
        Task {
            // The new page has to be drawn once before it can fade in.
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.move) { isHidden = false }
        }
    }
}

/// Works like the days on To Do. See `DayPager`.
private struct CalendarPages<Page: View>: View {
    static var reach: Int { 60 }

    @Binding var shown: Int
    /// Called after a swipe to the last page there is.
    let onEnd: () -> Void
    let page: (Int) -> Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.buildsAhead) private var buildsAhead
    @State private var position = ScrollPosition(id: 0)
    @State private var isSwiping = false
    /// Set at the first swipe, when the pages next to this one can't wait.
    @State private var hasMoved = false

    init(shown: Binding<Int>, onEnd: @escaping () -> Void, @ViewBuilder page: @escaping (Int) -> Page) {
        _shown = shown
        self.onEnd = onEnd
        self.page = page
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(-Self.reach...Self.reach, id: \.self) { number in
                    // The others are empty, until they are next to the page on screen.
                    ZStack {
                        if number == shown || (abs(number - shown) <= 1 && (buildsAhead || hasMoved)) { page(number) }
                    }
                    .frame(maxHeight: .infinity)
                    .containerRelativeFrame(.horizontal)
                    .accessibilityHidden(number != shown)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .onScrollPhaseChange { _, phase, context in
            isSwiping = phase == .interacting || phase == .decelerating
            if isSwiping { hasMoved = true }
            guard phase == .idle else { return }
            // Another page was picked while the pages still moved.
            if number(in: context.geometry) != shown {
                position.scrollTo(id: shown)
            } else if abs(shown) == Self.reach {
                onEnd()
            }
        }
        .onScrollGeometryChange(for: Int.self) { number(in: $0) } action: { _, number in
            // Only a swipe picks the page. Picking one scrolls here by itself.
            if isSwiping, abs(number) <= Self.reach { shown = number }
        }
        .onChange(of: shown) {
            guard !isSwiping else { return }
            withAnimation(reduceMotion ? nil : .turning) { position.scrollTo(id: shown) }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { _ in position.scrollTo(id: shown) }
    }

    private func number(in geometry: ScrollGeometry) -> Int {
        Int((geometry.contentOffset.x / max(1, geometry.containerSize.width)).rounded()) - Self.reach
    }
}
#endif
