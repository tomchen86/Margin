import CoreGraphics
import Foundation
import MarginReader
import Testing

/// docs/specs/reading/spec.md, going to a heading of the table of contents, through the reader:
/// which `<details>` it opens, checked in the page.
@MainActor
@Suite(.serialized)
struct TableOfContentsTests {
    @Test("[READING-10.2] opens the closed details that hide the heading, and no other, and leaves them open")
    func opensTheDetailsAroundAHeading() async throws {
        let shown = try await Self.showFolded()
        defer { shown.close() }
        #expect(try await Self.openDetails(in: shown) == ["Already"], "only one is open to begin with")

        try await Self.go(to: "Lemons inside", in: shown)
        #expect(
            try await Self.openDetails(in: shown) == ["Outer", "Inner", "Already"],
            "the one the heading is in and the one around it open, not the one beside them")
        try await Self.expectAtTheTop("Lemons inside", in: shown)
        #expect(!shown.reader.canGoBack, "no page was added")

        // Going there again must not close what it opened, and going elsewhere leaves it open.
        try await Self.go(to: "Lemons inside", in: shown)
        try await Self.go(to: "Orchard", in: shown)
        #expect(try await Self.openDetails(in: shown) == ["Outer", "Inner", "Already"], "they stay open")
    }

    @Test("[READING-10.2] keeps an open details open for a heading in it")
    func keepsAnOpenDetailsOpen() async throws {
        let shown = try await Self.showFolded()
        defer { shown.close() }
        try await Self.go(to: "Limes in the open", in: shown)
        #expect(try await Self.openDetails(in: shown) == ["Already"])
        try await Self.expectAtTheTop("Limes in the open", in: shown)
    }

    @Test("[READING-10.2] leaves a details closed for a heading in its summary, and opens the one around it")
    func leavesASummarysOwnDetailsClosed() async throws {
        let shown = try await Self.showFolded()
        defer { shown.close() }
        try await Self.go(to: "Loquats", in: shown)
        #expect(
            try await Self.openDetails(in: shown) == ["Outer", "Already"],
            "the summary shows once Outer is open, so its own details stays closed")
        try await Self.expectAtTheTop("Loquats", in: shown)
    }

    // MARK: Helpers

    /// A long document whose `<details>` are far down: a closed one in a closed one, one whose
    /// summary is a heading, a closed one beside them, and an open one.
    private static func showFolded() async throws -> ShownDocument {
        let filler = (1...60).map { "Paragraph \($0) of filler." }.joined(separator: "\n\n")
        let markdown = """
            # Orchard

            \(filler)

            <details><summary>Outer</summary>

            Outer text.

            <details><summary>Inner</summary>

            ## Lemons inside

            Inner text.

            </details>

            <details><summary><h2>Loquats</h2></summary>

            Loquat text.

            </details>

            </details>

            <details><summary>Beside</summary>

            ## Longans beside

            </details>

            <details open><summary>Already</summary>

            ## Limes in the open

            </details>

            \(filler)

            """
        return try await ShownDocument.show(markdown, named: "Folded.md")
    }

    /// Goes to the heading that reads `text`, as a tap on it in the table of contents does.
    private static func go(to text: String, in shown: ShownDocument) async throws {
        for _ in 0..<50 where shown.reader.headings.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        let heading = try #require(
            shown.reader.headings.first { $0.text == text }, "the table of contents lists \(text)")
        await shown.reader.go(to: heading)
    }

    /// The summaries of the page's open `<details>`, in page order.
    private static func openDetails(in shown: ShownDocument) async throws -> [String] {
        try await shown.json(
            [String].self,
            """
            return [...document.querySelectorAll("details")].filter((details) => details.open)
              .map((details) => details.querySelector("summary").textContent.trim());
            """)
    }

    /// Checks, for up to 5 s, that the page shows `text` at its top. The page fills the window here,
    /// with no toolbar over it.
    private static func expectAtTheTop(
        _ text: String, in shown: ShownDocument, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        var box: CGRect?
        for _ in 0..<50 {
            box = try await shown.lineBoxes(of: text).first
            if let box, box.minY >= -1, box.minY <= 100 { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        Issue.record(
            "\(text) is at the top of the page: \(box.map { "\($0)" } ?? "not shown")", sourceLocation: sourceLocation)
    }
}
