import SwiftUI

/// The parts that give every screen the same look: soft light at the top, cards with depth, and gradients in the
/// accent colour.
extension View {
    /// The page behind a screen, also behind its list or form.
    func pageLook() -> some View {
        scrollContentBackground(.hidden).background { PageBackground() }
    }

    /// `tint` washes the leading side of the card in the colour of what it is about.
    func cardBackground(tint: Color? = nil, isFaded: Bool = false) -> some View {
        modifier(CardBackground(tint: tint, isFaded: isFaded))
    }
}

struct PageBackground: View {
    var body: some View {
        ZStack {
            Color("Page")
            RadialGradient(
                colors: [Color.brand.opacity(0.22), Color.brand.opacity(0)],
                center: .top, startRadius: 0, endRadius: 420
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct CardBackground: ViewModifier {
    static let radius = 20.0

    let tint: Color?
    /// For something that is done, which shouldn't stand out.
    let isFaded: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        content.background {
            ZStack {
                shape.fill(Color("Card"))
                if let tint {
                    shape.fill(LinearGradient(
                        colors: [tint.opacity(0.14), tint.opacity(0)],
                        startPoint: .leading, endPoint: UnitPoint(x: 0.7, y: 0.5)
                    ))
                }
                shape.strokeBorder(.primary.opacity(0.06))
            }
            .opacity(isFaded ? 0.6 : 1)
            // On the shape alone, because a shadow under all the text is slow to draw.
            .compositingGroup()
            .shadow(color: .black.opacity(isFaded ? 0 : 0.07), radius: 9, y: 4)
        }
    }
}

/// Marks the card of what is going on now.
struct CurrentCardBorder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: CardBackground.radius, style: .continuous)
            .strokeBorder(Color.brandGradient, lineWidth: 2)
            .shadow(color: .brand.opacity(0.45), radius: 8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
                    .foregroundStyle(Color.black, Color.brandGradient)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            } else {
                Image(systemName: "circle").foregroundStyle(.secondary)
            }
        }
        .font(.title2)
    }
}

/// How far a goal is.
struct ProgressLine: View {
    let value: Int
    let goal: Int
    let color: Color

    var body: some View {
        Capsule()
            .fill(Color("Track"))
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule()
                        .fill(LinearGradient(
                            colors: [color.opacity(0.65), color], startPoint: .leading, endPoint: .trailing
                        ))
                        .frame(width: space.size.width * (goal > 0 ? min(1, Double(value) / Double(goal)) : 0))
                }
            }
            .clipShape(.capsule)
            .frame(height: 8)
            .animation(.snappy, value: value)
            .accessibilityHidden(true)
    }
}
