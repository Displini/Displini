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
            container = try Self.makeContainer()
        } catch {
            fatalError("Could not open the task database: \(error)")
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetData") { WidgetUpdates.clear() }
        #endif
        notifications.register()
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
        // The place is spelled out, because SwiftData otherwise moves to an empty store in the app group
        // as soon as the app has one, and to iCloud as soon as the app has that.
        let folder = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let schema = Schema(DispliniSchema.models)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, url: folder.appending(path: "default.store"), cloudKitDatabase: .none
        ))
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetData") {
            try container.mainContext.deleteEverything()
            Setting.resetAll()
            // The other tests start behind the welcome screens.
            let showsWelcome = ProcessInfo.processInfo.arguments.contains("-showsWelcome")
            UserDefaults.standard.set(!showsWelcome, forKey: Setting.hasSeenWelcome)
        }
        #endif
        return container
    }
}
