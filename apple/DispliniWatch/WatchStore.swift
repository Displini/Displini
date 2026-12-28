import DispliniKit
import SwiftUI
import WatchConnectivity
import WatchKit

/// The plan from the iPhone, and what was ticked off here.
///
/// The iPhone keeps the only store. A tick shows right away, and waits in `WatchState` until a plan comes back that
/// has it, so it also works while the iPhone is out of reach.
@MainActor
@Observable
final class WatchStore: NSObject {
    private(set) var state: WatchState
    @ObservationIgnored private let usesSample: Bool

    private static let file = URL.applicationSupportDirectory.appending(path: "plan.json")

    var accent: Color { Color(hex: state.plan?.accentHex ?? "30C4FF") }

    override init() {
        #if DEBUG
        usesSample = ProcessInfo.processInfo.arguments.contains("-sampleDay")
        #else
        usesSample = false
        #endif
        state = WatchState()
        super.init()
        #if DEBUG
        if usesSample {
            state = WatchState(plan: .sample)
            return
        }
        #endif
        if let data = try? Data(contentsOf: Self.file), let saved = try? JSONDecoder().decode(WatchState.self, from: data) {
            state = saved
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func toggle(_ item: WatchPlan.Item, on day: DayKey) {
        let done = !state.isDone(item, on: day)
        if state.plan?.usesHaptics ?? true { WKInterfaceDevice.current().play(done ? .success : .click) }
        withAnimation(.snappy(duration: 0.22)) { _ = state.setDone(done, item, on: day, at: Date()) }
        save()
        refresh()
    }

    /// Sends what is waiting, and asks for the newest plan.
    func refresh() {
        let session = WCSession.default
        guard !usesSample, session.activationState == .activated else { return }
        let message = WatchMessage.message(with: state.waiting)
        guard session.isReachable else { return queue(message) }
        // This also wakes the iPhone app when it isn't open.
        session.sendMessage(message) { @Sendable [weak self] reply in
            guard let plan = WatchMessage.plan(in: reply) else { return }
            Task { @MainActor in self?.receive(plan) }
        } errorHandler: { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.queue(WatchMessage.message(with: self.state.waiting))
            }
        }
    }

    /// The system delivers it once the iPhone is near, also when this app is closed by then.
    private func queue(_ message: [String: Any]) {
        guard !state.waiting.isEmpty else { return }
        // The new one holds everything that waits.
        for transfer in WCSession.default.outstandingUserInfoTransfers { transfer.cancel() }
        WCSession.default.transferUserInfo(message)
    }

    private func receive(_ plan: WatchPlan) {
        withAnimation(.snappy(duration: 0.22)) { state.receive(plan) }
        save()
    }

    private func save() {
        guard !usesSample else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(state).write(to: Self.file, options: .atomic)
    }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activation: WCSessionActivationState, error: (any Error)?
    ) {
        Task { @MainActor in refresh() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in refresh() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let plan = WatchMessage.plan(in: context) else { return }
        Task { @MainActor in receive(plan) }
    }
}
