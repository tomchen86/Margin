import UIKit
import XCTest

/// Margin's offer of folder access, and the system folder picker it opens.
extension DocumentBrowser {
    /// Launch arguments that make the app read files as iOS lets it on a device. The simulator does
    /// not enforce the sandbox for files outside the app (ADR-0004), so with these the app can read
    /// only the opened document, its own bundle and container, and the folders the owner granted.
    /// Reading any other file fails at the same call, with the error iOS gives
    /// (`NSFileReadNoPermissionError`), so the code that notices a blocked file is the same with or
    /// without the flag. The flag works only in Debug builds (`#if DEBUG`); a Release build ignores it.
    static let deviceSandbox = ["-SimulateSandbox"]

    /// The button that offers access to the folder called `name`.
    func accessOffer(naming name: String) -> XCUIElement {
        app.buttons["Allow Access to “\(name)”"].firstMatch
    }

    /// Any button that offers folder access.
    var anyAccessOffer: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow Access to'")).firstMatch
    }

    /// Whether the reader shows the image whose alternative text is `alt` at the size of
    /// ``photo()``, 200 × 100 points within 1, within `timeout` seconds. Only the photo itself has that
    /// size: a broken image's placeholder is drawn smaller, or sometimes about the page's full width,
    /// but never 200 × 100.
    ///
    /// It asks twice a second, each time for one snapshot, which throws rather than failing the test
    /// when the image isn't there or the page changes under it. No XCTWaiter polls it: a snapshot one
    /// was still taking when its wait ended failed the test as "Interrupted by waiter" (#128), and a
    /// test that expects no image always waits to the end.
    func readerShowsImage(_ alt: String, timeout: TimeInterval = 30) -> Bool {
        let image = app.webViews.images[alt].firstMatch
        let size = Self.photoSize
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            if let frame = try? image.snapshot().frame,
                abs(frame.width - size.width) <= 1, abs(frame.height - size.height) <= 1
            {
                return true
            }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date.now < deadline
        return false
    }

    /// The size of ``photo()``, in pixels, which the reader shows as points.
    static let photoSize = CGSize(width: 200, height: 100)

    /// A 200 × 100 PNG.
    static func photo() -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: photoSize, format: format).pngData { context in
            UIColor.systemOrange.setFill()
            context.fill(CGRect(origin: .zero, size: photoSize))
        }
    }
}
