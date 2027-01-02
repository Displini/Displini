import AppIntents
import DispliniKit
import SwiftData
import SwiftUI

@main
struct DispliniApp: App {
    private let container: ModelContainer
    private let notifications = NotificationDelegate()
    #if os(iOS)
    private let privacyCover = PrivacyCover()
    private let watchLink: WatchLink
    #endif

    init() {
        Setting.registerDefaults()
        do {
            let container = try Self.makeContainer()
            self.container = container
            // For Siri, which can start the app in the background.
            AppDependencyManager.shared.add(dependency: container)
        } catch {
            fatalError("Could not open the task database: \(error)")
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetData") {
            WidgetUpdates.clear()
            SharedItems.clear()
        }
        #endif
        notifications.register(context: container.mainContext)
        #if os(iOS)
        privacyCover.register()
        watchLink = WatchLink(context: container.mainContext)
        // Here and not on a screen, because the watch can start the app in the background.
        watchLink.start()
        #endif
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            LaunchCover { RootView() }
                #if os(macOS)
                .frame(minWidth: 480, minHeight: 600)
                .onAppear { AppIcon.showInDock() }
                #endif
        }
        .modelContainer(container)
        #if os(macOS)
        .defaultSize(width: 960, height: 760)
        .commands { MenuCommands() }
        #endif
    }

    private static func makeContainer() throws -> ModelContainer {
        let container = try PlannerStore.app.open()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetData") {
            try container.mainContext.deleteEverything()
            Setting.resetAll()
            // The other tests start behind the welcome screens.
            let showsWelcome = ProcessInfo.processInfo.arguments.contains("-showsWelcome")
            UserDefaults.standard.set(!showsWelcome, forKey: Setting.hasSeenWelcome)
            UserDefaults.standard.set(TryOut.welcomeRound, forKey: Setting.welcomeRound)
            // Most tests look for things from the top of the day down, whatever the time is.
            let opensAtNow = ProcessInfo.processInfo.arguments.contains("-opensAtNow")
            UserDefaults.standard.set(opensAtNow, forKey: Setting.scrollsToNow)
            if opensAtNow {
                // The timeline runs from waking up to going to sleep, and the tests also run at night.
                let schedule = SleepSchedule()
                schedule.wake = 0
                schedule.bedtime = 24 * 60 - 1
                container.mainContext.insert(schedule)
                try container.mainContext.save()
            }
        }
        // As after an update to a version that shows the welcome screens once more.
        if ProcessInfo.processInfo.arguments.contains("-reopensWelcome") {
            UserDefaults.standard.set(0, forKey: Setting.welcomeRound)
        }
        #endif
        return container
    }
}

extension PlannerStore {
    /// The app's own database.
    static let app: PlannerStore = {
        let folder = URL.applicationSupportDirectory
        #if DEBUG
        // Tries the two files that sync needs, away from the usual data and without iCloud.
        if ProcessInfo.processInfo.arguments.contains("-splitStore") {
            return PlannerStore(folder: folder.appending(path: "SplitStore"), splits: true)
        }
        #endif
        return PlannerStore(folder: folder, cloudContainer: CloudSync.container)
    }()
}
