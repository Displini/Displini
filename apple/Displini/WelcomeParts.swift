import DispliniKit
import SwiftUI

// What the welcome screens are made of.

/// A question with what belongs to it below. It scrolls when the text is too large for the screen.
struct WelcomePage<Content: View>: View {
    private let title: LocalizedStringKey
    private let text: Text?
    private let content: Content

    init(_ title: LocalizedStringKey, text: Text? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.text = text
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                WelcomeTitle(title, text: text)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct WelcomeTitle: View {
    private let title: LocalizedStringKey
    private let text: Text?

    init(_ title: LocalizedStringKey, text: Text? = nil) {
        self.title = title
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            text?.foregroundStyle(Color.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WelcomeButtonStyle: ButtonStyle {
    enum Kind {
        /// In the accent color.
        case main
        /// The color of the text, such as white on black.
        case ink
        case soft, plain
    }

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(text)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: kind == .plain ? 44 : 56)
            .background(fill, in: .capsule)
            .contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.feedback, value: configuration.isPressed)
    }

    private var text: Color {
        switch kind {
        case .main: .onBrand
        case .ink: Color("Page")
        case .soft: .primary
        case .plain: .muted
        }
    }

    private var fill: Color {
        switch kind {
        case .main: .brand
        case .ink: .primary
        case .soft: Color("Tile")
        case .plain: .clear
        }
    }
}

/// The logo from its separate lines, so that it can draw itself: first the list, and then it is ticked off.
struct DrawnLogo: View {
    let isDrawn: Bool
    var size = 150.0
    /// After a short rest, so that the check mark is what you see happen.
    private static let checkStart = 1.65
    static let duration = checkStart + 0.6

    var body: some View {
        ZStack {
            line(.topLeft, width: 70, after: 0.1, for: 0.5)
            line(.frame, width: 70, after: 0.35, for: 0.8)
            dot(y: 606, after: 0.85)
            line(.firstRow, width: 70, after: 0.9, for: 0.35)
            dot(y: 736, after: 1)
            line(.secondRow, width: 70, after: 1.05, for: 0.35)
            line(.check, width: 80, after: Self.checkStart, for: 0.5)
                .scaleEffect(isDrawn ? 1 : 0.7, anchor: UnitPoint(x: 0.5, y: 0.37))
                .animation(.bouncy(duration: 0.6, extraBounce: 0.15).delay(Self.checkStart), value: isDrawn)
        }
        .frame(width: size, height: size)
        .foregroundStyle(.primary)
        .accessibilityHidden(true)
    }

    private func line(_ part: LogoLine, width: Double, after delay: Double, for duration: Double) -> some View {
        part
            .trim(from: 0, to: isDrawn ? 1 : 0)
            .stroke(style: StrokeStyle(lineWidth: width / 1024 * size, lineCap: .round, lineJoin: .round))
            // A line without length still has its round end.
            .opacity(isDrawn ? 1 : 0)
            .animation(.smooth(duration: duration).delay(delay), value: isDrawn)
    }

    private func dot(y: Double, after delay: Double) -> some View {
        Circle()
            .frame(width: 100 / 1024 * size, height: 100 / 1024 * size)
            .scaleEffect(isDrawn ? 1 : 0)
            .position(x: 348 / 1024 * size, y: y / 1024 * size)
            .animation(.bouncy(duration: 0.4).delay(delay), value: isDrawn)
    }
}

/// The lines of the logo, measured on its picture of 1024 points.
private enum LogoLine: Shape {
    case topLeft, frame, check, firstRow, secondRow

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        switch self {
        case .topLeft:
            path.move(to: CGPoint(x: 346, y: 164))
            path.addLine(to: CGPoint(x: 300, y: 164))
            path.addArc(tangent1End: CGPoint(x: 180, y: 164), tangent2End: CGPoint(x: 180, y: 284), radius: 120)
            path.addLine(to: CGPoint(x: 180, y: 432))
        case .frame:
            path.move(to: CGPoint(x: 180, y: 619))
            path.addLine(to: CGPoint(x: 180, y: 740))
            path.addArc(tangent1End: CGPoint(x: 180, y: 860), tangent2End: CGPoint(x: 300, y: 860), radius: 120)
            path.addLine(to: CGPoint(x: 724, y: 860))
            path.addArc(tangent1End: CGPoint(x: 844, y: 860), tangent2End: CGPoint(x: 844, y: 740), radius: 120)
            path.addLine(to: CGPoint(x: 844, y: 324))
        case .check:
            path.move(to: CGPoint(x: 397, y: 389))
            path.addLine(to: CGPoint(x: 472, y: 451))
            path.addLine(to: CGPoint(x: 627, y: 299))
        case .firstRow:
            path.move(to: CGPoint(x: 477, y: 606))
            path.addLine(to: CGPoint(x: 690, y: 606))
        case .secondRow:
            path.move(to: CGPoint(x: 477, y: 736))
            path.addLine(to: CGPoint(x: 690, y: 736))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 1024, y: rect.height / 1024))
    }
}

/// Something on the line of a day.
struct DayLineItem: Identifiable {
    let id: String
    let emoji: String
    let title: String
    let start: Int
    var end: Int?
    /// Waking up and going to sleep stand on the line itself and can't be ticked off.
    var isMarker = false

    static func wake(at minute: Int) -> DayLineItem {
        DayLineItem(
            id: "wake", emoji: SleepTimes.defaultWakeEmoji, title: String(localized: "Wake up"), start: minute,
            isMarker: true
        )
    }

    static func sleep(at minute: Int) -> DayLineItem {
        DayLineItem(
            id: "sleep", emoji: SleepTimes.defaultSleepEmoji, title: String(localized: "Sleep"), start: minute,
            isMarker: true
        )
    }

    fileprivate var detail: String {
        guard let end else { return TimeText.clock(start) }
        let length = end > start ? end - start : end - start + Timeline.minutesPerDay
        return "\(TimeText.clock(start)) – \(TimeText.clock(end)), \(TimeText.duration(length))"
    }
}

/// A day as To Do shows it, with the same cards on a line that fills from the top.
struct DayLine: View {
    let items: [DayLineItem]
    /// How many of them the line has come to.
    let reached: Int
    /// Whether they are ticked off once the line is past them.
    var ticksOff = false
    @Environment(\.dynamicTypeSize) private var size
    private static let timeWidth = 54.0
    private static let barWidth = 4.0

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let isReached = index < reached
                Group {
                    if item.isMarker {
                        marker(item, isReached: isReached)
                    } else {
                        card(item, isDone: ticksOff && index < reached - 1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .padding(.leading, Self.timeWidth + Self.barWidth + 16)
                .background(alignment: .leading) {
                    bar(isFirst: index == 0, isLast: index == items.count - 1, isReached: isReached)
                }
                .overlay(alignment: item.isMarker ? .leading : .topLeading) { time(item) }
                .overlay(alignment: .leading) { if item.isMarker { dot(item, isReached: isReached) } }
                .accessibilityElement(children: .combine)
            }
        }
        .environment(\.hasQuietIcons, true)
    }

    private func marker(_ item: DayLineItem, isReached: Bool) -> some View {
        Text(item.title).font(.subheadline).padding(.leading, 12)
    }

    private func card(_ item: DayLineItem, isDone: Bool) -> some View {
        CardLine(isDone: isDone) {
            if !size.isAccessibilitySize { EmojiBadge(emoji: item.emoji, color: Color("Tile"), isDone: isDone) }
        } details: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(isDone ? AnyShapeStyle(.lessImportant) : AnyShapeStyle(.primary))
                Text(item.detail).font(.footnote).monospacedDigit().foregroundStyle(.lessImportant)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .cardBackground()
        .padding(.vertical, 4)
        .animation(.feedback, value: isDone)
    }

    private func time(_ item: DayLineItem) -> some View {
        Text(TimeText.clock(item.start))
            .font(.footnote)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(Color.muted)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .padding(.trailing, item.isMarker ? 8 : 0)
            .frame(width: Self.timeWidth, height: CardLayout.titleLine, alignment: .trailing)
            .padding(.top, item.isMarker ? 0 : CardLayout.titleTop)
            // The card says it too.
            .accessibilityHidden(!item.isMarker)
    }

    /// The day's first and last piece start and stop at their dot.
    private func bar(isFirst: Bool, isLast: Bool, isReached: Bool) -> some View {
        GeometryReader { space in
            let height = isFirst || isLast ? space.size.height / 2 : space.size.height
            Rectangle()
                .fill(Color("Track"))
                .overlay { Rectangle().fill(Color.brand).scaleEffect(y: isReached ? 1 : 0, anchor: .top) }
                .frame(width: Self.barWidth, height: height)
                .offset(x: Self.timeWidth + 8, y: isFirst ? height : 0)
        }
        .accessibilityHidden(true)
    }

    private func dot(_ item: DayLineItem, isReached: Bool) -> some View {
        let size = 26.0
        return Text(item.emoji)
            .font(.system(size: 15))
            .shadow(color: .black.opacity(0.6), radius: 0.75)
            .frame(width: size, height: size)
            .background(isReached ? Color.brand : Color("Track"), in: .circle)
            .offset(x: Self.timeWidth + 8 + (Self.barWidth - size) / 2)
            .accessibilityHidden(true)
    }
}

/// Something for the whole day, such as water, as at the top of To Do.
struct AllDayItem: Identifiable {
    let id: String
    let emoji: String
    let title: String
    let detail: String
}

struct AllDayRow: View {
    let items: [AllDayItem]

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(items) { item in
                VStack(spacing: 2) {
                    Text(item.emoji)
                        .font(.title2)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .frame(width: 56, height: 56)
                        .background { SoftSurface(shape: .circle) }
                        .padding(.bottom, 4)
                        .accessibilityHidden(true)
                    Text(item.title).font(.footnote.weight(.medium))
                    Text(item.detail).font(.caption).foregroundStyle(Color.muted)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A large column of times to turn, with the picked one in the middle.
struct TimeWheel: View {
    private let title: LocalizedStringKey
    private let minutes: [Int]
    @Binding private var minute: Int
    /// Which row is in the middle.
    @State private var index: Int
    @State private var scroll: ScrollPosition
    /// Only someone who turns it changes the time, not the wheel that finds its place.
    @State private var isTurned = false
    private nonisolated static let row = 60.0
    private static let height = 300.0

    /// `range` can go past midnight. What is picked is always a time on the clock.
    init(_ title: LocalizedStringKey, range: ClosedRange<Int>, minute: Binding<Int>) {
        self.title = title
        _minute = minute
        let current = minute.wrappedValue
        var minutes = Array(stride(from: range.lowerBound, through: range.upperBound, by: 15))
        // A time that someone set to the minute stays what it is.
        if !minutes.contains(where: { $0 % Timeline.minutesPerDay == current }) {
            let later = current + Timeline.minutesPerDay
            minutes.append(later <= range.upperBound ? later : current)
            minutes.sort()
        }
        self.minutes = minutes
        let index = minutes.firstIndex { $0 % Timeline.minutesPerDay == current } ?? 0
        _index = State(initialValue: index)
        _scroll = State(initialValue: ScrollPosition(y: Double(index) * Self.row))
    }

    var body: some View {
        ScrollView {
            // Not lazy: it has to open on the right row.
            VStack(spacing: 0) {
                ForEach(Array(minutes.enumerated()), id: \.element) { row, value in
                    let isPicked = row == index
                    Text(TimeText.clock(value % Timeline.minutesPerDay))
                        .font(.system(size: 46, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(isPicked ? Color.primary : Color.muted)
                        .scaleEffect(isPicked ? 1 : 0.58)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.row)
                        .animation(.feedback, value: isPicked)
                }
            }
            // Part of the content, so that a row is in the middle at a whole number of rows.
            .padding(.vertical, (Self.height - Self.row) / 2)
        }
        .scrollTargetBehavior(RowSnap(row: Self.row))
        .scrollPosition($scroll)
        .scrollIndicators(.hidden)
        .frame(height: Self.height)
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.4),
                    .init(color: .black, location: 0.6), .init(color: .clear, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
        }
        .onAppear { scroll.scrollTo(y: Double(index) * Self.row) }
        .onScrollPhaseChange { _, phase in if phase == .interacting { isTurned = true } }
        .onScrollGeometryChange(for: Int.self) { space in
            Int((Double(space.contentOffset.y) / Self.row).rounded())
        } action: { _, row in
            guard isTurned, minutes.indices.contains(row), row != index else { return }
            pick(row)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(TimeText.clock(minute))
        .accessibilityAdjustableAction { direction in
            let next = direction == .increment ? index + 1 : index - 1
            guard minutes.indices.contains(next) else { return }
            pick(next)
            scroll.scrollTo(y: Double(next) * Self.row)
        }
    }

    private func pick(_ row: Int) {
        index = row
        minute = minutes[row] % Timeline.minutesPerDay
        Haptics.play(.selection)
    }
}

/// Comes to rest with a row in the middle.
private struct RowSnap: ScrollTargetBehavior {
    let row: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = (target.rect.minY / row).rounded() * row
    }
}

/// A card that can be picked.
struct ChoiceCard: View {
    let emoji: String
    let title: LocalizedStringKey
    let isOn: Bool
    /// Narrow ones stand next to each other, with their name below the picture.
    var isTile = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.selection)
            action()
        } label: {
            label
                .background { SoftSurface(shape: .rect(cornerRadius: 22, style: .continuous)) }
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(isOn ? Color.brand : .clear, lineWidth: 2)
                }
                .contentShape(.rect)
                .animation(.feedback, value: isOn)
        }
        .buttonStyle(.pressCard)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private var label: some View {
        if isTile {
            VStack(spacing: 8) {
                badge
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topTrailing) {
                if isOn { CheckMark(isDone: true).padding(6) }
            }
        } else {
            HStack(spacing: 14) {
                badge
                Text(title).fontWeight(.semibold)
                Spacer(minLength: 0)
                CheckMark(isDone: isOn)
            }
            .padding(14)
        }
    }

    private var badge: some View {
        Text(emoji)
            .font(.title2)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 48, height: 48)
            .background(Color("Tile"), in: .circle)
    }
}

/// An amount in large numbers, with a button on each side.
struct AmountDial: View {
    let text: String
    let unit: LocalizedStringKey
    let value: Int
    let less: () -> Void
    let more: () -> Void

    var body: some View {
        HStack {
            button("Less", symbol: "minus", action: less)
            VStack(spacing: 4) {
                Text(text)
                    .font(.system(size: 60, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .rolls(value)
                Text(unit).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            button("More", symbol: "plus", action: more)
        }
        .padding(.top, 72)
    }

    private func button(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.selection)
            action()
        } label: {
            Image(systemName: symbol)
                .font(.title2.weight(.medium))
                .frame(width: 60, height: 60)
                .background { SoftSurface(shape: .circle) }
                .contentShape(.circle)
        }
        .buttonStyle(.press)
        .accessibilityLabel(Text(title))
        .buttonRepeatBehavior(.enabled)
    }
}

/// Agreeing to the terms and reading about privacy stay two sentences: using the app is no consent to use data.
struct LegalLine: View {
    private enum Page: String, Identifiable {
        case terms, privacy
        var id: Self { self }
    }

    @State private var page: Page?

    var body: some View {
        // The addresses only tell the two links apart. Nothing is opened outside the app.
        Text("By continuing you agree to the [Terms of Use](displini:terms). [Privacy](displini:privacy) says what happens with your data.")
            .font(.footnote)
            .foregroundStyle(Color.muted)
            .tint(.primary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
            .environment(\.openURL, OpenURLAction { url in
                page = url.absoluteString.hasSuffix("terms") ? .terms : .privacy
                return .handled
            })
            .sheet(item: $page) { LegalSheet(showsTerms: $0 == .terms).leavesCard() }
    }
}

private struct LegalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let showsTerms: Bool

    var body: some View {
        NavigationStack {
            Group {
                if showsTerms { TermsView() } else { PrivacyView() }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}
