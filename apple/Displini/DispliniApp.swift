import DispliniKit
import SwiftData
import SwiftUI

@main
struct DispliniApp: App {
    private let container: ModelContainer
    private let notifications = NotificationDelegate()

    init() {
        do {
            container = try Self.makeContainer()
        } catch {
            fatalError("Could not open the task database: \(error)")
        }
        notifications.register()
    }

    var body: some Scene {
        WindowGroup {
            PlannerView()
                #if os(macOS)
                .frame(minWidth: 480, minHeight: 560)
                #endif
        }
        .modelContainer(container)
        #if os(macOS)
        .defaultSize(width: 960, height: 760)
        #endif
    }

    private static func makeContainer() throws -> ModelContainer {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetData") {
            let storage = ModelConfiguration()
            let container = try ModelContainer(for: PlannerTask.self, configurations: storage)
            try container.mainContext.delete(model: PlannerTask.self)
            try container.mainContext.save()
            return container
        }
        #endif
        return try ModelContainer(for: PlannerTask.self)
    }
}
