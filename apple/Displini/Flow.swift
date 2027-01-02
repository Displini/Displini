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
    /// Makes what is going on now stand out, in the look picked in Settings. At first
    /// that is the accent colour flowing slowly behind it.
    func flowBackground(isOn: Bool, example: CurrentTaskLook? = nil) -> some View {
        modifier(FlowBackground(isOn: isOn, example: example))
    }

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
    @AppStorage(Setting.currentTaskLook) private var chosen = CurrentTaskLook.flow
    @Environment(\.colorScheme) private var colorScheme
    let isOn: Bool
    /// Set only for an example in Settings, which stands still.
    let example: CurrentTaskLook?

    func body(content: Content) -> some View {
        let look = example ?? chosen
        let isNight = colorScheme == .dark
        let color = isNight ? Theme.shared.colors.night : Theme.shared.colors.light
        content
            .environment(\.isOnFlow, isOn)
            .environment(\.currentTaskLook, look)
            .environment(\.pageColorScheme, isOn ? colorScheme : nil)
            // Text becomes black or white, whichever can be read on the colour.
            .environment(\.colorScheme, isOn ? look.textScheme(on: color, page: colorScheme) : colorScheme)
            .backgroundPreferenceValue(ElapsedFraction.self) { fraction in
                if isOn {
                    CurrentTaskSurface(
                        look: look, color: color, isNight: isNight, fraction: fraction, isStill: example != nil
                    )
                    .transition(.opacity)
                }
            }
    }
}

/// How much of the time of what is going on now has passed.
struct ElapsedLine: View {
    @Environment(\.currentTaskLook) private var look
    @Environment(\.colorScheme) private var colorScheme
    let fraction: Double

    init(minutesLeft: Int, from start: Int, to end: Int) {
        fraction = end > start ? min(1, max(0, 1 - Double(minutesLeft) / Double(end - start))) : 0
    }

    var body: some View {
        Capsule()
            .fill(.primary.opacity(0.16))
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule().fill(fill).frame(width: max(6, space.size.width * fraction))
                }
            }
            .frame(height: 6)
            .animation(.filling, value: fraction)
            // The card itself fills up then. The line keeps its room, so every look is as tall.
            .opacity(look == .fill ? 0 : 1)
            .preference(key: ElapsedFraction.self, value: fraction)
            // The time that is left is in the text already.
            .accessibilityHidden(true)
    }

    private var fill: Color {
        guard look == .ink else { return .primary }
        let isNight = colorScheme == .dark
        let color = isNight ? Theme.shared.colors.night : Theme.shared.colors.light
        return Color(color.adjusted(
            towards: isNight ? .white : .black, contrast: 3.5, on: CurrentTaskLook.ink(isDark: isNight)
        ))
    }
}
