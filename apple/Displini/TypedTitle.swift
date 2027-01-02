import DispliniKit
import SwiftUI

// What a new task shows when a day, time, length or repeat is typed in its title. See `TypedDetails`.

/// Marks the found words behind the title. It draws only the marks, because the field draws the letters.
struct TypedMarks: View {
    let text: String
    let ranges: [NSRange]

    var body: some View {
        pieces
            .textRenderer(MarkRenderer(color: Color.brand.opacity(0.28)))
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var pieces: Text {
        let whole = text as NSString
        var result = Text(verbatim: "")
        var end = 0
        for (index, range) in ranges.enumerated() where range.location >= end && NSMaxRange(range) <= whole.length {
            result = result + Text(verbatim: whole.substring(with: NSRange(location: end, length: range.location - end)))
                + Text(verbatim: whole.substring(with: range)).customAttribute(TypedMark(index: index))
            end = NSMaxRange(range)
        }
        return result + Text(verbatim: whole.substring(from: end))
    }
}

private struct TypedMark: TextAttribute {
    let index: Int
}

private struct MarkRenderer: TextRenderer {
    let color: Color

    var displayPadding: EdgeInsets { EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            // Words that go on in the next line get a mark on both.
            var marks: [Int: CGRect] = [:]
            for run in line {
                guard let mark = run[TypedMark.self] else { continue }
                let bounds = run.typographicBounds.rect
                marks[mark.index] = marks[mark.index]?.union(bounds) ?? bounds
            }
            for bounds in marks.values {
                let shape = RoundedRectangle(cornerRadius: 6, style: .continuous).path(in: bounds.insetBy(dx: -2, dy: 0))
                context.fill(shape, with: .color(color))
            }
        }
    }
}

/// One thing that was found in the title. A tap puts its words back.
struct TypedChip: View {
    let label: Text
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.selection)
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(Color.muted).accessibilityHidden(true)
                label.lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "xmark")
                    .imageScale(.small)
                    .foregroundStyle(Color.muted)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(Color("Tile"), in: .capsule)
            .padding(.vertical, 5)
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityHint("Keeps these words in the title instead.")
    }
}

/// Puts things next to each other, and goes on below when a line is full.
struct FlowRow: Layout {
    var spacing = 8.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(in: proposal.width ?? .infinity, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var origin = CGPoint.zero
        var lineHeight = 0.0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            // Half a point of room, because widths are rounded.
            if origin.x > 0, origin.x + size.width > width + 0.5 {
                origin = CGPoint(x: 0, y: origin.y + lineHeight)
                lineHeight = 0
            }
            defer {
                origin.x += size.width + spacing
                lineHeight = max(lineHeight, size.height)
            }
            return CGRect(origin: origin, size: size)
        }
    }
}
