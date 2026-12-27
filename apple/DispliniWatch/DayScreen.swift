import DispliniKit
import SwiftUI

/// The tasks of today or tomorrow. A tap on a task ticks it off.
struct DayScreen: View {
    enum Day { case today, tomorrow }

    @Environment(WatchStore.self) private var store
    let day: Day
    let now: Date

    var body: some View {
        let today = DayKey(now)
        let key = day == .today ? today : today.adding(days: 1)
        Group {
            if let items = store.state.plan?.items(on: key) {
                list(items, on: key)
            } else {
                ContentUnavailableView {
                    Label("Open Displini on your iPhone", systemImage: "iphone")
                } description: {
                    Text("Your tasks then appear here.")
                }
            }
        }
        .navigationTitle(day == .today ? "Today" : "Tomorrow")
    }

    private func list(_ items: [WatchPlan.Item], on key: DayKey) -> some View {
        let minute = day == .today ? Self.minute(of: now) : nil
        let timed = items.filter { $0.start != nil }
        let allDay = items.filter { $0.start == nil }
        return ScrollViewReader { scroll in
            List {
                if items.isEmpty {
                    Text("Nothing planned").foregroundStyle(Color.muted).listRowBackground(Color.clear)
                } else {
                    DayProgress(items: items, day: key).listRowBackground(Color.clear)
                }
                ForEach(timed) { ItemRow(item: $0, day: key, minute: minute) }
                if !allDay.isEmpty {
                    Section("All day") {
                        ForEach(allDay) { ItemRow(item: $0, day: key, minute: minute) }
                    }
                }
                if day == .today {
                    NavigationLink("Tomorrow") { DayScreen(day: .tomorrow, now: now) }
                        .listRowBackground(CardShape())
                }
            }
            .onAppear {
                // Opens at what comes now, not at this morning.
                guard let minute, let next = timed.first(where: { ($0.start ?? 0) + $0.duration > minute }),
                      next.id != timed.first?.id else { return }
                scroll.scrollTo(next.id, anchor: .top)
            }
        }
    }

    private static func minute(of date: Date) -> Int {
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (time.hour ?? 0) * 60 + (time.minute ?? 0)
    }
}

/// How much of the day is done.
private struct DayProgress: View {
    @Environment(WatchStore.self) private var store
    let items: [WatchPlan.Item]
    let day: DayKey

    var body: some View {
        let checkable = items.filter(\.isCheckable)
        let done = checkable.filter { store.state.isDone($0, on: day) }.count
        if !checkable.isEmpty {
            HStack(spacing: 8) {
                ZStack {
                    Circle().stroke(Color.track, lineWidth: 4)
                    Circle().trim(from: 0, to: Double(done) / Double(checkable.count))
                        .stroke(store.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .opacity(done > 0 ? 1 : 0)
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
                Text("\(done) of \(checkable.count) done")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct ItemRow: View {
    @Environment(WatchStore.self) private var store
    let item: WatchPlan.Item
    let day: DayKey
    /// Now, or nil when the day isn't today.
    let minute: Int?

    private var isDone: Bool { store.state.isDone(item, on: day) }
    private var isGoingOn: Bool { minute.map(item.isGoingOn) ?? false }

    var body: some View {
        Group {
            if item.isCheckable {
                Button { store.toggle(item, on: day) } label: { content }
                    .accessibilityLabel(isDone ? "Mark \(item.title) as not done" : "Mark \(item.title) as done")
                    .accessibilityValue(time ?? "")
            } else {
                content.accessibilityElement(children: .combine)
            }
        }
        .listRowBackground(CardShape())
    }

    private var content: some View {
        HStack(spacing: 8) {
            Text(item.emoji)
                .font(.system(size: 18))
                .frame(width: 32, height: 32)
                .background(Color(hex: item.colorHex), in: .circle)
                .opacity(isDone ? 0.45 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    if item.isImportant {
                        Image(systemName: "flag.fill").font(.caption2).foregroundStyle(.red)
                            .accessibilityLabel("Important")
                    }
                    Text(item.title)
                        .lineLimit(3)
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? Color.muted : .primary)
                        // Hidden while the wrist is down, for someone who set their watch to that.
                        .privacySensitive()
                }
                if let time {
                    Text(time)
                        .font(.footnote)
                        .foregroundStyle(isGoingOn && !isDone ? store.accent : Color.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.isCheckable {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? .primary : Color.muted)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .padding(.vertical, 4)
    }

    private var time: String? {
        guard let start = item.start else { return nil }
        let end = Self.clock(start + item.duration)
        if isGoingOn { return String(localized: "Now, until \(end)") }
        return item.duration > 0 ? "\(Self.clock(start)) – \(end)" : Self.clock(start)
    }

    /// In the person's own 12 or 24 hour style, on a fixed day without a clock change.
    private static func clock(_ minute: Int) -> String {
        let midnight = Calendar.current.startOfDay(for: DayKey(year: 2026, month: 1, day: 15).date())
        return midnight.addingTimeInterval(Double(minute) * 60).formatted(date: .omitted, time: .shortened)
    }
}

/// The surface of a row, the same as the cards on the iPhone.
private struct CardShape: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.card)
    }
}

/// The iPhone app's colours for a dark page. A watch is always dark.
extension Color {
    static let card = Color(hex: "161719")
    static let track = Color(hex: "26282C")
    static let muted = Color(hex: "9297A1")

    init(hex: String) {
        let rgb = RGB(hex: hex) ?? .white
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
