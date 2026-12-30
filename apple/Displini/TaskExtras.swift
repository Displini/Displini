import DispliniKit
import SwiftData
import SwiftUI

/// Where a task is, right below its title.
struct PlaceLine: View {
    @Environment(\.dynamicTypeSize) private var size
    let place: TaskPlace

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "mappin.and.ellipse").accessibilityHidden(true)
            Text(place.name).lineLimit(size.isAccessibilitySize ? 3 : 1)
        }
        .foregroundStyle(.lessImportant)
        .accessibilityElement(children: .combine)
    }
}

/// Where the place stands on a card.
struct PlaceBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// Opens Maps with a tap on the place. The place itself is on the button that ticks off the task, and a button can't
/// hold another one, so this one lies on top of it.
struct PlaceButton: View {
    @Environment(\.openURL) private var openURL
    let place: TaskPlace
    let bounds: CGRect

    var body: some View {
        Button {
            Haptics.play(.tap)
            openURL(place.mapsURL)
        } label: {
            Color.clear
                .frame(width: max(bounds.width, 44), height: max(bounds.height, 32))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .position(x: bounds.minX + max(bounds.width, 44) / 2, y: bounds.midY)
        .accessibilityLabel("Open \(place.name) in Maps")
        .accessibilityValue(place.address)
    }
}

/// The photos of a task, below it on the timeline. Each opens with a tap.
struct TaskExtras: View {
    @Environment(\.dynamicTypeSize) private var size
    @Query private var stored: [TaskPhoto]
    @State private var opened: PhotoDraft?
    /// More don't fit next to each other on a small iPhone. The last one says how many there are.
    private static let shown = 4

    init(task: PlannerTask) {
        _stored = Query(TaskPhoto.of(task.id))
    }

    var body: some View {
        if !stored.isEmpty {
            photos.padding(.leading, size.isAccessibilitySize ? 0 : CardLayout.titleLeading)
        }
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
