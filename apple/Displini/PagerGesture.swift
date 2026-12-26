#if os(iOS)
import SwiftUI

extension View {
    /// For a row with swipe actions: a sideways swipe on it opens the actions instead of moving to the next tab.
    func keepsSwipesFromTabs() -> some View { gesture(TabSwipeBlock()) }
}

private struct TabSwipeBlock: UIGestureRecognizerRepresentable {
    func makeUIGestureRecognizer(context: Context) -> BlockingRecognizer { BlockingRecognizer() }
}

/// Holds the tabs' scroll view still while a finger is on the row. It never recognizes anything itself.
private final class BlockingRecognizer: UIGestureRecognizer {
    private weak var tabs: UIScrollView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        var parent = view?.superview
        while let current = parent {
            if let scroll = current as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1 { tabs = scroll }
            parent = current.superview
        }
        tabs?.panGestureRecognizer.isEnabled = false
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
}
#endif
