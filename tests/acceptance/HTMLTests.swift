import Foundation
import MarginReader
import SwiftUI
import Testing
import UIKit
import WebKit

/// docs/specs/html/spec.md, through the reader: a `Reader` showing an HTML file in a window.
@MainActor
@Suite(.serialized)
struct HTMLTests {
    // MARK: As written

    @Test("[HTML-1.2] applies the document's inline style and runs its inline script")
    func runsInlineStylesAndScripts() async throws {
        let html = """
            <!doctype html>
            <html><head><style>p.note { color: rgb(0, 128, 0); }</style></head>
            <body><p class="note">Green note</p>
            <script>
              const added = document.createElement("p");
              added.id = "added";
              added.textContent = "Added by the script";
              document.body.append(added);
            </script></body></html>
            """
        let shown = try await ShownDocument.show(html, named: "Inline.html")
        defer { shown.close() }
        struct Page: Decodable {
            let note, added: String?
        }
        let page = try await shown.json(
            Page.self,
            """
            const note = document.querySelector("p.note");
            return { note: note ? getComputedStyle(note).color : null,
                     added: document.getElementById("added")?.textContent ?? null };
            """)
        #expect(page.note == "rgb(0, 128, 0)", "the document's <style> applies")
        #expect(page.added == "Added by the script", "the document's script runs")
    }

    @Test("[HTML-1.2] uses the stylesheet, script, image, and data next to the document")
    func usesFilesNextToTheDocument() async throws {
        let html = """
            <!doctype html>
            <html><head><link rel="stylesheet" href="style.css"></head>
            <body><p class="styled">Blue text</p><p id="ran"></p><p id="data"></p>
            <img id="photo" src="images/photo.png" alt="photo">
            <script src="app.js"></script></body></html>
            """
        let script = """
            document.getElementById("ran").textContent = "app.js ran";
            fetch("data.json").then(response => response.json())
              .then(data => { document.getElementById("data").textContent = data.fruit; });
            """
        let shown = try await ShownDocument.show(
            files: [
                "Page.html": Data(html.utf8),
                "style.css": Data("p.styled { color: rgb(0, 0, 255); }".utf8),
                "app.js": Data(script.utf8),
                "data.json": Data(#"{"fruit": "Kumquat"}"#.utf8),
                "images/photo.png": Self.png(width: 120, height: 60),
            ],
            opening: "Page.html")
        defer { shown.close() }
        // The script fetches data.json after the page loads, so wait for it, up to 10 s.
        _ = try await shown.evaluate(
            """
            for (let tries = 0; tries < 100 && !document.getElementById("data")?.textContent; tries++) {
              await new Promise(resolve => setTimeout(resolve, 100));
            }
            return true
            """)
        struct Page: Decodable {
            let styled, ran, data: String?
            let photo: Int
        }
        let page = try await shown.json(
            Page.self,
            """
            const styled = document.querySelector("p.styled");
            const photo = document.getElementById("photo");
            return { styled: styled ? getComputedStyle(styled).color : null,
                     ran: document.getElementById("ran")?.textContent ?? null,
                     data: document.getElementById("data")?.textContent ?? null,
                     photo: photo && photo.complete ? photo.naturalWidth : 0 };
            """)
        #expect(page.styled == "rgb(0, 0, 255)", "style.css applies")
        #expect(page.ran == "app.js ran", "app.js runs")
        #expect(page.data == "Kumquat", "the script reads data.json")
        #expect(page.photo == 120, "the image shows")
    }

    @Test("[HTML-1.2] adds no stylesheet or script of the reader's own")
    func addsNothingOfItsOwn() async throws {
        let shown = try await ShownDocument.show("<!doctype html><p>Plain paragraph</p>", named: "Plain.html")
        defer { shown.close() }
        struct Page: Decodable {
            let paragraph: String?
            let readerFiles, styles: Int
        }
        let page = try await shown.json(
            Page.self,
            """
            return { paragraph: document.querySelector("p")?.textContent ?? null,
                     readerFiles: document.querySelectorAll('link[href^="margin://app"], script[src^="margin://app"]').length,
                     styles: document.querySelectorAll("style, link[rel~=stylesheet]").length };
            """)
        #expect(page.paragraph == "Plain paragraph", "the reader renders the HTML")
        #expect(page.readerFiles == 0, "no file from the app")
        #expect(page.styles == 0, "no styles the document does not have")
    }

    @Test("[HTML-1.2] lets web scripts, stylesheets, images, and frames load, as a browser would")
    func letsWebContentLoad() async throws {
        let shown = try await ShownDocument.show("<!doctype html><p>Web page</p>", named: "Web.html")
        defer { shown.close() }
        let paragraph = try await shown.evaluate("return document.querySelector('p')?.textContent ?? null")
        #expect(paragraph as? String == "Web page", "the reader renders the HTML")
        #expect(try await !shown.policyRefuses("script", ["src": "https://margin.invalid/library.js"]))
        #expect(try await !shown.policyRefuses("link", ["rel": "stylesheet", "href": "https://margin.invalid/a.css"]))
        #expect(try await !shown.policyRefuses("img", ["src": "http://margin.invalid/a.png"]))
        #expect(try await !shown.policyRefuses("iframe", ["src": "https://margin.invalid/embed"]))
        #expect(try await !shown.policyRefuses("iframe", ["src": "http://margin.invalid/embed"]))
    }

    // MARK: Width

    @Test("[HTML-2.1] lays out a document without a viewport tag at the screen's width")
    func usesTheDevicesWidth() async throws {
        let shown = try await ShownDocument.show("<!doctype html><p>No viewport tag</p>", named: "Narrow.html")
        defer { shown.close() }
        let width = try await shown.json(
            [Double].self, "return [document.querySelector('p') ? 1 : 0, innerWidth, visualViewport.scale]")
        #expect(width.first == 1, "the reader renders the HTML")
        #expect(abs((width.dropFirst().first ?? 0) - ShownDocument.phone.width) < 1, "402 points wide: \(width)")
        #expect(abs((width.last ?? 0) - 1) < 0.01, "unzoomed: \(width)")
    }

    @Test("[HTML-2.1] lays out a document without a doctype or a viewport tag at the screen's width")
    func usesTheDevicesWidthWithoutADoctype() async throws {
        let shown = try await ShownDocument.show("<p>No doctype, no viewport tag</p>", named: "Bare.html")
        defer { shown.close() }
        let width = try await shown.json(
            [Double].self, "return [document.querySelector('p') ? 1 : 0, innerWidth, visualViewport.scale]")
        #expect(width.first == 1, "the reader renders the HTML")
        #expect(abs((width.dropFirst().first ?? 0) - ShownDocument.phone.width) < 1, "402 points wide: \(width)")
        #expect(abs((width.last ?? 0) - 1) < 0.01, "unzoomed: \(width)")
    }

    @Test("[HTML-2.1] follows the document's own viewport tag")
    func followsTheDocumentsViewport() async throws {
        let html = #"<!doctype html><meta name="viewport" content="width=600"><p>Own viewport tag</p>"#
        let shown = try await ShownDocument.show(html, named: "Own.html")
        defer { shown.close() }
        let width = try await shown.json(
            [Double].self, "return [document.querySelector('p') ? 1 : 0, document.documentElement.clientWidth]")
        #expect(width.first == 1, "the reader renders the HTML")
        #expect(abs((width.last ?? 0) - 600) < 1, "600 points wide: \(width)")
    }

    // MARK: Colors and sizes

    @Test("[HTML-3.1] keeps a document light in dark mode unless its own styles follow it")
    func keepsItsOwnColors() async throws {
        let html = """
            <!doctype html><style>@media (prefers-color-scheme: dark) { p.follows { color: rgb(200, 100, 0); } }</style>
            <p class="plain">Plain</p><p class="follows">Follows</p>
            """
        let shown = try await Self.show(html, style: .dark)
        defer { shown.close() }
        struct Page: Decodable {
            let dark: Bool
            let plain, follows: String?
        }
        let page = try await shown.json(
            Page.self,
            """
            const color = selector => { const e = document.querySelector(selector); return e ? getComputedStyle(e).color : null; };
            return { dark: matchMedia("(prefers-color-scheme: dark)").matches,
                     plain: color("p.plain"), follows: color("p.follows") };
            """)
        #expect(page.dark, "the page is shown in dark mode")
        #expect(page.plain == "rgb(0, 0, 0)", "unstyled text stays black")
        #expect(page.follows == "rgb(200, 100, 0)", "the document's own dark style applies")
    }

    @Test("[HTML-4.1] keeps the browser's default and the document's own text sizes, not the system's")
    func keepsItsOwnTextSizes() async throws {
        let html = """
            <!doctype html><p class="plain">Plain</p><p class="set" style="font-size: 20px">Set</p>
            <p class="system" style="font: -apple-system-body">System</p>
            """
        let shown = try await ShownDocument.show(html, named: "Sizes.html")
        defer { shown.close() }
        let sizes = try await shown.json(
            [Double].self,
            """
            return ["p.plain", "p.set", "p.system"].map(selector => {
              const e = document.querySelector(selector);
              return e ? parseFloat(getComputedStyle(e).fontSize) : 0;
            });
            """)
        #expect(sizes.count == 3 && sizes[2] > 16, "the system's text size differs from 16: \(sizes)")
        #expect(Array(sizes.prefix(2)) == [16, 20], "the browser's default and the document's size: \(sizes)")
    }

    // MARK: Dialogs

    @Test("[HTML-5.1] shows no alert, confirm, or prompt, and lets the script go on")
    func ignoresDialogs() async throws {
        let html = """
            <!doctype html><p>Dialogs</p>
            <script>
              alert("An alert");
              const confirmed = confirm("A question");
              const answer = prompt("A prompt", "default");
              document.body.dataset.result = JSON.stringify([confirmed, answer]);
            </script>
            """
        let shown = try await ShownDocument.show(html, named: "Dialogs.html")
        defer { shown.close() }
        try await shown.settle()
        let result = try await shown.evaluate("return document.body?.dataset.result ?? null")
        #expect(result as? String == "[false,null]", "confirm returns false and prompt null")
        let native = try await shown.evaluate(
            """
            // A native function prints as "function alert() { [native code] }" and is named "alert".
            // WebKit prints alert.bind(window) the same, but names it "bound alert"; a Proxy keeps
            // the name but prints as "function ProxyObject() { [native code] }".
            return ["alert", "confirm", "prompt"].every(name =>
              window[name].name === name &&
              new RegExp("^function " + name + "\\\\(\\\\)\\\\s*\\\\{\\\\s*\\\\[native code\\\\]\\\\s*\\\\}$").test(String(window[name])))
            """)
        #expect(native as? Bool == true, "the page's alert, confirm, and prompt are WebKit's own, not a script's")
        #expect(shown.window.rootViewController?.presentedViewController == nil, "no dialog appears")
    }

    // MARK: The location

    @Test(
        "[HTML-8.1] tells a page that asks where the owner is at once that it may not know",
        arguments: ["Page.html", "Notes.md"])
    func refusesTheLocation(name: String) async throws {
        let isFrame = name == "Notes.md"
        // Each call tells the server what it was told, such as `/watchPosition/refused`.
        let script = """
            for (const call of ["getCurrentPosition", "watchPosition"]) {
              const start = performance.now();
              const tell = (told) =>
                fetch(`${address}/${call}/${performance.now() - start < 2000 ? told : "late"}`).catch(() => {});
              navigator.geolocation[call](
                () => tell("position"),
                (error) => tell(error.code === 1 && error.PERMISSION_DENIED === 1 ? "refused" : "another-error"));
            }
            """
        // Nothing but a frame from https: runs a script of its own on a Markdown page.
        let server = try await LoopbackServer.start(
            secure: isFrame, page: "<!doctype html><script>const address = ''; \(script)</script>")
        defer { server.stop() }
        let address = "\(isFrame ? "https" : "http")://127.0.0.1:\(server.port)"
        let shown = try await ShownDocument.show(
            isFrame
                ? "# Notes\n\nLychee orchard\n\n<iframe src=\"\(address)/frame\" allow=\"geolocation\"></iframe>\n"
                : "<!doctype html><p>Kumquat orchard</p><script>const address = '\(address)'; \(script)</script>",
            named: name)
        defer { shown.close() }
        let trusting = isFrame ? try await TrustingDelegate.reloadFrame(in: shown.window) : nil
        let told = { server.received.compactMap { $0.firstMatch(of: /GET \/(\w+Position\/\S+)/)?.output.1 }.sorted() }
        for _ in 0..<100 where told().count < 2 { try await Task.sleep(for: .milliseconds(100)) }
        // A second more, for a position or an error that comes on top.
        try await Task.sleep(for: .seconds(1))
        #expect(told() == ["getCurrentPosition/refused", "watchPosition/refused"], "each call is refused, once")
        #expect(
            Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") == nil,
            "without a text for its question, iOS asks the owner nothing")
        withExtendedLifetime(trusting) {}
    }

    // MARK: Charset

    @Test(
        "[HTML-6.2] decodes a document in the charset it declares",
        arguments: [
            (#"<meta charset="windows-1252">"#, "Café au lait", String.Encoding.windowsCP1252),
            (
                #"<meta http-equiv="Content-Type" content="text/html; charset=iso-8859-1">"#, "Crème brûlée",
                String.Encoding.isoLatin1
            ),
            (#"<meta charset="shift_jis">"#, "古いメモ：今日はいい天気です。", String.Encoding.shiftJIS),
        ])
    func decodesTheDeclaredCharset(declaration: String, text: String, encoding: String.Encoding) async throws {
        let html = "<!doctype html><html><head>\(declaration)</head><body><p>\(text)</p></body></html>"
        let bytes = try #require(html.data(using: encoding, allowLossyConversion: false))
        let shown = try await ShownDocument.show(bytes, named: "Declared.html")
        defer { shown.close() }
        let paragraph = try await shown.evaluate("return document.querySelector('p')?.textContent ?? null")
        #expect(paragraph as? String == text)
    }

    @Test("[HTML-6.2] keeps to a declared utf-8 even when the bytes look like Big5")
    func keepsToTheDeclaration() async throws {
        let big5 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue)))
        let html = #"<!doctype html><html><head><meta charset="utf-8"></head><body><p>天氣很好</p></body></html>"#
        let bytes = try #require(html.data(using: big5, allowLossyConversion: false))
        let shown = try await ShownDocument.show(bytes, named: "Mislabeled.html")
        defer { shown.close() }
        let value = try await shown.evaluate("return document.querySelector('p')?.textContent ?? null")
        let paragraph = try #require(value as? String, "the reader renders the HTML")
        #expect(paragraph.contains("\u{FFFD}"), "decoded as UTF-8, with replacement marks: \(paragraph)")
        #expect(!paragraph.contains("天氣"), "not as Big5")
        try await shown.reader.load(showingSource: true)
        let source = try await shown.visibleText()
        #expect(source.contains("\u{FFFD}") && !source.contains("天氣"), "the source too: \(source)")
    }

    @Test("[HTML-6.2] finds a declaration that ends just before byte 1024, though the body has begun")
    func findsADeclarationNearByte1024() async throws {
        let before = "<!doctype html><html><head><title>Near</title></head><body><p>"
        let meta = #"<meta charset="koi8-r">"#
        let fill = 1010 - before.utf8.count - "</p>".utf8.count - meta.utf8.count
        let html = before + Self.padding(fill) + "</p>" + meta + "<p>\(Self.russian)</p></body></html>"
        let end = try #require(html.range(of: meta)).upperBound
        try #require(html[..<end].utf8.count == 1010, "the declaration ends at byte 1010")
        try await Self.expectDecoded(try Self.bytes(html, Self.koi8r), page: Self.russian, source: html)
    }

    @Test("[HTML-6.2] finds a declaration further on in the head, past byte 1024")
    func findsADeclarationFurtherOnInTheHead() async throws {
        let style = "<style>" + String(repeating: "p.lychee { color: rgb(1, 2, 3); }\n", count: 45) + "</style>"
        let html =
            "<!doctype html><html><head><title>Head</title>\(style)<meta charset=\"koi8-r\"></head>"
            + "<body><p>\(Self.russian)</p></body></html>"
        try #require(html.utf8.count > 1500 && style.utf8.count >= 1500, "the declaration is past byte 1500")
        try await Self.expectDecoded(try Self.bytes(html, Self.koi8r), page: Self.russian, source: html)
    }

    @Test("[HTML-6.2] counts a declaration too far into the body as none, and detects the charset")
    func ignoresADeclarationTooFarIntoTheBody() async throws {
        let before = "<!doctype html><html><head><title>Far</title></head><body><p>"
        let html =
            before + Self.padding(1150 - before.utf8.count) + "</p>" + #"<meta charset="windows-1252">"#
            + "<p>Café au lait</p></body></html>"
        try await Self.expectDecoded(Data(html.utf8), page: "Café au lait", source: html)
    }

    @Test("[HTML-6.2] counts a declaration inside a comment as none")
    func ignoresADeclarationInAComment() async throws {
        let html =
            #"<!doctype html><html><head><!-- <meta charset="koi8-r"> --></head><body><p>中文 café</p></body></html>"#
        try await Self.expectDecoded(Data(html.utf8), page: "中文 café", source: html)
    }

    @Test("[HTML-6.2] counts a declaration that a comment in the body pushes past byte 1024 as none")
    func ignoresADeclarationACommentPushesTooFar() async throws {
        let before = "<!doctype html><html><head><title>Far</title></head><body><p>Lychee orchard.</p><!-- "
        let html =
            before + Self.padding(1100 - before.utf8.count) + " -->" + #"<meta charset="windows-1252">"#
            + "<p>Café au lait</p></body></html>"
        let meta = try #require(html.range(of: "<meta"))
        try #require(html[..<meta.lowerBound].utf8.count > 1100, "the declaration starts past byte 1100")
        try await Self.expectDecoded(Data(html.utf8), page: "Café au lait", source: html)
    }

    @Test("[HTML-6.2] lets a byte-order mark win over a declaration")
    func letsAByteOrderMarkWin() async throws {
        let html =
            #"<!doctype html><html><head><meta charset="windows-1252"></head><body><p>Café au lait</p></body></html>"#
        try await Self.expectDecoded(Data([0xEF, 0xBB, 0xBF]) + Data(html.utf8), page: "Café au lait", source: html)
    }

    @Test("[HTML-6.2] skips a label it does not know for the next declaration")
    func skipsAnUnknownLabel() async throws {
        let html =
            #"<!doctype html><html><head><meta charset="bogus"><meta charset="koi8-r"></head>"#
            + "<body><p>\(Self.russian)</p></body></html>"
        try await Self.expectDecoded(try Self.bytes(html, Self.koi8r), page: Self.russian, source: html)
    }

    @Test("[HTML-6.2] detects the charset of a document whose only label it does not know")
    func detectsWhenNoLabelIsKnown() async throws {
        let html = #"<!doctype html><html><head><meta charset="bogus"></head><body><p>中文 café</p></body></html>"#
        try await Self.expectDecoded(Data(html.utf8), page: "中文 café", source: html)
    }

    @Test(
        "[HTML-6.2] decodes a UTF-16 label as UTF-8, and x-user-defined as windows-1252",
        arguments: [
            ("utf-16", "中文 café", String.Encoding.utf8),
            ("x-user-defined", "Café au lait", String.Encoding.windowsCP1252),
        ])
    func decodesLabelsAsWebKitDoes(label: String, text: String, encoding: String.Encoding) async throws {
        let html = "<!doctype html><html><head><meta charset=\"\(label)\"></head><body><p>\(text)</p></body></html>"
        try await Self.expectDecoded(try Self.bytes(html, encoding), page: text, source: html)
    }

    @Test("[HTML-6.2] decodes a label of the replacement encoding as a single replacement mark")
    func decodesTheReplacementEncoding() async throws {
        let html = #"<!doctype html><html><head><meta charset="iso-2022-kr"></head><body><p>Kumquat</p></body></html>"#
        try await Self.expectDecoded(Data(html.utf8), page: "\u{FFFD}", source: "\u{FFFD}", exactly: true)
    }

    @Test("[HTML-6.2] lets the last content attribute of a meta decide, as WebKit does")
    func letsTheLastContentAttributeDecide() async throws {
        let html =
            #"<!doctype html><html><head><meta http-equiv="Content-Type" content="text/html; charset=koi8-r" "#
            + #"content="text/html; charset=windows-1252"></head><body><p>Café au lait</p></body></html>"#
        try await Self.expectDecoded(try Self.bytes(html, .windowsCP1252), page: "Café au lait", source: html)
    }

    @Test("[HTML-6.2] counts a meta whose last content attribute names no charset as declaring none")
    func cancelsWithALastContentWithoutACharset() async throws {
        let html =
            #"<!doctype html><html><head><meta http-equiv="Content-Type" content="text/html; charset=koi8-r" "#
            + #"content="text/html"></head><body><p>中文 café</p></body></html>"#
        try await Self.expectDecoded(Data(html.utf8), page: "中文 café", source: html)
    }

    @Test("[HTML-6.2] reads a meta inside a script's double-escaped text as the script's, not a declaration")
    func readsAMetaInDoubleEscapedScriptAsText() async throws {
        let html =
            #"<!doctype html><html><head><script><!-- <script></script> <meta charset="koi8-r"> --></script>"#
            + "</head><body><p>中文 café</p></body></html>"
        try await Self.expectDecoded(Data(html.utf8), page: "中文 café", source: html)
    }

    @Test(
        "[HTML-7.1] decodes a document in the encoding its XML declaration names",
        arguments: ["Page.html", "Page.xhtml"])
    func honorsAnXMLDeclaration(name: String) async throws {
        let html =
            #"<?xml version="1.0" encoding="koi8-r"?>"# + "\n<!doctype html><html><head><title>Page</title></head>"
            + "<body><p>\(Self.russian)</p></body></html>"
        try await Self.expectDecoded(try Self.bytes(html, Self.koi8r), page: Self.russian, source: html, named: name)
    }

    @Test(
        "[HTML-7.1] reads an XML declaration in single quotes, with spaces, or with encoding first",
        arguments: [
            #"<?xml version='1.0' encoding='koi8-r'?>"#, #"<?xml encoding = "koi8-r" version="1.0"?>"#,
        ])
    func readsTheXMLDeclarationsSyntax(declaration: String) async throws {
        let html = declaration + "<!doctype html><html><head></head><body><p>\(Self.russian)</p></body></html>"
        try await Self.expectDecoded(try Self.bytes(html, Self.koi8r), page: Self.russian, source: html)
    }

    @Test("[HTML-7.1] keeps an XML declaration's x-user-defined, not windows-1252 as for a meta")
    func keepsAnXMLDeclarationsUserDefined() async throws {
        let html =
            #"<?xml version="1.0" encoding="x-user-defined"?>"#
            + "<!doctype html><html><head></head><body><p>Café au lait</p></body></html>"
        // x-user-defined reads a byte from 80 to FF as U+F780 plus its value above 80: é's E9 as U+F7E9.
        try await Self.expectDecoded(
            try Self.bytes(html, .windowsCP1252), page: "Caf\u{F7E9} au lait",
            source: html.replacingOccurrences(of: "é", with: "\u{F7E9}"))
    }

    @Test("[HTML-7.1] decodes an XML declaration's replacement label as a single replacement mark")
    func decodesAnXMLDeclarationsReplacementLabel() async throws {
        let html =
            #"<?xml version="1.0" encoding="iso-2022-kr"?>"#
            + "<!doctype html><html><head></head><body><p>Kumquat</p></body></html>"
        try await Self.expectDecoded(Data(html.utf8), page: "\u{FFFD}", source: "\u{FFFD}", exactly: true)
    }

    @Test("[HTML-7.1] lets a meta declaration win over an XML declaration")
    func letsAMetaWinOverAnXMLDeclaration() async throws {
        let html =
            #"<?xml version="1.0" encoding="koi8-r"?>"#
            + #"<!doctype html><html><head><meta charset="windows-1252"></head><body><p>Café au lait</p></body></html>"#
        try await Self.expectDecoded(try Self.bytes(html, .windowsCP1252), page: "Café au lait", source: html)
    }

    @Test(
        "[HTML-7.1] counts an XML declaration as none when it isn't at the first byte or in lowercase, or its label is unknown or unquoted",
        arguments: [
            "\n" + #"<?xml version="1.0" encoding="koi8-r"?>"#, #"<?XML version="1.0" encoding="koi8-r"?>"#,
            #"<?xml version="1.0" encoding=koi8-r?>"#, #"<?xml version="1.0" encoding="bogus"?>"#,
        ])
    func ignoresAnXMLDeclarationThatDoesNotCount(declaration: String) async throws {
        let html = declaration + "<!doctype html><html><head></head><body><p>中文 café</p></body></html>"
        try await Self.expectDecoded(Data(html.utf8), page: "中文 café", source: html)
    }

    @Test("[HTML-7.1] reads a UTF-16 label in an XML declaration as UTF-8, as WebKit does")
    func readsAUTF16XMLDeclarationAsUTF8() async throws {
        let html =
            #"<?xml version="1.0" encoding="utf-16"?>"#
            + "<!doctype html><html><head></head><body><p>中文 café</p></body></html>"
        try await Self.expectDecoded(Data(html.utf8), page: "中文 café", source: html)
    }

    // MARK: Fixtures

    nonisolated private static let koi8r = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.KOI8_R.rawValue)))

    /// Russian, which reads as nonsense in any charset but KOI8-R.
    private static let russian = "Привет, мир: сад личи"

    /// ASCII words, `count` bytes long.
    private static func padding(_ count: Int) -> String {
        String(String(repeating: "Lychee orchard. ", count: count / 16 + 1).prefix(count))
    }

    private static func bytes(_ text: String, _ encoding: String.Encoding) throws -> Data {
        try #require(text.data(using: encoding, allowLossyConversion: false), "the text fits \(encoding)")
    }

    /// Shows `bytes` as an HTML document, then its source, and expects the page to show `page` and
    /// the source to read `source`, exactly or, for the page, as part of its text.
    private static func expectDecoded(
        _ bytes: Data, page: String, source: String, exactly: Bool = false, named name: String = "Declared.html",
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let shown = try await ShownDocument.show(bytes, named: name)
        defer { shown.close() }
        let text = try await shown.visibleText()
        if exactly {
            #expect(
                text == page, "the page shows \(page.debugDescription): \(text.debugDescription)",
                sourceLocation: sourceLocation)
        } else {
            #expect(text.contains(page), "the page shows \(page): \(text)", sourceLocation: sourceLocation)
        }
        try await shown.reader.load(showingSource: true)
        let shownSource = try await shown.visibleText()
        #expect(
            shownSource == source, "the source is decoded as the page is: \(shownSource.prefix(200).debugDescription)",
            sourceLocation: sourceLocation)
    }

    /// Shows `html` in a phone-sized window with the given appearance.
    private static func show(_ html: String, style: UIUserInterfaceStyle) async throws -> ShownDocument {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "Page.html")
        try Data(html.utf8).write(to: file)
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

    private static func png(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData {
            context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }
}
