import DispliniKit
import SwiftData
import SwiftUI

/// A photo to show: one that is stored, or one that was just picked and is stored on Save.
struct PhotoDraft: Identifiable, Equatable {
    let id: UUID
    private let stored: TaskPhoto?
    private let picked: Data

    init(_ photo: TaskPhoto) { (id, stored, picked) = (photo.id, photo, Data()) }
    /// The same photo for a copy of its task. The stored one stays with the task itself.
    init(copyOf photo: PhotoDraft) { (id, stored, picked) = (UUID(), photo.stored, photo.picked) }
    init(data: Data) { (id, stored, picked) = (UUID(), nil, data) }

    /// Read only when it is needed, because a stored photo is a file of its own.
    var data: Data { stored?.data ?? picked }

    /// A photo never changes, so its id says enough.
    static func == (one: Self, other: Self) -> Bool { one.id == other.id }
}

/// A square cutout of a photo.
struct PhotoThumbnail: View {
    @Environment(\.displayScale) private var scale
    let photo: PhotoDraft
    let side: Double
    @State private var image: CGImage?

    var body: some View {
        Color("Track")
            .overlay {
                if let image { Image(decorative: image, scale: scale).resizable().scaledToFill() }
            }
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
            // Twice the side, because the short side of a wide photo has to fill the square.
            .task(id: photo.id) { image = await Thumbnails.image(of: photo, longestSide: Int(side * scale * 2)) }
    }
}

@MainActor
enum Thumbnails {
    private final class Entry: @unchecked Sendable {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private static let cache = NSCache<NSString, Entry>()

    static func image(of photo: PhotoDraft, longestSide: Int) async -> CGImage? {
        let key = "\(photo.id) \(longestSide)" as NSString
        if let kept = cache.object(forKey: key) { return kept.image }
        let data = photo.data
        let entry = await Task.detached { PhotoFile.thumbnail(data, longestSide: longestSide).map(Entry.init) }.value
        if let entry { cache.setObject(entry, forKey: key) }
        return entry?.image
    }
}

extension ModelContext {
    /// Stores the photos of a task or journal entry, and deletes the ones that were taken off it.
    @MainActor
    func savePhotos(_ drafts: [PhotoDraft], of id: UUID) {
        let stored = photos(of: id)
        for photo in stored where !drafts.contains(where: { $0.id == photo.id }) { delete(photo) }
        for (index, photo) in drafts.enumerated() {
            if let old = stored.first(where: { $0.id == photo.id }) {
                if old.position != index { old.position = index }
            } else {
                insert(TaskPhoto(id: photo.id, taskID: id, position: index, data: photo.data))
            }
        }
    }
}
