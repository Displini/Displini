import DispliniKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The sheet behind Displini in the share sheet of other apps.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let page = UIHostingController(rootView: ShareView(
            load: { [weak self] in await self?.readDraft() ?? SharedDraft(text: "", link: nil) },
            onCancel: { [weak self] in self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled)) },
            onSaved: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
        ))
        addChild(page)
        page.view.frame = view.bounds
        page.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(page.view)
        page.didMove(toParent: self)
    }

    private func readDraft() async -> SharedDraft {
        let items = (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem }
        var link: URL?
        var texts: [String] = []
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            // A link also counts as text, so that comes second.
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                let url = await Self.read(URL.self, from: provider)
                if link == nil, let url, ["http", "https"].contains(url.scheme?.lowercased()) { link = url }
            } else if provider.canLoadObject(ofClass: String.self), let text = await Self.read(String.self, from: provider) {
                texts.append(text)
            }
        }
        // Safari puts the title of the page here.
        if texts.isEmpty { texts = items.compactMap { $0.attributedContentText?.string } }
        return SharedDraft(text: texts.joined(separator: "\n"), link: link)
    }

    private static func read<Value: _ObjectiveCBridgeable & Sendable>(_ type: Value.Type, from provider: NSItemProvider) async -> Value?
    where Value._ObjectiveCType: NSItemProviderReading {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { @Sendable value, _ in continuation.resume(returning: value) }
        }
    }
}
