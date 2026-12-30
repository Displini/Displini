import DispliniKit
import PhotosUI
import SwiftUI
#if os(iOS)
import AVFoundation
#endif

/// The photos of a task or journal entry, in its editor.
struct PhotosSection: View {
    @Binding var photos: [PhotoDraft]
    /// Whether picked photos are still being read, which can take a while when they come from iCloud.
    @Binding var isLoading: Bool
    var limit = TaskPhoto.limit
    @State private var picked: [PhotosPickerItem] = []
    @State private var showsLibrary = false
    @State private var opened: PhotoDraft?
    @State private var problem: LocalizedStringKey?
    #if os(iOS)
    @State private var showsCamera = false
    #endif

    private var room: Int { limit - photos.count }

    var body: some View {
        Section {
            if !photos.isEmpty { grid }
            if isLoading {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Adding photos").foregroundStyle(Color.muted)
                }
            } else if room > 0 {
                Button {
                    closeKeyboard()
                    showsLibrary = true
                } label: {
                    FieldLabel("Choose Photos", symbol: "photo.on.rectangle")
                }
                .photosPicker(isPresented: $showsLibrary, selection: $picked, maxSelectionCount: room, matching: .images)
                .tint(.primary)
                .accessibilityIdentifier("choosePhotos")
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) { cameraButton }
                #endif
            }
        } header: {
            Text("Photos")
        } footer: {
            if let problem {
                Text(problem)
            } else if room <= 0 {
                Text("You can add up to \(limit) photos.")
            }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await add(items) }
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80, maximum: 80), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                Button {
                    Haptics.play(.tap)
                    opened = photo
                } label: {
                    PhotoThumbnail(photo: photo, side: 80)
                }
                .buttonStyle(.press)
                .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                .accessibilityHint("Opens the photo")
                .overlay(alignment: .topTrailing) {
                    Button {
                        Haptics.play(.selection)
                        withAnimation(.move) { photos.removeAll { $0.id == photo.id } }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .dynamicTypeSize(.large)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.6))
                            .padding(4)
                            .frame(width: 44, height: 44, alignment: .topTrailing)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Remove photo \(index + 1)")
                }
            }
        }
        .padding(.vertical, 4)
        .opensPhotos(photos, opened: $opened)
    }

    /// Otherwise the keyboard returns after the library or camera, and the form scrolls back to its field.
    private func closeKeyboard() {
        #if os(iOS)
        // Right away, while a change of focus would only come after the library opened.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }

    private func add(_ items: [PhotosPickerItem]) async {
        isLoading = true
        problem = nil
        var failed = 0
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), await add(data) { continue }
            failed += 1
        }
        isLoading = false
        if failed > 0 { problem = "Not every photo could be added. Check your connection and try again." }
    }

    /// Returns false if it is not a photo that can be read.
    private func add(_ data: Data) async -> Bool {
        guard let small = await Task.detached(operation: { PhotoFile.shrunk(data) }).value else { return false }
        withAnimation(.move) { photos.append(PhotoDraft(data: small)) }
        return true
    }

    #if os(iOS)
    private var cameraButton: some View {
        Button {
            closeKeyboard()
            Task {
                // The camera would open black without access.
                if await AVCaptureDevice.requestAccess(for: .video) {
                    problem = nil
                    showsCamera = true
                } else {
                    problem = "Displini can't use the camera. You can allow it in the Settings app."
                }
            }
        } label: {
            FieldLabel("Take Photo", symbol: "camera")
        }
        .tint(.primary)
        .fullScreenCover(isPresented: $showsCamera) {
            Camera { data in
                Task {
                    isLoading = true
                    if await !add(data) { problem = "That photo could not be added." }
                    isLoading = false
                }
            }
            .ignoresSafeArea()
        }
    }
    #endif
}

#if os(iOS)
/// The system's camera, for one photo.
private struct Camera: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPhoto: (Data) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let camera: Camera

        init(_ camera: Camera) { self.camera = camera }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.95) {
                camera.onPhoto(data)
            }
            camera.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { camera.dismiss() }
    }
}
#endif
