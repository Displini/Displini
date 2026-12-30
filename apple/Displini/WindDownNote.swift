import DispliniKit
import SwiftData
import SwiftUI

/// A place to write something down at the end of the day. It is kept in the journal, with the earlier ones.
struct WindDownNote: View {
    @Query private var entries: [JournalEntry]
    @State private var editing: JournalEntry?
    private let day: DayKey
    private let minute: Int

    /// `minute` is when the wind down starts, for a note on another day than today.
    init(day: DayKey, minute: Int) {
        self.day = day
        self.minute = minute
        let key = day.string
        _entries = Query(filter: #Predicate<JournalEntry> { $0.dayString == key }, sort: \.minute, order: .reverse)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let entry = entries.first {
                Button { editing = entry } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        if !entry.title.isBlank { Text(entry.title).foregroundStyle(Color.muted) }
                        if !entry.text.isBlank { Text(entry.text).lineLimit(3) }
                    }
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressCard)
                .accessibilityHint("Opens your note")
            }
            if entries.isEmpty {
                Button("Write a note", systemImage: "square.and.pencil", action: write)
                    .buttonStyle(.quiet)
                    .accessibilityIdentifier("windDownNote")
            }
        }
        .sheet(item: $editing) { JournalEditor(entry: $0) }
    }

    private func write() {
        let isToday = day == DayKey(Date())
        let entry = JournalEntry(day: day, minute: isToday ? TimeText.minute(of: Date()) : minute)
        entry.title = DailyText.prompt(on: day)
        editing = entry
    }
}
