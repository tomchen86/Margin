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
        let starts = try textStarts(of: entries)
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
        let shallow = try textStarts(of: assertEntries(["Limes", "Lemons"], in: browser))
        XCTAssertEqual(
            shallow[0], starts[0], accuracy: 1.5,
            "Limes, the shallowest level here, is not indented, as Lychees was not: \(shallow), \(starts)")
        XCTAssertEqual(shallow[1] - starts[0], step, accuracy: 1.5, "Lemons is one step in: \(shallow), \(starts)")
    }

    func test_READING_9_2_listsTheHeadingsReadablyInDarkMode() throws {
        // Margin runs in dark mode by its Debug launch argument, not by the simulator's setting: a
        // running iOS 26.5 simulator can ignore a switch of its mode until it reboots (#155).
        let browser = try DocumentBrowser.files(
            ["Levels.md": "# Lychees\n\nLychee orchard.\n\n## Limes\n"], arguments: DocumentBrowser.darkMode)
        browser.launchOpening("Levels.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Levels.md")
        let page = browser.app.webViews.firstMatch
        let flag = DocumentBrowser.darkMode.joined(separator: " ")
        assertWithin10Seconds("the page is dark, as in dark mode (READING-4.1), when Margin launches with \(flag)") {
            (try? self.tones(of: page).background).map { $0 < 0.2 } ?? false
        }
        openContents(in: browser)
        let entries = assertEntries(["Lychees", "Limes"], in: browser)
        for entry in entries {
            let tones = try tones(of: entry)
            XCTAssertLessThan(tones.background, 0.2, "\(entry.label)'s row is dark: \(tones)")
            XCTAssertGreaterThan(tones.text, 0.7, "its text is light: \(tones)")
        }
    }

    func test_READING_9_2_growsTheListAtTheLargestTextSize() throws {
        let regular = try entryHeight()
        let largest = try entryHeight(
            arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertGreaterThan(
            largest, 1.5 * regular, "an entry grows from \(regular) to over half as tall again: \(largest)")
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

    func test_READING_10_2_closesAndPutsTheHeadingBelowTheToolbar() throws {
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

    func test_READING_10_2_goesToTheHeadingTappedOfTwoAlike() throws {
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

    func test_READING_10_2_scrollsToTheEndForAHeadingNearIt() throws {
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

    func test_READING_10_2_goBackSkipsTheHeadingGoneTo() throws {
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

    func test_READING_10_2_opensTheDetailsAroundAHeading() throws {
        let markdown = """
            # Orchard

            Lychee orchard.

            \(Self.filler)

            <details><summary>Outer</summary>

            <details><summary>Inner</summary>

            ## Lemons inside

            Lemon grove.

            </details>

            </details>

            <details><summary>Beside</summary>

            Longan grove.

            </details>

            \(Self.filler)

            """
        let browser = try DocumentBrowser.files(["Folded.md": markdown])
        browser.launchOpening("Folded.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Folded.md")
        XCTAssertFalse(paragraph("Lemon grove.", in: browser).exists, "the details are closed")
        openContents(in: browser)
        let inside = assertEntries(["Orchard", "Lemons inside"], in: browser)[1]
        inside.tap()
        assertClosed(inside, in: browser)
        XCTAssertTrue(
            paragraph("Lemon grove.", in: browser).waitForExistence(timeout: 10),
            "the details the heading is in, and the one around it, open")
        let heading = browser.app.webViews.staticTexts["Lemons inside"].firstMatch
        let toolbar = browser.app.navigationBars.firstMatch
        assertWithin10Seconds("Lemons inside is just below the toolbar: \(heading.frame), toolbar \(toolbar.frame)") {
            heading.exists && heading.frame.minY >= toolbar.frame.maxY - 1
                && heading.frame.minY <= toolbar.frame.maxY + 100
        }
        XCTAssertFalse(paragraph("Longan grove.", in: browser).exists, "the details beside them stays closed")
        XCTAssertFalse(goBack(in: browser).waitForExistence(timeout: 3), "no Go Back: no page was added")
    }

    // MARK: Closing the list

    func test_READING_16_1_closesTheSheetOnASwipeDown() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPad in full screen shows a popover")
        let browser = try openLongScrolledDown()
        let place = try XCTUnwrap(placeOnThePage(in: browser), "a paragraph shows on the page")
        openContents(in: browser)
        let entries = assertEntries(["Orchard", "Later"], in: browser)
        let title = assertOnlyATitle(above: entries, in: browser)
        // By the list's title, down to the bottom.
        let top = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: browser.app.frame.height / 2)))
        assertClosed(entries[0], in: browser)
        try assertStillAt(place, in: browser)
    }

    func test_READING_16_1_closesThePopoverOnATapOutside() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone shows a sheet")
        let browser = try openLongScrolledDown()
        let place = try XCTUnwrap(placeOnThePage(in: browser), "a paragraph shows on the page")
        openContents(in: browser)
        let entries = assertEntries(["Orchard", "Later"], in: browser)
        assertOnlyATitle(above: entries, in: browser)
        // The popover hangs from the button at the right, so the page's lower left is beside it.
        browser.app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)).tap()
        assertClosed(entries[0], in: browser)
        try assertStillAt(place, in: browser)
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

    func test_READING_11_1_offersNoContentsOnAnImageOrACantShowPage() throws {
        let browser = try DocumentBrowser.files([
            "Notes.md": Data(
                "# Lychees\n\nLychee orchard: [the photo](photo.png), [the archive](archive.zip)\n\n## Care\n".utf8),
            "photo.png": DocumentBrowser.photo(),
            "archive.zip": Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)),
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md")
        XCTAssertTrue(contents(in: browser).waitForExistence(timeout: 10), "Notes.md offers Contents")
        tapLink("the photo", in: browser)
        XCTAssertTrue(goBack(in: browser).waitForExistence(timeout: 10), "the reader shows the photo, with Go Back")
        assertNoContents(in: browser, "for an image")
        goBack(in: browser).tap()
        XCTAssertTrue(contents(in: browser).waitForExistence(timeout: 10), "Contents is back on Notes.md")
        tapLink("the archive", in: browser)
        XCTAssertTrue(browser.readerShows("Margin can’t show “archive.zip”."), "the reader can't show the archive")
        assertNoContents(in: browser, "on a page that says so")
    }

    func test_READING_11_1_offersNoContentsOnAnAudioOrVideoPage() throws {
        let browser = try DocumentBrowser.files([
            "Notes.md": Data(
                "# Lychees\n\nLychee orchard: [the birdsong](Birdsong.wav), [the clip](Clip.mp4)\n\n## Care\n".utf8),
            "Birdsong.wav": DocumentBrowser.audio(),
            "Clip.mp4": try DocumentBrowser.video(),
        ])
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Notes.md")
        XCTAssertTrue(contents(in: browser).waitForExistence(timeout: 10), "Notes.md offers Contents")
        // WebKit's player names its parts in the device's language, and shows its controls only
        // once the file has played, which it no longer does by itself (LINKS-14.1). So the audio
        // page is known by its title and by not being a message; the video page by the page's
        // `<video>`, square like the clip. An iPhone shows the `<video>` in the page at the clip's
        // 64 points; one that plays the clip at once in full screen over the reader, as before
        // LINKS-14.1, keeps it in the page behind that player. An iPad shows it scaled up.
        tapLink("the birdsong", in: browser)
        XCTAssertTrue(goBack(in: browser).waitForExistence(timeout: 30), "the reader leaves Notes.md, with Go Back")
        let title = browser.app.navigationBars.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Birdsong")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the title names Birdsong.wav")
        assertNoContents(in: browser, "for an audio file")
        XCTAssertFalse(
            browser.readerShows("Margin can’t", timeout: 3), "the reader shows Birdsong.wav, not a message about it")
        goBack(in: browser).tap()
        XCTAssertTrue(contents(in: browser).waitForExistence(timeout: 10), "Contents is back on Notes.md")
        tapLink("the clip", in: browser)
        let picture = NSPredicate { _, _ in browser.pageSquare(atLeast: 64) != nil }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: picture, object: nil)], timeout: 30), .completed,
            "the reader shows Clip.mp4 in WebKit's player, square like the clip and at least its 64 points")
        assertNoContents(in: browser, "for a video file")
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

    /// Opens Long.md, headed `Orchard` and, far down, `Later`, and scrolls the page down a little.
    private func openLongScrolledDown(file: StaticString = #filePath, line: UInt = #line) throws -> DocumentBrowser {
        let browser = try DocumentBrowser.files([
            "Long.md": "# Orchard\n\nLychee orchard.\n\n\(Self.filler)\n\n## Later\n\n\(Self.filler)\n"
        ])
        browser.launchOpening("Long.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Long.md", file: file, line: line)
        let page = browser.app.webViews.firstMatch
        page.swipeUp()
        let first = paragraph("Lychee orchard.", in: browser)
        XCTAssertLessThan(first.frame.maxY, page.frame.minY, "the page scrolled down", file: file, line: line)
        return browser
    }

    /// The first paragraph the page shows in its middle, and where it is, once the page is still.
    private func placeOnThePage(in browser: DocumentBrowser) -> (text: String, y: CGFloat)? {
        var last: (text: String, y: CGFloat)?
        for _ in 0..<20 {
            let place = (try? browser.app.webViews.firstMatch.snapshot()).flatMap { page in
                texts(in: page).first { $0.y > page.frame.minY + page.frame.height / 4 }
            }
            if let place, let last, place == last { return place }
            last = place
            Thread.sleep(forTimeInterval: 0.5)
        }
        return nil
    }

    /// The texts in a snapshot of the page, and where each is, from top to bottom.
    private func texts(in page: any XCUIElementSnapshot) -> [(text: String, y: CGFloat)] {
        var found: [(text: String, y: CGFloat)] = []
        var pending = [page]
        while let element = pending.popLast() {
            if element.elementType == .staticText { found.append((element.label, element.frame.minY)) }
            pending += element.children
        }
        return found.sorted { $0.y < $1.y }
    }

    /// Checks that the page is where it was when it showed `place`, and that no page was added.
    private func assertStillAt(
        _ place: (text: String, y: CGFloat), in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let now = try XCTUnwrap(placeOnThePage(in: browser), "the page still shows", file: file, line: line)
        XCTAssertEqual(now.text, place.text, "the page is where it was", file: file, line: line)
        XCTAssertEqual(now.y, place.y, accuracy: 1, "the page is where it was", file: file, line: line)
        XCTAssertFalse(goBack(in: browser).exists, "no Go Back: no page was added", file: file, line: line)
    }

    /// Checks that the table of contents, whose first entries are `entries`, shows its title above
    /// them and holds no button but them: every other button the owner could tap is outside it.
    /// Returns the title.
    @discardableResult
    private func assertOnlyATitle(
        above entries: [XCUIElement], in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let first = entries[0].frame
        // The toolbar's button of the same name is no text.
        let title = browser.app.staticTexts["Contents"].firstMatch
        XCTAssertTrue(
            title.exists && title.isHittable && title.frame.maxY <= first.minY && title.frame.maxY > first.minY - 80
                && title.frame.midX > first.minX && title.frame.midX < first.maxX,
            "the list has its title, Contents, above its entries", file: file, line: line)
        let own = entries.map(\.label)
        // The entry spans the list. Above it is room for a bar with the list's title.
        let area = CGRect(x: first.minX, y: first.minY - 80, width: first.width, height: browser.app.frame.height)
        let others = browser.app.buttons.allElementsBoundByIndex.filter {
            !own.contains($0.label) && $0.frame.intersects(area) && $0.isHittable
        }
        XCTAssertEqual(
            others.map(\.label).filter { $0 != "Sheet Grabber" }, [], "no button closes the table of contents",
            file: file, line: line)
        return title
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

    private func tapLink(
        _ text: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let link = browser.app.webViews.links[text].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30), "the page has the link \(text)", file: file, line: line)
        link.tap()
    }

    /// Opens a document headed `Lychees` in a new launch with `arguments`, and measures how tall its
    /// entry in the table of contents is.
    private func entryHeight(arguments: [String] = []) throws -> CGFloat {
        let browser = try DocumentBrowser.files(
            ["Notes.md": Data("# Lychees\n\nLychee orchard.\n\n## Limes\n".utf8)], arguments: arguments)
        defer { browser.app.terminate() }
        browser.launchOpening("Notes.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard."), "the reader shows Notes.md")
        openContents(in: browser)
        return assertEntries(["Lychees"], in: browser)[0].frame.height
    }

    /// The luminance, 0 black to 1 white, of `entry`'s background, the color most pixels of its
    /// picture have, and of its text, the pixel furthest from it.
    private func tones(of entry: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws
        -> (background: Double, text: Double)
    {
        let image = try XCTUnwrap(
            entry.screenshot().image.cgImage, "a picture of \(entry.label)", file: file, line: line)
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let luminances = stride(from: 0, to: pixels.count, by: 4).map { index in
            (0.2126 * Double(pixels[index]) + 0.7152 * Double(pixels[index + 1]) + 0.0722 * Double(pixels[index + 2]))
                / 255
        }
        var counts: [Int: Int] = [:]
        for luminance in luminances { counts[Int(luminance * 20), default: 0] += 1 }
        let background = (Double(counts.max { $0.value < $1.value }?.key ?? 0) + 0.5) / 20
        let text = luminances.max { abs($0 - background) < abs($1 - background) } ?? background
        return (background, text)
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

    /// Where each of `entries`' text starts on screen, in points from the window's left edge: the
    /// first column, in the middle half of the entry's height, where a pixel stands out from the
    /// entry's background. The middle half leaves out the lines between entries. The text, not the
    /// entry: a list's entry spans the row however far in its text starts.
    ///
    /// The background is the color most of those pixels have, wherever it is, so a translucent,
    /// tinted, or striped row is read as well as an opaque one (#110). Columns that stand out in
    /// every entry alike, from the same column to the same column, are something drawn at the edge
    /// of every row, not text, and are passed over; entries at different levels never start alike.
    private func textStarts(of entries: [XCUIElement], file: StaticString = #filePath, line: UInt = #line) throws
        -> [CGFloat]
    {
        let inks = try entries.map { try ink(of: $0, file: file, line: line) }
        let runs = inks.map { Self.runs(of: $0) }
        let shared = runs.allSatisfy { run in
            guard let first = run.first, let other = runs.first?.first else { return false }
            return abs(first.lowerBound - other.lowerBound) <= 1 && abs(first.upperBound - other.upperBound) <= 1
        }
        return zip(entries, zip(inks, runs)).map { entry, ink in
            let (columns, runs) = ink
            guard let start = (shared ? runs.dropFirst() : runs[...]).first?.lowerBound else {
                XCTFail("\(entry.label) shows no text", file: file, line: line)
                return .nan
            }
            return entry.frame.minX + CGFloat(start) * entry.frame.width / CGFloat(columns.count)
        }
    }

    /// For each column of `entry`'s picture, whether a pixel in the middle half of its rows stands out
    /// from the color most of those pixels have.
    private func ink(of entry: XCUIElement, file: StaticString, line: UInt) throws -> [Bool] {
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
        let rows = height / 4..<height * 3 / 4
        var counts: [[Int]: Int] = [:]
        for y in rows { for x in 0..<width { counts[pixel(x, y).map { $0 / 16 }, default: 0] += 1 } }
        let common = counts.max { $0.value < $1.value }?.key ?? [0, 0, 0]
        let background = common.map { $0 * 16 + 8 }
        return (0..<width).map { x in
            rows.contains { y in zip(pixel(x, y), background).contains { abs($0 - $1) > 64 } }
        }
    }

    /// The runs of columns that stand out, left to right.
    private static func runs(of ink: [Bool]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var start: Int?
        for (x, inked) in ink.enumerated() {
            if inked, start == nil { start = x }
            if !inked, let first = start {
                runs.append(first..<x)
                start = nil
            }
        }
        if let start { runs.append(start..<ink.count) }
        return runs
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
