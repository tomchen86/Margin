import Foundation
import MarginReader
import Testing
import UIKit

/// docs/specs/local-files/spec.md, through the reader: a `Reader` showing a Markdown file in a window.
@MainActor
@Suite(.serialized)
struct LocalFilesTests {
    @Test("[LOCALFILES-1.2] shows images beside and below the document, SVG included")
    func showsImagesNextToTheDocument() async throws {
        let markdown = "![photo](images/photo.png)\n\n![diagram](diagram.svg)\n"
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data(markdown.utf8),
                "Notes/images/photo.png": Self.png(width: 120, height: 60),
                "Notes/diagram.svg": Data(Self.svg.utf8),
            ],
            opening: "Notes/Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["photo": 120, "diagram": 60])
    }

    @Test("[LOCALFILES-1.2] shows images whose names have spaces or other scripts")
    func showsImagesWithAnyName() async throws {
        let markdown = """
            ![spaced](<images/my photo.png>)

            ![chinese](%E5%9C%96%E7%89%87/%E7%9B%B8%E7%89%87.png)
            """
        let shown = try await ShownDocument.showing(
            files: [
                "Trip.md": Data(markdown.utf8),
                "images/my photo.png": Self.png(width: 120, height: 60),
                "圖片/相片.png": Self.png(width: 90, height: 45),
            ],
            opening: "Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["spaced": 120, "chinese": 90])
    }

    @Test("[LOCALFILES-1.2] ignores a query after the file name")
    func ignoresAQuery() async throws {
        let shown = try await ShownDocument.showing(
            files: [
                "Trip.md": Data("![query](images/photo.png?raw=true)\n".utf8),
                "images/photo.png": Self.png(width: 120, height: 60),
            ],
            opening: "Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["query": 120])
    }

    @Test("[LOCALFILES-5.1] answers a script only with files in the document's folder, not the app's or the system's")
    func servesAScriptOnlyTheDocumentsFolder() async throws {
        let secret = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "margin-secret-\(UUID().uuidString).txt")
        try Data("Container secret".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Page.html": Data("<!doctype html><title>Page</title><p>Kiwi grove</p>".utf8),
                "Notes/data.json": Data(#"{"fruit": "Guava"}"#.utf8),
                "secret.txt": Data("Folder secret".utf8),
            ],
            opening: "Notes/Page.html")
        defer { shown.close() }
        let notes = shown.reader.documentURL.deletingLastPathComponent()
        try FileManager.default.createSymbolicLink(
            at: notes.appending(path: "link.txt"),
            withDestinationURL: notes.deletingLastPathComponent().appending(path: "secret.txt"))
        let outside = [
            Bundle.main.bundleURL.appending(path: "Info.plist"), secret,
            URL(filePath: "/System/Library/CoreServices/SystemVersion.plist"),
        ]
        for file in outside {
            #expect((try? Data(contentsOf: file)) != nil, "the app can read \(file.path)")
        }
        let addresses =
            ["data.json", "../secret.txt", "link.txt"] + outside.map { Self.pageAddress(of: $0).absoluteString }
        let loaded = try await shown.json(
            [String?].self,
            """
            return await Promise.all(addresses.map(address =>
              fetch(address).then(response => response.text(), () => null)));
            """, ["addresses": addresses])
        #expect(loaded.count == addresses.count)
        for (address, text) in zip(addresses, loaded) {
            if address == "data.json" {
                #expect(text == #"{"fruit": "Guava"}"#, "the file beside the document loads")
            } else {
                // Only the size, so a binary file's bytes stay out of the report.
                let bytes = text.map { $0.utf8.count }
                #expect(bytes == nil, "\(address) does not load")
            }
        }
        #expect(shown.reader.filesOutOfReach.isEmpty, "nothing is out of reach: \(shown.reader.filesOutOfReach)")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test("[LOCALFILES-5.1] shows no image above the document's folder, and a link there finds nothing")
    func showsNothingAboveTheDocumentsFolder() async throws {
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data("![secret](../secret.png)\n\n[secret note](../Secret.md)\n".utf8),
                "secret.png": Self.png(width: 80, height: 40),
                "Secret.md": Data("# Secret\n\nQuince grove\n".utf8),
            ],
            opening: "Notes/Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["secret": 0], "the image above the folder does not show")
        _ = try await shown.evaluate(#"document.querySelector('a[href="../Secret.md"]').click(); return true"#)
        let message = "Margin can’t find “Secret.md”."
        var text = ""
        for _ in 0..<50 where !text.contains(message) && !text.contains("Quince grove") {
            try await Task.sleep(for: .milliseconds(200))
            // The page is replaced while the link loads, and asking it then can fail.
            text = (try? await shown.visibleText()) ?? ""
        }
        #expect(text.contains(message), "the link finds nothing: \(text)")
        #expect(!text.contains("Quince grove"), "Secret.md does not show")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    /// The address a page uses for `file`.
    private static func pageAddress(of file: URL) -> URL {
        var components = URLComponents()
        components.scheme = "margin"
        components.host = "file"
        components.path = file.path(percentEncoded: false)
        return components.url!
    }

    private static let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="60" height="30"><rect width="60" height="30" fill="teal"/></svg>
        """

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

extension ShownDocument {
    /// Writes `files` (path → contents) into a new folder of their own, then shows the one at `path`.
    fileprivate static func showing(files: [String: Data], opening path: String) async throws -> ShownDocument {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        for (name, contents) in files {
            let file = folder.appending(path: name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file)
        }
        return try await show(folder.appending(path: path))
    }

    /// Each image on the page, by its alternative text, with the width of the picture it loaded,
    /// or 0 when it loaded nothing.
    fileprivate func imageWidths() async throws -> [String: Int] {
        let script = """
            const images = [...document.images];
            await Promise.all(images.map(image => image.decode().catch(() => {})));
            return JSON.stringify(Object.fromEntries(
              images.map(image => [image.alt, image.complete ? image.naturalWidth : 0])));
            """
        let json = try #require(try await evaluate(script) as? String)
        return try JSONDecoder().decode([String: Int].self, from: Data(json.utf8))
    }
}
