#if os(iOS)
import SwiftUI

extension View {
    /// For a row with swipe actions: a sideways swipe on it opens the actions instead of moving to the next tab.
    func keepsSwipesFromTabs() -> some View { gesture(TabSwipeBlock(onlyOnRows: false)) }

    /// The same for a list. A row that is swiped open doesn't get touches itself, but the list around it does.
    func keepsRowSwipesFromTabs() -> some View { gesture(TabSwipeBlock(onlyOnRows: true)) }
}

private struct TabSwipeBlock: UIGestureRecognizerRepresentable {
    let onlyOnRows: Bool

    func makeUIGestureRecognizer(context: Context) -> BlockingRecognizer {
        let recognizer = BlockingRecognizer()
        recognizer.onlyOnRows = onlyOnRows
        return recognizer
    }
}

/// Holds the tabs' scroll view still while a finger is on the row. It never recognizes anything itself.
private final class BlockingRecognizer: UIGestureRecognizer {
    var onlyOnRows = false
    private weak var tabs: UIScrollView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if onlyOnRows, !touches.contains(where: isOnRow) { return }
        var parent = view?.superview
        while let current = parent {
            if let scroll = current as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1 { tabs = scroll }
            parent = current.superview
        }
        tabs?.panGestureRecognizer.isEnabled = false
    }

    private func isOnRow(_ touch: UITouch) -> Bool {
        var current = touch.view
        while let view = current {
            if let list = view as? UICollectionView { return list.indexPathForItem(at: touch.location(in: list)) != nil }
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
    func keepsRowSwipesFromTabs() -> some View { self }
}
#endif
