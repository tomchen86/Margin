import XCTest

/// docs/specs/reading/spec.md, finding in a page, through the app's interface.
@MainActor
final class FindUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func test_READING_5_1_findsFromTheMoreMenu() throws {
        let browser = try openNotes()
        browser.chooseFind()
        browser.assertFinds("Lychee", count: "1 of 3")
    }

    func test_READING_5_1_findsWithCommandF() throws {
        let browser = try openNotes()
        // ⌘F must also work once the page has focus, where #33 once lost it, so a tap puts it there.
        // A ⌘F pressed by the test can be lost; why, and why Escape comes first, is in
        // openFindBarWithCommandF.
        browser.app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        browser.app.webViews.firstMatch.tap()
        _ = browser.openFindBarWithCommandF()
        browser.assertFinds("Mango", count: "1 of 1")
    }

    func test_READING_5_1_findsInARenderedMarkdownPage() throws {
        let browser = try DocumentBrowser.files([
            "Notes.md": "# Notes\n\nLychee one.\n\n**Lychee** two, and *Lychee* three.\n\nMango.\n"
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Mango."), "the reader shows Notes.md")
        browser.chooseFind()
        browser.assertFinds("Lychee", count: "1 of 3")
    }

    func test_READING_5_1_findsInAnHTMLPage() throws {
        let browser = try DocumentBrowser.files([
            "Page.html": "<!doctype html><title>Page</title><p>Lychee one.</p><p><b>Lychee</b> two, and "
                + "<i>Lychee</i> three.</p><p>Mango.</p>\n"
        ])
        browser.launchOpening("Page.html")
        XCTAssertTrue(browser.readerShows("Mango."), "the reader shows Page.html")
        browser.chooseFind()
        browser.assertFinds("Lychee", count: "1 of 3")
    }

    func test_READING_8_1_runsThePageUnderTheFindBar() throws {
        try assertRunsUnderTheFindBar(Self.long(html: false), named: "Long.md")
    }

    func test_READING_8_1_runsAnHTMLPageUnderTheFindBar() throws {
        try assertRunsUnderTheFindBar(Self.long(html: true), named: "Long.html")
    }

    func test_READING_8_1_runsTheSourceUnderTheFindBar() throws {
        try assertRunsUnderTheFindBar(Self.long(html: false), named: "Long.md", source: true)
    }

    func test_READING_8_1_runsThePageUnderTheFindBarTurnedSideways() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        try assertRunsUnderTheFindBar(Self.long(html: false), named: "Long.md")
    }

    // MARK: Helpers

    private func openNotes() throws -> DocumentBrowser {
        let browser = try DocumentBrowser.files(["Notes.txt": "Lychee one\nLychee two\nMango\nLychee three"])
        browser.launchOpening("Notes.txt")
        XCTAssertTrue(browser.readerShows("Lychee one"))
        return browser
    }

    /// Sixty paragraphs, `Lychee 1.` to `Lychee 60.`, then `Mango, the last.` with `Mango` in bold,
    /// as Markdown or HTML. The bold markup shows in the source and not on the rendered page.
    private static func long(html: Bool) -> String {
        let paragraphs = (1...60).map { "Lychee \($0)." } + [html ? "<b>Mango</b>, the last." : "**Mango**, the last."]
        return html
            ? "<!doctype html><title>Long</title>\n" + paragraphs.map { "<p>\($0)</p>" }.joined(separator: "\n") + "\n"
            : paragraphs.joined(separator: "\n\n") + "\n"
    }

    /// Opens `contents` as `name`, or its source, finds `Mango` in its last paragraph, and checks that
    /// the page runs to the bottom of the window under the find bar and shows the match above it.
    private func assertRunsUnderTheFindBar(
        _ contents: String, named name: String, source: Bool = false, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let browser = try DocumentBrowser.files([name: contents])
        browser.launchOpening(name)
        XCTAssertTrue(browser.readerShows("Lychee 1."), "the reader shows \(name)", file: file, line: line)
        if source {
            let more = browser.app.buttons["More"].firstMatch
            XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu", file: file, line: line)
            more.tap()
            let view = browser.app.buttons["View Source"].firstMatch
            XCTAssertTrue(
                view.appears(within: 5), "the More menu offers View Source", file: file, line: line)
            view.tap()
            XCTAssertTrue(browser.readerShows("**Mango**"), "the source shows", file: file, line: line)
        }
        // The menu, not ⌘F: a ⌘F pressed by the test can be lost (openFindBarWithCommandF).
        browser.chooseFind(file: file, line: line)
        // Typing attaches XCUITest's hardware keyboard and detaches it when done, so the on-screen
        // keyboard is up from here on, whichever way the simulator started. The page runs under it
        // as under the find bar alone, which the owner sees with a hardware keyboard attached.
        browser.assertFinds("Mango", count: "1 of 1", file: file, line: line)
        let page = browser.app.webViews.firstMatch.frame
        let window = browser.app.windows.firstMatch.frame
        XCTAssertEqual(
            page.maxY, window.maxY, accuracy: 1,
            "the page runs under the find bar to the bottom of the window: \(page) in \(window)", file: file,
            line: line)
        let match = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Mango'")).firstMatch
        XCTAssertTrue(match.appears(within: 5), "the page holds the last paragraph", file: file, line: line)
        // The page scrolls to the match, and the bar goes up with the keyboard: only where they come to rest counts.
        let field = browser.app.system(.findField)
        let deadline = Date.now.addingTimeInterval(10)
        var last = (match.frame, field.frame)
        var now = last
        repeat {
            last = now
            Thread.sleep(forTimeInterval: 0.5)
            now = (match.frame, field.frame)
        } while now != last && Date.now < deadline
        let bar = field.frame
        XCTAssertLessThanOrEqual(
            match.frame.maxY, bar.minY, "the last match shows above the find bar: \(match.frame), find field \(bar)",
            file: file, line: line)
    }
}
