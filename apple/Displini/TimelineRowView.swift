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
    /// The colour of what is planned, for the part of the bar that is still to come.
    let color: Color?
    @ViewBuilder let content: Content
    let onEditSleep: () -> Void

    private let timeWidth = 54.0
    private let barWidth = 6.0

    private var progress: Double { moment.progress(of: row) }

    var body: some View {
        switch row.content {
        case .wake: marker("Wake up", emoji: "☀️")
        case .sleep: marker("Sleep", emoji: "🌙")
        case .item: stretch(minHeight: Timeline.height(forDuration: row.end - row.start))
        case .freeTime, .shortBreak: stretch(minHeight: Timeline.height(forGap: row.end - row.start))
        }
    }

    private func stretch(minHeight: Double) -> some View {
        HStack(alignment: row.isGap ? .center : .top, spacing: 10) {
            Color.clear.frame(width: timeWidth + barWidth + 8, height: 1)
            content
                .overlay {
                    if currentMinute != nil, !row.isGap {
                        CurrentCardBorder()
                    }
                }
                // Keeps cards that follow each other directly apart.
                .padding(.vertical, row.isGap ? 0 : 5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: minHeight)
        .background(alignment: .topLeading) {
            GeometryReader { space in
                let height = space.size.height
                bar(height: height).offset(x: timeWidth + 8)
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

    private let nowDotSize = 18.0

    /// Marks the current time on the bar.
    private var nowDot: some View {
        Circle()
            .fill(Color.brand)
            .strokeBorder(Color("Page"), lineWidth: 3)
            .frame(width: nowDotSize, height: nowDotSize)
            .background { Circle().fill(Color.brand.opacity(0.25)).padding(-5) }
            .accessibilityHidden(true)
    }

    private func bar(height: Double) -> some View {
        ZStack(alignment: .top) {
            Color("Track")
            color?.opacity(0.45)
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
        ZStack(alignment: .topTrailing) {
            Color.clear
            if !row.isGap {
                // The current time takes the place of a label it would cover.
                if showsStart, nowTop.map({ $0 >= 18 }) ?? true {
                    label(row.start).foregroundStyle(.secondary)
                }
                if showsEnd, row.end > row.start, nowTop.map({ $0 <= height - 36 }) ?? true {
                    label(row.end).foregroundStyle(.secondary).offset(y: height - 18)
                }
            }
            if let currentMinute, let nowTop {
                label(currentMinute)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.brandText)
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
        Text(TimeText.clock(minute)).font(.footnote.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    private func marker(_ title: LocalizedStringKey, emoji: String) -> some View {
        let color = progress >= 1 ? Color.brand : Color("Track")
        return Button(action: onEditSleep) {
            HStack(spacing: 0) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                    label(row.start)
                }
                .frame(width: timeWidth - 6, alignment: .trailing)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                Text(emoji)
                    .font(.footnote)
                    .frame(width: 28, height: 28)
                    .background(color, in: .circle)
                    .padding(.leading, 4)
                Spacer(minLength: 0)
            }
            .background(alignment: .leading) {
                // Joins the bar to the rows above and below.
                VStack(spacing: 0) {
                    isFirst ? Color.clear : color
                    isLast ? Color.clear : color
                }
                .frame(width: barWidth)
                .offset(x: timeWidth + 8)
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
