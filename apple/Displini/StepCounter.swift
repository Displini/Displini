import DispliniKit
import Foundation
import SwiftData
#if os(iOS)
@preconcurrency import CoreMotion
#endif

/// Copies the iPhone's own step count into Displini.
///
/// It uses Motion & Fitness, so it also works without the Health app (`HealthStore`): the iPhone counts by itself and keeps a week, so opening
/// the app fills in the days between.
@MainActor
@Observable
final class StepCounter {
    /// `unavailable` is a device that doesn't count steps, such as an iPad or a Mac.
    enum Access { case unavailable, notAsked, granted, refused }

    private(set) var access = Access.unavailable
    #if os(iOS)
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var liveDay: DayKey?
    @ObservationIgnored private var liveContext: ModelContext?
    #endif

    init() { readAccess() }

    private func readAccess() {
        #if os(iOS)
        guard CMPedometer.isStepCountingAvailable() else { return }
        access = switch CMPedometer.authorizationStatus() {
        case .authorized: .granted
        case .notDetermined: .notAsked
        default: .refused
        }
        #endif
    }

    /// Asks for permission the first time.
    func connect(to context: ModelContext) async {
        #if os(iOS)
        _ = await Self.count(DayKey(Date()), with: pedometer)
        await refresh(context)
        #endif
    }

    /// Never asks for permission. Does nothing before `connect`.
    func refresh(_ context: ModelContext) async {
        readAccess()
        #if os(iOS)
        guard access == .granted else { return }
        let today = DayKey(Date())
        for daysAgo in (0..<7).reversed() {
            let day = today.adding(days: -daysAgo)
            if let steps = await Self.count(day, with: pedometer) { Self.store(steps, on: day, in: context) }
        }
        follow(today, in: context)
        #endif
    }

    #if os(iOS)
    /// Keeps today's count moving while the app is open.
    private func follow(_ today: DayKey, in context: ModelContext) {
        liveContext = context
        guard liveDay != today else { return }
        pedometer.stopUpdates()
        liveDay = today
        pedometer.startUpdates(from: Calendar.current.startOfDay(for: today.date())) { @Sendable [weak self] data, _ in
            guard let steps = data?.numberOfSteps.intValue else { return }
            Task { @MainActor in self?.receive(steps, on: today) }
        }
    }

    private func receive(_ steps: Int, on day: DayKey) {
        // After midnight this still counts from yesterday, until the next refresh.
        guard let liveContext, DayKey(Date()) == day else { return }
        Self.store(steps, on: day, in: liveContext)
    }

    private static func count(_ day: DayKey, with pedometer: CMPedometer) async -> Int? {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day.date())
        let end = min(Date(), calendar.startOfDay(for: day.adding(days: 1).date()))
        return await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { @Sendable data, _ in
                continuation.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }

    static func store(_ steps: Int, on day: DayKey, in context: ModelContext) {
        // A day without steps needs no record.
        guard steps > 0 || context.stepDay(on: day) != nil else { return }
        let record = context.stepDayToChange(on: day)
        // The iPhone forgets part of a day after a week, and that must not lower the count.
        guard steps > record.counted else { return }
        record.counted = steps
        try? context.save()
    }
    #endif
}

@MainActor
extension ModelContext {
    func stepDay(on day: DayKey) -> StepDay? {
        let key = day.string
        return try? fetch(FetchDescriptor<StepDay>(predicate: #Predicate { $0.dayString == key })).first
    }

    func stepDayToChange(on day: DayKey) -> StepDay {
        if let existing = stepDay(on: day) { return existing }
        let new = StepDay(day: day)
        insert(new)
        return new
    }
}
