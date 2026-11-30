import XCTest

/// docs/specs/reading/spec.md, the table of contents, through the app's interface.
///
/// The list's entries are buttons, as VoiceOver reads them. No file is named like one of its
/// headings, since the title names the file.
@MainActor
final class TableOfContentsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: The list

    func test_READING_9_2_listsEveryLevelInOrderAndIndentsByLevel() throws {
        // Every heading starts with L, so each text's ink starts as far into its first letter.
        let browser = try DocumentBrowser.files([
            "Levels.md":
                "# Lychees\n\nLychee orchard.\n\n## Limes\n\n### Lemons\n\n## Loquats\n\n#### Longans\n",
            "Shallow.md": "## Limes\n\nLime grove.\n\n### Lemons\n",
        ])
        browser.launchOpening("Levels.md", "Shallow.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Levels.md")
        openContents(in: browser)
        let entries = assertEntries(["Lychees", "Limes", "Lemons", "Loquats", "Longans"], in: browser)
        let starts = try entries.map { try textStart(of: $0) }
        let step = starts[1] - starts[0]
        XCTAssertGreaterThan(step, 8, "Limes is a step in from Lychees: its text starts at \(starts)")
        XCTAssertEqual(starts[2] - starts[0], 2 * step, accuracy: 1.5, "Lemons is two steps in: \(starts)")
        XCTAssertEqual(starts[3], starts[1], accuracy: 1.5, "Loquats is in line with Limes: \(starts)")
        XCTAssertEqual(
            starts[4] - starts[0], 3 * step, accuracy: 1.5,
            "Longans, at level 4, is three steps in, although no level 3 comes between: \(starts)")
        entries[0].tap()
        assertClosed(entries[0], in: browser)

        browser.close()
        XCTAssertTrue(browser.readerShows("Lime grove."), "the reader shows Shallow.md")
        openContents(in: browser)
        let shallow = try assertEntries(["Limes", "Lemons"], in: browser).map { try textStart(of: $0) }
        XCTAssertEqual(
            shallow[0], starts[0], accuracy: 1.5,
            "Limes, the shallowest level here, is not indented, as Lychees was not: \(shallow), \(starts)")
        XCTAssertEqual(shallow[1] - starts[0], step, accuracy: 1.5, "Lemons is one step in: \(shallow), \(starts)")
    }

    func test_READING_9_2_listsEachHeadingByItsText() throws {
        let markdown = """
            Lychee orchard.

            ## Use `code` here

            ## Hello *world*

            ## Energy $E=mc^2$

            ## 中文標題

            <h2>Raw heading</h2>

            > ### Quoted

            ```sh
            # not a heading
            ```

            """
        let browser = try DocumentBrowser.files(["Texts.md": markdown])
        browser.launchOpening("Texts.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Texts.md")
        openContents(in: browser)
        assertEntries(
            ["Use code here", "Hello world", "Energy E=mc^2", "中文標題", "Raw heading", "Quoted"], in: browser)
        XCTAssertFalse(entry("not a heading", in: browser).exists, "a line in a code block is not a heading")
        XCTAssertFalse(entry("# not a heading", in: browser).exists, "a line in a code block is not a heading")
    }

    func test_READING_9_2_listsTheHeadingsThePageShowsOrCanShow() throws {
        let markdown = """
            Lychee orchard.

            ## Limes

            <details><summary>More limes</summary>

            ## Lemons inside

            </details>

            <h2 hidden>Loquats hidden</h2>

            <h2 style="display: none">Longans styled away</h2>

            ##

            ## ![leaf](leaf.png)

            ## Footnoted[^1]

            [^1]: A lychee note.

            """
        let browser = try DocumentBrowser.files(["Which.md": markdown])
        browser.launchOpening("Which.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Which.md")
        openContents(in: browser)
        let entries = assertEntries(["Limes", "Lemons inside", "Footnoted"], in: browser)
        for text in ["Loquats hidden", "Longans styled away", "Footnoted1", "Footnoted 1"] {
            XCTAssertFalse(entry(text, in: browser).exists, "the list leaves out \(text)")
        }
        let list = browser.app.collectionViews.containing(NSPredicate(format: "label == 'Limes'")).firstMatch
        XCTAssertEqual(
            list.cells.count, entries.count, "the list has no entry for the empty or the image-only heading either")
    }

    func test_READING_9_2_listsTheHeadingsOfThePageShown() throws {
        let browser = try openNotesLinkingToOther()
        openContents(in: browser)
        let notes = assertEntries(["Lychees", "Lychee care"], in: browser)
        notes[0].tap()
        assertClosed(notes[0], in: browser)
        let link = browser.app.webViews.links["the other one"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Notes.md links to Other.md")
        link.tap()
        XCTAssertTrue(browser.readerShows("Mango orchard."), "the reader shows Other.md")
        openContents(in: browser)
        assertEntries(["Mangoes", "Mango care"], in: browser)
        XCTAssertFalse(entry("Lychees", in: browser).exists, "none of Notes.md's headings")
        XCTAssertFalse(entry("Lychee care", in: browser).exists, "none of Notes.md's headings")
    }

    // MARK: VoiceOver

    func test_READING_13_1_tellsVoiceOverEachEntrysHeadingLevel() throws {
        let browser = try DocumentBrowser.files([
            "Levels.md": "# Lychees\n\nLychee orchard.\n\n## Limes\n\n### Lemons\n\n#### Longans\n"
        ])
        browser.launchOpening("Levels.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Levels.md")
        openContents(in: browser)
        let entries = assertEntries(["Lychees", "Limes", "Lemons", "Longans"], in: browser)
        XCTAssertEqual(
            entries.map { $0.value as? String },
            ["Heading level 1", "Heading level 2", "Heading level 3", "Heading level 4"],
            "each entry's accessibility value names its level, and its label is the heading's text")
    }

    // MARK: Going to a heading

    func test_READING_10_1_closesAndPutsTheHeadingBelowTheToolbar() throws {
        let browser = try DocumentBrowser.files([
            "Long.md": "# Orchard\n\nLychee orchard.\n\n\(Self.filler)\n\n## Later\n\n\(Self.filler)\n"
        ])
        browser.launchOpening("Long.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Long.md")
        openContents(in: browser)
        let later = assertEntries(["Orchard", "Later"], in: browser)[1]
        later.tap()
        assertClosed(later, in: browser)
        let heading = browser.app.webViews.staticTexts["Later"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10), "the page shows Later")
        let toolbar = browser.app.navigationBars.firstMatch
        assertWithin10Seconds("Later is just below the toolbar: \(heading.frame), toolbar \(toolbar.frame)") {
            heading.frame.minY >= toolbar.frame.maxY - 1 && heading.frame.minY <= toolbar.frame.maxY + 100
        }
        XCTAssertFalse(goBack(in: browser).waitForExistence(timeout: 3), "no Go Back: no page was added")
    }

    func test_READING_10_1_goesToTheHeadingTappedOfTwoAlike() throws {
        let markdown = """
            # Journal

            Lychee orchard.

            ## Notes

            First notes, on lychees.

            \(Self.filler)

            ## Notes

            Second notes, on mangoes.

            \(Self.filler)

            """
        let browser = try DocumentBrowser.files(["Diary.md": markdown])
        browser.launchOpening("Diary.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Diary.md")
        openContents(in: browser)
        assertEntries(["Journal", "Notes"], in: browser)
        let entries = browser.app.buttons.matching(NSPredicate(format: "label == 'Notes'"))
        assertWithin10Seconds("the list has two entries Notes, not \(entries.count)") { entries.count == 2 }
        let second = entries.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }!
        second.tap()
        assertClosed(second, in: browser)
        let headings = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label == 'Notes'"))
        let firstNotes = paragraph("First notes, on lychees.", in: browser)
        let secondNotes = paragraph("Second notes, on mangoes.", in: browser)
        let toolbar = browser.app.navigationBars.firstMatch
        assertWithin10Seconds(
            "the second Notes is just below the toolbar \(toolbar.frame), with its paragraph \(secondNotes.frame) "
                + "and the first's \(firstNotes.frame) above"
        ) {
            let top = toolbar.frame.maxY
            let placed = headings.allElementsBoundByIndex.contains {
                $0.frame.minY >= top - 1 && $0.frame.minY <= top + 100
            }
            return placed && secondNotes.frame.minY > top && secondNotes.frame.minY <= top + 200
                && firstNotes.frame.maxY < top
        }
    }

    func test_READING_10_1_scrollsToTheEndForAHeadingNearIt() throws {
        let browser = try DocumentBrowser.files([
            "Long.md": "# Orchard\n\nLychee orchard.\n\n\(Self.filler)\n\n## End\n\nThe last line of the page.\n"
        ])
        browser.launchOpening("Long.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Long.md")
        openContents(in: browser)
        let end = assertEntries(["Orchard", "End"], in: browser)[1]
        end.tap()
        assertClosed(end, in: browser)
        let heading = browser.app.webViews.staticTexts["End"].firstMatch
        let last = paragraph("The last line of the page.", in: browser)
        let first = paragraph("Paragraph 1 of filler.", in: browser)
        let toolbar = browser.app.navigationBars.firstMatch
        let window = browser.app.windows.firstMatch
        assertWithin10Seconds(
            "End \(heading.frame) and the last line \(last.frame) are in view, between the toolbar "
                + "\(toolbar.frame) and the window's bottom \(window.frame.maxY), the filler's start "
                + "\(first.frame) above"
        ) {
            heading.exists && heading.frame.minY >= toolbar.frame.maxY - 1 && last.frame.maxY <= window.frame.maxY
                && first.frame.maxY < toolbar.frame.maxY
        }
    }

    func test_READING_10_1_goBackSkipsTheHeadingGoneTo() throws {
        let browser = try openNotesLinkingToOther()
        let link = browser.app.webViews.links["the other one"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Notes.md links to Other.md")
        link.tap()
        XCTAssertTrue(browser.readerShows("Mango orchard."), "the reader shows Other.md")
        openContents(in: browser)
        let care = assertEntries(["Mangoes", "Mango care"], in: browser)[1]
        care.tap()
        assertClosed(care, in: browser)
        let back = goBack(in: browser)
        XCTAssertTrue(back.waitForExistence(timeout: 10), "Go Back, to Notes.md")
        back.tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Go Back returns to Notes.md, not to Other.md's top")
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: back)], timeout: 10), .completed,
            "no Go Back on the first page")
        openContents(in: browser)
        assertEntries(["Lychees", "Lychee care"], in: browser)
    }

    // MARK: No table of contents

    func test_READING_11_1_offersNoContentsWithoutHeadings() throws {
        let browser = try DocumentBrowser.files([
            "Plain.md": "Lychee orchard: [nothing](missing.md)\n\nMango grove.\n"
        ])
        browser.launchOpening("Plain.md")
        XCTAssertTrue(browser.readerShows("Mango grove."), "the reader shows Plain.md")
        assertNoContents(in: browser, "for a Markdown document without headings")
        let link = browser.app.webViews.links["nothing"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Plain.md links to missing.md")
        link.tap()
        XCTAssertTrue(browser.readerShows("Margin can’t find “missing.md”."), "the reader says the file is missing")
        assertNoContents(in: browser, "on a message")
    }

    func test_READING_11_1_offersNoContentsForHTMLOrText() throws {
        let browser = try DocumentBrowser.files([
            "Page.html": "<!doctype html><title>Kumquats</title><h1>Kumquat</h1><p>Kumquat orchard</p>"
                + "<h2>Pomelo</h2><p>Pomelo grove</p>\n",
            "Notes.txt": "# Heading\nLychee orchard\n## Another\n",
        ])
        browser.launchOpening("Page.html", "Notes.txt")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        assertNoContents(in: browser, "for an HTML document, even with headings")
        browser.close()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.txt")
        assertNoContents(in: browser, "for a document shown as its text")
    }

    func test_READING_11_1_offersNoContentsForTheSource() throws {
        let browser = try DocumentBrowser.files(["Notes.md": "# Lychees\n\nLychee **orchard**.\n\n## Lychee care\n"])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee"), "the reader shows Notes.md")
        let contents = contents(in: browser)
        XCTAssertTrue(contents.waitForExistence(timeout: 10), "the toolbar offers Contents on the rendered page")
        choose("View Source", in: browser)
        XCTAssertTrue(browser.readerShows("Lychee **orchard**."), "the source shows")
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: contents)], timeout: 10),
            .completed, "no Contents while the source shows")
        choose("View Rendered", in: browser)
        XCTAssertTrue(contents.waitForExistence(timeout: 10), "Contents is back with the rendered page")
    }

    // MARK: Helpers

    private static let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")

    /// Opens Notes.md, headed `Lychees` and `Lychee care`, which links to Other.md, headed `Mangoes`
    /// and `Mango care`.
    private func openNotesLinkingToOther(file: StaticString = #filePath, line: UInt = #line) throws
        -> DocumentBrowser
    {
        let browser = try DocumentBrowser.files([
            "Notes.md": "# Lychees\n\nLychee orchard: [the other one](Other.md)\n\n## Lychee care\n\nWater well.\n",
            "Other.md": "# Mangoes\n\nMango orchard.\n\n## Mango care\n\nPrune lightly.\n",
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md", file: file, line: line)
        return browser
    }

    private func contents(in browser: DocumentBrowser) -> XCUIElement {
        browser.app.buttons["Contents"].firstMatch
    }

    private func goBack(in browser: DocumentBrowser) -> XCUIElement {
        browser.app.buttons["Go Back"].firstMatch
    }

    /// The table of contents' entry that reads exactly `text`.
    private func entry(_ text: String, in browser: DocumentBrowser) -> XCUIElement {
        browser.app.buttons.matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    private func paragraph(_ text: String, in browser: DocumentBrowser) -> XCUIElement {
        browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Taps `Contents` in the toolbar.
    private func openContents(in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line) {
        let contents = contents(in: browser)
        XCTAssertTrue(contents.waitForExistence(timeout: 10), "the toolbar offers Contents", file: file, line: line)
        contents.tap()
    }

    /// Checks that the table of contents lists `texts`, each exactly, from top to bottom, and returns
    /// their entries in that order.
    @discardableResult
    private func assertEntries(
        _ texts: [String], in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) -> [XCUIElement] {
        let entries = texts.map { entry($0, in: browser) }
        for (text, entry) in zip(texts, entries) {
            XCTAssertTrue(
                entry.waitForExistence(timeout: 5), "the table of contents lists \(text)", file: file, line: line)
        }
        for index in entries.indices.dropFirst() {
            XCTAssertLessThan(
                entries[index - 1].frame.minY, entries[index].frame.minY,
                "\(texts[index - 1]) comes before \(texts[index])", file: file, line: line)
        }
        return entries
    }

    /// Where `entry`'s text starts on screen, in points from the window's left edge: the first column,
    /// in the middle half of the entry's height, where a pixel stands out from the entry's background
    /// at its left edge. The middle half leaves out the lines between entries. The text, not the
    /// entry: a list's entry spans the row however far in its text starts.
    private func textStart(of entry: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws
        -> CGFloat
    {
        let image = try XCTUnwrap(
            entry.screenshot().image.cgImage, "a picture of \(entry.label)", file: file, line: line)
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(drawn, "the picture of \(entry.label) is read", file: file, line: line)
        func pixel(_ x: Int, _ y: Int) -> [Int] {
            let index = (y * width + x) * 4
            return (0..<3).map { Int(pixels[index + $0]) }
        }
        let background = pixel(2, height / 2)
        let rows = height / 4..<height * 3 / 4
        for x in 0..<width
        where rows.contains(where: { y in zip(pixel(x, y), background).contains { abs($0 - $1) > 64 } }) {
            return entry.frame.minX + CGFloat(x) * entry.frame.width / CGFloat(width)
        }
        XCTFail("\(entry.label) shows no text", file: file, line: line)
        return .nan
    }

    /// Checks that the table of contents closed: `entry` is gone within 10 s.
    private func assertClosed(
        _ entry: XCUIElement, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: entry)], timeout: 10), .completed,
            "the table of contents closes", file: file, line: line)
    }

    /// Checks that the toolbar shows no `Contents` within 5 s of the page showing.
    private func assertNoContents(
        in browser: DocumentBrowser, _ when: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertFalse(
            contents(in: browser).waitForExistence(timeout: 5), "no Contents \(when)", file: file, line: line)
    }

    private func assertWithin10Seconds(
        _ message: @autoclosure () -> String, file: StaticString = #filePath, line: UInt = #line,
        _ condition: @escaping () -> Bool
    ) {
        let met = NSPredicate { _, _ in condition() }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: met, object: nil)], timeout: 10), .completed,
            message(), file: file, line: line)
    }

    /// Chooses `item` in the toolbar's More menu.
    private func choose(_ item: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line)
    {
        let more = browser.app.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let button = browser.app.buttons[item].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the More menu offers \(item)", file: file, line: line)
        button.tap()
    }
}
