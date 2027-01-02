import DispliniKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Moving a task to another time by dragging its card.
///
/// The day's normal timeline squeezes hours of free time into a small strip, so while a task is held, the day
/// is shown to scale instead.
@MainActor
@Observable
final class TaskDrag {
    struct Move: Equatable {
        let task: PlannerTask
        let start: Int
    }

    /// 15 minutes are 18 points, enough to aim at with a finger.
    static let pointsPerMinute = 1.2

    private(set) var isActive = false
    private(set) var start = 0
    /// The part of the day above the top edge, in points.
    private(set) var offset = 0.0
    /// Where the task goes, until that is saved.
    var move: Move?
    private(set) var task: PlannerTask?
    /// The card that is swiped open. Only one is at a time.
    var openCard: AnyHashable?
    @ObservationIgnored private var anchor: Double?
    @ObservationIgnored private var firstY = 0.0
    @ObservationIgnored private var y = 0.0
    @ObservationIgnored private var leftFirstSpot = false
    /// Where the finger came down, and the top of the day, both in the window.
    @ObservationIgnored var touchDown: Double?
    @ObservationIgnored var dayTop = 0.0

    /// The task that was picked up. Nothing shows until it is over the day.
    func lift(_ task: PlannerTask) {
        cancel()
        openCard = nil
        self.task = task
        start = task.startMinute ?? 0
    }

    func enter(at y: Double) {
        guard let task, let original = task.startMinute else { return }
        if anchor == nil {
            // The system reports a drag a moment late. Counting from where the finger came down keeps the first part.
            let first = touchDown.map { $0 - dayTop } ?? y
            // Puts the task under the finger, so nothing jumps.
            offset = Double(original) * Self.pointsPerMinute - first + 16
            anchor = first + offset
            firstY = first
            Haptics.play(.tap)
        }
        isActive = true
        drag(to: y)
    }

    func drag(to y: Double) {
        guard isActive, let anchor, let original = task?.startMinute else { return }
        self.y = y
        if abs(y - firstY) > 10 { leftFirstSpot = true }
        let moved = Timeline.draggedStart(from: original, movedBy: (y + offset - anchor) / Self.pointsPerMinute)
        guard moved != start else { return }
        start = moved
        Haptics.play(.selection)
    }

    /// Shows an earlier or later part of the day while the finger is near an edge.
    func scrollNearEdge(height: Double, seconds: Double) {
        guard isActive, leftFirstSpot else { return }
        let zone = min(70, height / 4)
        let speed = 420 * seconds
        let last = Double(Timeline.minutesPerDay) * Self.pointsPerMinute + 24 - height
        if y < zone, offset > -24 {
            offset = max(-24, offset - speed * min(1, (zone - y) / zone))
        } else if y > height - zone, offset < last {
            offset = min(last, offset + speed * min(1, (y - height + zone) / zone))
        } else {
            return
        }
        drag(to: y)
    }

    /// Hides the hours, but the task can still come back.
    func leave() { isActive = false }

    func cancel() {
        isActive = false
        task = nil
        anchor = nil
        leftFirstSpot = false
    }

    func drop() {
        if isActive, let task, start != task.startMinute { move = Move(task: task, start: start) }
        cancel()
    }
}

/// Something on the day, drawn to scale while a task is dragged.
struct DayBlock: Identifiable {
    let id: String
    let title: String
    let color: Color
    let time: TimelineItem
}

extension DayBlock {
    init?(_ task: PlannerTask) {
        guard let item = task.timelineItem else { return nil }
        self.init(
            id: item.id, title: "\(task.emoji) \(task.title)", color: Color(hex: task.colorHex), time: item)
    }

    init?(_ event: CalendarEntry) {
        guard let item = event.timelineItem else { return nil }
        self.init(id: item.id, title: event.title, color: event.color, time: item)
    }

    @MainActor
    init?(_ tracker: TrackerItem) {
        guard let item = tracker.timelineItem else { return nil }
        self.init(
            id: item.id, title: "\(tracker.emoji) \(tracker.title)", color: Color(hex: tracker.colorHex), time: item)
    }
}

extension View {
    /// Makes a task's card something to pick up: by holding it on iPhone and iPad, with the mouse on a Mac.
    func movesInTime(_ task: PlannerTask) -> some View { modifier(TaskLift(task: task)) }

    /// The area that tasks are dragged over. It saves the new time after a drop.
    func dropsTasks(_ drag: TaskDrag, on day: DayKey, blocks: [DayBlock]) -> some View {
        modifier(TaskDropArea(drag: drag, day: day, blocks: blocks))
    }
}

private struct TaskLift: ViewModifier {
    @Environment(TaskDrag.self) private var drag
    let task: PlannerTask

    func body(content: Content) -> some View {
        #if os(iOS)
        // The system's own drag, because it leaves scrolling and swiping between tabs alone.
        content.onDrag {
            drag.lift(task)
            let provider = NSItemProvider()
            // A second drag of the same card can come with the provider of the first, without `lift`.
            provider.suggestedName = task.id.uuidString
            // Empty, and hidden from other apps: `drag` already knows the task.
            provider.registerDataRepresentation(for: .data, visibility: .ownProcess) { $0(Data(), nil); return nil }
            return provider
        } preview: {
            Text("\(task.emoji) \(task.title)")
                .font(.headline)
                .lineLimit(1)
                .padding(12)
                .background(Color("Card"), in: .rect(cornerRadius: 8))
                .contentShape(.dragPreview, .rect(cornerRadius: 8))
        }
        #else
        content.highPriorityGesture(
            DragGesture(minimumDistance: 6, coordinateSpace: .named(TaskDropArea.space))
                .onChanged {
                    if drag.task !== task {
                        drag.lift(task)
                        drag.enter(at: $0.startLocation.y)
                    }
                    drag.drag(to: $0.location.y)
                }
                .onEnded { _ in drag.drop() }
        )
        #endif
    }
}

private struct TaskDropArea: ViewModifier {
    static let space = "day"

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    let drag: TaskDrag
    let day: DayKey
    let blocks: [DayBlock]
    /// A repeating task waits for an answer first.
    @State private var question: TaskDrag.Move?

    func body(content: Content) -> some View {
        content
            .overlay { if drag.isActive { DragHours(drag: drag, day: day, blocks: blocks).transition(.opacity) } }
            .animation(.feedback, value: drag.isActive)
            .coordinateSpace(.named(Self.space))
            #if os(iOS)
            .onDrop(of: [.data], delegate: TaskDropDelegate(drag: drag, find: task))
            .gesture(TouchDown { drag.touchDown = $0 })
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).minY } action: { drag.dayTop = $0 }
            #endif
            .onChange(of: day) {
                drag.cancel()
                drag.openCard = nil
            }
            .onChange(of: scenePhase) { if scenePhase == .background { drag.cancel() } }
            .onChange(of: drag.move) { _, move in
                guard let move else { return }
                drag.move = nil
                if move.task.repeatRule == nil {
                    save { move.task.startMinute = move.start }
                } else {
                    question = move
                }
            }
            // On its own small view, so that an iPad points at the middle of the day.
            .background {
                Color.clear.frame(width: 1, height: 1).modifier(MoveDialog(question: $question, onAnswer: answer))
            }
    }

    private func task(_ id: UUID) -> PlannerTask? {
        try? context.fetch(FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.id == id })).first
    }

    private func answer(_ move: TaskDrag.Move, thisDayOnly: Bool) {
        save {
            if thisDayOnly {
                context.insert(move.task.detachedCopy(on: day, start: move.start), withPhotosOf: move.task)
            } else {
                move.task.startMinute = move.start
            }
        }
    }

    private func save(_ change: () -> Void) {
        withAnimation(.feedback) { change() }
        Haptics.play(.success)
        context.saveNow()
    }
}

private struct MoveDialog: ViewModifier {
    @Binding var question: TaskDrag.Move?
    let onAnswer: (TaskDrag.Move, _ thisDayOnly: Bool) -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Move this repeating task?",
            isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } }),
            titleVisibility: .visible,
            presenting: question
        ) { move in
            Button("This Day Only") { onAnswer(move, true) }
            Button("All Days") { onAnswer(move, false) }
        }
    }
}

#if os(iOS)
private struct TaskDropDelegate: DropDelegate {
    let drag: TaskDrag
    let find: (UUID) -> PlannerTask?

    func validateDrop(info: DropInfo) -> Bool {
        if drag.task == nil,
           let id = info.itemProviders(for: [.data]).first?.suggestedName.flatMap(UUID.init(uuidString:)),
           let task = find(id) {
            drag.lift(task)
        }
        return drag.task != nil
    }

    func dropEntered(info: DropInfo) { drag.enter(at: info.location.y) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        drag.drag(to: info.location.y)
        return DropProposal(operation: .move)
    }
    func dropExited(info: DropInfo) { drag.leave() }
    func performDrop(info: DropInfo) -> Bool {
        // A fast drag can end further on than its last update.
        drag.drag(to: info.location.y)
        drag.drop()
        return true
    }
}

/// Tells how far down the window a finger comes down, and leaves everything else to the other gestures.
private struct TouchDown: UIGestureRecognizerRepresentable {
    let onTouch: (Double) -> Void

    func makeUIGestureRecognizer(context: Context) -> TouchDownRecognizer {
        let recognizer = TouchDownRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesEnded = false
        recognizer.onTouch = onTouch
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: TouchDownRecognizer, context: Context) { recognizer.onTouch = onTouch }
}

/// Never recognizes anything itself.
private final class TouchDownRecognizer: UIGestureRecognizer {
    var onTouch: (Double) -> Void = { _ in }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { onTouch(touch.location(in: nil).y) }
        state = .failed
    }
}
#endif

/// The day to scale, with the dragged task at the time it would get.
private struct DragHours: View {
    let drag: TaskDrag
    let day: DayKey
    let blocks: [DayBlock]

    private let timeWidth = 54.0
    private let scale = TaskDrag.pointsPerMinute

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(0...24, id: \.self) { hour in
                    HStack(spacing: 8) {
                        time(hour * 60 % Timeline.minutesPerDay).foregroundStyle(Color.muted)
                        Rectangle().fill(Color("Track")).frame(height: 1)
                    }
                    .frame(height: 20)
                    .offset(y: y(hour * 60) - 10)
                }
                let others = blocks.filter { $0.id != drag.task?.id.uuidString }
                let lanes = Timeline.lanes(for: others.map(\.time))
                let width = min(space.size.width, 640) - 24 - timeWidth - 12
                // Work and school lie behind the rest. What overlaps stands side by side, so the names can be read.
                ForEach(others.filter { lanes[$0.id] == nil } + others.filter { lanes[$0.id] != nil }) { other in
                    let lane = lanes[other.id]
                    let share = width / Double(lane?.count ?? 1)
                    block(other.title, color: other.color, opacity: 0.3, from: other.time.start, to: other.time.end)
                        .frame(width: max(0, timeWidth + 12 + share - (lane.map { $0.count > 1 } ?? false ? 4 : 0)))
                        .offset(x: share * Double(lane?.index ?? 0))
                }
                now
                if let task = drag.task {
                    let end = min(drag.start + task.durationMinutes, Timeline.minutesPerDay)
                    block(
                        "\(task.emoji) \(task.title)", color: Color(hex: task.colorHex), opacity: 1,
                        from: drag.start, to: end
                    )
                    time(drag.start)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.brandText)
                        .frame(height: 24)
                        .background(Color("Page"))
                        .offset(y: y(drag.start) - 12)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(Color("Page"))
            .clipped()
            // Also covers the timeline behind the bottom bar.
            .ignoresSafeArea(edges: .bottom)
            .task {
                let clock = ContinuousClock()
                var last = clock.now
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(8))
                    // The real time, so that a busy moment doesn't slow the scrolling down.
                    let now = clock.now
                    drag.scrollNearEdge(height: space.size.height, seconds: min(0.05, (now - last) / .seconds(1)))
                    last = now
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The current time and a line across the day, below the task that is dragged.
    private var now: some View {
        TimelineView(.everyMinute) { clock in
            if day == DayKey(clock.date) {
                let minute = TimeText.minute(of: clock.date)
                HStack(spacing: 8) {
                    time(minute).fontWeight(.semibold).frame(height: 20).background(Color("Page"))
                    Capsule().fill(Color.brand).frame(height: 3)
                }
                .offset(y: y(minute) - 10)
            }
        }
    }

    private func y(_ minute: Int) -> Double { Double(minute) * scale - drag.offset }

    private func time(_ minute: Int) -> some View {
        Text(TimeText.clock(minute))
            .font(.footnote)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(width: timeWidth, alignment: .trailing)
    }

    private func block(_ title: String, color: Color, opacity: Double, from start: Int, to end: Int) -> some View {
        let height = max(20, Double(end - start) * scale)
        return Text(title)
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(opacity < 1 ? Color.primary : drag.task.map { Color.readable(on: $0.colorHex) } ?? .black)
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .background(color.opacity(opacity), in: .rect(cornerRadius: 8))
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .padding(.leading, timeWidth + 12)
            .offset(y: y(start))
    }
}
