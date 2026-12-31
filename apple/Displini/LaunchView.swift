import QuartzCore
import SwiftUI

extension EnvironmentValues {
    /// Whether the logo is still on top.
    @Entry var isCoveredByLogo = false
}

/// Shows the logo and the waving dots while the app opens, and then what is below it.
struct LaunchCover<Content: View>: View {
    @ViewBuilder let content: Content
    /// False until the dots are on screen.
    @State private var isOpen = LaunchState.isDone
    @State private var isCovered = !LaunchState.isDone

    var body: some View {
        ZStack {
            if isOpen { content.accessibilityHidden(isCovered).environment(\.isCoveredByLogo, isCovered) }
            if isCovered {
                LaunchView()
                    // A quick tap while the logo fades is meant for the page below it.
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .task {
            guard isCovered else { return }
            let clock = ContinuousClock()
            let start = clock.now
            try? await Task.sleep(for: .seconds(0.15))
            // The first page is built under the cover. That keeps the app busy for a while, but the dots go on.
            isOpen = true
            try? await Task.sleep(for: .seconds(0.2))
            // At least once through the wave.
            try? await clock.sleep(until: start + .seconds(1.3))
            withAnimation(.move) { isCovered = false }
            LaunchState.isDone = true
        }
    }
}

/// A Mac can open more windows. Only the first one shows the logo.
@MainActor
private enum LaunchState {
    static var isDone = false
}

private struct LaunchView: View {
    @AppStorage(Setting.appearance) private var appearance = Appearance.system

    var body: some View {
        VStack(spacing: 32) {
            Image(AppIcon.current.imageName)
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            WaveDots()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Page"))
        .ignoresSafeArea()
        .preferredColorScheme(appearance.colorScheme)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening Displini")
    }
}

/// Five dots in the accent color that move up and down like a sine wave.
struct WaveDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        DotLayers(color: Color.brand.resolve(in: environment).cgColor, isMoving: !reduceMotion)
            .frame(width: WaveView.size.width, height: WaveView.size.height)
    }

    private var environment: EnvironmentValues {
        var values = EnvironmentValues()
        values.colorScheme = colorScheme
        return values
    }
}

#if os(iOS)
private typealias PlatformView = UIView
#else
private typealias PlatformView = NSView
#endif

/// Core Animation moves these dots outside the app, so they don't stop while the app is busy building its first page.
private final class WaveView: PlatformView {
    private static let count = 5
    private static let dot = 12.0
    private static let spacing = 8.0
    private static let height = 9.0
    private static let secondsPerWave = 1.2
    static let size = CGSize(width: Double(count) * dot + Double(count - 1) * spacing, height: dot + height * 2)

    private let dots = (0..<WaveView.count).map { _ in CALayer() }

    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        #if os(macOS)
        wantsLayer = true
        let parent = layer
        #else
        let parent: CALayer? = layer
        #endif
        for (index, dot) in dots.enumerated() {
            dot.frame = CGRect(
                x: Double(index) * (Self.dot + Self.spacing), y: Self.height, width: Self.dot, height: Self.dot
            )
            dot.cornerRadius = Self.dot / 2
            parent?.addSublayer(dot)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    func update(color: CGColor, isMoving: Bool) {
        for (index, dot) in dots.enumerated() {
            dot.backgroundColor = color
            dot.removeAnimation(forKey: "wave")
            guard isMoving else { continue }
            let wave = CAKeyframeAnimation(keyPath: "transform.translation.y")
            let steps = 24
            wave.values = (0...steps).map { step in
                let turn = Double(step) / Double(steps) - Double(index) / Double(Self.count)
                return sin(turn * 2 * .pi) * Self.height
            }
            wave.duration = Self.secondsPerWave
            wave.repeatCount = .infinity
            wave.isRemovedOnCompletion = false
            dot.add(wave, forKey: "wave")
        }
    }
}

#if os(iOS)
private struct DotLayers: UIViewRepresentable {
    let color: CGColor
    let isMoving: Bool

    func makeUIView(context: Context) -> WaveView { WaveView() }
    func updateUIView(_ view: WaveView, context: Context) { view.update(color: color, isMoving: isMoving) }
}
#else
private struct DotLayers: NSViewRepresentable {
    let color: CGColor
    let isMoving: Bool

    func makeNSView(context: Context) -> WaveView { WaveView() }
    func updateNSView(_ view: WaveView, context: Context) { view.update(color: color, isMoving: isMoving) }
}
#endif
