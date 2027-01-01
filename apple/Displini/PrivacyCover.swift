#if os(iOS)
import UIKit

/// Covers the app when it leaves the screen. The system then saves a picture of it for the app switcher,
/// which would otherwise hold journal, medication and cycle entries.
@MainActor
final class PrivacyCover: NSObject {
    /// A window for each scene, so that it also covers open sheets.
    private var covers: [ObjectIdentifier: UIWindow] = [:]

    func register() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(cover), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(uncover), name: UIScene.willEnterForegroundNotification, object: nil)
        center.addObserver(self, selector: #selector(uncover), name: UIScene.didDisconnectNotification, object: nil)
    }

    @objc private func cover(_ note: Notification) {
        guard let scene = note.object as? UIWindowScene else { return }
        let page = UIViewController()
        page.view.backgroundColor = UIColor(named: "Page")
        // Without the logo it looks like an app that hangs.
        let logo = UIImageView(image: UIImage(named: AppIcon.current.imageName))
        logo.contentMode = .scaleAspectFit
        logo.translatesAutoresizingMaskIntoConstraints = false
        page.view.addSubview(logo)
        NSLayoutConstraint.activate([
            logo.centerXAnchor.constraint(equalTo: page.view.centerXAnchor),
            logo.centerYAnchor.constraint(equalTo: page.view.centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: 112),
            logo.heightAnchor.constraint(equalToConstant: 112),
        ])
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = scene.keyWindow?.traitCollection.userInterfaceStyle ?? .unspecified
        window.rootViewController = page
        window.isHidden = false
        covers[ObjectIdentifier(scene)] = window
    }

    @objc private func uncover(_ note: Notification) {
        guard let scene = note.object as? UIScene else { return }
        covers.removeValue(forKey: ObjectIdentifier(scene))?.isHidden = true
    }
}
#endif
