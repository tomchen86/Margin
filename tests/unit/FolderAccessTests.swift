import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What the reader does with files out of reach, and once a folder that holds them is granted. A file
/// with no permissions beside the document stands for one iOS keeps out of reach.
@MainActor
@Suite struct FolderAccessTests {
    let notes: URL
    let grants = FolderGrants(defaultsKey: nil)

    init() throws {
        notes = FileManager.default.temporaryDirectory.appending(
            path: "\(UUID().uuidString)/Notes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        for (name, text) in [
            "Page.html": #"<p>Kiwi grove</p><img src="photo.svg"><a href="Day%201.md">one</a><a href="Other.md">o</a>"#,
            "photo.svg": #"<svg xmlns="http://www.w3.org/2000/svg" width="80" height="40"/>"#,
            "Day 1.md": "# Day 1\n", "Other.md": "# Other\n",
        ] {
            try Data(text.utf8).write(to: notes.appending(path: name))
        }
    }

    @Test func aScriptsClickCountsForThePagesButtonAndOpensNothingLater() async throws {
        try setPermissions(0, of: "Day 1.md")
        let reader = try await reader()
        var asked: [URL] = []
        reader.askForFolder = { asked.append($0.file) }
        try await click("Day%201.md", in: reader)
        try await wait("the link's file is out of reach") { !reader.filesOutOfReach.isEmpty }
        #expect(reader.filesOutOfReach.map(\.lastPathComponent) == ["Day 1.md"])
        #expect(reader.folderToOffer?.lastPathComponent == "Notes")
        #expect(asked.isEmpty, "only the owner's tap asks at once")

        try setPermissions(0o644, of: "Day 1.md")
        try grants.grant(notes)
        try await reader.reload()
        #expect(reader.shownName == "Page" && !reader.canGoBack, "the page stays")
        #expect(reader.folderToOffer == nil)
    }

    @Test func opensATappedLinkOnlyOnceAGrantedFolderHoldsItsFile() async throws {
        let reader = try await reader()
        let day = notes.appending(path: "Day 1.md")
        let link = Reader.LinkOutOfReach(file: day, folder: notes, page: ReaderScheme.pageURL(for: day))
        try await reader.reload(for: link)
        #expect(reader.shownName == "Page" && !reader.canGoBack, "no folder is granted")
        try grants.grant(notes)
        try await reader.reload(for: link)
        #expect(reader.shownName == "Day 1" && reader.canGoBack)
    }

    @Test func aPageBroughtBackShowsTheFilesAFolderGrantedSinceHolds() async throws {
        try setPermissions(0, of: "photo.svg")
        let reader = try await reader()
        try await wait("the image is out of reach") { !reader.filesOutOfReach.isEmpty }
        try await click("Other.md", in: reader)
        try await wait("the link opens") { reader.shownName == "Other" }
        #expect(reader.filesOutOfReach.isEmpty, "they are the other page's")

        try setPermissions(0o644, of: "photo.svg")
        try grants.grant(notes)
        reader.goBack()
        try await wait("the page is back, with its image") {
            guard reader.shownName == "Page" else { return false }
            let width = try? await reader.page.callJavaScript("return document.images[0].naturalWidth") as? Int
            return width == 80
        }
        #expect(reader.folderToOffer == nil && !reader.canGoBack)
    }

    // MARK: Helpers

    private func reader() async throws -> Reader {
        let reader = Reader(documentURL: notes.appending(path: "Page.html"), grants: grants)
        try await reader.load()
        return reader
    }

    /// Clicks the page's link to `address`, as a script of the page would.
    private func click(_ address: String, in reader: Reader) async throws {
        _ = try await reader.page.callJavaScript(
            "document.querySelector(`a[href=\"${address}\"]`).click(); return true", arguments: ["address": address])
    }

    /// Waits up to 10 s for `condition`.
    private func wait(_ what: Comment, for condition: () async -> Bool) async throws {
        for _ in 0..<100 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        Issue.record(what)
    }

    private func setPermissions(_ permissions: Int, of name: String) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: permissions], ofItemAtPath: notes.appending(path: name).path)
    }
}
