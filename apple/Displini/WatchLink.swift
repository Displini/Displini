#if os(iOS)
import CoreData
import DispliniKit
import EventKit
import SwiftData
import SwiftUI
import WatchConnectivity

/// Sends the coming days to the Apple Watch, and applies what is ticked off there.
///
/// The watch can wake the app in the background for this, so nothing here may depend on a screen.
@MainActor
final class WatchLink: NSObject {
    private static let ledgerKey = "watchTicks"

    private let context: ModelContext
    private let calendar = CalendarStore()
    private var ledger: TickLedger
    private var lastSent: WatchPlan?
    private var update: Task<Void, Never>?

    init(context: ModelContext) {
        self.context = context
        ledger = UserDefaults.standard.data(forKey: Self.ledgerKey)
            .flatMap { try? JSONDecoder().decode(TickLedger.self, from: $0) } ?? TickLedger()
        super.init()
    }

    func start() {
        // Not on an iPad.
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()

        let center = NotificationCenter.default
        // Changes from iCloud don't come from a save in this app.
        let names = [
            ModelContext.didSave, .EKEventStoreChanged, UIApplication.didBecomeActiveNotification,
            NSPersistentCloudKitContainer.eventChangedNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.planChanged() }
            }
        }
        // Settings don't tell when they change, and this is the last chance before the app sleeps.
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.send() }
        }
    }

    /// Sends the watch a new plan soon. Several changes right after each other go together.
    func planChanged() {
        update?.cancel()
        update = Task {
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            send()
        }
    }

    private func send() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let plan = makePlan()
        if let lastSent, plan.hasSameContent(as: lastSent) { return }
        guard let data = try? plan.encoded() else { return }
        do {
            try session.updateApplicationContext([WatchMessage.plan: data])
            lastSent = plan
        } catch {
            // The next change or opening the app tries again.
        }
    }

    /// Applies the ticks, and returns the plan that has them in it.
    private func receive(_ ticks: [WatchTick]) -> Data? {
        for tick in ticks where ledger.accept(tick) {
            guard let day = DayKey(tick.day) else { continue }
            context.setDone(tick.isDone, itemID: tick.itemID, on: day)
        }
        if !ticks.isEmpty {
            UserDefaults.standard.set(try? JSONEncoder().encode(ledger), forKey: Self.ledgerKey)
        }
        // Also when the watch gets an answer, because that can fail to arrive.
        send()
        return try? makePlan().encoded()
    }

    // MARK: The plan

    private func makePlan() -> WatchPlan {
        calendar.refresh()
        let today = DayKey(Date())
        let days = (0..<WatchPlan.dayCount).map { today.adding(days: $0) }
        let order = [SortDescriptor(\PlannerTask.createdAt)]
        let tasks = TaskIndex((try? context.fetch(FetchDescriptor<PlannerTask>(sortBy: order))) ?? [])
        let trackers = TrackerData(context: context)
        let events = calendar.entries(on: days)
        return WatchPlan(
            createdAt: Date(),
            days: days.map { day in
                WatchPlan.Day(
                    day,
                    // The cycle stays on the iPhone, because anyone can see a watch.
                    items: trackers.items(on: day).filter { $0.feature != .cycle }.map { WatchPlan.Item($0, on: day) }
                        + (events[day] ?? []).map(WatchPlan.Item.init)
                        + tasks.on(day).map { WatchPlan.Item($0, on: day) }
                )
            },
            accentHex: Theme.shared.nightHex,
            usesHaptics: UserDefaults.standard.bool(forKey: Setting.haptics),
            handledTicks: ledger.handled
        )
    }
}

private extension WatchPlan.Item {
    init(_ task: PlannerTask, on day: DayKey) {
        self.init(
            id: task.id.uuidString, title: task.title, emoji: task.emoji, colorHex: task.colorHex,
            start: task.startMinute, duration: task.durationMinutes, isImportant: task.isImportant,
            isDone: task.isCompleted(on: day)
        )
    }

    @MainActor
    init(_ item: TrackerItem, on day: DayKey) {
        self.init(
            id: item.id, title: item.title, emoji: item.emoji, colorHex: item.colorHex,
            start: item.start, duration: item.duration, isCheckable: item.isCheckable, isDone: item.isDone(on: day)
        )
    }

    init(_ event: CalendarEntry) {
        let color = event.color.resolve(in: EnvironmentValues())
        self.init(
            id: event.id, title: event.title, emoji: event.emoji ?? "📅",
            colorHex: RGB(red: Double(color.red), green: Double(color.green), blue: Double(color.blue)).hex,
            start: event.isAllDay ? nil : event.start, duration: event.end - event.start, isCheckable: false
        )
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?
    ) {
        Task { @MainActor in resend() }
    }

    /// The watch app was installed or removed, or another watch was paired.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in resend() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// The person put on another watch.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    nonisolated func session(
        _ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void
    ) {
        let ticks = WatchMessage.ticks(in: message)
        let reply = Reply(send: replyHandler)
        Task { @MainActor in
            reply.send(receive(ticks).map { [WatchMessage.plan: $0] } ?? [:])
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        let ticks = WatchMessage.ticks(in: userInfo)
        Task { @MainActor in _ = receive(ticks) }
    }

    private func resend() {
        lastSent = nil
        send()
    }
}

/// Watch Connectivity lets the answer be given on any thread, but doesn't say so in its type.
private struct Reply: @unchecked Sendable {
    let send: ([String: Any]) -> Void
}
#endif
