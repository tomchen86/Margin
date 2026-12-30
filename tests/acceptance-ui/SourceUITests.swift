import XCTest

/// docs/specs/reading/spec.md, the source view, through the app's interface.
@MainActor
final class SourceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func test_READING_6_1_showsMarkdownSourceAndSwitchesBack() throws {
        let browser = try DocumentBrowser.files(["Notes.md": "# Title\n\nSome **bold** words.\n"])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Some"))
        assertContents(in: browser)
        try choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("**bold**"), "the source shows the Markdown as typed")
        XCTAssertTrue(browser.readerShows("# Title"))
        assertContents(false, in: browser)
        try choose("View Rendered", in: browser)
        let gone = NSPredicate(format: "count == 0")
        let source = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS '**bold**'"))
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: source)], timeout: 30), .completed,
            "the rendered page is back")
        XCTAssertTrue(browser.readerShows("Title"))
    }

    func test_READING_6_1_showsHTMLSourceWithoutRunningIt() throws {
        let html = #"<!doctype html><p>Kumquat</p><script>document.body.append("Pom" + "elo")</script>"#
        let browser = try DocumentBrowser.files(["Page.html": html])
        browser.launchOpening("Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat"))
        try choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("<p>Kumquat</p>"), "the source shows the markup as typed")
        XCTAssertTrue(browser.readerShows(#""Pom" + "elo""#), "and the script as typed")
        XCTAssertFalse(browser.app.webViews.staticTexts["Pomelo"].appears(within: 1), "the script does not run")
    }

    func test_READING_6_1_offersNoSourceForPlainText() throws {
        let browser = try DocumentBrowser.files(["Notes.txt": "Lychee orchard"])
        browser.launchOpening("Notes.txt")
        XCTAssertTrue(browser.readerShows("Lychee orchard"))
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu")
        more.tap()
        XCTAssertTrue(browser.app.buttons["Find"].appears(within: 5), "the More menu is open")
        XCTAssertFalse(browser.app.buttons["View Source"].exists, "no View Source for plain text")
    }

    func test_READING_6_1_switchesToTheTopOfThePage() throws {
        let paragraphs = (1...80).map { "Paragraph \($0) of a long document." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.files(["Long.md": "# Long\n\n" + paragraphs + "\n"])
        browser.launchOpening("Long.md")
        XCTAssertTrue(browser.readerShows("Paragraph 1 of"))
        let page = browser.app.webViews.firstMatch
        for _ in 0..<6 { page.swipeUp() }
        let first = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Paragraph 1 of'"))
            .firstMatch
        XCTAssertLessThan(first.frame.minY, page.frame.minY, "scrolled far down")
        try choose("View Source", in: browser)
        try assertAtTop("# Long", of: page, in: browser)
        assertContents(false, in: browser)
        for _ in 0..<6 { page.swipeUp() }
        let source = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '# Long'"))
        XCTAssertLessThan(source.firstMatch.frame.minY, page.frame.minY, "the source scrolled far down")
        try choose("View Rendered", in: browser)
        try assertAtTop("Long", of: page, in: browser)
    }

    func test_READING_6_1_findSearchesTheSource() throws {
        let browser = try DocumentBrowser.files(["Notes.md": "Some **Lychee** words.\n"])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee"))
        try choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("**Lychee**"))
        // ⌘F must also work once the page has focus, as in FindUITests, so a tap puts it there.
        // A ⌘F pressed by the test can be lost; why, and why Escape comes first, is in
        // openFindBarWithCommandF.
        browser.app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        browser.app.webViews.firstMatch.tap()
        let field = browser.openFindBarWithCommandF()
        field.typeText("**")
        let result = browser.app.assertSystem(.findResult, "the find bar reports its matches", timeout: 10)
        let counted = NSPredicate(format: "label == '1 of 2'")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: counted, object: result)], timeout: 10),
            .completed, "Find finds the source's characters")
    }

    func test_READING_6_1_growsTheSourceAtTheLargestTextSize() throws {
        let regular = try sourceLineHeight()
        let largest = try sourceLineHeight(
            arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertGreaterThan(
            largest, 2 * regular, "the source's line grows from \(regular) to more than twice that: \(largest)")
    }

    func test_READING_15_1_offersViewRenderedInPlaceOfViewSource() throws {
        let browser = try DocumentBrowser.files(["Notes.md": "# Title\n\nSome **bold** words.\n"])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Some"))
        assertContents(in: browser)
        try assertMenu(offers: "View Source", not: "View Rendered", in: browser)
        try choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("**bold**"), "the source shows")
        assertContents(false, in: browser)
        try assertMenu(offers: "View Rendered", not: "View Source", in: browser)
        try choose("View Rendered", in: browser)
        // Not the word Title, which the source shows too.
        assertContents(in: browser)
        XCTAssertTrue(browser.readerShows("Title"), "the rendered page is back")
        try assertMenu(offers: "View Source", not: "View Rendered", in: browser)
    }

    /// Opens the `More` menu, checks that it offers `offered` and not `missing`, and closes it again.
    private func assertMenu(
        offers offered: String, not missing: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        XCTAssertTrue(
            browser.app.buttons[offered].firstMatch.appears(within: 5), "the More menu offers \(offered)",
            file: file, line: line)
        XCTAssertFalse(browser.app.buttons[missing].exists, "and not \(missing)", file: file, line: line)
        // A tap outside the menu closes it, above the keyboard iOS may show with an open menu.
        browser.app.webViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            browser.app.buttons[offered].firstMatch.disappears(within: 5), "the menu closes", file: file,
            line: line)
    }

    /// Waits until the toolbar has `Contents`, as for a rendered page with a heading, or has none, as for its source. The
    /// toolbar changes a moment after the page, and `More` offers the source or the rendered page by the same change.
    private func assertContents(
        _ shows: Bool = true, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let contents = browser.app.buttons["Contents"].firstMatch
        XCTAssertTrue(
            shows ? contents.appears(within: 30) : contents.disappears(within: 10),
            shows ? "Contents for the rendered page" : "no Contents for the source", file: file, line: line)
    }

    /// Opens a Markdown file's source in a new launch with `arguments`, and measures how tall a line
    /// of it is.
    private func sourceLineHeight(arguments: [String] = []) throws -> CGFloat {
        let browser = try DocumentBrowser.files(
            ["Notes.md": Data("# Notes\n\nLychee orchard\n".utf8)], arguments: arguments)
        defer { browser.app.terminate() }
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"))
        try choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("# Notes"), "the source shows")
        return browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Lychee orchard'"))
            .firstMatch
            .frame.height
    }

    /// Chooses `item` in the toolbar's More menu.
    private func choose(_ item: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line)
        throws
    {
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let button = browser.app.buttons[item].firstMatch
        XCTAssertTrue(button.appears(within: 5), "the More menu offers \(item)", file: file, line: line)
        button.tap()
    }

    /// Checks that the page shows `text` at its top, in the top quarter of the page, below the toolbar.
    private func assertAtTop(
        _ text: String, of page: XCUIElement, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertTrue(browser.readerShows(text), "the page shows \(text)", file: file, line: line)
        let element = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text))
            .firstMatch
        let top = NSPredicate { _, _ in
            element.exists && element.frame.minY >= page.frame.minY - 1
                && element.frame.minY < page.frame.minY + page.frame.height / 4
        }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: top, object: nil)], timeout: 10), .completed,
            "\(text) is at the top: \(element.frame) in \(page.frame)", file: file, line: line)
    }
}
