import SwiftUI

/// Falls once over a day when everything on it is done.
struct Confetti: View {
    @State private var start = Date()

    private static let seconds = 2.5

    var body: some View {
        TimelineView(.animation) { clock in
            Canvas { canvas, size in
                let progress = clock.date.timeIntervalSince(start) / Self.seconds
                guard progress < 1 else { return }
                for index in 0..<70 {
                    // Fixed fractions for each piece, so it follows one path.
                    let seed = Double(index)
                    let column = (seed * 0.618).truncatingRemainder(dividingBy: 1)
                    let speed = 0.7 + (seed * 0.37).truncatingRemainder(dividingBy: 1) * 0.6
                    let x = column * size.width + sin(progress * 8 + seed) * 14
                    let y = progress * speed * (size.height + 80) - 40

                    var piece = canvas
                    piece.opacity = min(1, (1 - progress) * 3)
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .degrees(progress * 540 + seed * 40))
                    piece.fill(
                        Path(CGRect(x: -4, y: -6, width: 8, height: 12)),
                        with: .color(Color(hex: Color.taskPalette[index % Color.taskPalette.count]))
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
