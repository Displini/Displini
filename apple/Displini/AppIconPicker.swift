import SwiftUI

/// The icons in the asset catalog: "Icon-…" to show in the app, and on iPhone and iPad "AppIcon-…" for the Home Screen.
enum AppIcon: String, CaseIterable {
    case black = "Black"
    case white = "White"
    case blue = "Blue"
    case gradient = "Gradient"
    case neon = "Neon"
    case purple = "Purple"
    case sunset = "Sunset"
    case forest = "Forest"

    var title: LocalizedStringKey { LocalizedStringKey(rawValue) }
    var imageName: String { "Icon-\(rawValue)" }

    #if os(iOS)
    /// The black icon is the app's own, which has no name.
    private var alternateName: String? { self == .black ? nil : "AppIcon-\(rawValue)" }

    @MainActor
    static var current: AppIcon {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.alternateName == name } ?? .black
    }

    @MainActor
    func use() async throws {
        try await UIApplication.shared.setAlternateIconName(alternateName)
    }
    #else
    private static let key = "appIcon"

    @MainActor
    static var current: AppIcon {
        AppIcon(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .black
    }

    @MainActor
    func use() async throws {
        UserDefaults.standard.set(rawValue, forKey: Self.key)
        Self.showInDock()
    }

    /// A Mac app can only change its icon while it is open, so this runs at each start.
    @MainActor
    static func showInDock() {
        NSApplication.shared.applicationIconImage = current == .black ? nil : NSImage(named: current.imageName)
    }
    #endif
}

/// Shows all icons. Tapping one uses it right away.
struct AppIconPicker: View {
    @Environment(\.dynamicTypeSize) private var size
    @State private var selected = AppIcon.current
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 120 : 68), spacing: 8)], spacing: 12) {
                ForEach(AppIcon.allCases, id: \.self) { icon in
                    Button { pick(icon) } label: { label(for: icon) }
                        .buttonStyle(.press)
                        .accessibilityLabel(Text(icon.title))
                        .accessibilityAddTraits(icon == selected ? .isSelected : [])
                        .accessibilityIdentifier("icon-\(icon.rawValue)")
                }
            }
            if failed {
                Text("The icon could not be changed. Please try again.").font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .padding(.vertical, 4)
    }

    private func label(for icon: AppIcon) -> some View {
        VStack(spacing: 4) {
            Image(icon.imageName)
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .background {
                    if icon == selected { RoundedRectangle(cornerRadius: 16).stroke(Color.brand, lineWidth: 2) }
                }
            Text(icon.title)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .foregroundStyle(icon == selected ? .primary : Color.muted)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func pick(_ icon: AppIcon) {
        guard icon != selected else { return }
        Haptics.play(.selection)
        let previous = selected
        selected = icon
        Task {
            do {
                try await icon.use()
                failed = false
            } catch {
                selected = previous
                failed = true
            }
        }
    }
}
