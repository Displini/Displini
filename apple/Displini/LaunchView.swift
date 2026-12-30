import SwiftUI

extension EnvironmentValues {
    /// Whether the logo is still on top.
    @Entry var isCoveredByLogo = false
}

/// Shows the logo and the waving dots while the app opens, and then what is below it.
struct LaunchCover<Content: View>: View {
    @ViewBuilder let content: Content
    /// False until the dots have been on screen, so that nothing opens over them, such as the welcome screens.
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
            // Once through the wave.
            try? await Task.sleep(for: .seconds(1.3))
            isOpen = true
            // The first page draws under the cover, so it doesn't stutter in view.
            try? await Task.sleep(for: .seconds(0.2))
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

    private let count = 5
    private let size = 12.0
    private let height = 9.0
    private let secondsPerWave = 1.2

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { clock in
            let time = clock.date.timeIntervalSinceReferenceDate / secondsPerWave * 2 * .pi
            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { index in
                    let wave = reduceMotion ? 0 : sin(time - Double(index) * 2 * .pi / Double(count))
                    Circle()
                        .fill(Color.brand)
                        .frame(width: size, height: size)
                        .offset(y: wave * height)
                }
            }
            .frame(height: size + height * 2)
        }
    }
}
