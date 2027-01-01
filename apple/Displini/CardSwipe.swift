import DispliniKit
import SwiftUI

extension View {
    /// Shows Edit and Delete when a task's card is swiped to the left.
    @ViewBuilder
    func swipesToEdit(
        _ task: PlannerTask, isOn: Bool, onEdit: @escaping () -> Void, onDelete: @escaping () -> Void
    ) -> some View {
        #if os(iOS)
        if isOn { modifier(CardSwipe(task: task, onEdit: onEdit, onDelete: onDelete)) } else { self }
        #else
        // A Mac has the pencil and the menu instead.
        self
        #endif
    }
}

#if os(iOS)
private struct CardSwipe: ViewModifier {
    /// Two buttons, the space between them, and the space to the text and to the card's edge.
    private static let openWidth = 48.0 * 2 + 8 * 3

    @Environment(TaskDrag.self) private var drag
    let task: PlannerTask
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var offset = 0.0
    /// Where the card was when the finger came down.
    @State private var origin = 0.0

    private var isOpen: Bool { drag.openCard == task.id }

    func body(content: Content) -> some View {
        content
            .overlay {
                // A tap on an open card closes it. It must not mark the task as done.
                if isOpen {
                    Color.clear.contentShape(.rect).onTapGesture { drag.openCard = nil }.accessibilityHidden(true)
                }
            }
            .offset(x: offset)
            .background {
                if offset != 0 {
                    buttons
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .opacity(min(1, abs(offset) / Self.openWidth))
                }
            }
            // Slides away under the card's edge, not over the times.
            .clipped()
            .gesture(SidewaysPan(isOpen: isOpen, onStart: { origin = offset }, onMove: move, onEnd: end))
            .onChange(of: isOpen) { if !isOpen { settle(at: 0) } }
            .onDisappear { if isOpen { drag.openCard = nil } }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            button("Edit \(task.title)", symbol: "pencil", color: .onBrand, fill: .brand, action: onEdit)
            button("Delete \(task.title)", symbol: "trash", color: .red, fill: Color("Card"), action: onDelete)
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
        // Pulls back a little once both buttons are out.
        offset = -(min(width, Self.openWidth) + max(0, width - Self.openWidth) * 0.2)
    }

    private func end(_ velocity: Double) {
        let opens = offset + velocity * 0.15 < -Self.openWidth / 2
        if opens, !isOpen {
            Haptics.play(.selection)
            drag.openCard = task.id
        } else if !opens, isOpen {
            drag.openCard = nil
        }
        settle(at: opens ? -Self.openWidth : 0, velocity: velocity)
    }

    /// Goes on at the speed of the finger.
    private func settle(at target: Double, velocity: Double = 0) {
        let distance = target - offset
        // A spring counts its speed in distances per second.
        let speed = abs(distance) < 1 ? 0 : min(max(velocity / distance, -10), 20)
        withAnimation(.interpolatingSpring(duration: 0.3, bounce: 0, initialVelocity: speed)) { offset = target }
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
