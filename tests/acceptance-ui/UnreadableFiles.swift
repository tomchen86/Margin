import XCTest

/// Files that exist and can't be read, and the page Margin shows in place of one.
extension DocumentBrowser {
    /// What Margin says of a file iOS refuses it (DOCUMENTS-13.1).
    static let noPermission = "Margin doesn’t have permission to read it. Open it again from the Files app."

    /// Takes away every permission of the file at `path` in the test's folder, so that no app can read
    /// it, with the error iOS gives on a device for a file it keeps from the app
    /// (`NSFileReadNoPermissionError`).
    func lock(_ path: String) throws {
        try setPermissions(0, of: path)
    }

    /// Lets apps read the file at `path` in the test's folder again.
    func unlock(_ path: String) throws {
        try setPermissions(0o644, of: path)
    }

    private func setPermissions(_ permissions: Int, of path: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: permissions], ofItemAtPath: folder.appending(path: path).path)
    }

    /// The button that reads a file again, on the page shown in its place.
    var tryAgain: XCUIElement {
        app.buttons["Try Again"].firstMatch
    }

    /// Checks that the page says Margin can't open the file `name`, gives `reason` on a line of its
    /// own, and offers `Try Again`.
    func assertCantOpen(
        _ name: String, because reason: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            readerShows("Margin can’t open “\(name)”."), "the page says Margin can't open \(name)", file: file,
            line: line)
        XCTAssertTrue(
            app.webViews.staticTexts[reason].firstMatch.waitForExistence(timeout: 5), "and why: \(reason)", file: file,
            line: line)
        XCTAssertTrue(tryAgain.waitForExistence(timeout: 5), "and offers Try Again", file: file, line: line)
        XCTAssertTrue(tryAgain.isHittable, "which can be tapped", file: file, line: line)
    }
}
