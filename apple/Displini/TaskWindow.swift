import DispliniKit
import SwiftData
import SwiftUI

/// An all-day task with a checklist, photos or a place. On the timeline a card shows these, but at the top of the day they would push it down.
struct TaskWindow: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Query private var stored: [TaskPhoto]
    @State private var openedPhoto: PhotoDraft?
    private let task: PlannerTask
    private let day: DayKey
    /// Called right before the window closes.
    private let onEdit: () -> Void

    init(task: PlannerTask, day: DayKey, onEdit: @escaping () -> Void) {
        self.task = task
        self.day = day
        self.onEdit = onEdit
        _stored = Query(TaskPhoto.of(task.id))
    }

    private var isDone: Bool { task.isCompleted(on: day) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        EmojiBadge(emoji: task.emoji, color: Color(hex: task.colorHex), isFlagged: task.isImportant)
                        Text(task.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    }
                    if !task.notes.isEmpty {
                        Text(task.notes).font(.subheadline).foregroundStyle(Color.muted)
                        NotesLink(notes: task.notes).font(.subheadline)
                    }
                    if let place = task.place { placeCard(place) }
                    if !stored.isEmpty { photos }
                    if !task.checklist.isEmpty {
                        TaskChecklist(task: task, day: day)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .cardBackground()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) { doneButton }
            .pageLook()
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") {
                        onEdit()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(width: 440, height: 480)
        #endif
    }

    @ViewBuilder
    private var doneButton: some View {
        Group {
            if isDone {
                Button(action: toggle) { Text("Mark as Not Done").frame(maxWidth: .infinity) }.buttonStyle(.quiet)
            } else {
                Button(action: toggle) { Text("Mark as Done").frame(maxWidth: .infinity) }.buttonStyle(.brand)
            }
        }
        .accessibilityIdentifier("completeTask")
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color("Page"))
    }

    private func placeCard(_ place: TaskPlace) -> some View {
        Button {
            Haptics.play(.tap)
            openURL(place.mapsURL)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(Color.brandText).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(place.name).font(.subheadline.weight(.medium))
                    if !place.address.isEmpty, place.address != place.name {
                        Text(place.address).font(.caption).foregroundStyle(Color.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(Color.muted).accessibilityHidden(true)
            }
            .padding(12)
            .frame(minHeight: 44)
            .cardBackground()
            .contentShape(.rect)
        }
        .buttonStyle(.pressCard)
        .accessibilityLabel("Open \(place.name) in Maps")
        .accessibilityValue(place.address)
    }

    private var photos: some View {
        let photos = stored.map(PhotoDraft.init)
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    Button {
                        Haptics.play(.tap)
                        openedPhoto = photo
                    } label: {
                        PhotoThumbnail(photo: photo, side: 120)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                    .accessibilityHint("Opens the photo")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .opensPhotos(photos, opened: $openedPhoto)
    }

    private func toggle() {
        let completes = !isDone
        Haptics.play(completes ? .success : .selection)
        withAnimation(.feedback) { task.setCompleted(completes, on: day) }
        context.saveNow()
        if completes { dismiss() }
    }
}

/// The checklist of a task. Its last item completes the task.
struct TaskChecklist: View {
    @Environment(\.modelContext) private var context
    let task: PlannerTask
    let day: DayKey

    var body: some View {
        ChecklistView(
            items: task.checklist,
            isChecked: { task.isChecked($0, on: day) },
            setChecked: { item, checked in
                if task.tick(item, checked, on: day), checked { Haptics.play(.success) }
                context.saveNow()
            }
        )
    }
}

extension TrackerItem {
    /// Work and school go on after what was on their list.
    var endsWithItsSteps: Bool {
        switch source {
        case .block(let block), .part(let block, _): block.kind == .workout
        default: true
        }
    }
}
