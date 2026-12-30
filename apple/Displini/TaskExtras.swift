import DispliniKit
import SwiftData
import SwiftUI

/// The place and photos of a task, below it on the timeline. Each opens with a tap.
struct TaskExtras: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var size
    @Query private var stored: [TaskPhoto]
    @State private var opened: PhotoDraft?
    private let task: PlannerTask

    /// More don't fit next to each other on a small iPhone. The last one says how many there are.
    private static let shown = 4

    init(task: PlannerTask) {
        self.task = task
        _stored = Query(TaskPhoto.of(task.id))
    }

    var body: some View {
        if task.place != nil || !stored.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if let place = task.place { placeButton(place) }
                if !stored.isEmpty { photos }
            }
            .padding(.leading, size.isAccessibilitySize ? 0 : CardLayout.titleLeading)
        }
    }

    private func placeButton(_ place: TaskPlace) -> some View {
        Button {
            Haptics.play(.tap)
            openURL(place.mapsURL)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(Color.muted)
                Text(place.name).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.pressCard)
        .accessibilityLabel("Open \(place.name) in Maps")
        .accessibilityValue(place.address)
    }

    private var photos: some View {
        let photos = stored.map(PhotoDraft.init)
        return HStack(spacing: 8) {
            ForEach(Array(photos.prefix(Self.shown).enumerated()), id: \.element.id) { index, photo in
                let more = index == Self.shown - 1 ? photos.count - Self.shown : 0
                Button {
                    Haptics.play(.tap)
                    opened = photo
                } label: {
                    PhotoThumbnail(photo: photo, side: 44)
                        .overlay {
                            if more > 0 {
                                Text("+\(more)")
                                    .font(.subheadline.weight(.semibold))
                                    .dynamicTypeSize(.large)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(.black.opacity(0.55), in: .rect(cornerRadius: 8, style: .continuous))
                            }
                        }
                }
                .buttonStyle(.press)
                .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                .accessibilityHint("Opens the photo")
            }
        }
        .opensPhotos(photos, opened: $opened)
    }
}

/// How many photos a task has, for a list.
struct PhotoCount: View {
    @Query private var stored: [TaskPhoto]

    init(taskID: UUID) { _stored = Query(TaskPhoto.of(taskID)) }

    var body: some View {
        if !stored.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "photo").accessibilityHidden(true)
                Text("\(stored.count)").lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stored.count == 1 ? "1 photo" : "\(stored.count) photos")
        }
    }
}
