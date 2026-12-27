import DispliniKit
import SwiftUI

/// One stretch of the day: the time on the left, the bar, and what is planned on the right.
///
/// Rows have no space between them, so their pieces of bar join into one line.
struct TimelineRowView<Content: View>: View {
    let row: TimelineRow
    let moment: DayMoment
    let isFirst: Bool
    let isLast: Bool
    let showsStart: Bool
    let showsEnd: Bool
    /// Its time has passed, but it is not done.
    let isMissed: Bool
    @ViewBuilder let content: Content
    let onEditSleep: () -> Void

    private let timeWidth = 54.0
    private let barWidth = 5.0
    @ScaledMetric(relativeTo: .headline) private var titleLine = CardLayout.titleLine

    private var progress: Double { moment.progress(of: row) }

    var body: some View {
        switch row.content {
        case .wake: marker("Wake up")
        case .sleep: marker("Sleep")
        case .item: stretch(minHeight: Timeline.height(forDuration: row.end - row.start))
        case .freeTime, .shortBreak: stretch(minHeight: Timeline.height(forGap: row.end - row.start))
        }
    }

    private func stretch(minHeight: Double) -> some View {
        HStack(alignment: row.isGap ? .center : .top, spacing: 8) {
            Color.clear.frame(width: timeWidth + barWidth + 8, height: 1)
            content
                .background {
                    // Only what is going on now gets a card, so it stands out without a colour.
                    if currentMinute != nil, !row.isGap { Color.clear.cardBackground() }
                }
                .padding(.vertical, row.isGap ? 0 : 4)
                .padding(.leading, row.isGap ? 12 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: minHeight)
        .background(alignment: .topLeading) {
            GeometryReader { space in
                let height = space.size.height
                bar(height: height).offset(x: timeWidth + 8)
                let endX = timeWidth + 8 + barWidth / 2 - endDotSize / 2
                if isFirst { endDot(isReached: progress > 0).offset(x: endX) }
                if isLast { endDot(isReached: progress >= 1).offset(x: endX, y: height - endDotSize) }
                if currentMinute != nil {
                    nowDot.offset(
                        x: timeWidth + 8 + barWidth / 2 - nowDotSize / 2,
                        y: min(max(height * progress - nowDotSize / 2, 0), height - nowDotSize)
                    )
                }
                times(height: height).frame(width: timeWidth, alignment: .trailing)
            }
        }
    }

    private let nowDotSize = 14.0
    private let endDotSize = 13.0

    /// Closes the bar at the start and at the end of the day.
    private func endDot(isReached: Bool) -> some View {
        Circle()
            .fill(isReached ? Color.brand : Color("Track"))
            .frame(width: endDotSize, height: endDotSize)
            .accessibilityHidden(true)
    }

    /// Marks the current time on the bar.
    private var nowDot: some View {
        Circle()
            .fill(.primary)
            .strokeBorder(Color("Page"), lineWidth: 3)
            .frame(width: nowDotSize, height: nowDotSize)
            .accessibilityHidden(true)
    }

    private func bar(height: Double) -> some View {
        ZStack(alignment: .top) {
            Color("Track")
            if isMissed {
                Stripes().fill(Color.brand)
            } else {
                Color.brand.frame(height: height * progress)
            }
        }
        .frame(width: barWidth, height: height)
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? 3 : 0, bottomLeadingRadius: isLast ? 3 : 0,
            bottomTrailingRadius: isLast ? 3 : 0, topTrailingRadius: isFirst ? 3 : 0
        ))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func times(height: Double) -> some View {
        // Stays inside this row, so it never covers a time in the next one.
        let nowTop = currentMinute.map { _ in min(max(height * progress - 9, 0), height - 18) }
        let startTop = CardLayout.titleTop + titleLine / 2 - 9
        ZStack(alignment: .topTrailing) {
            Color.clear
            if !row.isGap {
                // The current time takes the place of a label it would cover.
                if showsStart, nowTop.map({ $0 >= startTop + 18 }) ?? true {
                    label(row.start).foregroundStyle(Color.muted).frame(height: 18).offset(y: startTop)
                }
                if showsEnd, row.end > row.start, nowTop.map({ $0 <= height - 36 }) ?? true {
                    label(row.end).foregroundStyle(Color.muted).frame(height: 18).offset(y: height - 18)
                }
            }
            if let currentMinute, let nowTop {
                label(currentMinute)
                    .fontWeight(.semibold)
                    .frame(height: 18)
                    .offset(y: nowTop)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Now \(TimeText.clock(currentMinute))")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// Set only for the row that the current time falls in.
    private var currentMinute: Int? {
        guard case .today(let minute) = moment, minute >= row.start, minute < row.end else { return nil }
        return minute
    }

    private func label(_ minute: Int) -> some View {
        Text(TimeText.clock(minute)).font(.footnote).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    private func marker(_ title: LocalizedStringKey) -> some View {
        Button(action: onEditSleep) {
            HStack(spacing: 0) {
                label(row.start)
                    .foregroundStyle(Color.muted)
                    .frame(width: timeWidth, alignment: .trailing)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                // The day's first and last line start and stop at their dot.
                bar(height: isFirst || isLast ? 20 : 40)
                    .frame(height: 40, alignment: isFirst ? .bottom : .top)
                    .overlay { if isFirst || isLast { endDot(isReached: progress >= 1) } }
                    .padding(.leading, 8)
                Text(title).font(.subheadline).padding(.leading, 20)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Changes your sleep times")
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
