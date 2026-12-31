import DispliniKit
import SwiftUI

/// A title that opens a calendar to go to another day.
struct DayPickerButton<Title: View>: View {
    @Binding var day: DayKey
    let today: DayKey
    /// Off when the title has its own arrow.
    var showsArrow = true
    @ViewBuilder let title: Title
    @State private var isOpen = false

    var body: some View {
        Button {
            Haptics.play(.tap)
            isOpen = true
        } label: {
            HStack(spacing: 4) {
                title
                if showsArrow {
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Color.muted)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityHint("Opens a calendar to pick a day")
        .popover(isPresented: $isOpen) {
            VStack(spacing: 0) {
                DatePicker("Day", selection: Binding(
                    get: { day.date() },
                    set: {
                        day = DayKey($0)
                        isOpen = false
                    }
                ), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                // The selected day has white text, which the accent colors are too light for.
                .tint(Color.brandCalendar)
                if day != today {
                    Button("Today") {
                        day = today
                        isOpen = false
                    }
                    .buttonStyle(.quiet)
                }
            }
            .padding()
            .frame(width: 330)
            .presentationCompactAdaptation(.popover)
        }
    }
}
