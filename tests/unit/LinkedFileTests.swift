import Foundation
import Testing

@testable import MarginReader

/// How the reader's `margin://` handler answers a page load for a file a link leads to.
@Suite struct LinkedFileTests {
    let grants = FolderGrants(defaultsKey: "LinkedFileTests.grants")

    @Test(arguments: [
        ("Other.md", LinkedFile.document(.markdown)), ("Page.HTM", .document(.html)), ("Page.xhtml", .document(.html)),
        ("notes.txt", .document(.text)),
        ("data.json", .document(.text)), ("config.yaml", .document(.text)), ("feed.xml", .document(.text)),
        ("main.swift", .document(.text)), ("photo.png", .media), ("diagram.svg", .media), ("paper.pdf", .media),
        ("clip.mp4", .media), ("song.mp3", .media), ("archive.zip", .unshowable), ("no-extension", .unshowable),
    ])
    func sortsFilesByHowALinkShowsThem(_ name: String, _ kind: LinkedFile) {
        #expect(LinkedFile(URL(filePath: "/tmp/\(name)")) == kind)
    }

    @Test func servesALinkedFileAsAPageOfItsKind() throws {
        let folder = try Self.folder()
        let document = folder.appending(path: "Notes.md")
        try Data("# Notes".utf8).write(to: document)
        try Data("Plain <papaya>".utf8).write(to: folder.appending(path: "notes.txt"))
        try Data([0x50, 0x4B, 0x05, 0x06]).write(to: folder.appending(path: "archive.zip"))
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: folder.appending(path: "photo.png"))

        let text = try page("notes.txt", in: folder, document: document)
        #expect(String(decoding: text.data, as: UTF8.self).contains("Plain &lt;papaya&gt;"))
        #expect(!text.isMessage)

        let image = try page("photo.png", in: folder, document: document)
        #expect(image.mimeType == "image/png")
        #expect(image.data == Data([0x89, 0x50, 0x4E, 0x47]))

        let archive = try page("archive.zip", in: folder, document: document)
        #expect(archive.isMessage)
        #expect(String(decoding: archive.data, as: UTF8.self).contains("Margin can’t show “archive.zip”."))

        let missing = try page("missing.md", in: folder, document: document)
        #expect(missing.isMessage)
        #expect(String(decoding: missing.data, as: UTF8.self).contains("Margin can’t find “missing.md”."))
    }

    @Test func leavesAMissingFileAPageLoadsAnError() throws {
        let folder = try Self.folder()
        let document = folder.appending(path: "Notes.md")
        let url = ReaderScheme.pageURL(for: folder.appending(path: "missing.png"))
        #expect(throws: (any Error).self) {
            try ReaderSchemeHandler.contents(of: url, documentURL: document, grants: grants)
        }
    }

    @Test func remembersWhichPagesAreMessages() {
        let messages = MessagePages()
        let file = URL(filePath: "/tmp/missing.md")
        #expect(!messages.contains(file) && !messages.hasShown(file), "no link has led to it")
        messages.record(file, isMessage: true)
        #expect(messages.contains(URL(filePath: "/tmp/./missing.md")) && !messages.hasShown(file))
        messages.record(file, isMessage: false)
        #expect(!messages.contains(file) && messages.hasShown(file))
    }

    @Test func comparesPagesApartFromTheirFragments() throws {
        let page = try #require(URL(string: "margin://file/tmp/Other.md#deep"))
        #expect(ReaderScheme.sameResource(page, try #require(URL(string: "margin://file/tmp/Other.md"))))
        #expect(!ReaderScheme.sameResource(page, try #require(URL(string: "margin://file/tmp/Other.md?source"))))
    }

    private func page(_ name: String, in folder: URL, document: URL) throws -> ReaderSchemeHandler.Resource {
        try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: folder.appending(path: name)), documentURL: document, grants: grants,
            asPage: true)
    }

    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
