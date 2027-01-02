import DispliniKit
import SwiftUI

extension EnvironmentValues {
    /// Whether something stands on the flowing colour.
    @Entry var isOnFlow = false
    /// Whether the tab that something is on is the one on screen.
    @Entry var isPageShown = true
    /// Light or dark as on the page, when something stands on the flowing colour or on the black welcome screen.
    @Entry var pageColorScheme: ColorScheme?
}

/// Like `Color.muted`, but it can also be read on the flowing colour.
struct LessImportantStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        guard environment.isOnFlow else { return Color("Muted") }
        return environment.colorScheme == .dark ? .white.opacity(0.8) : .black.opacity(0.8)
    }
}

extension ShapeStyle where Self == LessImportantStyle {
    static var lessImportant: LessImportantStyle { LessImportantStyle() }
}

extension View {
    /// Makes what is going on now stand out, with the accent colour flowing slowly behind it.
    func flowBackground(isOn: Bool) -> some View { modifier(FlowBackground(isOn: isOn)) }

    /// For a sheet that a card opens, which would otherwise look as if it stands on that card.
    func leavesCard() -> some View { modifier(LeavesCard()) }
}

private struct LeavesCard: ViewModifier {
    @Environment(\.pageColorScheme) private var pageColorScheme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .environment(\.isOnFlow, false)
            .environment(\.hasQuietIcons, false)
            .environment(\.colorScheme, pageColorScheme ?? colorScheme)
    }
}

private struct FlowBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isOn: Bool

    func body(content: Content) -> some View {
        let color = colorScheme == .dark ? Theme.shared.colors.night : Theme.shared.colors.light
        content
            .environment(\.isOnFlow, isOn)
            .environment(\.pageColorScheme, isOn ? colorScheme : nil)
            // Text becomes black or white, whichever can be read on the colour.
            .environment(\.colorScheme, isOn ? (color.text == .black ? .light : .dark) : colorScheme)
            .background {
                if isOn { Flow(shades: color.flowShades).transition(.opacity) }
            }
    }
}

/// The accent colour in four shades that flow into each other, with film grain.
private struct Flow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPageShown) private var isPageShown
    @State private var isVisible = true
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    let shades: [RGB]

    /// Shared, so the colour goes on where it was when the card is drawn again. It starts where the shapes look good.
    private static let start = Date.now.addingTimeInterval(-148)

    var body: some View {
        let colors = shades.map { Color($0) }
        // It moves so slowly that more frames can't be seen. Out of sight it stands still.
        TimelineView(.animation(
            minimumInterval: 1 / 20, paused: reduceMotion || savesPower || !isPageShown || !isVisible
        )) { clock in
            let time = reduceMotion ? 148 : clock.date.timeIntervalSince(Self.start)
            RoundedRectangle(cornerRadius: CardLayout.corner, style: .continuous)
                .colorEffect(ShaderLibrary.flow(
                    .boundingRect, .color(colors[0]), .color(colors[1]), .color(colors[2]), .color(colors[3]),
                    .float(time)
                ))
        }
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)
        ) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .accessibilityHidden(true)
    }
}

/// How much of the time of what is going on now has passed.
struct ElapsedLine: View {
    let fraction: Double

    init(minutesLeft: Int, from start: Int, to end: Int) {
        fraction = end > start ? min(1, max(0, 1 - Double(minutesLeft) / Double(end - start))) : 0
    }

    var body: some View {
        Capsule()
            .fill(.primary.opacity(0.16))
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule().fill(.primary).frame(width: max(6, space.size.width * fraction))
                }
            }
            .frame(height: 6)
            .animation(.filling, value: fraction)
            // The time that is left is in the text already.
            .accessibilityHidden(true)
    }
}
