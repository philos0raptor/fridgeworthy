import UIKit

/// Holds the iPhone interface in portrait while a screen that cannot rotate is showing.
enum OrientationLock {
    private(set) static var isPortraitLocked = false

    static func setPortraitLocked(_ locked: Bool) {
        // iPad windows are resizable, so a lock has no reliable effect there.
        guard UIDevice.current.userInterfaceIdiom == .phone, isPortraitLocked != locked else { return }
        isPortraitLocked = locked

        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                var controller = window.rootViewController
                while let current = controller {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = current.presentedViewController
                }
            }
            if locked {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        if OrientationLock.isPortraitLocked { return .portrait }
        return UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }
}
