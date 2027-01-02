import DispliniKit
import SwiftData
import SwiftUI

/// Two things on a day that can't both happen.
@MainActor
struct DayClash: Identifiable {
    let day: DayKey
    let clash: Clash
    let first: AgendaItem
    let second: AgendaItem
    /// A free time on the same day, for each of the two that has one.
    let freeStarts: [String: Int]

    nonisolated var id: String { "\(day.string)|\(clash.id)" }
    /// What is kept when the person wants both. Things that repeat together ask only once.
    var acceptedKey: String { first.repeats && second.repeats ? clash.id : id }
}

@MainActor
enum ClashFinder {
    /// What still clashes from now on. `items` are all things of the day, also the ones a page hides.
    static func find(on day: DayKey, among items: [AgendaItem], sleep: SleepPlan, accepted: String) -> [DayClash] {
        let now = Date()
        let today = DayKey(now)
        guard day >= today else { return [] }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let parts = byID.values.compactMap { $0.clashItem(on: day) }
            .filter { day > today || $0.end > TimeText.minute(of: now) }
        let kept = Set(accepted.split(separator: "\n").map(String.init))
        let earliest = day == today ? max(sleep.wake, TimeText.nextQuarterHour()) : sleep.wake
        let latest = sleep.bedtime > sleep.wake ? min(sleep.bedtime, Timeline.minutesPerDay) : Timeline.minutesPerDay
        return Clashes.find(in: parts).compactMap { clash in
            guard let first = byID[clash.first.id], let second = byID[clash.second.id] else { return nil }
            var free: [String: Int] = [:]
            for item in [clash.first, clash.second] where item.kind != .work {
                free[item.id] = Clashes.freeStart(for: item, among: parts, from: earliest, until: latest)
            }
            let found = DayClash(day: day, clash: clash, first: first, second: second, freeStarts: free)
            return kept.contains(found.acceptedKey) ? nil : found
        }
    }
}

private extension AgendaItem {
    var repeats: Bool {
        switch content {
        case .event: false
        case .task(let task): task.repeatRule != nil
        case .tracker: true
        }
    }

    /// Nil for what never clashes, such as a meal, medication or something that is done.
    func clashItem(on day: DayKey) -> ClashItem? {
        guard let time = timelineItem, time.duration > 0, !isDone(on: day) else { return nil }
        var spans = [TimeSpan(start: time.start, end: time.end)]
        let kind: ClashItem.Kind
        switch content {
        case .event(let event):
            guard event.special == nil, !Clashes.isDayOff(title: title) else { return nil }
            if Clashes.isWork(title: title, calendar: event.calendarName) {
                // A shift is work itself, and a meeting is something to do during it.
                kind = time.duration >= 180 ? .work : .task
            } else {
                kind = event.isOnline ? .task : .appointment
            }
        case .task(let task):
            let isAway = task.place != nil || Clashes.isAppointment(title: title)
            kind = isAway && VideoCall.first(in: task.notes) == nil ? .appointment : .task
        case .tracker(let item):
            guard case .block(let block) = item.source else { return nil }
            kind = block.kind == .workout ? .task : .work
            spans = block.parts
        }
        return ClashItem(id: id, title: title, kind: kind, spans: spans)
    }
}

/// A triangle that says what clashes, and opens the ways out. Shows nothing when all is well.
struct ClashNotice: View {
    let clashes: [DayClash]
    @State private var isOpen = false

    var body: some View {
        if let first = clashes.first {
            Button {
                Haptics.play(.tap)
                isOpen = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.title3)
                    Text(clashes.count == 1
                        ? "\(first.first.title) and \(first.second.title) are at the same time"
                        : "\(clashes.count) things are at the same time")
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.press)
            .accessibilityHint("Shows what you can do about it")
            .accessibilityIdentifier("clashNotice")
            // Closes by itself once nothing clashes, because this view goes away then.
            .sheet(isPresented: $isOpen) { ClashSheet(clashes: clashes) }
        }
    }
}

private struct ClashSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(DaySelection.self) private var selection
    @AppStorage(Setting.acceptedClashes) private var accepted = ""
    let clashes: [DayClash]
    @State private var editor: EditorRequest?
    @State private var openedEvent: CalendarEntry?

    var body: some View {
        NavigationStack {
            CardForm {
                ForEach(clashes) { clash in
                    Section {
                        row(clash.first)
                        row(clash.second)
                        actions(for: clash.first, in: clash)
                        actions(for: clash.second, in: clash)
                        Button("Keep Both", systemImage: "checkmark") { keep(clash) }.tint(.primary)
                    } header: {
                        Text(clash.day.title(today: selection.today))
                    }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle("At the same time")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .offersUndo()
        .sheet(item: $editor) { TaskEditor(request: $0) }
        .eventSheet($openedEvent)
        #if os(macOS)
        .frame(width: 440, height: 480)
        #endif
    }

    private func row(_ item: AgendaItem) -> some View {
        HStack(spacing: 12) {
            Circle().fill(item.color).frame(width: 12, height: 12).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.headline)
                if let time = item.timelineItem {
                    Text("\(TimeText.clock(time.start)) – \(TimeText.clock(time.end % Timeline.minutesPerDay))")
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func actions(for item: AgendaItem, in clash: DayClash) -> some View {
        let free = clash.freeStarts[item.id]
        switch item.content {
        case .task(let task):
            // Moving one that repeats would move it on every day.
            if let free, task.repeatRule == nil {
                Button("Move \(task.title) to \(TimeText.clock(free))", systemImage: "arrow.right.circle") {
                    Haptics.play(.success)
                    withAnimation(.move) { task.startMinute = free }
                    context.saveNow()
                }
                .tint(.primary)
            }
            Button("Change \(task.title)", systemImage: "pencil") { editor = .edit(task, day: clash.day) }.tint(.primary)
        case .event(let event):
            // Never moved with one tap, because others can be invited.
            VStack(alignment: .leading, spacing: 4) {
                Button("Change \(event.title)", systemImage: "pencil") { openedEvent = event }.tint(.primary)
                if let free {
                    Text("You are free at \(TimeText.clock(free)) that day.").font(.caption).foregroundStyle(Color.muted)
                }
            }
        case .tracker(let tracker):
            if case .block(let block) = tracker.source {
                Button(block.kind == .work ? "Take the day off from \(block.name)" : "Skip \(block.name) this day",
                       systemImage: block.kind == .work ? "beach.umbrella" : "forward.end") {
                    Haptics.play(.success)
                    withAnimation(.move) { block.setDayOff(true, on: clash.day) }
                    context.saveNow()
                }
                .tint(.primary)
            }
        }
    }

    private func keep(_ clash: DayClash) {
        Haptics.play(.selection)
        // The oldest go first, so the list stays short.
        let keys = accepted.split(separator: "\n").map(String.init).suffix(199) + [clash.acceptedKey]
        withAnimation(.move) { accepted = keys.joined(separator: "\n") }
    }
}

extension ClashFinder {
    /// What a new appointment would clash with, by name. For a suggestion that is not on the day yet.
    /// Something with the same name at that time is that appointment itself, so it doesn't count.
    static func titles(
        clashingWith title: String, on day: DayKey, start: Int, duration: Int, isOnline: Bool = false,
        in context: ModelContext, calendar: CalendarStore
    ) -> [String] {
        let key = day.string
        let tasks = (try? context.fetch(FetchDescriptor<PlannerTask>(
            predicate: #Predicate { $0.dayString == key || $0.repeatRaw != nil }
        ))) ?? []
        let items = tasks.filter { $0.occurs(on: day) }.map { AgendaItem(.task($0)) }
            + calendar.entries(on: day).map { AgendaItem(.event($0)) }
            + TrackerData(context: context).items(on: day).map { AgendaItem(.tracker($0)) }
        let new = ClashItem(
            id: "new", title: title, kind: isOnline ? .task : .appointment,
            spans: [TimeSpan(start: start, end: min(start + duration, Timeline.minutesPerDay))]
        )
        return Clashes.find(in: items.compactMap { $0.clashItem(on: day) } + [new])
            .filter { $0.first.id == new.id || $0.second.id == new.id }
            .map { $0.first.id == new.id ? $0.second.title : $0.first.title }
    }
}

/// One line with the triangle, for a page that has no room for the ways out.
struct ClashLabel: View {
    let titles: [String]

    var body: some View {
        if !titles.isEmpty {
            Label {
                Text("At the same time as \(titles.formatted(.list(type: .and)))")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.footnote)
        }
    }
}
