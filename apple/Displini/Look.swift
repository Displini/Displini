import SwiftUI

/// The parts that give every screen the same look.
///
/// It is flat on purpose: black and white like the logo, with colour only where it says something. No gradients,
/// glows or tinted boxes.
extension View {
    /// The page behind a screen, also behind its list or form.
    func pageLook() -> some View {
        scrollContentBackground(.hidden).background(Color("Page"))
    }

    func cardBackground() -> some View {
        background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color("Card"))
                .strokeBorder(Color("Track"))
        }
    }
}

/// The round mark that something is done, or still has to be.
struct CheckMark: View {
    let isDone: Bool

    var body: some View {
        Group {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color("Page"), Color.primary)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Image(systemName: "circle").fontWeight(.light).foregroundStyle(.secondary)
            }
        }
        .font(.title2)
    }
}

/// Where the first line of a title on the timeline is, so its time can stand level with it.
enum CardLayout {
    static let badge = 42.0
    /// From the badge's edge to the title.
    static let titleLeading = badge + 12
    /// Above the title: the space around the card and the space in it.
    static let titleTop = 13.0
    #if os(macOS)
    static let titleLine = 16.0
    #else
    static let titleLine = 22.0
    #endif
}

/// How far a goal is.
struct ProgressLine: View {
    let value: Int
    let goal: Int
    let color: Color

    var body: some View {
        Capsule()
            // Not "Track", which is as dark as the cards of a list at night.
            .fill(.primary.opacity(0.1))
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule()
                        .fill(color)
                        .frame(width: space.size.width * (goal > 0 ? min(1, Double(value) / Double(goal)) : 0))
                }
            }
            .clipShape(.capsule)
            .frame(height: 5)
            .animation(.snappy, value: value)
            .accessibilityHidden(true)
    }
}
