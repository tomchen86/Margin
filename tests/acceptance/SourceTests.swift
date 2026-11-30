import Foundation
import MarginReader
import Testing
import UIKit

/// docs/specs/reading/spec.md, the source view, through the reader.
@MainActor
@Suite(.serialized)
struct SourceTests {
    @Test(
        "[READING-6.1] shows the source as written, monospaced, wrapped, at the body size",
        arguments: ["Notes.md", "Page.html"])
    func showsTheSource(name: String) async throws {
        let word = String(repeating: "w", count: 200)
        let text =
            name.hasSuffix(".md")
            ? "# Title\n\n  Some **bold** and <b>tags</b>.\n\n\(word)"
            : "<!doctype html>\n<p>Kumquat &amp; <b>pear</b></p>\n<script>document.body.append(\"Pom\" + \"elo\")</script>\n\(word)"
        let shown = try await ShownDocument.show(text, named: name)
        defer { shown.close() }
        try await shown.reader.load(showingSource: true)
        #expect(try await shown.visibleText() == text, "the file's text as written")
        let marker = name.hasSuffix(".md") ? "Title" : "Kumquat"
        let family = try #require(try await shown.style("font-family", of: marker))
        #expect(family.hasPrefix("ui-monospace"), "the system's monospaced font: \(family)")
        let body = UIFont.preferredFont(forTextStyle: .body).pointSize
        let size = try await shown.style("font-size", of: word)
        #expect(size == "\(Int(body))px", "the body size, \(body): \(String(describing: size))")
        let page = try #require(
            try await shown.evaluate("return [innerWidth, document.documentElement.scrollWidth]") as? [Int])
        #expect(page[1] <= page[0], "long lines wrap; the page does not scroll sideways")
    }

    @Test(
        "[READING-14.1] shows the source with light text on a dark background in dark mode",
        arguments: ["Notes.md", "Page.html"])
    func showsTheSourceInDarkMode(name: String) async throws {
        let text = name.hasSuffix(".md") ? "# Title\n\nLychee orchard\n" : "<!doctype html>\n<p>Lychee orchard</p>\n"
        let shown = try await ShownDocument.show(text, named: name)
        defer { shown.close() }
        shown.window.overrideUserInterfaceStyle = .dark
        try await shown.reader.load(showingSource: true)
        let colors = try await shown.json(
            [Double].self,
            """
            const luminance = color => {
              const [r, g, b] = (color.match(/[\\d.]+/g) ?? []).map(Number);
              return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
            };
            const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
            let holder = null;
            for (let node = walker.nextNode(); node; node = walker.nextNode()) {
              if (node.data.includes("Lychee orchard")) { holder = node.parentElement; break; }
            }
            const canvas = document.createElement("div");
            canvas.style.backgroundColor = "Canvas";
            document.documentElement.append(canvas);
            const page = [document.body, document.documentElement, canvas]
              .map(e => getComputedStyle(e).backgroundColor).find(c => !/rgba\\(.*, 0\\)$/.test(c) && c !== "transparent");
            canvas.remove();
            return [holder ? luminance(getComputedStyle(holder).color) : -1, luminance(page)];
            """)
        #expect(colors.count == 2 && colors[0] > 0.7 && colors[1] < 0.2, "light text on a dark background: \(colors)")
    }

    @Test("[READING-14.1] wraps the source at 80 characters in a centered column on a wide page")
    func wrapsTheSourceAtEightyCharacters() async throws {
        let line = String(repeating: "x", count: 200)
        let iPad = CGSize(width: 1194, height: 834)
        let shown = try await ShownDocument.show("0123456789\n\n" + line, named: "Wide.md", in: iPad)
        defer { shown.close() }
        try await shown.reader.load(showingSource: true)
        let ten = try #require(try await shown.lineBoxes(of: "0123456789").first)
        let first = try #require(try await shown.lineBoxes(of: line).first)
        #expect(abs(first.width / (ten.width / 10) - 80) < 0.5, "the first line holds 80 characters")
        let page = try #require(try await shown.evaluate("return innerWidth") as? Double)
        #expect(abs(first.minX - (page - first.maxX)) <= 1, "the column is centered")
    }

    @Test("[READING-6.1] decodes the source as the rendered page does: in the charset an HTML document declares")
    func decodesTheDeclaredCharset() async throws {
        let html =
            #"<!doctype html><html><head><meta charset="windows-1252"></head><body><p>Café au lait</p></body></html>"#
        let bytes = try #require(html.data(using: .windowsCP1252, allowLossyConversion: false))
        let shown = try await ShownDocument.show(bytes, named: "Declared.html")
        defer { shown.close() }
        try await shown.reader.load(showingSource: true)
        #expect(try await shown.visibleText() == html, "decoded as windows-1252, as HTML-6.2 decodes the page")
    }
}
