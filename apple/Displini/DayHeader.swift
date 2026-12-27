import DispliniKit
import SwiftUI

/// The texts above the timeline, for someone who turned them on.
struct DayHeader: View {
    @AppStorage(Setting.showsQuote) private var showsQuote = false
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = false
    let day: DayKey

    var body: some View {
        if showsAffirmation || showsQuote {
            VStack(spacing: 8) {
                if showsAffirmation {
                    text(Text(DailyText.affirmation(on: day)).font(.subheadline.weight(.medium)))
                }
                if showsQuote {
                    let quote = DailyText.quote(on: day)
                    text(Text("“\(quote.text)”").font(.subheadline.italic())
                        + Text("\n\(quote.author)").font(.caption).foregroundStyle(Color.muted))
                }
            }
            .padding(.bottom, 16)
        }
    }

    private func text(_ text: Text) -> some View {
        text
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
    }
}
