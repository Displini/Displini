import CoreTransferable
import DispliniKit
import SwiftUI

extension View {
    /// Shows the opened photo on the whole screen, with the others next to it.
    func opensPhotos(_ photos: [PhotoDraft], opened: Binding<PhotoDraft?>) -> some View {
        #if os(iOS)
        fullScreenCover(item: opened) { PhotoViewer(photos: photos, first: $0) }
        #else
        sheet(item: opened) { PhotoViewer(photos: photos, first: $0).frame(width: 720, height: 560) }
        #endif
    }
}

/// Photos to swipe through, zoom and share.
///
/// The system's own viewer works with files in another process. It stayed white for a while and then missed taps.
private struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [PhotoDraft]
    @State private var current: UUID?

    init(photos: [PhotoDraft], first: PhotoDraft) {
        self.photos = photos
        _current = State(initialValue: first.id)
    }

    private var index: Int { photos.firstIndex { $0.id == current } ?? 0 }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    PhotoPage(photo: photo, name: String(localized: "Photo \(index + 1) of \(photos.count)"))
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
        .background(.black)
        .overlay(alignment: .top) { bar }
        // The page is black by day too.
        .environment(\.colorScheme, .dark)
        #if os(iOS)
        .statusBarHidden()
        #endif
        .calmsMotion()
    }

    private var bar: some View {
        HStack {
            Button { dismiss() } label: { symbol("xmark") }
                .buttonStyle(.press)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
            Spacer()
            if photos.count > 1 {
                Text("\(index + 1) of \(photos.count)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(.black.opacity(0.6), in: .capsule)
            }
            Spacer()
            if photos.indices.contains(index) {
                ShareLink(item: SharedPhoto(data: photos[index].data), preview: SharePreview("Photo")) {
                    symbol("square.and.arrow.up")
                }
                .buttonStyle(.press)
                .accessibilityLabel("Share")
            }
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .background(.black.opacity(0.6), in: .circle)
            .contentShape(.circle)
    }
}

private struct SharedPhoto: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }
    }
}

private struct PhotoPage: View {
    let photo: PhotoDraft
    let name: String
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                #if os(iOS)
                ZoomingImage(image: image, name: name)
                #else
                Image(image, scale: 1, label: Text(name)).resizable().scaledToFit()
                #endif
            } else {
                ProgressView()
            }
        }
        .task(id: photo.id) { image = await Thumbnails.image(of: photo, longestSide: PhotoFile.longestSide) }
    }
}

#if os(iOS)
/// An image to pinch or double-tap. At its normal size it leaves swiping to the pages.
private struct ZoomingImage: UIViewRepresentable {
    let image: CGImage
    let name: String

    func makeUIView(context: Context) -> ZoomView { ZoomView() }

    func updateUIView(_ view: ZoomView, context: Context) {
        view.imageView.image = UIImage(cgImage: image)
        view.accessibilityLabel = name
    }
}

private final class ZoomView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    private var fittedSize = CGSize.zero

    init() {
        super.init(frame: .zero)
        delegate = self
        maximumZoomScale = 4
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        tap.numberOfTapsRequired = 2
        addGestureRecognizer(tap)
        isAccessibilityElement = true
        accessibilityTraits = .image
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not made from a file") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Also after the device was turned.
        guard bounds.size != fittedSize else { return }
        fittedSize = bounds.size
        zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
        let animated = !UIAccessibility.isReduceMotionEnabled
        guard zoomScale == 1 else { return setZoomScale(1, animated: animated) }
        let point = tap.location(in: imageView)
        let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: animated)
    }
}
#endif
