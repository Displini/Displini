import SwiftUI

/// The parts that give every screen the same look.
///
/// It is flat on purpose: black and white like the logo, with colour only where it says something. No gradients,
/// glows or tinted boxes.
extension View {
    /// The page behind a screen, also behind its list or form.
    func pageLook() -> some View {
        scrollContentBackground(.hidden).background(Color("Page")).calmsMotion()
    }

    func cardBackground() -> some View {
        background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color("Card"))
                .strokeBorder(Color("Track"))
        }
    }
}

/// A form whose rows are the same surface as the cards. The system's own rows are a lighter grey at night.
struct CardForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.cardRows() }
            // The number pad has no key that closes it.
            .scrollDismissesKeyboard(.immediately)
    }
}

/// The same for a list.
struct CardList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(iOS)
        List { Group { content }.cardRows() }
        #else
        // A list has no cards on a Mac. In a wide window the rows stay short enough to read across.
        Form { content }
            .formStyle(.grouped)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        #endif
    }
}

private extension View {
    @ViewBuilder
    func cardRows() -> some View {
        #if os(iOS)
        listRowBackground(Color("Card"))
        #else
        self
        #endif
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
                Image(systemName: "circle").fontWeight(.light).foregroundStyle(.lessImportant)
            }
        }
        .font(.title2)
        // It has to stay inside the 44 points of its button, clear of what is next to it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Where the first line of a title on the timeline is, so its time can stand level with it.
enum CardLayout {
    static let badge = 44.0
    /// From the badge's edge to the title.
    static let titleLeading = badge + 12
    /// Above the title: the space around the card and the space in it.
    static let titleTop = 16.0
    #if os(macOS)
    static let titleLine = 16.0
    #else
    static let titleLine = 22.0
    #endif
}

/// How far something is, as a ring.
struct ProgressRing: View {
    let fraction: Double
    let width: Double
    var color = Color.brand
    var track = Color("Track")

    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(track, lineWidth: width)
            // Always there, so that the first step also grows from the top. Its round end would show at zero.
            Circle().inset(by: width / 2).trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(fraction > 0 ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// How far a goal is. The bar fills up when it comes on screen, and again with each step.
struct ProgressLine: View {
    let value: Int
    let goal: Int
    var height = 8.0
    @State private var isShown = false

    private var fraction: Double { goal > 0 ? min(1, max(0, Double(value) / Double(goal))) : 0 }

    var body: some View {
        Capsule()
            // Not "Track", which is as dark as the cards of a list at night.
            .fill(.primary.opacity(0.1))
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule()
                        .fill(Color.brand)
                        // Never narrower than high, so that the ends stay round.
                        .frame(width: isShown && fraction > 0 ? max(height, space.size.width * fraction) : 0)
                }
            }
            .clipShape(.capsule)
            .frame(height: height)
            .animation(.filling, value: value)
            .animation(.filling, value: isShown)
            .onAppear { isShown = true }
            .accessibilityHidden(true)
    }
}
