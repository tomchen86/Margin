import XCTest

/// A file shared as a copy, as Mail and Messages share an attachment, and what the `View in Margin`
/// extension keeps of it.
extension DocumentBrowser {
    /// Launches Margin with `-ShareCopy <path>`, so that it opens the system share sheet for the file
    /// at `path` in the test's folder, handed over as a copy rather than in place, as Mail and
    /// Messages hand over an attachment. Debug builds only (`#if DEBUG`), like `-OpenDocument`.
    func launchSharingCopy(of path: String, file: StaticString = #filePath, line: UInt = #line) {
        if app.state != .notRunning { app.terminate() }
        var arguments = app.launchArguments
        while let flag = arguments.firstIndex(of: "-ShareCopy") { arguments.removeSubrange(flag...flag + 1) }
        app.launchArguments = arguments + ["-ShareCopy", folder.appending(path: path).path]
        app.launch()
        assertShareSheetOpens(file: file, line: line)
    }

    /// Chooses `View in Margin` in the share sheet ``launchSharingCopy(of:file:line:)`` opened, and
    /// returns the sheet once it opens, titled `title`. This share sheet runs in a process of its
    /// own, in the simulator's language rather than the test's, so it waits for the row of actions,
    /// not for `Copy` as ``offersViewInMargin(file:line:)`` does, and finds `View in Margin` in the
    /// row or behind View More (``revealViewInMargin(file:line:)``, #145).
    func chooseViewInMarginForTheCopy(titled title: String, file: StaticString = #filePath, line: UInt = #line)
        -> MarginSheet
    {
        XCTAssertTrue(
            revealViewInMargin(file: file, line: line), "the share sheet offers View in Margin", file: file,
            line: line)
        viewInMarginAction.tap()
        let sheet = MarginSheet(app: app, title: title)
        XCTAssertTrue(
            sheet.toolbar.waitForExistence(timeout: 30), "the sheet opens, titled \(title), with Done", file: file,
            line: line)
        return sheet
    }
}

/// The `View in Margin` extension's own storage on the simulator, which the test runner can read and
/// write: the data container iOS made for the extension, found by its bundle identifier.
struct ExtensionStorage {
    static let bundleIdentifier = "io.github.tomchen86.Margin.ViewInMargin"

    let container: URL

    /// The extension's container, once the extension has run at least once on this simulator.
    static func find(file: StaticString = #filePath, line: UInt = #line) throws -> ExtensionStorage {
        // The runner's own container is …/Containers/Data/Application/<id>; extensions' are beside,
        // in …/Containers/Data/PluginKitPlugin/<id>, each named in a metadata file.
        let plugins = URL(filePath: NSHomeDirectory(), directoryHint: .isDirectory)
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "PluginKitPlugin")
        let found = SystemContainers.container(of: bundleIdentifier, in: plugins)
        return ExtensionStorage(
            container: try XCTUnwrap(
                found, SystemContainers.missing(bundleIdentifier, in: plugins), file: file, line: line))
    }

    /// The files anywhere in the extension's storage whose bytes are `contents`.
    func copies(of contents: Data) -> [URL] {
        let walker = FileManager.default.enumerator(
            at: container, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])
        var found: [URL] = []
        while let url = walker?.nextObject() as? URL {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values?.isRegularFile == true, values?.fileSize == contents.count else { continue }
            if (try? Data(contentsOf: url)) == contents { found.append(url) }
        }
        return found
    }

    /// Writes a file the extension did not make into each of its temporary folder and its caches
    /// folder, and returns them.
    func filesItDidNotMake() throws -> [URL] {
        try ["tmp", "Library/Caches"].map { folder in
            let file = container.appending(path: "\(folder)/Not made by View in Margin \(UUID().uuidString).txt")
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("Left alone".utf8).write(to: file)
            return file
        }
    }

    /// Makes every copy of `contents` look as if the extension made it `hours` earlier: the copy and
    /// each folder it is in, up to the container's own folders such as `tmp` and `Library/Caches`,
    /// get that date as both their creation and their modification date. The extension tells a
    /// copy's age only by these file dates (VIEW-16.2), not by a name or a list of its own, so either
    /// date it reads, of the copy or of a folder it keeps it in, says the copy is old.
    func age(copiesOf contents: Data, byHours hours: Double) throws {
        let own = ["tmp", "Library", "Library/Caches", "Documents"].map {
            container.appending(path: $0).standardizedFileURL.path
        }
        for copy in copies(of: contents) {
            var item = copy.standardizedFileURL
            var items: [URL] = []
            while item.path.hasPrefix(container.standardizedFileURL.path + "/"), !own.contains(item.path) {
                items.append(item)
                item = item.deletingLastPathComponent().standardizedFileURL
            }
            try age(items, byHours: hours)
        }
    }

    /// Gives each of `items` a creation and a modification date `hours` earlier.
    func age(_ items: [URL], byHours hours: Double) throws {
        let date = Date.now.addingTimeInterval(-hours * 3600)
        for item in items {
            try FileManager.default.setAttributes(
                [.creationDate: date, .modificationDate: date], ofItemAtPath: item.path)
        }
    }

    /// Puts `contents` back at each of `copies`, the copies the extension kept while its sheet showed,
    /// where it is gone, and returns them. An extension may also remove its copy when its sheet ends
    /// without closing, as when the app behind it quits, which VIEW-16.2 allows; a test that needs
    /// the copy an earlier run left then plants it where that run kept it (#142).
    @discardableResult
    func plantAgain(_ copies: [URL], holding contents: Data) throws -> [URL] {
        for copy in copies where !FileManager.default.fileExists(atPath: copy.path) {
            try FileManager.default.createDirectory(
                at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: copy)
        }
        return copies
    }

    /// Removes every copy of `contents`, so a test leaves no copy it kept on purpose for later runs.
    func removeCopies(of contents: Data) {
        for copy in copies(of: contents) { try? FileManager.default.removeItem(at: copy) }
    }

    /// Waits up to `timeout` seconds for no file in the extension's storage to hold `contents`.
    func holdsNoCopy(of contents: Data, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while !copies(of: contents).isEmpty {
            guard Date.now < deadline else { return false }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return true
    }
}
