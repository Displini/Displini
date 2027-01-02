import DispliniKit
import SwiftUI

// How each tab works: a small moving example and a few lines about it.

/// All tabs below each other, opened from Settings.
struct TourView: View {
    var body: some View {
        ScrollView {
            // Lazy, so that an example starts when it comes on screen.
            LazyVStack(spacing: 48) {
                ForEach(AppSection.allCases, id: \.self) { TabTour(section: $0) }
            }
            .padding(24)
        }
        .pageLook()
        .navigationTitle("How Displini works")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct TabTour: View {
    let section: AppSection

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(section.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(summary).font(.subheadline).foregroundStyle(Color.muted)
            }
            example
            points
        }
        .frame(maxWidth: 420, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private var example: some View {
        VStack(spacing: 0) {
            Group {
                switch section {
                case .toDo: ToDoExample()
                case .reminders: RemindersExample()
                case .calendar: CalendarExample()
                case .assistant: AssistantExample()
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 200, alignment: .top)
            Rectangle().fill(Color("Track")).frame(height: 1)
            tabBar
        }
        .cardBackground()
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        // The lines below say the same.
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Shows where the tab is.
    private var tabBar: some View {
        HStack(spacing: 4) {
            icon(.reminders)
            icon(.toDo)
            Image(systemName: "plus")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.onBrand)
                .frame(width: 28, height: 28)
                .background(Color.brand, in: .circle)
                .frame(maxWidth: .infinity)
            icon(.calendar)
            icon(.assistant)
        }
        .padding(8)
    }

    private func icon(_ item: AppSection) -> some View {
        let isShown = item == section
        return VStack(spacing: 4) {
            Image(systemName: item.symbol)
                .symbolVariant(isShown ? .fill : .none)
                .font(.body.weight(isShown ? .semibold : .regular))
                .frame(height: 20)
            Text(item.title).font(.caption2.weight(isShown ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(isShown ? Color.primary : Color.muted)
        .frame(maxWidth: .infinity)
    }

    private var summary: LocalizedStringKey {
        switch section {
        case .toDo: "Your whole day on one line, from waking up to going to sleep."
        case .reminders: "For everything you don't want to forget, but that has no day yet."
        case .calendar: "Look further ahead than today."
        case .assistant: "Helps you find a time for what you want to do."
        }
    }

    @ViewBuilder
    private var points: some View {
        switch section {
        case .toDo:
            InfoPoint("checkmark.circle", "Tap a task when it's done", "Work, school and breaks too. The line fills up as your day goes by.")
            #if os(iOS)
            InfoPoint("hand.draw", "Hold a task to move it", "Drag it to another time. Swipe it to edit or delete it. A swipe next to it goes to the next day.")
            #else
            InfoPoint("hand.draw", "Drag a task to move it", "Use the pencil to edit it, or right-click for more.")
            #endif
            InfoPoint("plus.circle", "Add with +", "A new task goes to your first free time. You can change that.")
            InfoPoint("line.3.horizontal", "Open the menu", "It has your trackers, such as water and sleep, and Settings.")
        case .reminders:
            InfoPoint("square.and.pencil", "Write it down", "Type it at the top and press return. It doesn't need a day.")
            InfoPoint("flag", "Flag what is important", "The buttons at the top show only those.")
            InfoPoint("calendar.badge.plus", "Give it a day", "Tap the calendar next to it. It then shows up on that day.")
            InfoPoint("clock.arrow.circlepath", "Nothing gets lost", "What you didn't finish on an earlier day comes back here.")
        case .calendar:
            InfoPoint("calendar", "Tap a day", "It opens with everything that is planned, hour by hour. Swipe to go to the next one.")
            InfoPoint("rectangle.grid.1x2", "Pick your view", "Switch between month, week, day and a list.")
            InfoPoint("plus.circle", "Add with +", "Here it makes an event on the day you picked.")
            InfoPoint("person.crop.circle", "See your other calendars", "Connect Apple Calendar, also for Google and Outlook on this device.")
        case .assistant:
            InfoPoint("bell", "Plan my reminders", "It finds free time for your open reminders. This works on every device.")
            InfoPoint("bubble.left", "Ask in your own words", "This needs a device with Apple Intelligence.")
            InfoPoint("checkmark.circle", "You decide", "It only suggests. Nothing is planned until you tap Add.")
            InfoPoint("lock", "Private", "Your questions stay on this device.")
        }
    }
}

/// Goes through the steps of an example a few times, and then rests on the last one.
private struct ExampleSteps<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let count: Int
    @ViewBuilder let content: (Int) -> Content
    @State private var step = 0

    var body: some View {
        content(reduceMotion ? count - 1 : step)
            .animation(.move, value: step)
            .task {
                guard !reduceMotion else { return }
                for tick in 1..<(count * 3) {
                    do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
                    step = tick % count
                }
            }
    }
}

private struct ToDoExample: View {
    var body: some View {
        ExampleSteps(count: 4) { step in
            VStack(spacing: 0) {
                row(420, isFilled: true, height: 32, isStart: true) { Text("Wake up").font(.subheadline) }
                row(480, isFilled: step > 0, height: 64) {
                    taskRow("🏃", "Morning run", from: 480, to: 510, color: "00CC7A", isDone: step > 0)
                }
                row(600, isFilled: step > 2, height: 64) {
                    if step > 1 {
                        taskRow("🛒", "Groceries", from: 600, to: 630, color: "FFD400", isDone: step > 2)
                            .transition(.opacity)
                    } else {
                        Text("Free time").font(.footnote).foregroundStyle(Color.muted)
                    }
                }
            }
        }
    }

    private func row(
        _ minute: Int, isFilled: Bool, height: Double, isStart: Bool = false, @ViewBuilder content: () -> some View
    ) -> some View {
        // The line starts at the dot, in the middle of its row.
        let lineHeight = isStart ? height / 2 : height
        return HStack(spacing: 12) {
            Text(TimeText.clock(minute))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Color.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 48, alignment: .trailing)
            ZStack(alignment: .top) {
                Color("Track")
                Color.brand.frame(height: isFilled ? lineHeight : 0)
            }
            .frame(width: 4, height: lineHeight)
            .frame(height: height, alignment: .bottom)
            .overlay { if isStart { Circle().fill(Color.brand).frame(width: 13, height: 13) } }
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
    }

    private func taskRow(
        _ emoji: String, _ title: LocalizedStringKey, from start: Int, to end: Int, color: String, isDone: Bool
    ) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(emoji: emoji, isDone: isDone)
                .overlay(alignment: .bottomTrailing) { if isDone { IconCheck() } }
            ExampleTitle(title: title, detail: "\(TimeText.clock(start)) – \(TimeText.clock(end))", isDone: isDone)
        }
    }
}

private struct RemindersExample: View {
    var body: some View {
        ExampleSteps(count: 4) { step in
            VStack(spacing: 16) {
                row("Book the dentist", detail: step > 1 ? tomorrow : nil, isFlagged: step > 0, isDone: false)
                row("Buy milk", detail: nil, isFlagged: false, isDone: step > 2)
                row("Call grandma", detail: nil, isFlagged: false, isDone: false)
            }
        }
    }

    private var tomorrow: String { String(localized: "Tomorrow") + ", " + TimeText.clock(600) }

    private func row(_ title: LocalizedStringKey, detail: String?, isFlagged: Bool, isDone: Bool) -> some View {
        HStack(spacing: 12) {
            CheckMark(isDone: isDone)
            ExampleTitle(title: title, detail: detail, isDone: isDone)
            Image(systemName: isFlagged ? "flag.fill" : "flag").foregroundStyle(isFlagged ? .red : Color.muted)
            Image(systemName: "calendar.badge.plus").foregroundStyle(detail == nil ? Color.muted : Color.brandText)
        }
        .frame(minHeight: 44)
    }
}

private struct CalendarExample: View {
    private struct Event {
        let emoji: String
        let title: LocalizedStringKey
        let start: Int
        let end: Int
        let color: String
    }

    /// By how many days after today, going round the week.
    private static let events: [Int: [Event]] = [
        2: [Event(emoji: "💼", title: "Work", start: 540, end: 1020, color: "30C4FF")],
        0: [
            Event(emoji: "🦷", title: "Dentist", start: 600, end: 630, color: "FF7A1D"),
            Event(emoji: "🏋️", title: "Workout", start: 1080, end: 1140, color: "00CC7A"),
        ],
        4: [Event(emoji: "🎂", title: "Birthday", start: 1200, end: 1320, color: "DB1DD8")],
    ]

    var body: some View {
        let today = DayKey(Date())
        let week = today.week(calendar: .planner)
        let todayIndex = week.firstIndex(of: today) ?? 0
        ExampleSteps(count: 3) { step in
            // Rests on today.
            let picked = [2, 4, 0][step]
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 4) {
                    ForEach(week.indices, id: \.self) { index in
                        let distance = (index - todayIndex + 7) % 7
                        day(week[index], events: Self.events[distance] ?? [], isPicked: distance == picked)
                    }
                }
                ForEach(Array((Self.events[picked] ?? []).enumerated()), id: \.element.emoji) { _, event in
                    HStack(spacing: 12) {
                        EmojiBadge(emoji: event.emoji)
                        ExampleTitle(
                            title: event.title,
                            detail: "\(TimeText.clock(event.start)) – \(TimeText.clock(event.end))", isDone: false
                        )
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private func day(_ day: DayKey, events: [Event], isPicked: Bool) -> some View {
        VStack(spacing: 4) {
            Text(day.date().formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(Color.muted)
            Text(day.day, format: .number)
                .foregroundStyle(isPicked ? Color("Page") : Color.primary)
                .frame(width: 32, height: 32)
                .background(isPicked ? Color.brand : Color.clear, in: .circle)
            HStack(spacing: 4) {
                ForEach(events, id: \.emoji) { Circle().fill(Color(hex: $0.color)).frame(width: 4, height: 4) }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct AssistantExample: View {
    var body: some View {
        ExampleSteps(count: 4) { step in
            VStack(alignment: .leading, spacing: 16) {
                Text("Plan a workout tomorrow")
                    .font(.subheadline)
                    .foregroundStyle(Color.onBrand)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.brand, in: .rect(
                        topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20,
                        style: .continuous
                    ))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if step > 0 {
                    Text("You are free in the evening. How about this?").font(.subheadline).transition(.opacity)
                }
                if step > 1 {
                    HStack(spacing: 12) {
                        EmojiBadge(emoji: "🏋️")
                        ExampleTitle(
                            title: "Workout", detail: String(localized: "Tomorrow") + ", " + TimeText.clock(1080),
                            isDone: false
                        )
                        Label(step > 2 ? "Added" : "Add", systemImage: step > 2 ? "checkmark" : "plus")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.brandText)
                            .fixedSize()
                    }
                    .transition(.opacity)
                }
            }
        }
    }
}

private struct ExampleTitle: View {
    let title: LocalizedStringKey
    let detail: String?
    let isDone: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .strikethrough(isDone)
                .foregroundStyle(isDone ? Color.muted : Color.primary)
            if let detail { Text(detail).font(.caption).foregroundStyle(Color.muted) }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A symbol with a name and a line about it.
struct InfoPoint: View {
    private let symbol: String
    private let title: LocalizedStringKey
    private let text: LocalizedStringKey

    init(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) {
        self.symbol = symbol
        self.title = title
        self.text = text
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                // The room it has does not grow with the text.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(Color.brandText)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Color.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
