import CloudKit
import CoreData
import DispliniKit
import SwiftData
import SwiftUI

/// Whether tasks go to the other devices, and how that is going.
@MainActor
@Observable
final class CloudSync {
    /// The iCloud container, such as "iCloud.com.displini.app", or nil while sync is off.
    ///
    /// Set it only together with the iCloud capability of the target. An app without that capability
    /// crashes as soon as it touches CloudKit. The README lists the steps.
    nonisolated static let container: String? = nil
    nonisolated static var isOn: Bool { container != nil }

    enum State: Equatable {
        case starting, noAccount, failed
        case done(Date)
    }

    private(set) var state = State.starting

    /// Without an iCloud account the app works as always, and sync starts once there is one.
    func checkAccount() async {
        guard let container = Self.container else { return }
        let status = try? await CKContainer(identifier: container).accountStatus()
        if status == .noAccount || status == .restricted {
            state = .noAccount
        } else if state == .noAccount {
            state = .starting
        }
    }

    /// Returns true when there can be changes from another device.
    func receive(_ note: Notification) -> Bool {
        let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
        guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event, let end = event.endDate else {
            return false
        }
        if state != .noAccount { state = event.succeeded ? .done(end) : .failed }
        return event.type == .import && event.succeeded
    }
}

extension View {
    /// Keeps an eye on iCloud, and shares its state with the screens inside.
    func followsCloudSync() -> some View { modifier(FollowsCloudSync()) }
}

private struct FollowsCloudSync: ViewModifier {
    @Environment(\.modelContext) private var context
    @State private var sync = CloudSync()

    func body(content: Content) -> some View {
        content
            .environment(sync)
            .task { await sync.checkAccount() }
            .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged).receive(on: RunLoop.main)) { _ in
                Task { await sync.checkAccount() }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: NSPersistentCloudKitContainer.eventChangedNotification)
                    .receive(on: RunLoop.main)
            ) { note in
                // Screens follow by themselves. Whatever else depends on the tasks is brought up to date here,
                // because these changes don't come from a save in this app.
                // `WatchLink` listens for them itself.
                if sync.receive(note) {
                    Notifications.reschedule(from: context)
                    WidgetUpdates.write(from: context)
                }
            }
    }
}

/// How sync is going, in Settings.
struct CloudSyncRow: View {
    @Environment(CloudSync.self) private var sync

    var body: some View {
        LabeledContent("iCloud") {
            switch sync.state {
            case .starting: Text("Getting ready")
            case .noAccount: Text("Not signed in")
            case .failed: Text("Waiting to try again")
            case .done(let date): Text("Synced at \(date, format: .dateTime.hour().minute())")
            }
        }
    }
}
