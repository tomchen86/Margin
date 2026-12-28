import UIKit

/// The navigation bar that `DocumentGroup` keeps in each of the app's windows, also where only the document browser
/// shows. At the browser's full height the bar's `Back` lies, unseen, right on the browser's arrow and takes the taps
/// meant for that (DOCUMENTS-19.1). So each window hides its bar, except while a document shows in it
/// (``DocumentPlaceView``).
enum BrowserBar {
    /// Hides the bar of each window from the start, before a document can show in it.
    static func hideInNewWindows() {
        NotificationCenter.default.addObserver(
            forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main
        ) { notification in
            nonisolated(unsafe) let window = notification.object as? UIWindow
            MainActor.assumeIsolated { of(window)?.isHidden = true }
        }
    }

    /// The bar of `window`, if it is one of the app's.
    static func of(_ window: UIWindow?) -> UINavigationBar? {
        (window?.rootViewController as? UINavigationController)?.navigationBar
    }
}
