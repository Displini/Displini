import DispliniKit
import SwiftUI

/// Today's inspiration and quote, between the all-day tasks and the timeline. A tap makes them short.
struct DayHeader: View {
    @Environment(DaySelection.self) private var selection
    @AppStorage(Setting.showsQuote) private var showsQuote = true
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = true
    @AppStorage(Setting.shortensDailyText) private var isShort = false
    let day: DayKey

    var body: some View {
        if day == selection.today, showsAffirmation || showsQuote {
            Button {
                Haptics.play(.selection)
                withAnimation(.feedback) { isShort.toggle() }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    texts.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .rotationEffect(.degrees(isShort ? 0 : 180))
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                }
                .padding(12)
                .cardBackground()
                .contentShape(.rect)
            }
            .buttonStyle(.pressCard)
            .accessibilityElement(children: .combine)
            .accessibilityHint(isShort ? "Shows the whole text" : "Makes the text shorter")
            .accessibilityIdentifier("dailyText")
            .padding(.bottom, 16)
        }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsAffirmation {
                Text(DailyText.affirmation(on: day)).font(.subheadline.weight(.medium)).lineLimit(isShort ? 1 : nil)
            }
            // The short version is one line, whichever texts are on.
            if showsQuote, !(isShort && showsAffirmation) {
                let quote = DailyText.quote(on: day)
                VStack(alignment: .leading, spacing: 4) {
                    Text("“\(quote.text)”").font(.subheadline.italic()).lineLimit(isShort ? 1 : nil)
                    if !isShort { Text(quote.author).font(.caption).foregroundStyle(Color.muted) }
                }
            }
        }
        .multilineTextAlignment(.leading)
    }
}
