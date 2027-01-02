import DispliniKit
import SwiftData
import SwiftUI

/// What was written down at the end of the day. It is kept in the journal, with the earlier ones.
struct WindDownNote: View {
    @Query private var entries: [JournalEntry]
    @State private var editing: JournalEntry?

    init(day: DayKey) { _entries = Query(JournalEntry.latest(on: day)) }

    var body: some View {
        if let entry = entries.first {
            Button { editing = entry } label: {
                VStack(alignment: .leading, spacing: 4) {
                    if !entry.title.isBlank { Text(entry.title).foregroundStyle(.lessImportant) }
                    if !entry.text.isBlank { Text(entry.text).lineLimit(3) }
                }
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.pressCard)
            .accessibilityHint("Opens your note")
            .sheet(item: $editing) { JournalEditor(entry: $0).leavesCard() }
        }
    }
}

/// Starts a note at the end of the day, for as long as there is none.
struct WindDownButton: View {
    @Query private var entries: [JournalEntry]
    @State private var editing: JournalEntry?
    private let day: DayKey
    private let minute: Int
    private let isSmall: Bool

    /// `minute` is when the wind down starts, for a note on another day than today.
    init(day: DayKey, minute: Int, isSmall: Bool) {
        (self.day, self.minute, self.isSmall) = (day, minute, isSmall)
        _entries = Query(JournalEntry.latest(on: day))
    }

    var body: some View {
        // The sheet stays when the button goes.
        ZStack {
            if entries.isEmpty {
                LogButton(title: "Note", symbol: "square.and.pencil", isSmall: isSmall, action: write)
                    .accessibilityLabel("Write a note")
                    .accessibilityIdentifier("windDownNote")
            }
        }
        .sheet(item: $editing) { JournalEditor(entry: $0).leavesCard() }
    }

    private func write() {
        let isToday = day == DayKey(Date())
        editing = JournalEntry(day: day, minute: isToday ? TimeText.minute(of: Date()) : minute)
    }
}

private extension JournalEntry {
    static func latest(on day: DayKey) -> FetchDescriptor<JournalEntry> {
        let key = day.string
        return FetchDescriptor(
            predicate: #Predicate<JournalEntry> { $0.dayString == key }, sortBy: [SortDescriptor(\.minute, order: .reverse)]
        )
    }
}
