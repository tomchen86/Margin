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
        app.system(.shareSheet)
    }

    /// Checks that the share sheet opens within `timeout` seconds.
    func assertShareSheetOpens(timeout: TimeInterval = 30, file: StaticString = #filePath, line: UInt = #line) {
        app.assertSystem(.shareSheet, "the share sheet opens", timeout: timeout, file: file, line: line)
    }

    /// Checks that the open share sheet holds a file named `name`, without its extension, of `size`
    /// bytes, as its captions say: a rendering of the file would have neither its name nor its size.
    /// The sheet can open with a placeholder, the file's name with its extension and no size, and
    /// show its item's name and size only later: after more than 20 s the first time after a fresh
    /// install. So it waits up to a minute for the captions themselves.
    func assertSharing(
        named name: String, size: Int, file: StaticString = #filePath, line: UInt = #line
    ) {
        assertShareSheetOpens(file: file, line: line)
        let title = shareSheet.system(.shareSheetTitle)
        let detail = shareSheet.system(.shareSheetDetail)
        let named = NSPredicate { _, _ in title.exists && title.label == name }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: named, object: nil)], timeout: 60), .completed,
            title.exists
                ? "the share sheet names its item, \(name), not “\(title.label)”"
                : SystemID.shareSheetTitle.missing("the share sheet names its item, \(name)", within: 60),
            file: file, line: line)
        let sized = NSPredicate { _, _ in
            detail.exists && detail.label.range(of: "\\b\(size) byte", options: .regularExpression) != nil
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: sized, object: nil)], timeout: 60), .completed,
            detail.exists
                ? "it shows the file's size, \(size) bytes, not “\(detail.label)”"
                : SystemID.shareSheetDetail.missing("it shows the file's size, \(size) bytes", within: 60),
            file: file, line: line)
    }

    /// The share sheet's `View in Margin` action.
    var viewInMarginAction: XCUIElement {
        shareSheet.descendants(matching: .any).matching(NSPredicate(format: "label == 'View in Margin'")).firstMatch
    }

    /// Whether the open share sheet offers `View in Margin`, in its row of actions or, when the row
    /// is full, behind View More, the row's last entry, which lists the rest (#145). iOS fills the
    /// row with as many actions as fit, and another device, language, or iOS version can push `View
    /// in Margin` out of it. View More is tapped by its place, since its name, and the label of its
    /// icon, are in the share sheet's language, which can be the simulator's rather than the test's:
    /// the last of the row's entries in reading order, once the row has stopped changing, which is
    /// the trailing one in a right-to-left language too. For a sheet expected to offer `View in
    /// Margin`: were the last entry an action, `View in Margin` isn't offered at all, and the test
    /// fails either way.
    func revealViewInMargin(file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let actions = shareSheet.cells.matching(identifier: SystemID.shareSheetAction.rawValue)
        XCTAssertTrue(
            actions.firstMatch.waitForExistence(timeout: 30),
            SystemID.shareSheetAction.missing("the share sheet lists its actions", within: 30), file: file, line: line)
        if viewInMarginAction.waitForExistence(timeout: 30) { return true }
        // The row can still be filling on a fresh simulator: wait until its count holds for 2 s.
        var count = actions.count
        var steady = Date.now
        let deadline = Date.now.addingTimeInterval(10)
        while Date.now < deadline, Date.now.timeIntervalSince(steady) < 2 {
            Thread.sleep(forTimeInterval: 0.5)
            if actions.count != count {
                count = actions.count
                steady = Date.now
            }
        }
        if viewInMarginAction.exists { return true }
        guard let last = actions.allElementsBoundByIndex.last else { return false }
        last.tap()
        return viewInMarginAction.waitForExistence(timeout: 10)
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
        assertShareSheetOpens(file: file, line: line)
    }

    /// In the Files app: chooses Select, selects each file whose name starts with one of `names`, and
    /// taps Share.
    func shareSelected(_ names: [String], file: StaticString = #filePath, line: UInt = #line) {
        let more = app.assertSystem(.filesMoreMenu, "Files has a More menu", timeout: 10, file: file, line: line)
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
        assertShareSheetOpens(file: file, line: line)
    }

    /// Whether the open share sheet offers `View in Margin`, checked once it lists its actions, Copy
    /// among them. It taps nothing, so it also tells that a sheet offers no `View in Margin`.
    func offersViewInMargin(file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let copy = shareSheet.cells.matching(NSPredicate(format: "label == 'Copy'")).firstMatch
        XCTAssertTrue(
            copy.waitForExistence(timeout: 30), "the share sheet lists its actions", file: file, line: line)
        return viewInMarginAction.waitForExistence(timeout: 10)
    }

    /// Closes the open share sheet without choosing anything, by tapping beside it.
    func closeShareSheet(file: StaticString = #filePath, line: UInt = #line) {
        app.assertSystem(
            .popoverDismissRegion, "the share sheet can be closed beside it", timeout: 5, file: file, line: line
        ).tap()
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
    /// The title the sheet's toolbar shows, or nil for the sheet whatever its title.
    let title: String?

    /// The sheet's toolbar: the navigation bar with `Done` that shows ``title``.
    var toolbar: XCUIElement {
        let bars = app.navigationBars.containing(.button, identifier: "Done")
        guard let title else { return bars.firstMatch }
        return bars.containing(NSPredicate(format: "label == %@", title)).firstMatch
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
