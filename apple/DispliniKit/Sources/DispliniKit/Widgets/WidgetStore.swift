import Foundation

/// The folder that the app and its widgets share.
///
/// Each change is a file of its own, because the app and a widget run at the same time and could overwrite
/// each other's changes in a shared one.
public struct WidgetStore: Sendable {
    public static let groupID = "group.com.displini.app"

    /// Nil when the app was signed without the app group. Widgets exist only on iPhone and iPad.
    public static var shared: WidgetStore? {
        #if os(iOS)
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
            .map { WidgetStore(folder: $0.appending(path: "Widgets", directoryHint: .isDirectory)) }
        #else
        nil
        #endif
    }

    private let summaryFile: URL
    private let changesFolder: URL

    public init(folder: URL) {
        summaryFile = folder.appending(path: "summary.json")
        changesFolder = folder.appending(path: "changes", directoryHint: .isDirectory)
    }

    /// The summary as the app wrote it, with the waiting changes in it.
    public func summary() -> WidgetSummary? {
        guard let data = try? Data(contentsOf: summaryFile) else { return nil }
        return (try? JSONDecoder().decode(WidgetSummary.self, from: data))?.applying(changes())
    }

    /// Returns false when nothing changed, so that the widgets need no new drawing.
    public func write(_ summary: WidgetSummary) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(summary)
        guard data != (try? Data(contentsOf: summaryFile)) else { return false }
        try FileManager.default.createDirectory(at: changesFolder, withIntermediateDirectories: true)
        try data.write(to: summaryFile, options: .atomic)
        return true
    }

    /// Oldest first.
    public func changes() -> [WidgetChange] {
        let files = (try? FileManager.default.contentsOfDirectory(at: changesFolder, includingPropertiesForKeys: nil)) ?? []
        return files
            .compactMap { try? JSONDecoder().decode(WidgetChange.self, from: Data(contentsOf: $0)) }
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    public func add(_ change: WidgetChange) throws {
        try FileManager.default.createDirectory(at: changesFolder, withIntermediateDirectories: true)
        try JSONEncoder().encode(change).write(to: file(for: change), options: .atomic)
    }

    public func remove(_ change: WidgetChange) {
        try? FileManager.default.removeItem(at: file(for: change))
    }

    public func removeEverything() {
        try? FileManager.default.removeItem(at: summaryFile)
        try? FileManager.default.removeItem(at: changesFolder)
    }

    private func file(for change: WidgetChange) -> URL {
        changesFolder.appending(path: "\(change.id.uuidString).json")
    }
}
