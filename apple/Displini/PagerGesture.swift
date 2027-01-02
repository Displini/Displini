#if os(iOS)
import SwiftUI

extension View {
    /// For a row with swipe actions: a sideways swipe on it opens the actions instead of moving to the next tab.
    func keepsSwipesFromTabs() -> some View { gesture(TabSwipeBlock(onlyWithOpenRow: false)) }

    /// For the list around such rows. A row that is swiped open doesn't get touches itself, so the list keeps the
    /// swipe that closes it.
    func keepsOpenRowsFromTabs() -> some View { gesture(TabSwipeBlock(onlyWithOpenRow: true)) }
}

private struct TabSwipeBlock: UIGestureRecognizerRepresentable {
    let onlyWithOpenRow: Bool

    func makeUIGestureRecognizer(context: Context) -> BlockingRecognizer {
        let recognizer = BlockingRecognizer()
        recognizer.onlyWithOpenRow = onlyWithOpenRow
        return recognizer
    }
}

/// Holds the tabs' scroll view still while a finger is on the row. It never recognizes anything itself.
private final class BlockingRecognizer: UIGestureRecognizer {
    var onlyWithOpenRow = false
    private weak var tabs: UIScrollView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if onlyWithOpenRow, !touches.contains(where: hasOpenRow) { return }
        var parent = view?.superview
        while let current = parent {
            if let scroll = current as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1 { tabs = scroll }
            parent = current.superview
        }
        tabs?.panGestureRecognizer.isEnabled = false
    }

    private func hasOpenRow(_ touch: UITouch) -> Bool {
        var current = touch.view
        while let view = current {
            if let list = view as? UICollectionView {
                return list.visibleCells.contains { $0.configurationState.isSwiped }
            }
            current = view.superview
        }
        return false
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    override func reset() {
        super.reset()
        tabs?.panGestureRecognizer.isEnabled = true
        tabs = nil
    }
}
#else
import SwiftUI

extension View {
    func keepsSwipesFromTabs() -> some View { self }
    func keepsOpenRowsFromTabs() -> some View { self }
}
#endif
