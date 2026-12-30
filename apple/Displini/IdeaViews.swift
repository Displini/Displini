import DispliniKit
import SwiftData
import SwiftUI

extension DayIdea {
    var title: String {
        switch kind {
        case .clash(let day, let first, let second):
            String(localized: "\(day.title(today: DayKey(Date()))): \(first) and \(second) are at the same time")
        case .planToday(let missed, let reminders):
            missed == 0 ? String(localized: "Reminders without a time: \(reminders)")
                : reminders == 0 ? String(localized: "Not finished on earlier days: \(missed)")
                : String(localized: "Still open: \(missed + reminders)")
        case .makeRoom: String(localized: "Your day is packed")
        case .usual(let titles): String(localized: "You often do this today: \(titles.formatted(.list(type: .and)))")
        case .prepareTomorrow(let open): String(localized: "Tomorrow is still empty. Open: \(open)")
        }
    }

    /// On the button, and as what the person said once it is tapped.
    var request: String {
        switch kind {
        case .clash: String(localized: "Find a way out")
        case .planToday: String(localized: "Make today's plan")
        case .makeRoom: String(localized: "Make some room")
        case .usual: String(localized: "Add it to today")
        case .prepareTomorrow: String(localized: "Plan tomorrow")
        }
    }

    var symbol: String {
        switch kind {
        case .clash: "exclamationmark.triangle"
        case .planToday: "calendar.badge.plus"
        case .makeRoom: "arrow.uturn.right"
        case .usual: "arrow.clockwise"
        case .prepareTomorrow: "moon"
        }
    }
}

/// An idea on the AI tab.
struct IdeaCard: View {
    let idea: DayIdea
    let onAccept: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(idea.title, systemImage: idea.symbol).font(.subheadline.weight(.medium))
            Button(idea.request, action: onAccept).buttonStyle(.brand)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .accessibilityIdentifier("idea-\(idea.id)")
    }
}

/// The best idea of the moment, above today's timeline. The answer comes on the AI tab.
struct IdeaLine: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarStore.self) private var calendar
    @Environment(DaySelection.self) private var selection
    @Environment(Assistant.self) private var assistant
    @AppStorage(Setting.showsIdeas) private var showsIdeas = true
    @AppStorage(Setting.ideasRemovedOn) private var removedOn = 0
    let day: DayKey
    let changes: [[Int]]

    private struct Moment: Equatable {
        let changes: [[Int]]
        let openings: Int
    }

    /// Today's clash has its own notice right above this.
    private var idea: DayIdea? {
        assistant.ideas.first { idea in
            if case .clash(let on, _, _) = idea.kind { on != day } else { true }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if showsIdeas, removedOn != day.ordinal, let idea {
                HStack(spacing: 0) {
                    Button { assistant.show(idea, calendar: calendar, context: context) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles").foregroundStyle(Color.brandText).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(idea.title).font(.footnote).foregroundStyle(Color.muted)
                                Text(idea.request).font(.subheadline.weight(.medium))
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding([.leading, .vertical], 12)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.pressCard)
                    .accessibilityIdentifier("ideaLine")
                    Menu {
                        Section("You can turn it back on in Settings.") {
                            Button("Remove for Today", systemImage: "sun.max") { withAnimation(.move) { removedOn = day.ordinal } }
                            Button("Remove Every Day", systemImage: "xmark") { withAnimation(.move) { showsIdeas = false } }
                        }
                    } label: {
                        Image(systemName: "xmark").font(.footnote).foregroundStyle(Color.muted)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("Remove the AI's idea")
                }
                .cardBackground()
                .padding(.bottom, 16)
                .transition(.opacity)
            }
        }
        // Reading the whole planner would make the opening movement stutter, so it waits for that.
        .task(id: Moment(changes: changes, openings: selection.openings)) {
            guard (try? await selection.waitUntilStill()) != nil else { return }
            withAnimation(.feedback) { assistant.refresh(calendar: calendar, context: context) }
        }
    }
}
