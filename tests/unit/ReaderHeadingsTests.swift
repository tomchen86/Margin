import Foundation
import MarginReader
import Testing

/// The reader's headings for the table of contents, read from the page it shows.
@MainActor
@Suite struct ReaderHeadingsTests {
    @Test func readsLevelsAndTextsOfAMarkdownPage() async throws {
        let reader = try await shown(
            "# One\n\n## Two `code`\n\n## \n\n### $x^2$ and *more*\n\n```\n# not one\n```\n", named: "Doc.md")
        let headings = try await headings(of: reader)
        #expect(headings.map(\.level) == [1, 2, 3])
        #expect(headings.map(\.text) == ["One", "Two code", "x^2 and more"])
        #expect(headings.map(\.id) == [0, 1, 3], "an empty heading is left out but keeps its place")
    }

    @Test func readsNoneForHTMLOrTheSource() async throws {
        let html = try await shown("<h1>One</h1><p>Text</p>", named: "Page.html")
        try await Task.sleep(for: .seconds(1))
        #expect(html.headings.isEmpty)

        let markdown = try await shown("# One\n", named: "Doc.md")
        _ = try await headings(of: markdown)
        try await markdown.showSource(true)
        #expect(markdown.headings.isEmpty)
        try await markdown.showSource(false)
        #expect(try await headings(of: markdown).map(\.text) == ["One"])
    }

    private func shown(_ text: String, named name: String) async throws -> Reader {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try Data(text.utf8).write(to: file)
        let reader = Reader(documentURL: file)
        try await reader.load()
        return reader
    }

    /// The reader's headings, once it has read some, within 5 s.
    private func headings(of reader: Reader) async throws -> [Reader.Heading] {
        for _ in 0..<50 where reader.headings.isEmpty {
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(!reader.headings.isEmpty, "the reader reads the page's headings")
        return reader.headings
    }
}
