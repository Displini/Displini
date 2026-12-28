import DispliniKit
import SwiftUI

/// Today's inspiration and quote, between the all-day tasks and the timeline. Both can be removed, each on its own.
struct DayHeader: View {
    @Environment(DaySelection.self) private var selection
    @AppStorage(Setting.showsQuote) private var showsQuote = true
    @AppStorage(Setting.showsAffirmation) private var showsAffirmation = true
    @AppStorage(Setting.quoteRemovedOn) private var quoteRemovedOn = 0
    @AppStorage(Setting.affirmationRemovedOn) private var affirmationRemovedOn = 0
    let day: DayKey

    private var hasAffirmation: Bool { showsAffirmation && affirmationRemovedOn != day.ordinal }
    private var hasQuote: Bool { showsQuote && quoteRemovedOn != day.ordinal }

    var body: some View {
        if day == selection.today, hasAffirmation || hasQuote {
            VStack(spacing: 0) {
                if hasAffirmation {
                    DailyTextRow(
                        name: "daily inspiration", id: "affirmation", isOn: $showsAffirmation,
                        removedOn: $affirmationRemovedOn, day: day
                    ) { isShort in
                        Text(DailyText.affirmation(on: day))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(isShort ? 1 : nil)
                    }
                }
                if hasAffirmation, hasQuote { Divider().padding(.leading, 12) }
                if hasQuote {
                    DailyTextRow(
                        name: "quote of the day", id: "quote", isOn: $showsQuote,
                        removedOn: $quoteRemovedOn, day: day
                    ) { isShort in
                        let quote = DailyText.quote(on: day)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("“\(quote.text)”").font(.subheadline.italic()).lineLimit(isShort ? 1 : nil)
                            if !isShort { Text(quote.author).font(.caption).foregroundStyle(Color.muted) }
                        }
                    }
                }
            }
            .cardBackground()
            .padding(.bottom, 16)
            .transition(.opacity)
        }
    }
}

/// A tap on the text makes both texts short or whole again. The cross removes this one.
private struct DailyTextRow<Content: View>: View {
    @AppStorage(Setting.shortensDailyText) private var isShort = false
    /// As it stands in "Remove quote of the day".
    let name: LocalizedStringResource
    let id: String
    @Binding var isOn: Bool
    @Binding var removedOn: Int
    let day: DayKey
    @ViewBuilder let text: (Bool) -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button {
                Haptics.play(.selection)
                withAnimation(.feedback) { isShort.toggle() }
            } label: {
                text(isShort)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.leading, .vertical], 12)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.pressCard)
            .accessibilityElement(children: .combine)
            .accessibilityHint(isShort ? "Shows the whole text" : "Makes the text shorter")
            .accessibilityIdentifier(id)
            Menu {
                Section("You can turn it back on in Settings.") {
                    Button("Remove for Today", systemImage: "sun.max") { remove { removedOn = day.ordinal } }
                    Button("Remove Every Day", systemImage: "xmark") { remove { isOn = false } }
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.press)
            .menuIndicator(.hidden)
            .accessibilityLabel(Text("Remove \(name)"))
            .accessibilityIdentifier("remove-\(id)")
        }
    }

    private func remove(_ change: () -> Void) {
        Haptics.play(.selection)
        withAnimation(.move, change)
    }
}
