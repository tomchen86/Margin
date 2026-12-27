import Foundation
import Testing

@testable import MarginReader

/// What the `margin://` handler of a reader for a shared file serves: the document and the bundled
/// files, and nothing next to the document.
@Suite struct SharedFileReaderTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    private func write(_ name: String, _ contents: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try Data(contents.utf8).write(to: file)
        return file
    }

    @Test func servesTheDocumentAndTheBundledFiles() throws {
        let document = try write("Notes.md", "# Lychee\n")
        let page = try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: document), documentURL: document, grants: .none, onlyTheDocument: true)
        #expect(String(decoding: page.data, as: UTF8.self).contains("Lychee"))
        #expect(!page.isMessage)
        let stylesheet = try ReaderSchemeHandler.contents(
            of: ReaderScheme.appURL("text.css"), documentURL: document, grants: .none, onlyTheDocument: true)
        #expect(stylesheet.mimeType == "text/css")
    }

    @Test(arguments: [false, true])
    func servesNoFileNextToTheDocument(asPage: Bool) throws {
        let document = try write("Notes.md", "![photo](photo.png)\n")
        let neighbor = try write("Other.md", "# Other\n")
        #expect {
            try ReaderSchemeHandler.contents(
                of: ReaderScheme.pageURL(for: neighbor), documentURL: document, grants: .none, onlyTheDocument: true,
                asPage: asPage)
        } throws: { error in
            // Missing rather than out of reach, so the reader offers no folder.
            (error as? URLError)?.code == .fileDoesNotExist && !FileReading.isOutOfReach(error)
        }
    }

    @Test func showsAMessageForADocumentGone() throws {
        let document = folder.appending(path: "Notes.md")
        let page = try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: document), documentURL: document, grants: .none, onlyTheDocument: true)
        #expect(page.isMessage)
        #expect(String(decoding: page.data, as: UTF8.self).contains("Margin can’t find “Notes.md”."))
    }

    @Test func theAppsReaderShowsTheSameMessageForADocumentGone() throws {
        let document = folder.appending(path: "Notes.md")
        let page = try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: document), documentURL: document,
            grants: FolderGrants(defaultsKey: "SharedFileReaderTests.grants"))
        #expect(page.isMessage)
        #expect(String(decoding: page.data, as: UTF8.self).contains("Margin can’t find “Notes.md”."))
    }

    @Test func keepsNoGrant() throws {
        let grants = FolderGrants(defaultsKey: nil)
        try grants.grant(folder)
        #expect(grants.covers(folder.appending(path: "Notes.md")), "while the reader runs")
        #expect(!FolderGrants(defaultsKey: nil).covers(folder.appending(path: "Notes.md")), "and not after")
        #expect(!FolderGrants.none.covers(folder.appending(path: "Notes.md")))
    }
}
