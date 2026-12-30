import XCTest

/// docs/specs/view-in-margin/spec.md, through the share sheet of Margin's document browser and of
/// the Files app.
@MainActor
final class ViewInMarginUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Where it is offered

    func test_VIEW_1_1_isOfferedForEachKindOfDocument() throws {
        // YAML and XML are text but not plain text, so a rule has to name each of them.
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n", "Lychee.markdown": "# Lychee\n", "Page.html": "<p>Kumquat</p>\n",
            "Plain.txt": "Papaya\n", "Data.json": #"{"fruit": "Guava"}"#, "Config.yaml": "fruit: mango\n",
            "Feed.xml": #"<?xml version="1.0"?><feed><title>Durian</title></feed>"#,
        ])
        for name in ["Notes", "Lychee", "Page", "Plain", "Data", "Config", "Feed"] {
            browser.share(name)
            XCTAssertTrue(browser.offersViewInMargin(), "the share sheet offers View in Margin for \(name)")
            browser.closeShareSheet()
        }
    }

    func test_VIEW_1_1_isOfferedInFiles() throws {
        let files = try DocumentBrowser.filesApp(with: ["Notes.md": Data("# Notes\n".utf8)])
        files.shareSelected(["Notes"])
        XCTAssertTrue(files.offersViewInMargin(), "Files' share sheet offers View in Margin")
    }

    func test_VIEW_2_1_isNotOfferedForAnImageOrTOML() throws {
        let browser = try DocumentBrowser.launch(with: [
            "photo.png": DocumentBrowser.photo(), "Settings.toml": Data("fruit = \"lychee\"\n".utf8),
        ])
        for name in ["photo", "Settings"] {
            browser.share(name)
            XCTAssertFalse(browser.offersViewInMargin(), "no View in Margin for \(name)")
            browser.closeShareSheet()
        }
    }

    // MARK: The sheet

    func test_VIEW_4_1_showsMarkdownRendered() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Lychee Title\n\nSome *emphasis* here.\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee Title"), "the sheet shows the heading")
        XCTAssertTrue(sheet.shows("emphasis"), "and the paragraph")
        let markup = browser.app.webViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '#' OR label CONTAINS '*'"))
        XCTAssertEqual(markup.count, 0, "no # or * on the page: \(markup.allElementsBoundByIndex.map(\.label))")
    }

    func test_VIEW_4_1_showsHTMLAsWritten() throws {
        let html = """
            <!doctype html><title>Kumquats</title><p>Kumquat orchard</p>
            <script>document.body.append("Pom" + "elo")</script>
            """
        let browser = try DocumentBrowser.launch(with: ["Page.html": html])
        let sheet = browser.view("Page", titled: "Page")
        XCTAssertTrue(sheet.shows("Pomelo"), "the page's script runs")
        let kumquats = browser.app.navigationBars.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Kumquats'"))
        XCTAssertFalse(
            kumquats.firstMatch.appears(within: 1), "the title names the file, not the page's own <title>")
    }

    func test_VIEW_4_1_showsPlainTextAsWritten() throws {
        let text = "<b>bold</b> &amp; **stars**"
        // No line break at the end, which the page's text would keep.
        let browser = try DocumentBrowser.launch(with: ["Notes.txt": text])
        let sheet = browser.view("Notes", titled: "Notes")
        let exact = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
        XCTAssertTrue(exact.appears(within: 30), "the sheet shows \(text) as typed")
        XCTAssertTrue(sheet.toolbar.exists)
    }

    func test_VIEW_4_1_decodesBig5() throws {
        let big5 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue)))
        let contents = try XCTUnwrap("# 天氣\n\n今天很好\n".data(using: big5))
        let browser = try DocumentBrowser.launch(with: ["筆記.md": contents])
        let sheet = browser.view("筆記", titled: "筆記")
        XCTAssertTrue(sheet.shows("天氣"), "the sheet decodes the Big5 heading")
        XCTAssertTrue(sheet.shows("今天很好"), "and the paragraph")
    }

    func test_VIEW_6_1_doneReturnsToFilesAndLeavesTheFile() throws {
        let files = try DocumentBrowser.filesApp(with: ["Notes.md": Data("# Notes\n\nLychee orchard\n".utf8)])
        let before = try files.snapshot()
        files.shareSelected(["Notes"])
        let sheet = files.chooseViewInMargin(titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"), "the sheet shows the document")
        sheet.done()
        XCTAssertEqual(files.app.state, .runningForeground, "Files stays")
        XCTAssertTrue(files.cell("Notes").isHittable, "Files shows the folder again")
        XCTAssertEqual(try files.snapshot(), before, "the folder holds the same files, unchanged")
    }

    func test_VIEW_8_1_showsTheSourceAndSwitchesBack() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Lychee Title\n\nSome **bold** words.\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee Title"))
        let contents = sheet.button("Contents")
        XCTAssertTrue(contents.appears(within: 10), "with Contents for its heading")
        sheet.choose("View Source")
        XCTAssertTrue(sheet.shows("# Lychee Title"), "the source shows the heading as typed")
        XCTAssertTrue(sheet.shows("**bold**"), "and the bold text as typed")
        XCTAssertTrue(contents.disappears(within: 10), "with no Contents")
        sheet.choose("View Rendered")
        let gone = NSPredicate(format: "count == 0")
        let source = browser.app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS '**bold**'"))
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: source)], timeout: 30), .completed,
            "the rendered page is back")
        XCTAssertTrue(sheet.shows("Lychee Title"))
    }

    func test_VIEW_9_1_goesToAHeadingFromContents() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Lychees\n\n\(filler)\n\n## Limes\n\n\(filler)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Paragraph 1 of"))
        let contents = sheet.button("Contents")
        XCTAssertTrue(contents.appears(within: 10), "the sheet offers Contents")
        contents.tap()
        let lychees = browser.app.buttons["Lychees"].firstMatch
        let limes = browser.app.buttons["Limes"].firstMatch
        XCTAssertTrue(lychees.appears(within: 10), "the list shows Lychees")
        XCTAssertTrue(limes.exists, "and Limes")
        limes.tap()
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: lychees)], timeout: 10),
            .completed, "the list closes")
        assertBelowTheToolbar("Limes", of: sheet)
    }

    func test_VIEW_9_1_opensTheDetailsAroundAHeadingFromContents() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Lychees\n\n\(filler)\n\n<details><summary>More</summary>\n\n## Lemons inside\n\n"
                + "Lemon grove.\n\n</details>\n\n\(filler)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Paragraph 1 of"))
        let contents = sheet.button("Contents")
        XCTAssertTrue(contents.appears(within: 10), "the sheet offers Contents")
        contents.tap()
        let lemons = browser.app.buttons["Lemons inside"].firstMatch
        XCTAssertTrue(lemons.appears(within: 10), "the list shows Lemons inside")
        lemons.tap()
        XCTAssertTrue(lemons.disappears(within: 10), "the list closes")
        XCTAssertTrue(sheet.shows("Lemon grove.", timeout: 10), "the details the heading is in opens")
        assertBelowTheToolbar("Lemons inside", of: sheet)
    }

    func test_VIEW_9_1_offersNoContentsForPlainText() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.txt": "# Not a heading\n\nLychee orchard\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        XCTAssertFalse(sheet.button("Contents").appears(within: 1), "no Contents for plain text")
    }

    func test_VIEW_10_1_offersFindAndSourceButNoShare() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Notes\n\nLychee orchard\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        sheet.openMore()
        XCTAssertTrue(browser.app.buttons["View Source"].exists, "the More menu offers View Source")
        assertNothingLeavesTheSheet(in: browser)
    }

    func test_VIEW_10_1_offersOnlyFindForPlainText() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.txt": "Lychee orchard\n"])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"))
        sheet.openMore()
        XCTAssertFalse(browser.app.buttons["View Source"].exists, "no View Source for plain text")
        assertNothingLeavesTheSheet(in: browser)
    }

    // MARK: Copies

    func test_VIEW_16_2_removesItsCopyWhenTheOwnerTapsDone() throws {
        let name = "Mailed \(UUID().uuidString.prefix(8))"
        let contents = Data("# Mailed\n\nLychee orchard, \(name)\n".utf8)
        let browser = try DocumentBrowser.files(["\(name).md": contents])
        browser.launchSharingCopy(of: "\(name).md")
        let sheet = browser.chooseViewInMarginForTheCopy(titled: name)
        XCTAssertTrue(sheet.shows("Lychee orchard"), "the sheet shows the shared copy")
        let storage = try ExtensionStorage.find()
        XCTAssertFalse(storage.copies(of: contents).isEmpty, "while the sheet shows it, the extension keeps a copy")
        let others = try storage.filesItDidNotMake()
        sheet.done()
        XCTAssertTrue(storage.holdsNoCopy(of: contents), "once the sheet closes, no copy is left")
        for other in others {
            XCTAssertTrue(FileManager.default.fileExists(atPath: other.path), "\(other.lastPathComponent) stays")
        }
    }

    func test_VIEW_16_2_removesAnOldCopyAnEarlierRunLeft() throws {
        let first = "First \(UUID().uuidString.prefix(8))"
        let second = "Second \(UUID().uuidString.prefix(8))"
        let firstContents = Data("# First\n\nLychee orchard, \(first)\n".utf8)
        let browser = try DocumentBrowser.files([
            "\(first).md": firstContents, "\(second).md": Data("# Second\n\nMango orchard, \(second)\n".utf8),
        ])
        browser.launchSharingCopy(of: "\(first).md")
        XCTAssertTrue(
            browser.chooseViewInMarginForTheCopy(titled: first).shows("Lychee orchard"), "the sheet shows First")
        let storage = try ExtensionStorage.find()
        let kept = storage.copies(of: firstContents)
        XCTAssertFalse(kept.isEmpty, "the extension keeps a copy of First")
        let others = try storage.filesItDidNotMake()
        // The sheet ends without closing: Margin, behind it, quits. Should the extension remove its
        // copy then, the copy the earlier run left is planted where it was kept (#142). A day and an
        // hour pass, for the copy and for the files the extension did not make alike, so only the
        // copy may go.
        browser.app.terminate()
        try storage.plantAgain(kept, holding: firstContents)
        try storage.age(copiesOf: firstContents, byHours: 25)
        try storage.age(others, byHours: 25)

        browser.launchSharingCopy(of: "\(second).md")
        let sheet = browser.chooseViewInMarginForTheCopy(titled: second)
        XCTAssertTrue(sheet.shows("Mango orchard"), "the sheet shows Second")
        XCTAssertTrue(storage.holdsNoCopy(of: firstContents), "the old copy the earlier run left is gone")
        for other in others {
            XCTAssertTrue(FileManager.default.fileExists(atPath: other.path), "\(other.lastPathComponent) stays")
        }
        sheet.done()
    }

    func test_VIEW_16_2_keepsANewerCopyAnotherRunKept() throws {
        let first = "First \(UUID().uuidString.prefix(8))"
        let second = "Second \(UUID().uuidString.prefix(8))"
        let firstContents = Data("# First\n\nLychee orchard, \(first)\n".utf8)
        let secondContents = Data("# Second\n\nMango orchard, \(second)\n".utf8)
        let browser = try DocumentBrowser.files(["\(first).md": firstContents, "\(second).md": secondContents])
        browser.launchSharingCopy(of: "\(first).md")
        XCTAssertTrue(
            browser.chooseViewInMarginForTheCopy(titled: first).shows("Lychee orchard"), "the sheet shows First")
        let storage = try ExtensionStorage.find()
        defer { storage.removeCopies(of: firstContents) }
        let kept = storage.copies(of: firstContents)
        XCTAssertFalse(kept.isEmpty, "the extension keeps a copy of First")
        // The sheet ends without closing a moment before another starts, as another sheet that is
        // still open would look. Should the extension remove its copy as Margin quits, the copy is
        // planted where it was kept (#142).
        browser.app.terminate()
        try storage.plantAgain(kept, holding: firstContents)

        browser.launchSharingCopy(of: "\(second).md")
        let sheet = browser.chooseViewInMarginForTheCopy(titled: second)
        XCTAssertTrue(sheet.shows("Mango orchard"), "the sheet shows Second")
        XCTAssertFalse(storage.copies(of: firstContents).isEmpty, "the newer copy of First stays at the start")
        sheet.done()
        XCTAssertTrue(storage.holdsNoCopy(of: secondContents), "Done removes the copy of Second")
        XCTAssertFalse(storage.copies(of: firstContents).isEmpty, "and leaves the copy of First")
    }

    /// On iPad the sheet is a form sheet over the app, and a tap beside it closes it without Done.
    /// The extension removes its copy only on Done, so the copy stays until a run more than a day
    /// later removes it (#144). An iPhone's sheet has no such way to close: in #129's review, two
    /// fast drags down left it in place.
    func test_VIEW_16_2_leavesTheCopyWhenTheIPadSheetClosesBesideIt() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "on iPad only, where the sheet is a form sheet")
        let name = "Mailed \(UUID().uuidString.prefix(8))"
        let contents = Data("# Mailed\n\nLychee orchard, \(name)\n".utf8)
        let browser = try DocumentBrowser.files(["\(name).md": contents])
        browser.launchSharingCopy(of: "\(name).md")
        let sheet = browser.chooseViewInMarginForTheCopy(titled: name)
        XCTAssertTrue(sheet.shows("Lychee orchard"), "the sheet shows the shared copy")
        let storage = try ExtensionStorage.find()
        defer { storage.removeCopies(of: contents) }
        XCTAssertFalse(storage.copies(of: contents).isEmpty, "while the sheet shows it, the extension keeps a copy")
        let beside = CGVector(dx: 0.02, dy: 0.5)
        let window = browser.app.windows.firstMatch.frame
        XCTAssertGreaterThan(
            sheet.toolbar.frame.minX, window.minX + beside.dx * window.width + 10,
            "the sheet leaves room beside it, where the tap goes: \(sheet.toolbar.frame) in \(window)")
        browser.app.coordinate(withNormalizedOffset: beside).tap()
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: sheet.toolbar)], timeout: 10),
            .completed, "a tap beside the sheet closes it")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(storage.copies(of: contents).isEmpty, "the copy stays, for a later run to remove")
    }

    // MARK: What the sheet loads

    func test_VIEW_11_1_loadsNoImageBesideAMarkdownDocument() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": Data("# Notes\n\nLychee orchard\n\n![photo](photo.png)\n".utf8),
            "photo.png": DocumentBrowser.photo(),
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        XCTAssertTrue(sheet.shows("Lychee orchard"), "the sheet shows the document")
        XCTAssertFalse(browser.readerShowsImage("photo", timeout: 10), "but not the image beside it")
        XCTAssertFalse(browser.anyAccessOffer.exists, "and offers no folder access")
    }

    func test_VIEW_11_1_loadsNoImageBesideAnHTMLDocument() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Page.html": Data(#"<!doctype html><p>Kumquat orchard</p><img src="photo.png" alt="photo">"#.utf8),
            "photo.png": DocumentBrowser.photo(),
        ])
        let sheet = browser.view("Page", titled: "Page")
        XCTAssertTrue(sheet.shows("Kumquat orchard"), "the sheet shows the page")
        XCTAssertFalse(browser.readerShowsImage("photo", timeout: 10), "but not the image beside it")
        XCTAssertFalse(browser.anyAccessOffer.exists, "and offers no folder access")
    }

    func test_VIEW_11_1_runsNoScriptBesideAnHTMLDocument() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Page.html": #"<!doctype html><p>Kumquat orchard</p><script src="extra.js"></script>"#,
            "extra.js": #"document.body.append("Pom" + "elo")"#,
        ])
        let sheet = browser.view("Page", titled: "Page")
        XCTAssertTrue(sheet.shows("Kumquat orchard"), "the sheet shows the page")
        XCTAssertFalse(sheet.shows("Pomelo", timeout: 10), "but does not run the script beside it")
        XCTAssertFalse(browser.anyAccessOffer.exists, "and offers no folder access")
    }

    // MARK: Links

    func test_VIEW_12_2_scrollsToAHeadingOnThePage() throws {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard: [Jump to later](#later)\n\n\(filler)\n\n## Later\n\n\(filler)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        tapLink("Jump to later", in: browser)
        assertBelowTheToolbar("Later", of: sheet)
        // In the app such a link adds Go Back; the sheet has none (VIEW-10.1).
        XCTAssertFalse(browser.app.buttons["Go Back"].appears(within: 5), "and there is no Go Back")
    }

    func test_VIEW_12_2_staysOnThePageForALinkToAFileOrAFolder() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard: [Other](Other.md), [Photos](Photos/)\n",
            "Other.md": "# Other\n\nMango orchard\n", "Photos/List.md": "# List\n",
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        for (link, shown) in [("Other", "Mango orchard"), ("Photos", "can’t show")] {
            tapLink(link, in: browser)
            XCTAssertFalse(sheet.shows(shown, timeout: 5), "the sheet does not follow the link \(link)")
            XCTAssertTrue(sheet.shows("Lychee orchard", timeout: 1), "it still shows the document")
            XCTAssertTrue(sheet.toolbar.exists, "still titled Notes")
            XCTAssertFalse(browser.app.buttons["Go Back"].exists, "with no Go Back")
        }
    }

    /// A guard more than a check: `margin.invalid` never loads, and the simulator refuses to open it
    /// from the extension, so a sheet that tried to show the page in place, or to open the browser,
    /// would pass here too. A device with a network tells them apart.
    func test_VIEW_12_2_staysOnThePageForAWebLink() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": "# Notes\n\nLychee orchard: [Web](https://margin.invalid/page)\n"
        ])
        let sheet = browser.view("Notes", titled: "Notes")
        tapLink("Web", in: browser)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertFalse(safari.wait(for: .runningForeground, timeout: 5), "the browser does not open")
        XCTAssertEqual(browser.app.state, .runningForeground, "Margin's browser stays")
        XCTAssertTrue(sheet.shows("Lychee orchard", timeout: 1), "the sheet still shows the document")
        XCTAssertTrue(sheet.toolbar.exists, "still titled Notes")
    }

    func test_LINKS_19_1_opensNothingAndDoesNotAskInTheSheet() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Page.html": #"<!doctype html><p>Kumquat orchard</p><script>location = "sms:5551234"</script>"#
        ])
        let sheet = browser.view("Page", titled: "Page")
        XCTAssertTrue(sheet.shows("Kumquat orchard"), "the sheet shows the page")
        let messages = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        XCTAssertFalse(messages.wait(for: .runningForeground, timeout: 5), "Messages does not open")
        XCTAssertFalse(browser.app.alerts.firstMatch.exists, "no alert asks")
        XCTAssertTrue(sheet.shows("Kumquat orchard", timeout: 1), "the sheet still shows the page")
        XCTAssertTrue(sheet.toolbar.exists, "still titled Page")
    }

    // MARK: A closed sheet

    func test_VIEW_20_1_endsThePageOnDone() throws {
        let server = try PageServer()
        defer { server.stop() }
        try viewBusyPage(telling: server).done()
        DocumentBrowser.assertPageEnded(server)
    }

    /// After `Try Again` the sheet waits for the page to load, and this one never finishes.
    func test_VIEW_20_1_endsAPageStillLoadingAfterTryAgain() throws {
        let server = try PageServer()
        defer { server.stop() }
        server.holdPictureBack()
        let page = Data(DocumentBrowser.busyPage(telling: server, showing: [server.picture]).utf8)
        let browser = try DocumentBrowser.files(["Page.html": page])
        browser.launchSharingCopy(of: "Page.html")
        XCTAssertTrue(browser.revealViewInMargin(), "the share sheet offers View in Margin")
        // Margin, the app that shares it, reads the file when it is asked for it, and can't for now.
        let file = browser.folder.appending(path: "Page.html")
        try FileManager.default.removeItem(at: file)
        browser.viewInMarginAction.tap()
        let sheet = MarginSheet(app: browser.app, title: nil)
        XCTAssertTrue(sheet.shows("Margin can’t open this file."), "the sheet gets no file")
        try page.write(to: file)
        browser.tryAgain.tap()
        XCTAssertTrue(sheet.shows("Kumquat orchard"), "Try Again shows Page.html")
        XCTAssertTrue(server.hears("/picture", within: 10, since: .distantPast), "which waits for its picture")
        XCTAssertTrue(server.hears("/nothing/silent", within: 10), "while its script tells the server that it runs")
        sheet.done()
        DocumentBrowser.assertPageEnded(server)
    }

    /// The extension hears that it goes to the background both when the owner goes to the Home Screen and when iOS closes
    /// the sheet, so that is no sign that it closes.
    func test_VIEW_20_1_keepsThePageWhileTheOwnerIsOnTheHomeScreen() throws {
        let server = try PageServer()
        defer { server.stop() }
        let app = try viewBusyPage(telling: server).app
        let before = app.timeOfLoading.label
        app.visitTheHomeScreen()
        XCTAssertTrue(app.timeOfLoading.appears(within: 30), "back in Margin, the sheet shows the page")
        app.assertNotLoadedAnew(before)
        // Not whether its sound plays on, which is up to iOS.
        XCTAssertTrue(server.hears("/running", within: 10), "and its script goes on")
    }

    func test_VIEW_20_1_endsThePageWhenTheIPadSheetClosesBesideIt() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "on iPad only, where the sheet is a form sheet")
        let server = try PageServer()
        defer { server.stop() }
        let sheet = try viewBusyPage(telling: server)
        // Beside it, as test_VIEW_16_2_leavesTheCopyWhenTheIPadSheetClosesBesideIt checks.
        sheet.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        XCTAssertTrue(sheet.toolbar.disappears(within: 10), "a tap beside the sheet closes it")
        DocumentBrowser.assertPageEnded(server)
    }

    /// Views a page whose script tells `server` four times a second that it runs, and plays its sound.
    private func viewBusyPage(telling server: PageServer) throws -> MarginSheet {
        let browser = try DocumentBrowser.files(["Page.html": DocumentBrowser.busyPage(telling: server)])
        browser.launchSharingCopy(of: "Page.html")
        let sheet = browser.chooseViewInMarginForTheCopy(titled: "Page")
        XCTAssertTrue(sheet.shows("Kumquat orchard"), "the sheet shows Page.html")
        XCTAssertTrue(server.hears("/nothing/silent", within: 10), "its script tells the server that it runs")
        browser.app.webViews.buttons["Play"].firstMatch.tap()
        XCTAssertTrue(server.hears("/nothing/playing", within: 10), "its sound plays")
        return sheet
    }

    // MARK: A file gone

    func test_VIEW_13_2_saysWhenTheFileIsGone() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Notes\n\nLychee orchard\n"])
        browser.share("Notes")
        XCTAssertTrue(browser.offersViewInMargin(), "the share sheet offers View in Margin")
        try FileManager.default.removeItem(at: browser.folder.appending(path: "Notes.md"))
        let sheet = browser.chooseViewInMargin(titled: "Notes")
        XCTAssertTrue(sheet.shows("Margin can’t find “Notes.md”."), "the sheet says the file is gone")
        sheet.done()
    }

    // MARK: A file that can't be read

    func test_VIEW_17_1_VIEW_18_1_saysWhenNoFileComesAndAsksForItAgain() throws {
        let name = "Mailed \(UUID().uuidString.prefix(8))"
        let contents = Data("# Mailed\n\nLychee orchard, \(name)\n".utf8)
        let browser = try DocumentBrowser.files(["\(name).md": contents])
        browser.launchSharingCopy(of: "\(name).md")
        XCTAssertTrue(browser.revealViewInMargin(), "the share sheet offers View in Margin")
        // Margin, the app that shares it, reads the file when it is asked for it, and can't any more.
        let file = browser.folder.appending(path: "\(name).md")
        try FileManager.default.removeItem(at: file)
        browser.viewInMarginAction.tap()
        let untitled = MarginSheet(app: browser.app, title: nil)
        XCTAssertTrue(untitled.toolbar.appears(within: 30), "the sheet opens, with Done")
        // iOS's own words for a missing file, not the share sheet's, which name a type to load.
        let reason = CocoaError(.fileReadNoSuchFile, userInfo: [NSFilePathErrorKey: file.path]).localizedDescription
        assertCantOpenThisFile(because: reason, in: untitled)
        XCTAssertEqual(
            untitled.toolbar.staticTexts.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }, [],
            "the sheet has no title")
        untitled.openMore()
        XCTAssertFalse(browser.app.buttons["View Source"].exists, "the More menu offers no View Source")
        // A tap beside the menu closes it, below Try Again and above a keyboard iOS may show with the menu.
        browser.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(browser.app.buttons["Find"].firstMatch.disappears(within: 5), "the menu closes")

        browser.tryAgain.tap()
        Thread.sleep(forTimeInterval: 3)
        assertCantOpenThisFile(because: reason, in: untitled)

        // Back, but the app that shares it may not read it: iOS's own words again, as Margin isn't the
        // one refused.
        try contents.write(to: file)
        try browser.lock("\(name).md")
        browser.tryAgain.tap()
        Thread.sleep(forTimeInterval: 3)
        let refused = CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: file.path]).localizedDescription
        assertCantOpenThisFile(because: refused, in: untitled)

        try browser.unlock("\(name).md")
        browser.tryAgain.tap()
        let sheet = MarginSheet(app: browser.app, title: name)
        XCTAssertTrue(sheet.shows("Lychee orchard"), "Try Again asks for the file again, which comes now")
        XCTAssertTrue(sheet.toolbar.appears(within: 10), "and the sheet is titled \(name)")
        XCTAssertFalse(sheet.shows("can’t open", timeout: 1), "in place of the message")
        sheet.done()
        XCTAssertTrue(try ExtensionStorage.find().holdsNoCopy(of: contents), "and Done leaves no copy (VIEW-16.2)")
    }

    func test_VIEW_19_1_saysWhyTheFileCantBeReadAndTriesAgain() throws {
        let browser = try DocumentBrowser.launch(with: ["Notes.md": "# Notes\n\nLychee orchard\n"])
        browser.share("Notes")
        XCTAssertTrue(browser.offersViewInMargin(), "the share sheet offers View in Margin")
        try browser.lock("Notes.md")
        let sheet = browser.chooseViewInMargin(titled: "Notes")
        browser.assertCantOpen("Notes.md", because: DocumentBrowser.noPermission)
        try browser.unlock("Notes.md")
        browser.tryAgain.tap()
        XCTAssertTrue(sheet.shows("Lychee orchard"), "Try Again shows the file, which can be read now")
        XCTAssertFalse(sheet.shows("can’t open", timeout: 1), "in place of the message")
        XCTAssertTrue(sheet.button("Contents").appears(within: 10), "with its Contents")
        sheet.done()
    }

    /// Checks that `sheet` reads `Margin can’t open this file.`, then `reason` and nothing else, and
    /// offers `Try Again`.
    private func assertCantOpenThisFile(
        because reason: String, in sheet: MarginSheet, file: StaticString = #filePath, line: UInt = #line
    ) {
        let message = "Margin can’t open this file."
        XCTAssertTrue(sheet.shows(message), "the sheet says it can't open the file", file: file, line: line)
        let tryAgain = sheet.app.buttons["Try Again"].firstMatch
        XCTAssertTrue(tryAgain.appears(within: 5), "and offers Try Again", file: file, line: line)
        XCTAssertTrue(sheet.shows(reason), "the sheet shows \(reason)", file: file, line: line)
        let others = sheet.app.webViews.staticTexts.allElementsBoundByIndex.map(\.label)
            .filter { !$0.isEmpty && $0 != message && $0 != "Try Again" }
        XCTAssertEqual(others, [reason], "and says why", file: file, line: line)
    }

    // MARK: Helpers

    private func tapLink(
        _ text: String, in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        let link = browser.app.webViews.links[text].firstMatch
        XCTAssertTrue(link.appears(within: 30), "the page has the link \(text)", file: file, line: line)
        link.tap()
    }

    /// Checks, in the open `More` menu, that the sheet offers no Share, no `Go Back`, and no folder
    /// access.
    private func assertNothingLeavesTheSheet(
        in browser: DocumentBrowser, file: StaticString = #filePath, line: UInt = #line
    ) {
        // Not the document browser's Shared tab, behind the sheet.
        let share = browser.app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Share' AND NOT label BEGINSWITH 'Shared'")
        ).firstMatch
        XCTAssertFalse(share.exists, "no Share", file: file, line: line)
        XCTAssertFalse(browser.app.buttons["Go Back"].exists, "no Go Back", file: file, line: line)
        XCTAssertFalse(browser.anyAccessOffer.exists, "no folder access", file: file, line: line)
    }

    private func assertBelowTheToolbar(
        _ heading: String, of sheet: MarginSheet, file: StaticString = #filePath, line: UInt = #line
    ) {
        let element = sheet.app.webViews.staticTexts[heading].firstMatch
        XCTAssertTrue(element.appears(within: 30), "the page shows \(heading)", file: file, line: line)
        // Polled, not waited for with an expectation: reading the frames of the sheet's elements,
        // which another process draws, fails when a waiter interrupts it.
        let toolbar = sheet.toolbar
        var placed = false
        let deadline = Date.now.addingTimeInterval(10)
        repeat {
            let top = element.frame.minY
            let bottom = toolbar.frame.maxY
            placed = top >= bottom - 1 && top <= bottom + 100
            if !placed { Thread.sleep(forTimeInterval: 0.5) }
        } while !placed && Date.now < deadline
        XCTAssertTrue(
            placed, "\(heading) is just below the sheet's toolbar: \(element.frame), toolbar \(toolbar.frame)",
            file: file, line: line)
    }
}
