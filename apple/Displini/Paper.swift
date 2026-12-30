import SwiftUI

/// The background of every page: paper in a hint of the accent color, with film grain.
///
/// It is drawn once and then stays as it is, so scrolling over it and swiping between pages cost nothing extra.
struct Paper: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    /// Makes the paper of a bar continue that of the page behind it. Only the height counts: following a swipe
    /// sideways would draw the paper again for each frame.
    @State private var top = 0.0

    var body: some View {
        Rectangle()
            .fill(Color.paper)
            .colorEffect(
                ShaderLibrary.paper(.float(top), .float(colorScheme == .dark ? 1 : 0)),
                // Someone who asks for more contrast gets a plain page.
                isEnabled: contrast == .standard
            )
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).minY.rounded() } action: { top = $0 }
            .accessibilityHidden(true)
    }
}

/// Water that stands as high as the goal is reached.
///
/// It moves when it comes on screen and after each drink, and then comes to rest, which also saves the battery.
struct WaterSurface: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let amount: Int
    let goal: Int
    @State private var level = 0.0
    @State private var start = Date.distantPast
    @State private var isMoving = false

    private static let duration = 8.0

    private var fraction: Double { goal > 0 ? min(1, max(0, Double(amount) / Double(goal))) : 0 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { clock in
            WaterLevel(level: level, time: Self.time(after: clock.date.timeIntervalSince(start)))
        }
        .accessibilityHidden(true)
        .task(id: fraction) {
            guard !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled else {
                level = fraction
                return
            }
            start = .now
            isMoving = true
            withAnimation(.filling) { level = fraction }
            guard (try? await Task.sleep(for: .seconds(Self.duration))) != nil else { return }
            isMoving = false
        }
    }

    /// Runs slower and slower, and stands still at the end.
    private static func time(after seconds: Double) -> Double {
        let left = 1 - min(1, max(0, seconds / duration))
        return duration / 2 * (1 - left * left)
    }
}

/// Its own view, because only then the level moves smoothly.
private struct WaterLevel: View, Animatable {
    var level: Double
    let time: Double

    nonisolated var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Rectangle()
            .fill(Color("Card"))
            .colorEffect(ShaderLibrary.water(.boundingRect, .color(.brand), .float(level), .float(time)))
    }
}
