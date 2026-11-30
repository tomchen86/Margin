import XCTest

/// The system share sheet, opened for a file in a document browser (Margin's or the Files app's), and
/// its `View in Margin` action.
///
/// On the simulator, long-pressing a file in the Files app waits a minute for each of the menu and
/// the share sheet, as Files never reports its animations done; Margin's own document browser and
/// Files' Select mode do not. So tests share from Margin's document browser, where nothing behind
/// the sheet shows a web page, and use Files' Select mode where Files itself matters.
extension DocumentBrowser {
    /// The share sheet, while it is open.
    var shareSheet: XCUIElement {
        app.otherElements["ActivityListView"].firstMatch
    }

    /// The share sheet's `View in Margin` action.
    var viewInMarginAction: XCUIElement {
        shareSheet.descendants(matching: .any).matching(NSPredicate(format: "label == 'View in Margin'")).firstMatch
    }

    /// The Files app, in English, showing the test's folder with `files` (path in the folder →
    /// contents) in it. Margin is launched and closed first, so it is installed, and with it its
    /// extension, before Files shares anything.
    static func filesApp(
        with files: [String: Data], file: StaticString = #filePath, line: UInt = #line
    ) throws -> DocumentBrowser {
        let margin = try Self.files(files)
        margin.app.launch()
        margin.app.terminate()
        let filesApp = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        filesApp.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        filesApp.launch()
        let browser = DocumentBrowser(app: filesApp, folder: margin.folder)
        try browser.showFolder(named: margin.folder.lastPathComponent, file: file, line: line)
        return browser
    }

    /// Long-presses the file whose name starts with `name` and chooses Share in its menu.
    func share(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let cell = cell(name)
        XCTAssertTrue(cell.waitForExistence(timeout: 30), "the browser lists \(name)", file: file, line: line)
        cell.press(forDuration: 1.5)
        let share = app.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the menu of \(name) offers Share", file: file, line: line)
        share.tap()
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 30), "the share sheet opens", file: file, line: line)
    }

    /// In the Files app: chooses Select, selects each file whose name starts with one of `names`, and
    /// taps Share.
    func shareSelected(_ names: [String], file: StaticString = #filePath, line: UInt = #line) {
        let more = app.buttons["OverflowBarButtonItem"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "Files has a More menu", file: file, line: line)
        more.tap()
        let select = app.buttons["Select"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 10), "Files offers Select", file: file, line: line)
        select.tap()
        for name in names {
            let cell = cell(name)
            XCTAssertTrue(cell.waitForExistence(timeout: 30), "Files lists \(name)", file: file, line: line)
            cell.tap()
            // A tap that comes too soon after the last can be lost, and then fewer files are shared.
            let selected = NSPredicate(format: "isSelected == true")
            XCTAssertEqual(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: cell)], timeout: 10),
                .completed, "Files selects \(name)", file: file, line: line)
        }
        let share = app.buttons.matching(NSPredicate(format: "label == 'Share'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10), "Files offers Share", file: file, line: line)
        share.tap()
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 30), "the share sheet opens", file: file, line: line)
    }

    /// Whether the open share sheet offers `View in Margin`, checked once it lists its actions, Copy
    /// among them.
    func offersViewInMargin(file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let copy = shareSheet.cells.matching(NSPredicate(format: "label == 'Copy'")).firstMatch
        XCTAssertTrue(
            copy.waitForExistence(timeout: 30), "the share sheet lists its actions", file: file, line: line)
        return viewInMarginAction.waitForExistence(timeout: 10)
    }

    /// Closes the open share sheet without choosing anything, by tapping beside it.
    func closeShareSheet(file: StaticString = #filePath, line: UInt = #line) {
        app.otherElements["PopoverDismissRegion"].firstMatch.tap()
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: shareSheet)], timeout: 10),
            .completed, "the share sheet closes", file: file, line: line)
    }

    /// Shares the file whose name starts with `name` and chooses `View in Margin`, and returns the
    /// sheet once it opens, titled `title`.
    func view(_ name: String, titled title: String, file: StaticString = #filePath, line: UInt = #line)
        -> MarginSheet
    {
        share(name, file: file, line: line)
        return chooseViewInMargin(titled: title, file: file, line: line)
    }

    /// Chooses `View in Margin` in the open share sheet, and returns the sheet once it opens, titled
    /// `title`.
    func chooseViewInMargin(titled title: String, file: StaticString = #filePath, line: UInt = #line)
        -> MarginSheet
    {
        XCTAssertTrue(
            offersViewInMargin(file: file, line: line), "the share sheet offers View in Margin", file: file, line: line)
        viewInMarginAction.tap()
        let sheet = MarginSheet(app: app, title: title)
        XCTAssertTrue(
            sheet.toolbar.waitForExistence(timeout: 30), "the sheet opens, titled \(title), with Done", file: file,
            line: line)
        return sheet
    }
}

/// The sheet `View in Margin` opens over the app that shared a file. Nothing behind it shows a web
/// page, so every web view the app has is the sheet's.
@MainActor
struct MarginSheet {
    let app: XCUIApplication
    /// The title the sheet's toolbar shows.
    let title: String

    /// The sheet's toolbar: the navigation bar with `Done` that shows ``title``.
    var toolbar: XCUIElement {
        app.navigationBars.containing(.button, identifier: "Done")
            .containing(NSPredicate(format: "label == %@", title)).firstMatch
    }

    /// The button labelled `label` in the sheet's toolbar.
    func button(_ label: String) -> XCUIElement {
        toolbar.buttons[label].firstMatch
    }

    /// Whether the sheet's page shows text containing `text` within `timeout` seconds.
    func shows(_ text: String, timeout: TimeInterval = 30) -> Bool {
        app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            .waitForExistence(timeout: timeout)
    }

    /// Opens the toolbar's `More` menu and returns once it shows Find.
    func openMore(file: StaticString = #filePath, line: UInt = #line) {
        let more = button("More")
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the sheet's toolbar has a More menu", file: file, line: line)
        more.tap()
        XCTAssertTrue(
            app.buttons["Find"].firstMatch.waitForExistence(timeout: 5), "the More menu offers Find", file: file,
            line: line)
    }

    /// Chooses the item whose label starts with `item` in the toolbar's `More` menu.
    func choose(_ item: String, file: StaticString = #filePath, line: UInt = #line) {
        openMore(file: file, line: line)
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", item)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the More menu offers \(item)", file: file, line: line)
        button.tap()
    }

    /// Taps `Done` and returns once the sheet has closed.
    func done(file: StaticString = #filePath, line: UInt = #line) {
        let done = button("Done")
        XCTAssertTrue(done.waitForExistence(timeout: 10), "the sheet has Done", file: file, line: line)
        done.tap()
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: toolbar)], timeout: 10),
            .completed, "the sheet closes", file: file, line: line)
    }
}
