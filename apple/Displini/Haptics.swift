#if os(iOS)
import UIKit
#endif

/// Small taps in the hand. They do nothing on a device without them, or when Settings turned them off.
///
/// Called at the moment something happens, because a view that closes, such as an editor, can't react to a change.
@MainActor
enum Haptics {
    enum Feedback {
        /// Moving to another tab, day or choice.
        case selection
        /// Opening something, or a small step such as logging water.
        case tap
        /// Something is done or saved.
        case success
        /// Something was deleted.
        case warning
    }

    static func play(_ feedback: Feedback) {
        #if os(iOS)
        guard UserDefaults.standard.bool(forKey: Setting.haptics) else { return }
        switch feedback {
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        case .tap: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        #endif
    }
}
