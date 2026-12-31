import CoreGraphics
import Foundation
import ImageIO
import SwiftData

/// A photo on a task. It never changes once it is stored: it is only added or deleted.
///
/// It names its task by id instead of through a relationship, so reading tasks never touches photos.
/// Delete a task with `ModelContext.deleteWithPhotos`, or its photos stay behind.
@Model
public final class TaskPhoto {
    /// How many photos one task can have.
    public static let limit = 10

    public var id: UUID = UUID()
    /// The `PlannerTask` or `JournalEntry` it belongs to.
    public var taskID: UUID = UUID()
    public var position: Int = 0
    public var createdAt: Date = Date()
    /// A JPEG from `PhotoFile.shrunk`.
    @Attribute(.externalStorage) public var data: Data = Data()

    public init(id: UUID = UUID(), taskID: UUID, position: Int, data: Data) {
        self.id = id
        self.taskID = taskID
        self.position = position
        self.data = data
    }

    /// The photos of a task, in the order they were added.
    public static func of(_ taskID: UUID) -> FetchDescriptor<TaskPhoto> {
        FetchDescriptor(
            predicate: #Predicate { $0.taskID == taskID },
            sortBy: [SortDescriptor(\.position), SortDescriptor(\.createdAt)]
        )
    }
}

public extension ModelContext {
    func photos(of taskID: UUID) -> [TaskPhoto] { (try? fetch(TaskPhoto.of(taskID))) ?? [] }

    func deletePhotos(of id: UUID) {
        for photo in photos(of: id) { delete(photo) }
    }

    func deleteWithPhotos(_ task: PlannerTask) {
        deletePhotos(of: task.id)
        delete(task)
    }

    /// Adds a task made with `PlannerTask.detachedCopy`, with its own copies of the photos.
    func insert(_ copy: PlannerTask, withPhotosOf original: PlannerTask) {
        insert(copy)
        for photo in photos(of: original.id) {
            insert(TaskPhoto(taskID: copy.id, position: photo.position, data: photo.data))
        }
    }
}

/// Makes photos small enough to keep and to show.
public enum PhotoFile {
    /// Sharp on a full screen, at a few hundred kilobytes.
    public static let longestSide = 2048

    /// A JPEG that is upright and has none of the original's details, such as where it was taken.
    ///
    /// Returns nil if the data is not an image.
    public static func shrunk(_ data: Data, longestSide: Int = longestSide) -> Data? {
        guard let image = thumbnail(data, longestSide: longestSide) else { return nil }
        let result = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(result, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(file) ? result as Data : nil
    }

    /// Reads the image at a smaller size, without loading all of it. A smaller image keeps its size.
    public static func thumbnail(_ data: Data, longestSide: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Turns the pixels the way the camera was held.
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
