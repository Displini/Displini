import SwiftUI

/// The parts that give every screen the same look.
///
/// It is calm on purpose: black and white like the logo, with colour only where it says something. Cards lie on the page
/// with a soft shadow instead of an outline. No gradients, glows or tinted boxes.
extension View {
    /// The page behind a screen, also behind its list or form.
    func pageLook() -> some View {
        scrollContentBackground(.hidden).background(Color("Page")).calmsMotion()
            #if os(iOS)
            // The same small title everywhere, also on a page that forgets to ask for it.
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }

    func cardBackground() -> some View {
        background { SoftSurface(shape: .rect(cornerRadius: CardLayout.corner, style: .continuous)) }
    }
}

/// What cards and round buttons are made of. At night a shadow can't be seen, so there the surface is lighter.
struct SoftSurface<Surface: InsettableShape>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: Surface

    var body: some View {
        let isNight = colorScheme == .dark
        shape
            .fill(
                Color("Card")
                    .shadow(.drop(color: .black.opacity(isNight ? 0 : 0.05), radius: 1, y: 1))
                    .shadow(.drop(color: .black.opacity(isNight ? 0 : 0.06), radius: 9, y: 6))
            )
            .strokeBorder(edge(isNight: isNight))
    }

    /// Someone who asks for more contrast still gets an outline.
    private func edge(isNight: Bool) -> Color {
        if contrast == .increased { return Color("Track") }
        return isNight ? .white.opacity(0.05) : .clear
    }
}

/// A quiet grey, for what lies on a card: the circle behind an icon, and every button that isn't the main one.
struct QuietFill: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        guard environment.isOnFlow else { return Color("Tile") }
        return .white.opacity(environment.colorScheme == .dark ? 0.18 : 0.5)
    }
}

extension View {
    /// The circle behind an icon. It has a color only where someone picks that color.
    func iconCircle(_ color: Color? = nil) -> some View {
        background(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(QuietFill()), in: .circle)
    }
}

/// Behind a small button on a card, or behind one of a few choices.
struct ButtonSurface: View {
    @Environment(\.colorSchemeContrast) private var contrast
    /// Whether it is the picked one.
    var isOn = false
    /// Under a finger or a pointer.
    var isActive = false

    var body: some View {
        Capsule()
            .fill(isOn ? AnyShapeStyle(Color.brand) : AnyShapeStyle(QuietFill()))
            // Someone who asks for more contrast still gets an outline.
            .strokeBorder(contrast == .increased && !isOn ? Color("Track") : .clear)
            .overlay { Capsule().fill(.primary.opacity(isActive ? 0.06 : 0)) }
    }
}

/// A form whose rows are the same surface as the cards. The system's own rows are a lighter grey at night.
struct CardForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollViewReader { scroll in
            Form {
                Group { content }
                    .cardRows()
                    .environment(\.showsRow) { scroll.scrollTo($0, anchor: .center) }
            }
            // The number pad has no key that closes it.
            .scrollDismissesKeyboard(.immediately)
        }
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
    /// Smaller for the steps of something.
    var font = Font.title2

    var body: some View {
        Group {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.onBrand, Color.brand)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Image(systemName: "circle").fontWeight(.light).foregroundStyle(.lessImportant)
            }
        }
        .font(font)
        // It has to stay inside the 44 points of its button, clear of what is next to it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// The same mark as a button by itself, next to something in a list.
struct CheckButton: View {
    let title: String
    let isDone: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CheckMark(isDone: isDone).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityLabel(isDone ? "Mark \(title) as not done" : "Mark \(title) as done")
    }
}

/// The check mark on the icon of what is done.
struct IconCheck: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color.onBrand)
            .frame(width: 22, height: 22)
            .background(Color.brand, in: .circle)
            .offset(x: 4, y: 4)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .accessibilityHidden(true)
    }
}

/// Where the first line of a title on the timeline is, so its time can stand level with it.
enum CardLayout {
    static let corner = 18.0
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
