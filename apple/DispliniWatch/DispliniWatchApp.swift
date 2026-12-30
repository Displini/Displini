import SwiftUI

@main
struct DispliniWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            // Redraws each minute, for what is going on now and for a new day.
            TimelineView(.everyMinute) { clock in
                NavigationStack { DayScreen(day: .today, now: clock.date) }
            }
            .environment(store)
            .tint(store.accent)
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { store.refresh() }
        }
    }
}
