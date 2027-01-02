import DispliniKit
import SwiftUI

/// The colour of buttons, rings and the timeline, picked in Settings.
///
/// Black text has to stay readable on each of these, because buttons use it. Someone can also pick a colour of
/// their own, see `AccentColors`.
enum Accent: String, CaseIterable {
    case blue, teal, green, yellow, orange, red, pink, purple

    var title: LocalizedStringKey {
        switch self {
        case .blue: "Blue"
        case .teal: "Teal"
        case .green: "Green"
        case .yellow: "Yellow"
        case .orange: "Orange"
        case .red: "Red"
        case .pink: "Pink"
        case .purple: "Purple"
        }
    }

    var color: Color { Color(hex: hexes.color) }
    /// Dark enough for small text on a light page, and for white text on top of it.
    var dark: Color { Color(hex: hexes.dark) }

    fileprivate var hexes: (color: String, dark: String) {
        switch self {
        case .blue: ("30C4FF", "006AA3")
        case .teal: ("2DD4BF", "187065")
        case .green: ("00CC7A", "007446")
        case .yellow: ("FFD400", "786400")
        case .orange: ("FF9234", "94551E")
        case .red: ("FF6B6B", "A64646")
        case .pink: ("FF7AC6", "994977")
        case .purple: ("B08CFF", "6F58A1")
        }
    }
}

/// The accent colour in each place it is used.
struct AccentColors {
    /// Buttons, rings and the timeline.
    let fill: Color
    /// Text and symbols on `fill`.
    let onFill: Color
    /// Text on a page or card.
    let text: Color
    /// Behind white text.
    let dark: Color
    /// The system's calendar, which uses one colour behind white text and for today's number.
    let calendar: Color
    /// The colour of `fill` by day and by night, for what is worked out from it.
    let light: RGB, night: RGB

    private static let nightCard = RGB(hex: "161719") ?? .black

    private static func calendar(_ dark: RGB) -> Color {
        Color(light: Color(dark), dark: Color(dark.adjusted(towards: .white, contrast: 4, on: nightCard)))
    }

    fileprivate static func night(_ custom: RGB) -> RGB {
        custom.adjusted(towards: .white, contrast: 2.2, on: nightCard)
    }

    init(_ accent: Accent) {
        (fill, onFill, dark) = (accent.color, .black, accent.dark)
        text = Color(light: accent.dark, dark: accent.color)
        calendar = Self.calendar(RGB(hex: accent.hexes.dark) ?? .black)
        light = RGB(hex: accent.hexes.color) ?? .black
        night = light
    }

    /// Any colour someone picks. It changes only where it could not be seen or read otherwise.
    init(custom: RGB) {
        let page = RGB(hex: "F7F7F9") ?? .white, nightCard = Self.nightCard
        // The empty part of a line or ring is a grey, so a colour that is almost one has to differ more.
        let light = custom.adjusted(towards: .black, contrast: custom.isGray ? 2.2 : 1.3, on: page)
        let night = Self.night(custom)
        let dark = custom.adjusted(towards: .black, contrast: 4.5, on: page)
        fill = Color(light: Color(light), dark: Color(night))
        onFill = Color(light: Color(light.text), dark: Color(night.text))
        // Also the colour of a switch, whose knob is white.
        let nightText = custom.adjusted(towards: .white, contrast: 4.5, on: nightCard)
            .adjusted(towards: .black, contrast: 1.4, on: .white)
        text = Color(light: Color(dark), dark: Color(nightText))
        self.dark = Color(dark)
        calendar = Self.calendar(dark)
        (self.light, self.night) = (light, night)
    }
}

private extension RGB {
    var isGray: Bool { max(red, green, blue) - min(red, green, blue) < 0.25 }
}

/// Holds the picked colour. Any view that uses `Color.brand` while it draws follows a change by itself.
@MainActor
@Observable
final class Theme {
    static let shared = Theme()

    /// The name of an `Accent`, or the six digits of someone's own colour.
    private(set) var choice = Accent.blue.rawValue
    private(set) var colors = AccentColors(.blue)

    /// The accent colour on a black background, for the watch.
    var nightHex: String {
        if let accent = Accent(rawValue: choice) { return accent.hexes.color }
        return AccentColors.night(RGB(hex: choice) ?? .white).hex
    }

    /// Set only for someone's own colour.
    var customHex: String? { Accent(rawValue: choice) == nil ? choice : nil }

    private init() { reload() }

    func pick(_ accent: Accent) { save(accent.rawValue) }
    func pick(customHex: String) { save(customHex) }

    private func save(_ new: String) {
        UserDefaults.standard.set(new, forKey: Setting.accent)
        reload()
    }

    /// Reads the setting again, after the settings were reset.
    func reload() {
        let saved = UserDefaults.standard.string(forKey: Setting.accent) ?? ""
        if let custom = RGB(hex: saved) {
            (choice, colors) = (saved, AccentColors(custom: custom))
        } else {
            let accent = Accent(rawValue: saved) ?? .blue
            (choice, colors) = (accent.rawValue, AccentColors(accent))
        }
    }
}

@MainActor
extension Color {
    /// The picked accent colour. Use it instead of `accentColor`, which is always the app's own blue.
    static var brand: Color { Theme.shared.colors.fill }
    /// Text and symbols on `brand`.
    static var onBrand: Color { Theme.shared.colors.onFill }
    /// The accent colour for text on a page or card.
    static var brandText: Color { Theme.shared.colors.text }
    /// For less important text. The system's own grey is only 3.4 to 1 on a white card.
    static var muted: Color { Color("Muted") }
    /// The accent colour behind white text.
    static var brandDark: Color { Theme.shared.colors.dark }
    /// The accent colour in the system's calendar.
    static var brandCalendar: Color { Theme.shared.colors.calendar }
}

extension Color {
    init(_ rgb: RGB) { self.init(red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

private extension Color {
    init(light: Color, dark: Color) {
        #if os(iOS)
        let (light, dark) = (UIColor(light), UIColor(dark))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
        #else
        let (light, dark) = (NSColor(light), NSColor(dark))
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
        #endif
    }
}

/// A filled button in the accent colour.
///
/// The system's own turns grey on a Mac when the window is not in front, which makes black text unreadable.
struct BrandButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(Color.brand, in: .rect(cornerRadius: 8, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .pressed(configuration.isPressed)
            // Easy to hit, although it looks lower.
            .padding(.vertical, 4)
            .contentShape(.rect)
            .padding(.vertical, -4)
    }
}

/// Any other button on a card: a thin line instead of a grey block.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { QuietButton(configuration: configuration) }
}

private struct QuietButton: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isEnabled ? .primary : Color.muted)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minHeight: 36)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isEnabled && (configuration.isPressed || isHovered) ? Color("Track") : Color("Card"))
                    .strokeBorder(Color("Track"))
            }
            .pressed(configuration.isPressed, opacity: 1)
            // Easy to hit, although it looks lower.
            .padding(.vertical, 4)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .padding(.vertical, -4)
            .animation(.feedback, value: isHovered)
    }
}

/// For buttons with a look of their own. They give way a little under a finger.
struct PressButtonStyle: ButtonStyle {
    var scale = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressed(configuration.isPressed, scale: scale)
    }
}

private struct Pressed: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPressed: Bool
    let scale: Double
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .opacity(isPressed ? opacity : 1)
            .scaleEffect(isPressed && !reduceMotion ? scale : 1)
            .animation(.feedback, value: isPressed)
    }
}

extension View {
    /// How a button gives way under a finger.
    func pressed(_ isPressed: Bool, scale: Double = 0.97, opacity: Double = 0.7) -> some View {
        modifier(Pressed(isPressed: isPressed, scale: scale, opacity: opacity))
    }
}

/// All springs, so that a second tap halfway picks up where the first one was.
extension Animation {
    /// For what someone just did.
    static var feedback: Animation { .snappy(duration: 0.22) }
    /// For moving to another day, page or view.
    static var move: Animation { .smooth(duration: 0.3) }
    /// For the row of days and the days themselves, which move over a larger distance.
    static var turning: Animation { .smooth(duration: 0.5) }
    /// For numbers that change.
    static var rolling: Animation { .snappy(duration: 0.2) }
    /// For rings and bars that fill up.
    static var filling: Animation { .smooth(duration: 0.7) }
}

extension View {
    /// Stops the app's own animations for someone who turned on Reduce Motion. A sheet doesn't get this from the
    /// screen below it, so it is part of `pageLook`.
    func calmsMotion() -> some View { modifier(CalmMotion()) }

    /// Makes the digits that change roll to their new value instead of jumping.
    func rolls(_ value: some Equatable & BinaryInteger, countsDown: Bool = false) -> some View {
        monospacedDigit()
            .contentTransition(countsDown ? .numericText(countsDown: true) : .numericText(value: Double(value)))
            .animation(.rolling, value: value)
    }
}

private struct CalmMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transaction {
            guard reduceMotion else { return }
            $0.animation = nil
            // Without this, `animation(_:value:)` further down would bring one back.
            $0.disablesAnimations = true
        }
    }
}

extension ButtonStyle where Self == PressButtonStyle {
    static var press: PressButtonStyle { PressButtonStyle() }
    /// Something large needs less of it.
    static var pressCard: PressButtonStyle { PressButtonStyle(scale: 0.98) }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var quiet: QuietButtonStyle { QuietButtonStyle() }
}

extension ButtonStyle where Self == BrandButtonStyle {
    static var brand: BrandButtonStyle { BrandButtonStyle() }
}
