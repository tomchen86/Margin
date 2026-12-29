import UIKit
import XCTest

/// Margin's offer of folder access: the button for a page's own files, the alert it and a link out of
/// reach show, and the system folder picker the alert opens.
extension DocumentBrowser {
    /// Launch arguments that make the app read files as iOS lets it on a device. The simulator does
    /// not enforce the sandbox for files outside the app (ADR-0004), so with these the app can read
    /// only the opened document, its own bundle and container, and the folders the owner granted.
    /// Reading any other file fails at the same call, with the error iOS gives
    /// (`NSFileReadNoPermissionError`), so the code that notices a blocked file is the same with or
    /// without the flag. The flag works only in Debug builds (`#if DEBUG`); a Release build ignores it.
    static let deviceSandbox = ["-SimulateSandbox"]

    /// The button at the bottom of a page that offers folder access. It names no folder: its alert does.
    var accessOffer: XCUIElement {
        app.buttons["Allow Access"].firstMatch
    }

    /// Any button that offers folder access, whatever its label says after that.
    var anyAccessOffer: XCUIElement {
        accessOffers.firstMatch
    }

    /// The labels of the buttons that offer folder access, for a failure message.
    var accessOfferLabels: [String] {
        accessOffers.allElementsBoundByIndex.map(\.label)
    }

    private var accessOffers: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow Access'"))
    }

    /// What the alert for a page's own files says before the folder picker opens (LOCALFILES-10.1).
    static func pageMessage(naming folder: String) -> String {
        "Next, choose the “\(folder)” folder, so this page can load its files. A folder that contains it works as well."
    }

    /// What the alert for a link's file says before the folder picker opens (LINKS-7.3).
    static func linkMessage(naming folder: String) -> String {
        "Next, choose the “\(folder)” folder, so its other files open too. A folder that contains it works as well."
    }

    /// Checks that an alert asks for access to `name`, a folder or a file, and says `message`, with
    /// the buttons `Cancel` and `Choose Folder` and no other, and returns it.
    @discardableResult
    func assertAsksForAccess(
        to name: String, saying message: String, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(
            alert.waitForExistence(timeout: 30), "an alert asks for access to \(name)", file: file, line: line)
        XCTAssertEqual(alert.label, "Allow access to “\(name)”?", "the alert's title", file: file, line: line)
        let texts = alert.staticTexts.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(texts.contains(message), "the alert says “\(message)”: \(texts)", file: file, line: line)
        XCTAssertEqual(
            Set(alert.buttons.allElementsBoundByIndex.map(\.label)), ["Cancel", "Choose Folder"],
            "the alert's buttons", file: file, line: line)
        return alert
    }

    /// Taps `button` in the alert on screen and returns once the alert has closed.
    func tapInAlert(_ button: String, file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        let target = alert.buttons[button].firstMatch
        XCTAssertTrue(
            target.waitForExistence(timeout: 30), "an alert offers \(button)", file: file, line: line)
        target.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10), "\(button) closes the alert", file: file, line: line)
    }

    /// The navigation bar of the system folder picker, the one with an Open button.
    private var pickerBar: XCUIElement {
        app.navigationBars.containing(.button, identifier: "Open").firstMatch
    }

    /// The title of the system folder picker while it shows the folder `name`.
    private func pickerTitle(_ name: String) -> XCUIElement {
        pickerBar.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    /// Checks that the system folder picker is open in the folder `name`, listing `entry`. Both are
    /// looked up in the picker itself, by the navigation bar that holds its Open button and by cells
    /// the owner can tap, since the document browser behind the reader may show the same folder.
    func assertPickerShows(
        _ name: String, listing entry: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(pickerBar.waitForExistence(timeout: 30), "the folder picker opens", file: file, line: line)
        XCTAssertTrue(
            pickerTitle(name).waitForExistence(timeout: 10), "the folder picker shows \(name)", file: file, line: line)
        let cell = cell(entry)
        let listed = NSPredicate { _, _ in cell.exists && cell.isHittable }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: listed, object: nil)], timeout: 10), .completed,
            "the folder picker lists \(entry)", file: file, line: line)
    }

    /// Goes to the folder `name`, which lists `entry`, once the system folder picker has opened, as an owner does whose
    /// picker started elsewhere: down through On My iPhone, the test's folder and `parents`, the folders in it that lead
    /// to `name`; or up with Back; or from Recents to Browse. The app asks for that folder, but iOS may start in another
    /// (LOCALFILES-10.1): it goes to one of its own choice too, Margin's at first, and on a slow machine that can come
    /// last. For tests whose requirement is not about where the picker starts.
    func goInPicker(
        to name: String, through parents: [String] = [], listing entry: String, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(pickerBar.waitForExistence(timeout: 30), "the folder picker opens", file: file, line: line)
        // The deepest folder on the way that the picker lists comes first.
        let folders = ([folder.lastPathComponent] + parents + [name]).reversed().map { cell($0 + ", Folder") }
        let location = app.cells.containing(.staticText, identifier: "On My iPhone").firstMatch
        let steps = folders + [location, pickerBar.system(.browserBackButton)]
        for _ in 0..<steps.count + 2 where !pickerTitle(name).waitForExistence(timeout: 10) {
            // The document browser behind has a tab named Browse too.
            let step =
                steps.first { $0.exists && $0.isHittable }
                ?? app.buttons.matching(identifier: "Browse").allElementsBoundByIndex.first { $0.isHittable }
            step?.tap()
        }
        assertPickerShows(name, listing: entry, file: file, line: line)
    }

    /// Whether the system folder picker opens within `timeout` seconds.
    func pickerOpens(timeout: TimeInterval) -> Bool {
        pickerBar.waitForExistence(timeout: timeout)
    }

    /// Goes from the folder the picker shows into `name`, which it lists; `entry` is in it.
    func openInPicker(_ name: String, listing entry: String, file: StaticString = #filePath, line: UInt = #line) {
        cell(name).tap()
        assertPickerShows(name, listing: entry, file: file, line: line)
    }

    /// Goes from the folder `start`, which the picker shows, up to the folder `name`, which contains it.
    ///
    /// A picker opened again keeps the places it showed before under the folder the app asks for, so
    /// Back can lead from `start` to `start` first: it is tapped up to three times. Any other folder on
    /// the way fails the test, as then the picker didn't open where the caller says.
    func goUpInPicker(
        from start: String, to name: String, listing entry: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            pickerTitle(start).waitForExistence(timeout: 10), "the folder picker shows \(start)", file: file,
            line: line)
        let up = pickerBar.system(.browserBackButton)
        for _ in 1...3 {
            XCTAssertTrue(
                up.waitForExistence(timeout: 10), "the folder picker goes up a level", file: file, line: line)
            up.tap()
            if pickerTitle(name).waitForExistence(timeout: 10) { break }
            XCTAssertTrue(
                pickerTitle(start).exists, "Back leads from \(start) to \(name), or to \(start) again", file: file,
                line: line)
        }
        assertPickerShows(name, listing: entry, file: file, line: line)
    }

    /// Chooses the folder the picker shows, and returns once the picker has closed.
    func chooseFolderInPicker(file: StaticString = #filePath, line: UInt = #line) {
        let open = pickerBar.buttons["Open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 30), "the folder picker offers Open", file: file, line: line)
        open.tap()
        XCTAssertTrue(pickerBar.waitForNonExistence(timeout: 10), "Open closes the picker", file: file, line: line)
    }

    /// Closes the picker without choosing a folder. On an iPhone it is a sheet with no Cancel, so the
    /// owner swipes it down.
    func swipePickerAway(file: StaticString = #filePath, line: UInt = #line) {
        let top = pickerBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
        top.press(forDuration: 0.05, thenDragTo: bottom)
        XCTAssertTrue(
            pickerBar.waitForNonExistence(timeout: 10), "a swipe down closes the picker", file: file, line: line)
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
