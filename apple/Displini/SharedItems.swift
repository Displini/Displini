import DispliniKit
import Foundation
import SwiftData
import SwiftUI

/// What was saved with the Share button in other apps. Only iPhone and iPad have it.
@MainActor
enum SharedItems {
    /// Turns what is waiting into tasks.
    static func add(to context: ModelContext) {
        #if os(iOS)
        for item in SharedInbox.items() {
            let id = item.id
            // It is already there if the app stopped before the item was removed.
            guard let known = try? context.fetchCount(FetchDescriptor<PlannerTask>(predicate: #Predicate { $0.id == id })) else { continue }
            if known == 0 {
                let task = item.task
                task.colorHex = Setting.newItemColor
                context.insert(task)
                context.saveNow()
            }
            // An unsaved task would be lost with its item. The next time tries again.
            if !context.hasChanges { SharedInbox.remove(item) }
        }
        #endif
    }

    static func clear() {
        #if os(iOS)
        SharedInbox.removeEverything()
        #endif
    }
}

/// Opens the first web address in someone's notes.
struct NotesLink: View {
    let notes: String

    var body: some View {
        if let link = WebLink.first(in: notes) {
            Link(destination: link) {
                Label("Open \(WebLink.name(of: link.absoluteString))", systemImage: "arrow.up.right")
            }
            .accessibilityIdentifier("notesLink")
        }
    }
}
