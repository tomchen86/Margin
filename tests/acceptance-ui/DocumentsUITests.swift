import XCTest

/// docs/specs/documents/spec.md, through the app's interface.
@MainActor
final class DocumentsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func test_DOCUMENTS_1_2_opensEveryMarkdownExtension() throws {
        try opensEach([
            "Apricot.md": "Apricot orchard",
            "Banana.markdown": "Banana orchard",
            "Cherry.mdown": "Cherry orchard",
            "Damson.mkd": "Damson orchard",
            "Elder.mkdn": "Elder orchard",
            "README.MD": "Capital orchard",
        ])
    }

    func test_DOCUMENTS_1_2_opensHTML() throws {
        try opensEach([
            "Fig.html": "<!doctype html><title>Fig</title><p>Fig orchard</p>",
            "Grape.htm": "<!doctype html><title>Grape</title><p>Grape orchard</p>",
        ])
    }

    func test_DOCUMENTS_1_2_opensXHTMLAsAnHTMLPage() throws {
        // The script spells the word in two halves, so only a page that runs it shows the word whole.
        let xhtml = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE html>
            <html xmlns="http://www.w3.org/1999/xhtml"><head><title>Page</title></head>
            <body><p>Kumquat<br>orchard</p>
            <script>document.body.append("Pom" + "elo")</script></body></html>
            """
        let browser = try DocumentBrowser.files(["Page.xhtml": xhtml])
        browser.launchOpening("Page.xhtml")
        XCTAssertTrue(browser.readerShows("Pomelo"), "the page runs its script, as an HTML page does")
        XCTAssertTrue(browser.readerShows("Kumquat"), "the page shows its text")
        XCTAssertTrue(browser.readerShows("orchard"), "the page shows the text after the unclosed <br>")
        XCTAssertFalse(browser.readerShows("<p>", timeout: 2), "the page shows none of its markup")
    }

    func test_DOCUMENTS_1_2_theDocumentBrowserOffersMarkdownAndHTML() throws {
        try assertTheBrowserOffers(
            [
                "Apricot.md": "Apricot orchard", "Banana.markdown": "Banana orchard", "Cherry.mdown": "Cherry orchard",
                "Damson.mkd": "Damson orchard", "Notes.mkdn": "Elder orchard", "README.MD": "Capital orchard",
                "Fig.html": "<!doctype html><p>Fig orchard</p>", "Grape.htm": "<!doctype html><p>Grape orchard</p>",
                "Page.xhtml": "<!doctype html><p>Kumquat orchard</p>",
            ], opening: "Notes", showing: "Elder orchard")
    }

    func test_DOCUMENTS_1_2_theDocumentBrowserOffersTextJSONYAMLAndXML() throws {
        try assertTheBrowserOffers(
            [
                "Kiwi.txt": "Kiwi orchard", "Lemon.swift": "let lemon = 1", "Mango.log": "12:00 Mango orchard",
                "Nectarine.json": #"{"fruit": "Nectarine"}"#, "Orange.yaml": "fruit: Orange",
                "Peach.yml": "fruit: Peach",
                "Quince.xml": #"<?xml version="1.0"?><fruit>Quince</fruit>"#,
                "Tangerine.svg": #"<svg xmlns="http://www.w3.org/2000/svg"><text>Tangerine</text></svg>"#,
                "Map.geojson": #"{"type": "Feature", "properties": {"name": "Ugli orchard"}}"#,
            ], opening: "Map", showing: "Ugli orchard")
    }

    func test_DOCUMENTS_1_2_opensPlainTextSourceCodeAndLogs() throws {
        try opensEach([
            "Kiwi.txt": "Kiwi orchard",
            "Lemon.swift": "let lemon = \"Lemon orchard\"",
            "Mango.log": "12:00 Mango orchard",
        ])
    }

    func test_DOCUMENTS_1_2_opensJSONYAMLXMLAndFormatsBuiltOnThem() throws {
        try opensEach([
            "Nectarine.json": #"{"fruit": "Nectarine orchard"}"#,
            "Orange.yaml": "fruit: Orange orchard",
            "Peach.yml": "fruit: Peach orchard",
            "Quince.xml": #"<?xml version="1.0"?><fruit>Quince orchard</fruit>"#,
            "Tangerine.svg": #"<svg xmlns="http://www.w3.org/2000/svg"><text>Tangerine orchard</text></svg>"#,
            "Ugli.geojson": #"{"type": "Feature", "properties": {"name": "Ugli orchard"}}"#,
        ])
    }

    func test_DOCUMENTS_2_1_leavesOtherFilesClosed() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Settings.toml": #"fruit = "Raspberry orchard""#,
            "Setup.ini": "[fruit]\nname = Strawberry orchard",
            "Letter.rtf": #"{\rtf1\ansi Vanilla orchard}"#,
        ])
        for name in ["Settings", "Setup", "Letter"] {
            let cell = browser.cell(name)
            XCTAssertTrue(cell.appears(within: 30))
            XCTAssertFalse(cell.isEnabled, "the browser shows \(name) as unavailable")
        }
        browser.cell("Settings").tap()
        XCTAssertFalse(browser.readerShows("orchard", timeout: 3), "no reader opens")
        XCTAssertTrue(browser.cell("Setup").exists, "the document browser stays")
    }

    func test_DOCUMENTS_4_1_writesNothingToTheFolder() throws {
        let browser = try DocumentBrowser.launch(with: [
            "Notes.md": Data("# Notes\n\nOlive orchard\n".utf8),
            "Other.txt": Data("Papaya orchard\n".utf8),
            "images/photo.png": Data(base64Encoded: Self.onePixelPNG)!,
        ])
        let before = try browser.snapshot()
        XCTAssertEqual(before.count, 4, "two files, a folder, and the image in it")
        browser.open("Notes")
        XCTAssertTrue(browser.readerShows("Olive orchard"))
        browser.closeToTheBrowser()
        browser.open("Other")
        XCTAssertTrue(browser.readerShows("Papaya orchard"))
        browser.closeToTheBrowser()
        XCTAssertTrue(browser.cell("Notes").appears(within: 30), "back in the document browser")
        XCTAssertEqual(try browser.snapshot(), before, "same files, contents, and modification dates")
    }

    func test_DOCUMENTS_5_1_titleOffersNoFileActions() throws {
        let browser = try DocumentBrowser.files(["Notes.txt": "Quince orchard"])
        browser.launchOpening("Notes.txt")
        XCTAssertTrue(browser.readerShows("Quince orchard"))
        let title = browser.app.navigationBars.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Notes'")).firstMatch
        XCTAssertTrue(title.appears(within: 5), "the title names the file")
        title.tap()
        let fileAction = browser.app.descendants(matching: .any)
            .matching(NSPredicate(format: "label IN %@", ["Rename", "Move", "Duplicate"])).firstMatch
        XCTAssertFalse(
            fileAction.appears(within: 3),
            "the title offers no Rename, Move, or Duplicate, but shows \(fileAction.label)")
    }

    // MARK: Documents that can't be read

    func test_DOCUMENTS_12_1_DOCUMENTS_15_1_saysWhyADocumentCantBeReadAndTriesAgain() throws {
        // The document browser opens no file that can't be read, so the reader opens this one first and
        // reads it again when it switches to the source and back.
        let browser = try DocumentBrowser.files(["Locked.md": "# Locked\n\nLychee orchard\n"])
        browser.launchOpening("Locked.md")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Locked.md")
        let contents = browser.app.buttons["Contents"].firstMatch
        XCTAssertTrue(contents.appears(within: 10), "with Contents for its heading")
        browser.choose("View Source")
        XCTAssertTrue(browser.readerShows("# Locked"), "then its source")
        XCTAssertTrue(contents.disappears(within: 10), "which has none")
        try browser.lock("Locked.md")
        browser.choose("View Rendered")
        browser.assertCantOpen("Locked.md", because: DocumentBrowser.noPermission)
        XCTAssertTrue(
            browser.app.navigationBars.staticTexts["Locked"].firstMatch.exists, "under the document's title")
        XCTAssertFalse(
            browser.anyAccessOffer.appears(within: 3), "and offers no folder access, which would not help")

        browser.tryAgain.tap()
        Thread.sleep(forTimeInterval: 3)
        browser.assertCantOpen("Locked.md", because: DocumentBrowser.noPermission)

        try browser.unlock("Locked.md")
        browser.tryAgain.tap()
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "Try Again shows the document, which can be read now")
        XCTAssertFalse(browser.readerShows("can’t open", timeout: 1), "in place of the message")
        XCTAssertFalse(browser.readerShows("# Locked", timeout: 1), "rendered, as the owner chose")
        XCTAssertTrue(contents.appears(within: 10), "with Contents for its heading")
        XCTAssertFalse(browser.app.buttons["Go Back"].exists, "and no Go Back to the message")
        browser.app.buttons["More"].firstMatch.tap()
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertTrue(share.appears(within: 5), "with Share")
        let source = browser.app.buttons["View Source"].firstMatch
        XCTAssertTrue(source.exists, "and View Source")

        try browser.lock("Locked.md")
        source.tap()
        browser.assertCantOpen("Locked.md", because: DocumentBrowser.noPermission)
        try browser.unlock("Locked.md")
        browser.tryAgain.tap()
        XCTAssertTrue(browser.readerShows("# Locked"), "Try Again shows the source, which the owner chose this time")

        try browser.lock("Locked.md")
        browser.choose("View Rendered")
        browser.assertCantOpen("Locked.md", because: DocumentBrowser.noPermission)
        try FileManager.default.removeItem(at: browser.folder.appending(path: "Locked.md"))
        browser.tryAgain.tap()
        XCTAssertTrue(browser.readerShows("Margin can’t find “Locked.md”."), "Try Again says the document is gone now")
        XCTAssertFalse(browser.tryAgain.exists, "with nothing left to try")
    }

    // MARK: A closed document

    func test_DOCUMENTS_17_1_endsThePageAtOnce() throws {
        let server = try PageServer()
        defer { server.stop() }
        let browser = try DocumentBrowser.files([
            "Page.html": DocumentBrowser.busyPage(telling: server), "note.txt": "before",
        ])
        browser.launchOpening("Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        XCTAssertTrue(server.hears("/before/silent", within: 10), "its script reads note.txt and tells the server")
        browser.app.webViews.buttons["Play"].firstMatch.tap()
        XCTAssertTrue(server.hears("/before/playing", within: 10), "its sound plays")
        try closeAndAssertPageEnded(server, reading: "note.txt", in: browser)
    }

    /// Once the owner has chosen a folder, the app loads the page again and waits for it, and this one never finishes.
    func test_DOCUMENTS_17_1_endsAPageStillLoadingInAFolderJustGranted() throws {
        let server = try PageServer()
        defer { server.stop() }
        let page = DocumentBrowser.busyPage(
            telling: server, showing: ["../Shared/photo.png", server.picture], canReload: true)
        let browser = try DocumentBrowser.files(
            [
                "Trips/Notes/Page.html": Data(page.utf8), "Trips/Notes/note.txt": Data("before".utf8),
                "Trips/Shared/photo.png": DocumentBrowser.photo(),
            ],
            arguments: DocumentBrowser.deviceSandbox)
        browser.launchOpening("Trips/Notes/Page.html")
        XCTAssertTrue(browser.readerShows("Kumquat orchard"), "the reader shows Page.html")
        XCTAssertTrue(browser.accessOffer.appears(within: 30), "the page offers access")
        server.holdPictureBack()
        browser.accessOffer.tap()
        browser.tapInAlert("Choose Folder")
        browser.goInPicker(to: "Trips", listing: "Shared")
        let chosen = Date.now
        browser.chooseFolderInPicker()
        XCTAssertTrue(server.hears("/picture", within: 20, since: chosen), "the page loads again, with its picture")
        XCTAssertTrue(server.hears("/before/silent", within: 10), "its script reads note.txt, in the folder granted")
        try closeAndAssertPageEnded(server, reading: "Trips/Notes/note.txt", in: browser)
    }

    func test_DOCUMENTS_17_1_keepsThePageUnderTheHomeScreenAndTheShareSheet() throws {
        let server = try PageServer()
        defer { server.stop() }
        let browser = try DocumentBrowser.files([
            "Page.html": DocumentBrowser.busyPage(telling: server), "note.txt": "before",
        ])
        browser.launchOpening("Page.html")
        let loaded = browser.app.timeOfLoading
        XCTAssertTrue(loaded.appears(within: 30), "the reader shows Page.html")
        let before = loaded.label
        browser.app.visitTheHomeScreen()
        XCTAssertTrue(loaded.appears(within: 30), "back in Margin, the reader shows the page")

        browser.app.buttons["More"].firstMatch.tap()
        let share = browser.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Share'")).firstMatch
        XCTAssertTrue(share.appears(within: 5), "the More menu offers Share")
        share.tap()
        browser.assertShareSheetOpens()
        browser.closeShareSheet()
        XCTAssertTrue(loaded.appears(within: 10), "with the share sheet closed, the reader shows the page")
        browser.app.assertNotLoadedAnew(before)
        XCTAssertTrue(server.hears("/before/silent", within: 10), "and its script goes on")
    }

    // MARK: The document browser's arrow

    func test_DOCUMENTS_19_1_leadsBackAtFullHeight() throws {
        try skipOnIPad()
        let browser = try DocumentBrowser.launch(with: ["Trips/Notes/Trip.md": "# Trip\n\nLychee orchard\n"])
        XCTAssertTrue(browser.cell("Trips").appears(within: 30), "the browser lists Trips")
        browser.pullUp()
        for _ in 1...3 {
            browser.cell("Trips").tap()
            XCTAssertTrue(browser.cell("Notes").appears(within: 10), "Trips opens and lists Notes")
            XCTAssertTrue(browser.cell("Trips").disappears(within: 5), "in place of the folder before")
            browser.tapBackArrow()
            XCTAssertTrue(browser.cell("Trips").appears(within: 5), "one tap on the arrow leads back")
            XCTAssertTrue(browser.cell("Notes").disappears(within: 5), "in place of Trips")
        }
    }

    func test_DOCUMENTS_19_1_leadsBackOnceADocumentHasClosed() throws {
        try skipOnIPad()
        let browser = try DocumentBrowser.launch(with: ["Trips/Notes/Trip.md": "# Trip\n\nLychee orchard\n"])
        XCTAssertTrue(browser.cell("Trips").appears(within: 30), "the browser lists Trips")
        browser.pullUp()
        browser.cell("Trips").tap()
        XCTAssertTrue(browser.cell("Notes").appears(within: 10), "Trips opens and lists Notes")
        XCTAssertTrue(browser.cell("Trips").disappears(within: 5), "in place of the folder before")
        browser.cell("Notes").tap()
        browser.open("Trip")
        XCTAssertTrue(browser.readerShows("Lychee orchard"), "the reader shows Trip.md")
        browser.closeToTheBrowser()
        browser.tapBackArrow()
        XCTAssertTrue(browser.cell("Notes").appears(within: 5), "one tap on the arrow leads back to Trips")
    }

    /// Goes back to the document browser, changes the file at `path`, which the page has read, and checks that the page
    /// tells `server` nothing more, and never what the file says now.
    private func closeAndAssertPageEnded(
        _ server: PageServer, reading path: String, in browser: DocumentBrowser, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        browser.close(file: file, line: line)
        XCTAssertTrue(
            browser.app.webViews.firstMatch.disappears(within: 10), "the document closes", file: file,
            line: line)
        try Data("after".utf8).write(to: browser.folder.appending(path: path))
        continueAfterFailure = true
        DocumentBrowser.assertPageEnded(server, file: file, line: line)
        XCTAssertFalse(
            server.paths().contains { $0.hasPrefix("/after") }, "the server never hears what note.txt says now",
            file: file, line: line)
    }

    /// The arrow has to lead back on an iPad too, where the browser can be pulled up as well. But there the browser lists
    /// On My iPad in a sidebar, where ``DocumentBrowser/launch(with:arguments:file:line:)`` doesn't look for the test's
    /// folder, and the arrow has another name, `DOC.navBarButton.backInHistory`.
    private func skipOnIPad() throws {
        try XCTSkipIf(
            UIDevice.current.userInterfaceIdiom == .pad,
            "an iPad's document browser is laid out differently: check its arrow by hand (DOCUMENTS-20.1)")
    }

    /// Shows `files` in the document browser itself, not through `-OpenDocument`, and checks that it
    /// offers every one of them, then taps the one whose name starts with `name` and checks that the
    /// reader shows `text`.
    private func assertTheBrowserOffers(
        _ files: [String: String], opening name: String, showing text: String, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let browser = try DocumentBrowser.launch(with: files)
        for path in files.keys.sorted() {
            let cell = browser.cell(String(path.prefix { $0 != "." }))
            XCTAssertTrue(cell.appears(within: 30), "the browser lists \(path)", file: file, line: line)
            XCTAssertTrue(cell.isEnabled, "the browser offers \(path)", file: file, line: line)
        }
        browser.open(name, file: file, line: line)
        XCTAssertTrue(browser.readerShows(text), "tapping \(name) opens it in the reader", file: file, line: line)
    }

    /// Opens each file from one folder and checks that the reader shows its words.
    private func opensEach(_ files: [String: String], file: StaticString = #filePath, line: UInt = #line) throws {
        let browser = try DocumentBrowser.files(files)
        let sorted = files.sorted(by: { $0.key < $1.key })
        browser.launchOpening(sorted.map(\.key))
        for (name, contents) in sorted {
            let word = try XCTUnwrap(contents.firstMatch(of: /[A-Z][a-z]+ orchard/)).output
            XCTAssertTrue(browser.readerShows(String(word)), "the reader shows \(name)", file: file, line: line)
            browser.close(file: file, line: line)
        }
    }

    private static let onePixelPNG =
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
}
