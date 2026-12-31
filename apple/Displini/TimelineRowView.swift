import DispliniKit
import SwiftUI

/// How far the line has come while the app opens, measured over all rows together.
struct LineOpening {
    /// From 0 to 1.
    var progress = 1.0
    /// The filled length above this row, and of all rows. Only what they are to each other counts.
    var above = 0.0
    var own = 0.0
    var total = 0.0
}

/// The colored part of the line in one row. All rows follow the same movement, so together they are one line.
private struct GrowingLine<Line: View>: View, Animatable {
    let height: Double
    var opening: LineOpening
    @ViewBuilder let line: Line

    nonisolated var animatableData: Double {
        get { opening.progress }
        set { opening.progress = newValue }
    }

    private var part: Double {
        guard opening.progress < 1, opening.own > 0 else { return 1 }
        return min(1, max(0, (opening.progress * opening.total - opening.above) / opening.own))
    }

    var body: some View { line.frame(height: height * part, alignment: .top).clipped() }
}

/// One stretch of the day: the time on the left, the bar, and what is planned on the right.
///
/// Rows have no space between them, so their pieces of bar join into one line.
struct TimelineRowView<Content: View>: View {
    let row: TimelineRow
    /// How much of its time has passed.
    let progress: Double
    /// How much of this row's piece of the line has the accent color. Never more than `progress`.
    let fill: Double
    let isDone: Bool
    /// The time now, if the line ends in this row.
    let currentMinute: Int?
    /// More things at the same time have a card of their own.
    let isShared: Bool
    let isFirst: Bool
    let isLast: Bool
    let showsStart: Bool
    let showsEnd: Bool
    /// Its time has passed, so it is missed for as long as it isn't done.
    let isMissable: Bool
    /// While the app opens, the line grows from the top of the day to this row's part of it.
    let opening: LineOpening
    @ViewBuilder let content: Content
    let onEditSleep: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Counts how often something that is going on was ticked off.
    @State private var sweeps = 0
    @AppStorage(SleepTimes.wakeEmojiKey) private var wakeEmoji = SleepTimes.defaultWakeEmoji
    @AppStorage(SleepTimes.sleepEmojiKey) private var sleepEmoji = SleepTimes.defaultSleepEmoji

    private let timeWidth = 54.0
    private let barWidth = 4.0
    @ScaledMetric(relativeTo: .headline) private var titleLine = CardLayout.titleLine

    var body: some View {
        switch row.content {
        case .wake: marker("Wake up", emoji: wakeEmoji)
        case .sleep: marker("Sleep", emoji: sleepEmoji)
        case .item: stretch(minHeight: Timeline.height(forDuration: row.end - row.start))
        case .freeTime, .shortBreak: stretch(minHeight: Timeline.height(forGap: row.end - row.start))
        }
    }

    private func stretch(minHeight: Double) -> some View {
        HStack(alignment: row.isGap ? .center : .top, spacing: 8) {
            Color.clear.frame(width: timeWidth + barWidth + 8, height: 1)
            FillsRow(minHeight: row.isGap || isShared ? 0 : minHeight - 8) { content }
                .background {
                    // Everything planned has the same card. Things that share a row have one each.
                    if !row.isGap, !isShared { Color.clear.cardBackground() }
                }
                .padding(.vertical, row.isGap ? 0 : 4)
                .padding(.leading, row.isGap ? 12 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: minHeight)
        .backgroundPreferenceValue(SharedCards.self, alignment: .topLeading) { cards in
            GeometryReader { space in
                let height = space.size.height
                let cards = cards.map { (start: $0.start, end: $0.end, bounds: space[$0.bounds]) }
                let progress = progress(next: cards, height: height)
                bar(height: height, fill: currentMinute != nil && fill > 0 ? progress : fill).offset(x: timeWidth + 8)
                let endX = timeWidth + 8 + barWidth / 2 - endDotSize / 2
                if isFirst { endDot(isReached: fill > 0).offset(x: endX) }
                if isLast { endDot(isReached: fill >= 1).offset(x: endX, y: height - endDotSize) }
                if currentMinute != nil {
                    nowDot.opacity(opening.progress).offset(
                        x: timeWidth + 8 + barWidth / 2 - nowDotSize / 2,
                        y: min(max(height * progress - nowDotSize / 2, 0), height - nowDotSize)
                    )
                }
                times(height: height, progress: progress, cards: cards).frame(width: timeWidth, alignment: .trailing)
            }
        }
    }

    /// Cards that share the row stand at their own times, and the time now stands next to the right part of them.
    private func progress(next cards: [(start: Int, end: Int, bounds: CGRect)], height: Double) -> Double {
        guard let currentMinute, !cards.isEmpty, height > 0 else { return progress }
        var marks: [Int: Double] = [:]
        for card in cards {
            // Halfway the space between two cards.
            marks[card.start] = Double(card.bounds.minY) - 4
            if card.end > card.start { marks[card.end] = Double(card.bounds.maxY) + 4 }
        }
        marks[row.start] = 0
        marks[row.end] = height
        return min(1, max(0, Timeline.height(at: currentMinute, between: marks) / height))
    }

    /// The times at which cards further down start, where there is room for them.
    private func laterStarts(
        _ cards: [(start: Int, end: Int, bounds: CGRect)], from first: Double, height: Double, nowTop: Double?
    ) -> [(minute: Int, top: Double)] {
        var taken = [first] + (nowTop.map { [$0] } ?? [])
        if showsEnd { taken.append(height - 18) }
        var starts: [(minute: Int, top: Double)] = []
        for card in cards.sorted(by: { $0.start < $1.start }) where card.start > row.start {
            let top = Double(card.bounds.minY) - 4 + first
            guard top <= height - 18, taken.allSatisfy({ abs($0 - top) >= 18 }) else { continue }
            taken.append(top)
            starts.append((card.start, top))
        }
        return starts
    }

    private let nowDotSize = 16.0
    private let endDotSize = 13.0
    private let endEmojiSize = 26.0

    /// Closes the bar at the start and at the end of the day.
    private func endDot(isReached: Bool) -> some View {
        Circle()
            .fill(isReached ? Color.brand : Color("Track"))
            .animation(.filling, value: isDone)
            .frame(width: endDotSize, height: endDotSize)
            .accessibilityHidden(true)
    }

    /// Marks the current time on the bar.
    private var nowDot: some View {
        Circle()
            .fill(Color.brand)
            .strokeBorder(Color("Page"), lineWidth: 3)
            .frame(width: nowDotSize, height: nowDotSize)
            .accessibilityHidden(true)
    }

    private func bar(height: Double, fill: Double) -> some View {
        ZStack(alignment: .top) {
            Color("Track")
            // Stays below the fill, which slides over it when the task is done after all.
            if isMissable { GrowingLine(height: height, opening: opening) { Stripes().fill(Color.brand) } }
            GrowingLine(height: height * fill, opening: opening) { Color.brand }
                // What is going on is full up to now already, so it fills again when it is ticked off.
                .keyframeAnimator(initialValue: 1.0, trigger: sweeps) { line, part in
                    line.scaleEffect(y: part, anchor: .top)
                } keyframes: { _ in
                    MoveKeyframe(0)
                    CubicKeyframe(1, duration: 0.6)
                }
        }
        .animation(.filling, value: isDone)
        .onChange(of: isDone) { if isDone, !isMissable, fill > 0, !reduceMotion { sweeps += 1 } }
        .frame(width: barWidth, height: height)
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? 3 : 0, bottomLeadingRadius: isLast ? 3 : 0,
            bottomTrailingRadius: isLast ? 3 : 0, topTrailingRadius: isFirst ? 3 : 0
        ))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func times(
        height: Double, progress: Double, cards: [(start: Int, end: Int, bounds: CGRect)]
    ) -> some View {
        // Stays inside this row, so it never covers a time in the next one.
        let nowTop = currentMinute.map { _ in min(max(height * progress - 9, 0), height - 18) }
        let startTop = CardLayout.titleTop + titleLine / 2 - 9
        ZStack(alignment: .topTrailing) {
            Color.clear
            if !row.isGap {
                // The current time takes the place of a label it would cover.
                if showsStart, nowTop.map({ $0 >= startTop + 18 }) ?? true {
                    label(row.start).foregroundStyle(Color.muted).frame(height: 18).offset(y: startTop)
                        // VoiceOver already hears the time from the card.
                        .accessibilityHidden(true)
                }
                ForEach(laterStarts(cards, from: startTop, height: height, nowTop: nowTop), id: \.minute) { start in
                    label(start.minute).foregroundStyle(Color.muted).frame(height: 18).offset(y: start.top)
                        .accessibilityHidden(true)
                }
                if showsEnd, row.end > row.start, nowTop.map({ $0 <= height - 36 }) ?? true {
                    label(row.end).foregroundStyle(Color.muted).frame(height: 18).offset(y: height - 18)
                        .accessibilityHidden(true)
                }
            }
            if row.isGap, showsStart, nowTop.map({ $0 >= 18 }) ?? true {
                label(row.start).foregroundStyle(Color.muted).frame(height: 18).accessibilityHidden(true)
            }
            if let currentMinute, let nowTop {
                label(currentMinute)
                    .fontWeight(.semibold)
                    .rolls(currentMinute)
                    .frame(height: 18)
                    .offset(y: nowTop)
                    .accessibilityLabel("Now \(TimeText.clock(currentMinute))")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func label(_ minute: Int) -> some View {
        Text(TimeText.clock(minute)).font(.footnote).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    /// Whether the day starts or ends here. Otherwise something comes before waking up or after going to sleep.
    private var isEnd: Bool { isFirst || isLast }

    /// Takes the place of the dot at the start and at the end of the line.
    private func endEmoji(_ emoji: String) -> some View {
        Text(emoji)
            .font(.system(size: 15))
            // A thin dark edge, because a sun or a moon can hardly be seen on a yellow dot.
            .shadow(color: .black.opacity(0.6), radius: 0.75)
            .fixedSize()
            .frame(width: endEmojiSize, height: endEmojiSize)
            // Solid, like the line and the other dots.
            .background {
                Circle().fill(fill >= 1 ? Color.brand : Color("Track"))
            }
            .accessibilityHidden(true)
    }

    private func marker(_ title: LocalizedStringKey, emoji: String) -> some View {
        Button(action: onEditSleep) {
            HStack(spacing: 0) {
                label(row.start)
                    .foregroundStyle(Color.muted)
                    // Leaves room for the emoji on the line, which is wider than a dot.
                    .padding(.trailing, isEnd ? 8 : 0)
                    .frame(width: timeWidth, alignment: .trailing)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                // The day's first and last line start and stop at their dot.
                Color.clear
                    .frame(width: barWidth)
                    .frame(minHeight: 40)
                    .overlay {
                        GeometryReader { space in
                            let height = space.size.height
                            bar(height: isEnd ? height / 2 : height, fill: fill)
                                .frame(height: height, alignment: isFirst ? .bottom : .top)
                        }
                    }
                    .overlay { if isEnd { endEmoji(emoji) } else { endDot(isReached: fill >= 1) } }
                    .padding(.leading, 8)
                HStack(spacing: 12) {
                    // In the same column as the icons of the tasks, which also leave out theirs at the largest sizes.
                    if !isEnd, !size.isAccessibilitySize {
                        Text(emoji).font(.title2).frame(width: CardLayout.badge).accessibilityHidden(true)
                    }
                    Text(title).font(.subheadline)
                }
                .padding(.leading, 20)
                Spacer(minLength: 0)
            }
            // The line is as high as the row, also with large text.
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Changes your sleep times and icons")
    }
}

/// Makes a card as high as its time, or higher when its texts need that.
private struct FillsRow: Layout {
    let minHeight: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        // The whole width, or a rounded one makes a text break that just fits.
        return CGSize(width: proposal.width ?? size.width, height: max(size.height, CGFloat(minHeight)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// Diagonal stripes, like the web app's bar for a task that was missed.
private struct Stripes: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let thickness = 6.0
        for y in stride(from: -rect.width, to: rect.height + rect.width, by: thickness * 2) {
            path.move(to: CGPoint(x: 0, y: y + rect.width))
            path.addLine(to: CGPoint(x: rect.width, y: y))
            path.addLine(to: CGPoint(x: rect.width, y: y + thickness))
            path.addLine(to: CGPoint(x: 0, y: y + rect.width + thickness))
            path.closeSubpath()
        }
        return path
    }
}
