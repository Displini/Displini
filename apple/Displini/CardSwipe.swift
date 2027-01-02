import DispliniKit
import SwiftUI

extension View {
    /// Shows Edit and Delete when a task's card is swiped to the left.
    @ViewBuilder
    func swipesToEdit(
        _ task: PlannerTask, isOn: Bool, onEdit: @escaping () -> Void, onDelete: @escaping () -> Void
    ) -> some View {
        #if os(iOS)
        if isOn {
            modifier(CardSwipe(id: task.id, title: task.title, onEdit: onEdit, onDelete: onDelete))
        } else {
            self
        }
        #else
        // A Mac has the pencil and the menu instead.
        self
        #endif
    }

    /// Shows Edit when the card of a tracker, such as medication, is swiped to the left. It opens the tracker, which is
    /// also where things are deleted.
    func swipesToOpen(_ item: TrackerItem) -> some View { modifier(TrackerSwipe(item: item)) }
}

/// Whether a card is swiped away from its place. It then carries its own surface along.
struct SwipedCard: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// The surface of a card on the timeline, for as long as the card is in its place.
    func restingCardBackground(isOn: Bool = true) -> some View {
        backgroundPreferenceValue(SwipedCard.self) { isSwiped in
            if isOn, !isSwiped { Color.clear.cardBackground() }
        }
    }
}

private struct TrackerSwipe: ViewModifier {
    @Environment(\.isInScrollingRow) private var isInScrollingRow
    let item: TrackerItem
    @State private var opensFeature = false

    func body(content: Content) -> some View {
        #if os(iOS)
        // When not all cards fit, a swipe goes to the next one. The card has a pencil then.
        if isInScrollingRow {
            content
        } else {
            content
                .modifier(CardSwipe(id: item.id, title: item.title, onEdit: { opensFeature = true }, onDelete: nil))
                .sheet(isPresented: $opensFeature) { FeatureSheet(feature: item.feature).leavesCard() }
        }
        #else
        content
        #endif
    }
}

#if os(iOS)
private struct CardSwipe: ViewModifier {
    /// The buttons, the space between them, and the space to the text and to the card's edge.
    private var openWidth: Double { onDelete == nil ? 48 + 8 * 2 : 48 * 2 + 8 * 3 }

    @Environment(TaskDrag.self) private var drag
    @Environment(\.isSideBySide) private var isSideBySide
    let id: AnyHashable
    let title: String
    let onEdit: () -> Void
    /// Nil when it can't be deleted from here.
    let onDelete: (() -> Void)?
    @State private var offset = 0.0
    /// Where the card was when the finger came down.
    @State private var origin = 0.0
    /// Stays on until a closing card is back in its place.
    @State private var isMoved = false

    private var isOpen: Bool { drag.openCard == id }

    func body(content: Content) -> some View {
        content
            .overlay {
                // A tap on an open card closes it. It must not mark the task as done.
                if isOpen {
                    Color.clear.contentShape(.rect).onTapGesture { drag.openCard = nil }.accessibilityHidden(true)
                }
            }
            // The whole card slides over the buttons and the times, like a row in a list.
            .background { if isMoved { Color.clear.cardBackground() } }
            .offset(x: offset)
            .background { if isMoved { buttons.frame(maxWidth: .infinity, alignment: .trailing) } }
            // Next to another card it stays in its own place, where it covers nothing and a tap still reaches it.
            .clipShape(OwnPlace(isOn: isMoved && isSideBySide))
            .preference(key: SwipedCard.self, value: isMoved)
            .gesture(SidewaysPan(isOpen: isOpen, onStart: { origin = offset }, onMove: move, onEnd: end))
            .onChange(of: isOpen) { if !isOpen { settle(at: 0) } }
            .onDisappear { if isOpen { drag.openCard = nil } }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            button("Edit \(title)", symbol: "pencil", color: .onBrand, fill: .brand, action: onEdit)
            if let onDelete {
                button("Delete \(title)", symbol: "trash", color: .red, fill: Color("Card"), action: onDelete)
            }
        }
        .frame(maxHeight: 48)
        .padding(.horizontal, 8)
    }

    private func button(
        _ label: LocalizedStringKey, symbol: String, color: Color, fill: Color, action: @escaping () -> Void
    ) -> some View {
        Button {
            drag.openCard = nil
            action()
        } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 48)
                .frame(maxHeight: .infinity)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill).strokeBorder(Color("Track"))
                }
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }

    private func move(_ distance: Double) {
        guard !drag.isActive else { return }
        let width = max(0, -(origin + distance))
        if width > 0 { isMoved = true }
        // Pulls back a little once the buttons are out.
        offset = -(min(width, openWidth) + max(0, width - openWidth) * 0.2)
    }

    private func end(_ velocity: Double) {
        let opens = offset + velocity * 0.15 < -openWidth / 2
        if opens, !isOpen {
            Haptics.play(.selection)
            drag.openCard = id
        } else if !opens, isOpen {
            drag.openCard = nil
        }
        settle(at: opens ? -openWidth : 0, velocity: velocity)
    }

    /// Goes on at the speed of the finger.
    private func settle(at target: Double, velocity: Double = 0) {
        let distance = target - offset
        // A spring counts its speed in distances per second.
        let speed = abs(distance) < 1 ? 0 : min(max(velocity / distance, -10), 20)
        withAnimation(.interpolatingSpring(duration: 0.3, bounce: 0, initialVelocity: speed)) {
            offset = target
        } completion: {
            if offset == 0 { isMoved = false }
        }
    }
}

/// The place of a card, or anything around it too. One shape for both, so the card isn't built again when it moves.
private struct OwnPlace: Shape {
    let isOn: Bool

    func path(in rect: CGRect) -> Path {
        isOn
            ? Path(roundedRect: rect, cornerRadius: CardLayout.corner, style: .continuous)
            : Path(rect.insetBy(dx: -400, dy: -400))
    }
}

/// A pan that only starts to the left, or either way on an open card. Scrolling and the swipe between days wait for it.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let isOpen: Bool
    let onStart: () -> Void
    let onMove: (Double) -> Void
    /// Gets the speed in points per second.
    let onEnd: (Double) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.isOpen = isOpen
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isOpen = isOpen
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began:
            onStart()
            onMove(pan.translation(in: pan.view).x)
        case .changed: onMove(pan.translation(in: pan.view).x)
        case .ended: onEnd(pan.velocity(in: pan.view).x)
        case .cancelled, .failed: onEnd(0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isOpen = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y) && (isOpen || speed.x < 0)
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}
#endif
