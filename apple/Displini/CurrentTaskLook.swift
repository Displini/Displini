import DispliniKit
import SwiftUI

/// How the card of what is going on now looks. All of them use the accent colour.
enum CurrentTaskLook: String, CaseIterable {
    case flow, lines, dots, fill, plain, ink

    var title: LocalizedStringKey {
        switch self {
        case .flow: "Flow"
        case .lines: "Lines"
        case .dots: "Dots"
        case .fill: "Fill"
        case .plain: "Plain"
        case .ink: "Ink"
        }
    }

    /// The scheme in which text can be read on the card.
    func textScheme(on color: RGB, page: ColorScheme) -> ColorScheme {
        switch self {
        case .flow, .lines, .dots, .plain: color.text == .black ? .light : .dark
        case .fill: page
        case .ink: page == .dark ? .light : .dark
        }
    }

    /// The card of `ink`: dark by day and light by night.
    static func ink(isDark: Bool) -> RGB { RGB(hex: isDark ? "15161A" : "E2E4E9") ?? .black }
}

extension EnvironmentValues {
    /// The look of the card that something stands on, for its time bar.
    @Entry var currentTaskLook = CurrentTaskLook.flow
}

/// How much of the time has passed, from the time bar to the card around it.
struct ElapsedFraction: PreferenceKey {
    static var defaultValue: Double? { nil }
    static func reduce(value: inout Double?, nextValue: () -> Double?) { value = value ?? nextValue() }
}

/// What the card of the current task is made of.
struct CurrentTaskSurface: View {
    let look: CurrentTaskLook
    let color: RGB
    let isNight: Bool
    /// `nil` when the card is too small for a time bar.
    let fraction: Double?
    let isStill: Bool

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: CardLayout.corner, style: .continuous) }

    var body: some View {
        // The second one is the accent colour itself, changed only as far as text needs it.
        let shades = color.flowShades
        Group {
            switch look {
            case .flow, .lines, .dots: MovingPattern(look: look, shades: shades, isStill: isStill)
            case .plain: shape.fill(Color(shades[1]))
            case .ink: shape.fill(Color(CurrentTaskLook.ink(isDark: !isNight)))
            case .fill: filling
            }
        }
        .accessibilityHidden(true)
    }

    private var filling: some View {
        let shades = color.fillShades(isNight: isNight)
        return Color(shades.left)
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Color(shades.passed).frame(width: space.size.width * (fraction ?? 1))
                }
            }
            .clipShape(shape)
            .animation(.filling, value: fraction)
    }
}

/// The accent colour in shades that move slowly: flowing into each other with film grain, or as lines or dots.
private struct MovingPattern: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPageShown) private var isPageShown
    @State private var isVisible = true
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    let look: CurrentTaskLook
    let shades: [RGB]
    let isStill: Bool

    /// Here the shapes look good.
    private static let firstTime = 148.0
    /// Shared, so the colour goes on where it was when the card is drawn again.
    private static let start = Date.now.addingTimeInterval(-firstTime)

    private var standsStill: Bool { isStill || reduceMotion }

    var body: some View {
        // It moves so slowly that more frames can't be seen. Out of sight it stands still.
        TimelineView(.animation(
            minimumInterval: 1 / 20, paused: standsStill || savesPower || !isPageShown || !isVisible
        )) { clock in
            RoundedRectangle(cornerRadius: CardLayout.corner, style: .continuous)
                .colorEffect(shader(time: standsStill ? Self.firstTime : clock.date.timeIntervalSince(Self.start)))
        }
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)
        ) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }

    private func shader(time: Double) -> Shader {
        switch look {
        case .lines:
            let front = Color(shades[1].mixed(with: shades[0], amount: 0.8))
            return ShaderLibrary.contourLines(.boundingRect, .color(Color(shades[1])), .color(front), .float(time))
        case .dots:
            let front = Color(shades[1].mixed(with: shades[0], amount: 0.55))
            return ShaderLibrary.printedDots(.boundingRect, .color(Color(shades[1])), .color(front), .float(time))
        default:
            let colors = shades.map { Color($0) }
            return ShaderLibrary.flow(
                .boundingRect, .color(colors[0]), .color(colors[1]), .color(colors[2]), .color(colors[3]), .float(time)
            )
        }
    }
}

/// Shows a small card in every look. Tapping one uses it right away.
struct CurrentTaskLookPicker: View {
    @AppStorage(Setting.currentTaskLook) private var selected = CurrentTaskLook.flow
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 130 : 88), spacing: 12)], spacing: 12
        ) {
            ForEach(CurrentTaskLook.allCases, id: \.self) { look in
                Button {
                    guard look != selected else { return }
                    Haptics.play(.selection)
                    selected = look
                } label: {
                    label(for: look)
                }
                .buttonStyle(.press)
                .accessibilityLabel(Text(look.title))
                .accessibilityAddTraits(look == selected ? .isSelected : [])
                .accessibilityIdentifier("look-\(look.rawValue)")
            }
        }
        .padding(.vertical, 4)
    }

    private func label(for look: CurrentTaskLook) -> some View {
        VStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                // Stands for the words on a card.
                Capsule().fill(.primary).frame(width: 44, height: 6)
                Capsule().fill(.lessImportant).frame(width: 28, height: 4)
                Spacer(minLength: 0)
                ElapsedLine(minutesLeft: 42, from: 0, to: 100)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .frame(height: 72)
            .flowBackground(isOn: true, example: look)
            .background {
                if look == selected {
                    RoundedRectangle(cornerRadius: CardLayout.corner + 3, style: .continuous)
                        .stroke(Color.brand, lineWidth: 2)
                        .padding(-3)
                }
            }
            Text(look.title)
                .font(.caption)
                .foregroundStyle(look == selected ? .primary : Color.muted)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}
