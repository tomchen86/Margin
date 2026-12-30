import Foundation
import MarginReader
import SwiftUI
import Testing
import UIKit
import WebKit

/// docs/specs/reading/spec.md, through the reader: a `Reader` showing a file in a window.
@MainActor
@Suite(.serialized)
struct ReadingTests {
    @Test("[READING-1.1] shows a Markdown document's headings, paragraphs, and lists in the system font")
    func usesTheSystemFont() async throws {
        let shown = try await Self.show("# Heading\n\nA paragraph.\n\n- An item\n", named: "Font.md")
        defer { shown.close() }
        let families = try await Self.json(
            [String].self,
            """
            return ["h1", "p", "li"].map(selector => {
              const element = document.querySelector(selector);
              return element ? getComputedStyle(element).fontFamily : "missing";
            });
            """, in: shown)
        let system = ["system-ui", "-apple-system", "-apple-system-body"]
        for family in families {
            let first = family.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            #expect(system.contains(first), "the system font comes first: \(families)")
        }
    }

    @Test(
        "[READING-2.1] sizes Markdown and plain text at the system's body size",
        arguments: [("Size.md", "Lychee orchard"), ("Size.txt", "Lychee orchard")])
    func usesTheBodySize(name: String, text: String) async throws {
        let shown = try await Self.show(name.hasSuffix(".md") ? "# Title\n\n\(text)\n" : text, named: name)
        defer { shown.close() }
        let body = UIFont.preferredFont(forTextStyle: .body).pointSize
        let size = try await shown.style("font-size", of: text)
        #expect(size == "\(Int(body))px", "the system's body size, \(body): \(String(describing: size))")
    }

    @Test(
        "[READING-4.1] shows dark text on light in light mode and light text on dark in dark mode",
        arguments: [
            ("Colors.md", UIUserInterfaceStyle.light), ("Colors.md", .dark), ("Colors.txt", .light),
            ("Colors.txt", .dark),
        ])
    func followsTheMode(name: String, style: UIUserInterfaceStyle) async throws {
        let shown = try await Self.show("Lychee orchard", named: name, style: style)
        defer { shown.close() }
        let colors = try await Self.colors(of: "Lychee orchard", in: shown)
        #expect(colors.dark == (style == .dark), "the page is in the window's mode")
        if style == .dark {
            #expect(colors.background < 0.2 && colors.text > 0.7, "light text on a dark background: \(colors)")
        } else {
            #expect(colors.background > 0.8 && colors.text < 0.3, "dark text on a light background: \(colors)")
        }
    }

    @Test(
        "[READING-4.1] gives a quote and inline code colors of their own in each mode, readable on the page",
        arguments: ["> Quoted lychee", "Some `inline lychee` code"])
    func colorsQuotesAndCodeForTheMode(markdown: String) async throws {
        let text = markdown.contains("Quoted") ? "Quoted lychee" : "inline lychee"
        var seen: [String] = []
        for style in [UIUserInterfaceStyle.light, .dark] {
            let shown = try await Self.show("# Title\n\n\(markdown)\n", named: "Parts.md", style: style)
            let part = try await Self.contrast(of: text, in: shown)
            shown.close()
            #expect(part.contrast >= 3, "\(text) is readable in \(style == .dark ? "dark" : "light") mode: \(part)")
            seen.append(part.color)
        }
        #expect(seen[0] != seen[1], "\(text) takes another color in dark mode, not light mode's: \(seen)")
    }

    @Test(
        "[READING-4.1] turns dark at once when the mode changes while a document is shown",
        arguments: [("Switch.md", "# Title\n\nLychee orchard\n"), ("Switch.txt", "Lychee orchard\n")])
    func switchesWhileOpen(name: String, contents: String) async throws {
        let shown = try await Self.show(contents, named: name, style: .light)
        defer { shown.close() }
        let light = try await Self.colors(of: "Lychee orchard", in: shown)
        #expect(light.background > 0.8, "light at first: \(light)")
        shown.window.overrideUserInterfaceStyle = .dark
        _ = try await shown.evaluate("await new Promise(resolve => setTimeout(resolve, 500)); return true")
        let dark = try await Self.colors(of: "Lychee orchard", in: shown)
        #expect(dark.dark && dark.background < 0.2 && dark.text > 0.7, "dark without reopening: \(dark)")
    }

    // MARK: Margin's own messages, docs/specs/links/spec.md

    @Test(
        "[LINKS-10.2] shows the can't-find and can't-show pages in the system font, at the body size, in the mode",
        arguments: [
            ("missing.md", "Margin can’t find “missing.md”.", UIUserInterfaceStyle.dark),
            ("missing.md", "Margin can’t find “missing.md”.", .light),
            ("archive.zip", "Margin can’t show “archive.zip”.", .dark),
            ("archive.zip", "Margin can’t show “archive.zip”.", .light),
        ])
    func showsItsMessagesLikeItsOwnPages(target: String, message: String, style: UIUserInterfaceStyle) async throws {
        let shown = try await Self.show("# Notes\n\n[the link](\(target))\n", named: "Notes.md", style: style)
        defer { shown.close() }
        if target == "archive.zip" {
            let folder = shown.reader.documentURL.deletingLastPathComponent()
            try Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)).write(
                to: folder.appending(path: target))
        }
        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        var text = ""
        for _ in 0..<50 where !text.contains(message) {
            try await Task.sleep(for: .milliseconds(200))
            // The page is replaced while the link loads, and asking it then can fail.
            text = (try? await shown.visibleText()) ?? ""
        }
        try #require(text.contains(message), "the reader shows \(message), not: \(text)")
        // Its styles come with the end of its load, not with its text.
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        try await Self.assertLooksLikeItsOwnPages(
            target == "missing.md" ? "can’t find" : "can’t show", in: shown, style: style)
    }

    @Test(
        "[LINKS-10.2] shows the can't-open page and its reason in the system font, at the body size, in the mode",
        arguments: [UIUserInterfaceStyle.dark, .light])
    func showsWhyItCantOpenLikeItsOwnPages(style: UIUserInterfaceStyle) async throws {
        let shown = try await ShownDocument.tryToShow(try ShownDocument.lockedFile(named: "Locked.md"), style: style)
        defer { shown.close() }
        let lines = await shown.lines(once: "Margin can’t open “Locked.md”.")
        try #require(lines.contains("Margin can’t open “Locked.md”."), "the reader says it can't open it: \(lines)")
        try #require(lines.contains(ShownDocument.noPermission), "and why: \(lines)")
        for words in ["can’t open", "permission"] {
            try await Self.assertLooksLikeItsOwnPages(words, in: shown, style: style)
        }
    }

    /// Checks that the line of a message that holds `words` is in the system font, at the system's body
    /// size, and in the colors of `style`.
    private static func assertLooksLikeItsOwnPages(
        _ words: String, in shown: ShownDocument, style: UIUserInterfaceStyle
    ) async throws {
        let family = try await shown.style("font-family", of: words) ?? ""
        let first = family.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        #expect(["system-ui", "-apple-system", "-apple-system-body"].contains(first), "the system font: \(family)")
        let body = UIFont.preferredFont(forTextStyle: .body).pointSize
        let size = try await shown.style("font-size", of: words)
        #expect(size == "\(Int(body))px", "the system's body size, \(body): \(String(describing: size))")
        let colors = try await Self.colors(of: words, in: shown)
        if style == .dark {
            #expect(
                colors.dark && colors.background < 0.2 && colors.text > 0.7,
                "light text on a dark background: \(colors)")
        } else {
            #expect(
                !colors.dark && colors.background > 0.8 && colors.text < 0.3,
                "dark text on a light background: \(colors)")
        }
    }

    // MARK: Fixtures

    /// The page's mode, and the luminance (0 black to 1 white) of its background and of `text`.
    private struct Colors: Decodable, CustomStringConvertible {
        let dark: Bool
        let background, text: Double

        var description: String { "dark \(dark), background \(background), text \(text)" }
    }

    private static func colors(of text: String, in shown: ShownDocument) async throws -> Colors {
        try await json(
            Colors.self,
            """
            const luminance = color => {
              const [r, g, b, a = 1] = (color.match(/[\\d.]+/g) ?? []).map(Number);
              return a === 0 || r === undefined ? null : (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
            };
            const background = () => {
              for (const element of [document.body, document.documentElement]) {
                const value = element && luminance(getComputedStyle(element).backgroundColor);
                if (value !== null && value !== undefined) return value;
              }
              const canvas = document.createElement("div");
              canvas.style.backgroundColor = "Canvas";
              document.documentElement.append(canvas);
              const value = luminance(getComputedStyle(canvas).backgroundColor);
              canvas.remove();
              return value;
            };
            const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
            let holder = null;
            for (let node = walker.nextNode(); node; node = walker.nextNode()) {
              if (node.data.includes(text)) { holder = node.parentElement; break; }
            }
            return { dark: matchMedia("(prefers-color-scheme: dark)").matches,
                     background: background() ?? -1,
                     text: holder ? luminance(getComputedStyle(holder).color) : -1 };
            """, ["text": text], in: shown)
    }

    /// The color of the element that holds `text`, and its contrast with the background behind it,
    /// the first background color up its ancestors that isn't transparent, with the text's own alpha
    /// blended over it.
    private struct Part: Decodable, CustomStringConvertible {
        let color: String
        let contrast: Double

        var description: String { "\(color), contrast \(contrast)" }
    }

    private static func contrast(of text: String, in shown: ShownDocument) async throws -> Part {
        try await json(
            Part.self,
            """
            const rgba = color => { const [r, g, b, a = 1] = (color.match(/[\\d.]+/g) ?? []).map(Number); return [r, g, b, a]; };
            const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
            let holder = null;
            for (let node = walker.nextNode(); node; node = walker.nextNode()) {
              if (node.data.includes(text)) { holder = node.parentElement; break; }
            }
            if (!holder) return { color: "none", contrast: 0 };
            let background = [255, 255, 255, 1];
            for (let e = holder; e; e = e.parentElement) {
              const [r, g, b, a] = rgba(getComputedStyle(e).backgroundColor);
              if (r !== undefined && a > 0) { background = [r, g, b, 1]; break; }
              if (e === document.documentElement) {
                const canvas = document.createElement("div");
                canvas.style.backgroundColor = "Canvas";
                document.documentElement.append(canvas);
                const [cr, cg, cb] = rgba(getComputedStyle(canvas).backgroundColor);
                canvas.remove();
                background = [cr, cg, cb, 1];
              }
            }
            const color = getComputedStyle(holder).color;
            const [r, g, b, a] = rgba(color);
            const blended = [r, g, b].map((c, i) => c * a + background[i] * (1 - a));
            const luminance = rgb => {
              const [lr, lg, lb] = rgb.map(c => { c /= 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; });
              return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
            };
            const [l1, l2] = [luminance(blended), luminance(background.slice(0, 3))].sort((x, y) => y - x);
            return { color, contrast: (l1 + 0.05) / (l2 + 0.05) };
            """, ["text": text], in: shown)
    }

    /// Writes `contents` to a file called `name` and shows it in a phone-sized window in `style`.
    private static func show(_ contents: String, named name: String, style: UIUserInterfaceStyle = .light)
        async throws -> ShownDocument
    {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try Data(contents.utf8).write(to: file)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let reader = Reader(documentURL: file)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: ShownDocument.phone)
        window.overrideUserInterfaceStyle = style
        window.rootViewController = UIHostingController(rootView: WebView(reader.page).ignoresSafeArea())
        window.makeKeyAndVisible()
        try await reader.load()
        return ShownDocument(reader: reader, window: window)
    }

    private static func json<Value: Decodable>(
        _ type: Value.Type, _ body: String, _ arguments: [String: Any] = [:], in shown: ShownDocument
    ) async throws -> Value {
        let value = try await shown.evaluate("return JSON.stringify(await (async () => { \(body) })());", arguments)
        let text = try #require(value as? String)
        return try JSONDecoder().decode(Value.self, from: Data(text.utf8))
    }
}
