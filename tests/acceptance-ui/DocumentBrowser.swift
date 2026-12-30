import XCTest

/// Margin's document browser, driven the way the owner uses it.
///
/// Test files go into a new folder of their own in "On My iPhone". On the simulator that folder is
/// a directory the test runner can write to and read back, so a test can also check that Margin
/// left the files alone.
@MainActor
struct DocumentBrowser {
    let app: XCUIApplication
    /// The test's folder, as the test runner sees it.
    let folder: URL

    /// Puts `files` (path in the folder → contents) into a new folder in On My iPhone, launches the
    /// app in English with `arguments` added, and shows that folder in the document browser.
    static func launch(
        with files: [String: Data], arguments: [String] = [], file: StaticString = #filePath, line: UInt = #line
    ) throws -> DocumentBrowser {
        let browser = try Self.files(files, arguments: arguments)
        browser.app.launch()
        try browser.showFolder(named: browser.folder.lastPathComponent, file: file, line: line)
        return browser
    }

    static func launch(with files: [String: String], file: StaticString = #filePath, line: UInt = #line) throws
        -> DocumentBrowser
    {
        try launch(with: files.mapValues { Data($0.utf8) }, file: file, line: line)
    }

    /// Puts `files` (path in the folder → contents) into a new folder in On My iPhone, as
    /// ``launch(with:arguments:file:line:)`` does, without launching the app: ``launchOpening(_:)``
    /// launches it, in English with `arguments` added, with one of the files open.
    static func files(_ files: [String: Data], arguments: [String] = []) throws -> DocumentBrowser {
        try Self.files(files, in: try onMyIPhone(), arguments: arguments)
    }

    static func files(_ files: [String: String], arguments: [String] = []) throws -> DocumentBrowser {
        try Self.files(files.mapValues { Data($0.utf8) }, arguments: arguments)
    }

    /// Puts `files` into a new folder in the test runner's own Documents folder, as ``files(_:arguments:)`` puts them
    /// into one in On My iPhone. The runner is an app of its own, so to Margin this is another app's folder.
    static func filesInAnotherAppsFolder(_ files: [String: Data], arguments: [String] = []) throws -> DocumentBrowser {
        try Self.files(files, in: .documentsDirectory, arguments: arguments)
    }

    private static func files(_ files: [String: Data], in storage: URL, arguments: [String]) throws -> DocumentBrowser {
        _ = keyboardIsDetached
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        // Earlier runs leave their folders behind on a reused simulator.
        for old in try FileManager.default.contentsOfDirectory(at: storage, includingPropertiesForKeys: nil)
        where old.lastPathComponent.hasPrefix(folderPrefix) {
            try? FileManager.default.removeItem(at: old)
        }
        let folder = storage.appending(path: folderPrefix + UUID().uuidString.prefix(8), directoryHint: .isDirectory)
        for (path, contents) in files {
            let url = folder.appending(path: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: url)
        }
        return DocumentBrowser(app: app, folder: folder)
    }

    /// Asked for the first time in a run, before the app launches, presses Escape on the Home Screen, where it does
    /// nothing. A new simulator tells iOS that a hardware keyboard is attached, until XCUITest presses a key: it
    /// attaches a keyboard of its own for that and detaches it afterwards. While one is attached, iOS brings up its
    /// on-screen keyboard with an open menu, such as `More`, over the lower part of the page. So what a test saw
    /// depended on whether a test before it had pressed a key, and so on how CI deals the tests out.
    private static let keyboardIsDetached: Bool = {
        XCUIApplication(bundleIdentifier: "com.apple.springboard").typeKey(
            XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        return true
    }()

    /// Launch arguments that run the app in dark mode, whatever mode the simulator is in: every
    /// window of the app takes the dark interface style, from the first one on. A running simulator
    /// can ignore a change of its own mode (`XCUIDevice.appearance`) until it reboots, so tests use
    /// these instead (#155). The flag works only in Debug builds (`#if DEBUG`); a Release build
    /// ignores it.
    static let darkMode = ["-Appearance", "dark"]

    /// Launches the app, closing it first if it runs, with the file at the first of `paths` in the
    /// test's folder open in the reader; each time the test closes a document, the next one opens.
    /// The app hands each file to the document browser's delegate, as the browser does when the
    /// owner taps it (`-OpenDocument`, Debug builds only), so the test does not walk the browser,
    /// which takes a minute on a slow runner. For tests whose requirement is not about opening from
    /// the document browser; those that are use ``launch(with:arguments:file:line:)`` and
    /// ``open(_:file:line:)``.
    func launchOpening(_ paths: String...) {
        launchOpening(paths)
    }

    func launchOpening(_ paths: [String]) {
        if app.state != .notRunning { app.terminate() }
        var arguments = app.launchArguments
        while let flag = arguments.firstIndex(of: "-OpenDocument") { arguments.removeSubrange(flag...flag + 1) }
        app.launchArguments = arguments + paths.flatMap { ["-OpenDocument", folder.appending(path: $0).path] }
        app.launch()
    }

    /// The browser's cell for the file or folder whose name starts with `name`.
    func cell(_ name: String) -> XCUIElement {
        app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@", name)).firstMatch
    }

    /// Taps the file whose name starts with `name`.
    ///
    /// XCUITest waits for Margin to be idle before a tap, but not for the system document browser,
    /// which runs in a process of its own. On a slow runner the browser can drop a tap that arrives
    /// before it handles taps. So while the browser still offers the file and the reader shows
    /// nothing, the file is tapped again: up to three taps, about 10 s apart. A tap counts as taken,
    /// and is not repeated, once the browser stops offering the file or the document's navigation
    /// bar appears, so a document that is slow to show is not asked for twice (#46).
    func open(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let cell = cell(name)
        XCTAssertTrue(cell.appears(within: 30), "the browser lists \(name)", file: file, line: line)
        // The reader's Back button is no sign the file opened: it sits behind the launch card
        // while the browser shows.
        let readerText = app.webViews.staticTexts.firstMatch
        // A tap that registers adds a navigation bar named after the document within a second,
        // though the document can take much longer to show. Bars of documents opened before can
        // stay behind the browser, so only a new one counts.
        let bars = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH %@", name))
        for tap in 1...3 {
            let barsBefore = bars.count
            cell.tap()
            guard tap < 3 else { return }
            let deadline = Date.now.addingTimeInterval(10)
            repeat {
                // The cell goes as the document opens. Asked just then whether it is hittable, it could fail the test.
                if !cell.exists || bars.count > barsBefore || (readerText.exists && readerText.isHittable) {
                    return
                }
                Thread.sleep(forTimeInterval: 0.5)
            } while Date.now < deadline
        }
    }

    /// Whether the reader shows `text` within `timeout` seconds. The default allows for a slow CI
    /// runner, where the system document browser can take more than 10 s to open a file.
    func readerShows(_ text: String, timeout: TimeInterval = 30) -> Bool {
        app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            .appears(within: timeout)
    }

    /// Closes the document and goes back to the browser.
    func close(file: StaticString = #filePath, line: UInt = #line) {
        let back = app.navigationBars.buttons["Back"].firstMatch
        XCTAssertTrue(back.appears(within: 5), "the reader has a Back button", file: file, line: line)
        back.tap()
    }

    /// Closes the document, and returns once the document browser takes taps. iOS's own animation of the closing takes
    /// every tap until it is over, which nothing on the screen says: DOCUMENTS-20.1 allows it 2 s from the tap on `Back`.
    func closeToTheBrowser(file: StaticString = #filePath, line: UInt = #line) {
        close(file: file, line: line)
        let closed = Date.now
        XCTAssertTrue(app.webViews.firstMatch.disappears(within: 10), "the document closes", file: file, line: line)
        Thread.sleep(until: closed.addingTimeInterval(2))
    }

    /// Chooses `item` in the toolbar's `More` menu.
    func choose(_ item: String, file: StaticString = #filePath, line: UInt = #line) {
        let more = app.buttons["More"].firstMatch
        XCTAssertTrue(more.appears(within: 10), "the toolbar has a More menu", file: file, line: line)
        more.tap()
        let button = app.buttons[item].firstMatch
        XCTAssertTrue(button.appears(within: 5), "the More menu offers \(item)", file: file, line: line)
        button.tap()
    }

    /// Every file and folder in the test's folder, with its contents and modification date.
    func snapshot() throws -> [String: Entry] {
        var entries: [String: Entry] = [:]
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
        let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys)
        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: Set(keys))
            let contents = values.isDirectory == true ? nil : try Data(contentsOf: url)
            let path = String(url.path.dropFirst(folder.path.count))
            entries[path] = Entry(contents: contents, modified: values.contentModificationDate)
        }
        return entries
    }

    struct Entry: Equatable {
        let contents: Data?
        let modified: Date?
    }

    private static let folderPrefix = "Margin Acceptance "

    /// The directory behind "On My iPhone" on the simulator the tests run on.
    private static func onMyIPhone() throws -> URL {
        // The runner's home is <device>/data/Containers/Data/Application/<id>.
        let containers = URL(filePath: NSHomeDirectory()).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let groups = containers.appending(path: "Shared/AppGroup", directoryHint: .isDirectory)
        let owner = "group.com.apple.FileProvider.LocalStorage"
        guard let group = SystemContainers.container(of: owner, in: groups) else {
            throw CocoaError(
                .fileNoSuchFile,
                userInfo: [
                    NSFilePathErrorKey: groups.path,
                    NSLocalizedDescriptionKey: SystemContainers.missing(owner, in: groups),
                ])
        }
        return group.appending(path: "File Provider Storage", directoryHint: .isDirectory)
    }

    /// Closes the app and opens it again with the same launch arguments, back in the test's folder.
    func relaunch(file: StaticString = #filePath, line: UInt = #line) throws {
        app.terminate()
        app.launch()
        try showFolder(named: folder.lastPathComponent, file: file, line: line)
    }

    /// Goes to Browse, up to its list of locations, then On My iPhone, then the folder `name`.
    func showFolder(named name: String, file: StaticString, line: UInt) throws {
        let browse = app.buttons["Browse"].firstMatch
        XCTAssertTrue(browse.appears(within: 30), "the document browser shows", file: file, line: line)
        browse.tap()
        let onMyIPhone = app.staticTexts["On My iPhone"].firstMatch
        for _ in 0..<6 where !onMyIPhone.isHittable {
            guard backArrow.appears(within: 2) else { break }
            // The arrow is named after the folder it leads to, so the next one has another name.
            let arrow = app.buttons.matching(
                NSPredicate(
                    format: "identifier == %@ AND label == %@", SystemID.browserBackButton.rawValue, backArrow.label)
            ).firstMatch
            arrow.tap()
            _ = arrow.disappears(within: 5)
        }
        XCTAssertTrue(onMyIPhone.appears(within: 5), "the browser lists On My iPhone", file: file, line: line)
        // Its cell in the list of locations: once the browser is in that folder, its title reads the same.
        enter(app.cells.containing(.staticText, identifier: "On My iPhone").firstMatch)
        let folder = cell(name)
        XCTAssertTrue(folder.appears(within: 30), "On My iPhone lists \(name)", file: file, line: line)
        enter(folder)
    }

    /// Taps `folder`, a location or a folder the document browser lists, and returns once that list is gone. The browser
    /// can drop a tap, as ``open(_:file:line:)`` says, so it taps up to three times.
    private func enter(_ folder: XCUIElement) {
        for _ in 1...3 where folder.exists {
            folder.tap()
            if folder.disappears(within: 10) { return }
        }
    }

    /// The arrow at the top left of the document browser that leads back to the folder before, or to the list of
    /// locations. The reader's own Back button, which has the same identifier, is there behind the browser too.
    var backArrow: XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier == %@ AND label != 'Back'", SystemID.browserBackButton.rawValue)
        ).firstMatch
    }

    /// Taps the middle of ``backArrow`` once, whatever lies there: XCUITest's own tap could look for a spot of the arrow
    /// that nothing covers.
    func tapBackArrow(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(backArrow.appears(within: 10), "the browser has an arrow back", file: file, line: line)
        let arrow = backArrow.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: arrow.midX, dy: arrow.midY)).tap()
    }

    /// Pulls the document browser up by its top edge to its full height, as the owner does. It opens as a sheet below
    /// the app's name. A press on the title in its bar, below that edge, opens a menu on a slow machine instead.
    func pullUp(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(backArrow.appears(within: 10), "the browser has an arrow back", file: file, line: line)
        let edge = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: app.frame.midX, dy: backArrow.frame.minY - 12))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        // The arrow can be gone while the browser moves. Asked for its frame then, it would fail the test (#128).
        let bottom = { (try? backArrow.snapshot().frame.maxY) ?? .infinity }
        let deadline = Date.now.addingTimeInterval(30)
        while bottom() > 150, Date.now < deadline { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertLessThan(bottom(), 150, "the browser is at its full height", file: file, line: line)
    }
}
