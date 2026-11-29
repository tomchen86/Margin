import XCTest

/// docs/specs/reading/spec.md, finding in a page, through the app's interface.
@MainActor
final class FindUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func test_READING_5_1_findsFromTheMoreMenu() throws {
        let browser = try openNotes()
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu")
        more.tap()
        let find = browser.app.buttons["Find"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 5), "the More menu offers Find")
        find.tap()
        try assertFinds("Lychee", count: "1 of 3", in: browser)
    }

    func test_READING_5_1_findsWithCommandF() throws {
        let browser = try openNotes()
        // ⌘F must also work once the page has focus, where #33 once lost it, so a tap puts it there.
        // A ⌘F pressed by the test can be lost; why, and why Escape comes first, is in
        // openFindBarWithCommandF.
        browser.app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        browser.app.webViews.firstMatch.tap()
        _ = browser.openFindBarWithCommandF()
        try assertFinds("Mango", count: "1 of 1", in: browser)
    }

    func test_READING_8_1_runsThePageUnderTheFindBar() throws {
        let paragraphs = (1...60).map { "Lychee \($0)." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.files(["Long.md": paragraphs + "\n\nMango, the last.\n"])
        browser.launchOpening("Long.md")
        XCTAssertTrue(browser.readerShows("Lychee 1."))
        // The menu, not ⌘F: a ⌘F pressed by the test can be lost (openFindBarWithCommandF).
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu")
        more.tap()
        let find = browser.app.buttons["Find"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 5), "the More menu offers Find")
        find.tap()
        // Typing attaches XCUITest's hardware keyboard and detaches it when done, so the on-screen
        // keyboard is up from here on, whichever way the simulator started. The page runs under it
        // as under the find bar alone, which the owner sees with a hardware keyboard attached.
        try assertFinds("Mango", count: "1 of 1", in: browser)
        let page = browser.app.webViews.firstMatch.frame
        let window = browser.app.windows.firstMatch.frame
        XCTAssertEqual(
            page.maxY, window.maxY, accuracy: 1,
            "the page runs under the find bar to the bottom of the window: \(page) in \(window)")
        let match = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Mango'")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5), "the page holds the last paragraph")
        let bar = browser.app.searchFields["find.searchField"].firstMatch.frame
        XCTAssertLessThanOrEqual(
            match.frame.maxY, bar.minY, "the last match shows above the find bar: \(match.frame), find field \(bar)")
    }

    private func openNotes() throws -> DocumentBrowser {
        let browser = try DocumentBrowser.files(["Notes.txt": "Lychee one\nLychee two\nMango\nLychee three"])
        browser.launchOpening("Notes.txt")
        XCTAssertTrue(browser.readerShows("Lychee one"))
        return browser
    }

    /// Checks that the system find bar is open, types `text`, and waits for it to report `count`.
    private func assertFinds(
        _ text: String, count: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let field = browser.app.searchFields["find.searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the system find bar opens", file: file, line: line)
        field.typeText(text)
        let result = browser.app.staticTexts["find.resultLabel"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10), "the find bar reports its matches", file: file, line: line)
        let counted = NSPredicate(format: "label == %@", count)
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: counted, object: result)], timeout: 10),
            .completed, "the find bar shows \(count), not \(result.label)", file: file, line: line)
    }
}
