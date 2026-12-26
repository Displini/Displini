import SwiftUI

/// The colour of buttons, rings and the timeline, picked in Settings.
///
/// Black text has to stay readable on each of them, because buttons use it.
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

    /// A neighbouring colour for the end of a gradient. Black text stays readable on it too.
    var end: Color {
        switch self {
        case .blue: Color(hex: "5B8CFF")
        case .teal: Color(hex: "30C4FF")
        case .green: Color(hex: "2DD4BF")
        case .yellow: Color(hex: "FFAA2B")
        case .orange: Color(hex: "FF6B6B")
        case .red: Color(hex: "FF7AC6")
        case .pink: Color(hex: "B08CFF")
        case .purple: Color(hex: "7C8CFF")
        }
    }

    private var hexes: (color: String, dark: String) {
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

/// Holds the picked colour. Any view that uses `Color.brand` while it draws follows a change by itself.
@MainActor
@Observable
final class Theme {
    static let shared = Theme()

    var accent = Accent.blue {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: Setting.accent) }
    }

    private init() { reload() }

    /// Reads the setting again, after the settings were reset.
    func reload() {
        let saved = Accent(rawValue: UserDefaults.standard.string(forKey: Setting.accent) ?? "") ?? .blue
        if saved != accent { accent = saved }
    }
}

@MainActor
extension Color {
    /// The picked accent colour. Use it instead of `accentColor`, which is always the app's own blue.
    static var brand: Color { Theme.shared.accent.color }
    /// The accent colour for text on a page or card.
    static var brandText: Color {
        let accent = Theme.shared.accent
        return Color(light: accent.dark, dark: accent.color)
    }
    /// The accent colour for filled things, such as buttons and the selected day.
    static var brandGradient: LinearGradient {
        let accent = Theme.shared.accent
        return LinearGradient(colors: [accent.color, accent.end], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// The accent colour behind white text.
    static var brandDark: Color { Theme.shared.accent.dark }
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(.black)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.brandGradient, in: .capsule)
            .shadow(color: .brand.opacity(0.35), radius: 8, y: 4)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
            .contentShape(.capsule)
    }
}

extension ButtonStyle where Self == BrandButtonStyle {
    static var brand: BrandButtonStyle { BrandButtonStyle() }
}
