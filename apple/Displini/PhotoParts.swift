import DispliniKit
import QuickLook
import SwiftUI

/// A photo to show: one that is stored, or one that was just picked and is stored on Save.
struct PhotoDraft: Identifiable, Equatable {
    let id: UUID
    private let stored: TaskPhoto?
    private let picked: Data

    init(_ photo: TaskPhoto) { (id, stored, picked) = (photo.id, photo, Data()) }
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
private enum Thumbnails {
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

/// Opens photos in the system's viewer, where they can be zoomed, swiped through and shared.
private struct PhotoViewer: ViewModifier {
    let photos: [PhotoDraft]
    @Binding var opened: UUID?
    @State private var files: [URL] = []
    @State private var selected: URL?

    private static let folder = URL.temporaryDirectory.appending(path: "OpenPhotos", directoryHint: .isDirectory)

    func body(content: Content) -> some View {
        content
            .quickLookPreview($selected, in: files)
            .onChange(of: opened) { _, id in
                if let id { open(id) }
            }
            .onChange(of: selected) { _, url in
                guard url == nil else { return }
                opened = nil
                files = []
                try? FileManager.default.removeItem(at: Self.folder)
            }
    }

    /// The viewer only takes files, so there are copies while it is open.
    private func open(_ id: UUID) {
        try? FileManager.default.removeItem(at: Self.folder)
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            files = try photos.enumerated().map { index, photo in
                let url = Self.folder.appending(path: "\(index + 1).jpg")
                try photo.data.write(to: url, options: .completeFileProtection)
                return url
            }
            selected = photos.firstIndex { $0.id == id }.map { files[$0] }
        } catch {
            files = []
        }
        if selected == nil { opened = nil }
    }
}

extension View {
    /// Shows the photo whose id is in `opened`, with the others next to it.
    func opensPhotos(_ photos: [PhotoDraft], opened: Binding<UUID?>) -> some View {
        modifier(PhotoViewer(photos: photos, opened: opened))
    }
}
