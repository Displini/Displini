import Foundation
import SwiftData

/// Opens the database, and makes it ready for iCloud when sync is on.
///
/// Without sync everything is in one file, `default.store`. A file goes to iCloud as a whole, so sync
/// needs two: one with what may leave the device and one with the rest. The first time, everything is
/// copied into those two and `default.store` stays behind untouched.
public struct PlannerStore: Sendable {
    let folder: URL
    let cloudContainer: String?
    let splits: Bool

    /// `splits` uses the two files without iCloud, to test them.
    public init(folder: URL, cloudContainer: String? = nil, splits: Bool = false) {
        self.folder = folder
        self.cloudContainer = cloudContainer
        self.splits = splits || cloudContainer != nil
    }

    var originalURL: URL { folder.appending(path: "default.store") }
    /// Exists once everything has been copied. From then on `default.store` is out of date.
    private var markerURL: URL { folder.appending(path: "Split.done") }
    var isSplit: Bool { FileManager.default.fileExists(atPath: markerURL.path(percentEncoded: false)) }

    public func open() throws -> ModelContainer {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if isSplit {
            // iCloud must never keep someone from their tasks.
            do { return try openSplit(cloudContainer: cloudContainer) } catch { return try openSplit(cloudContainer: nil) }
        }
        guard splits else { return try openOriginal() }
        do {
            let container = try openSplit(cloudContainer: cloudContainer)
            try copyOriginal(to: container)
            try Data().write(to: markerURL)
            return container
        } catch {
            // Nothing is lost: the original is still complete, and the next launch tries again.
            return try openOriginal()
        }
    }

    /// Deletes the file that stayed behind after copying. Without this, "Delete All Data" would leave a copy.
    public func removeOriginal() throws {
        guard isSplit else { return }
        for name in ["default.store", "default.store-wal", "default.store-shm", ".default_SUPPORT"] {
            let url = folder.appending(path: name)
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { continue }
            try FileManager.default.removeItem(at: url)
        }
    }

    func openOriginal() throws -> ModelContainer {
        let schema = Schema(DispliniSchema.models)
        // The place is spelled out, because SwiftData otherwise moves to an empty file in the app group
        // as soon as the app has one, and to iCloud as soon as the app has that.
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: originalURL, cloudKitDatabase: .none)
        )
    }

    private func openSplit(cloudContainer: String?) throws -> ModelContainer {
        let synced = ModelConfiguration(
            "Synced",
            schema: Schema(DispliniSchema.persistent(DispliniSchema.synced)),
            url: folder.appending(path: "Synced.store"),
            cloudKitDatabase: cloudContainer.map { .private($0) } ?? .none
        )
        let local = ModelConfiguration(
            "Local",
            schema: Schema(DispliniSchema.persistent(DispliniSchema.local)),
            url: folder.appending(path: "Local.store"),
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: Schema(DispliniSchema.models), configurations: synced, local)
    }

    /// Object by object, because Apple advises that over reusing the file: it makes iCloud see them as new.
    private func copyOriginal(to container: ModelContainer) throws {
        guard FileManager.default.fileExists(atPath: originalURL.path(percentEncoded: false)) else { return }
        let old = ModelContext(try openOriginal())
        let new = ModelContext(container)
        new.autosaveEnabled = false
        for type in DispliniSchema.synced + DispliniSchema.local { try Self.copy(type, from: old, to: new) }
        try new.save()
    }

    private static func copy<Model: StoredModel>(_ type: Model.Type, from old: ModelContext, to new: ModelContext) throws {
        let originals = try old.fetch(FetchDescriptor<Model>())
        let ids = Set(originals.map(\.id))
        // Left by an earlier try that was cut short.
        for leftover in try new.fetch(FetchDescriptor<Model>()) where ids.contains(leftover.id) { new.delete(leftover) }
        for original in originals { new.insert(original.copyForMove()) }
    }
}
