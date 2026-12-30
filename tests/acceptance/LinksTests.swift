import AVFoundation
import CoreFoundation
import Foundation
import MarginReader
import Network
import Synchronization
import Testing
import UIKit

/// docs/specs/links/spec.md, through the reader: frames from the web, and links to files WebKit
/// shows, checked in the page.
@MainActor
@Suite(.serialized)
struct LinksTests {
    // MARK: Frames

    @Test("[LINKS-2.1] loads a Markdown document's https: frame in the page, and hands nothing to the browser")
    func loadsAMarkdownDocumentsWebFrame() async throws {
        let server = try await LoopbackServer.start()
        defer { server.stop() }
        let opened = Opened()
        let shown = try await Self.show(
            "# Notes\n\nLychee orchard\n\n<iframe src=\"https://127.0.0.1:\(server.port)/embed\"></iframe>\n",
            named: "Notes.md", opened: opened)
        defer { shown.close() }
        // A frame from 127.0.0.1 can't prove itself with a certificate, but asking for it opens a
        // connection, which a frame the reader cancels or hands away never does.
        #expect(await server.connects(within: 10), "the reader asks for the frame: \(server.received)")
        #expect(opened.addresses.isEmpty, "and hands nothing to the browser: \(opened.addresses)")
    }

    @Test("[LINKS-2.1] loads an HTML document's http: and https: frames in the page, and hands nothing to the browser")
    func loadsAnHTMLDocumentsWebFrames() async throws {
        let server = try await LoopbackServer.start()
        defer { server.stop() }
        let opened = Opened()
        let shown = try await Self.show(
            "<!doctype html><title>Page</title><p>Kumquat orchard</p>\n"
                + "<iframe src=\"http://127.0.0.1:\(server.port)/plain\"></iframe>\n"
                + "<iframe src=\"https://127.0.0.1:\(server.port)/secure\"></iframe>\n",
            named: "Page.html", opened: opened)
        defer { shown.close() }
        // The https: frame alone can open two connections, as WebKit retries the failed handshake, so
        // the request for /plain is what shows the http: frame was asked for.
        #expect(await server.connects(within: 10, count: 2), "the reader asks for both frames: \(server.received)")
        #expect(server.received.contains { $0.hasPrefix("GET /plain ") }, "the http: frame by its address")
        #expect(opened.addresses.isEmpty, "and hands nothing to the browser: \(opened.addresses)")
    }

    @Test("[LINKS-13.1] neither loads a frame a Markdown document can't have nor hands it to the browser")
    func keepsABlockedFrameOutOfTheBrowser() async throws {
        let server = try await LoopbackServer.start()
        defer { server.stop() }
        let opened = Opened()
        // An https: frame beside it, which the page may load, shows the server would see a frame.
        let shown = try await Self.show(
            "# Notes\n\nLychee orchard\n\n<iframe src=\"http://127.0.0.1:\(server.port)/blocked\"></iframe>\n\n"
                + "<iframe src=\"https://127.0.0.1:\(server.port)/allowed\"></iframe>\n",
            named: "Notes.md", opened: opened)
        defer { shown.close() }
        #expect(await server.connects(within: 10), "the https: frame beside it is asked for: \(server.received)")
        try await Task.sleep(for: .seconds(2))
        #expect(
            !server.received.contains { $0.hasPrefix("GET /blocked ") },
            "an http: frame in Markdown isn't asked for: \(server.received)")
        #expect(opened.addresses.isEmpty, "nor handed to the browser: \(opened.addresses)")
    }

    // MARK: Files WebKit shows

    @Test(
        "[LINKS-5.2] shows a linked PDF, audio, or video file as WebKit shows it, with Go Back",
        arguments: ["Leaflet.pdf", "Birdsong.wav", "Clip.mp4"])
    func showsMediaAsWebKitDoes(name: String) async throws {
        let shown = try await Self.show(
            "# Notes\n\nLychee orchard: [the file](\(name))\n", named: "Notes.md", opened: Opened())
        defer { shown.close() }
        let folder = shown.reader.documentURL.deletingLastPathComponent()
        try await Self.contents(of: name).write(to: folder.appending(path: name))
        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        var file: String?
        for _ in 0..<50 where file != name {
            try await Task.sleep(for: .milliseconds(200))
            file = shown.reader.shownFile?.lastPathComponent
        }
        #expect(file == name, "the reader shows \(name), not a message: \(String(describing: file))")
        #expect(shown.reader.canGoBack, "with Go Back")
        if !name.hasSuffix(".pdf") {
            // WebKit shows a media file in a page of its own, as a player.
            var players = 0
            for _ in 0..<25 where players == 0 {
                try await Task.sleep(for: .milliseconds(200))
                players =
                    (try? await shown.evaluate("return document.querySelectorAll('video, audio').length") as? Int)
                    ?? 0
            }
            #expect(players == 1, "WebKit's player shows \(name)")
        }
    }

    /// iOS names no type for these, so WebKit has to be told one it knows.
    @Test(
        "[LINKS-5.2] [LINKS-14.1] shows audio that iOS names no type for in WebKit's player, which can play all of it",
        arguments: ["Birdsong.caf", "Birdsong.aifc", "Birdsong.m4b"])
    func playsAudioOfOtherKinds(name: String) async throws {
        let shown = try await Self.show(
            "# Notes\n\nLychee orchard: [the file](\(name))\n", named: "Notes.md", opened: Opened())
        defer { shown.close() }
        let folder = shown.reader.documentURL.deletingLastPathComponent()
        try await Self.contents(of: name).write(to: folder.appending(path: name))
        #expect(try await Self.follow(to: name, in: shown), "the reader shows \(name), not a message")
        #expect(shown.reader.canGoBack, "with Go Back")
        let players = await Self.players(in: shown)
        let text = try await shown.visibleText()
        try #require(players == 1, "WebKit's player shows it, not its bytes as text: \(text.prefix(40))")
        try await Task.sleep(for: .seconds(1))
        #expect(
            try await shown.evaluate("return document.querySelector('video, audio').paused") as? Bool == true,
            "it doesn't play by itself")

        // What a tap on its Play does. Its time may stand still on a machine with no sound output, so what the player
        // has of the file is the check: enough to play it to its end (4), two seconds, and no error.
        _ = try await shown.evaluate("document.querySelector('video, audio').play().catch(() => {}); return true")
        let look = """
            const player = document.querySelector("video, audio");
            return [player.readyState, player.duration || 0, player.error ? player.error.code : 0];
            """
        var found: [Double] = []
        for _ in 0..<50 where found.first != 4 {
            try await Task.sleep(for: .milliseconds(200))
            found = try await shown.evaluate(look) as? [Double] ?? []
        }
        try #require(found.count == 3, "the player says what it has: \(found)")
        #expect(
            found[0] == 4 && abs(found[1] - 2) < 0.2 && found[2] == 0,
            "the player can play the file, 2 s, to its end: \(found)")
    }

    /// By their names, iOS takes the first four for audio, video, and an image. WebKit shows none of these kinds on
    /// iOS. It does show MP4, but there is no film in the last one, until a film takes its place.
    @Test(
        "[LINKS-5.2] says it can't show an image, audio, or video file that WebKit can't, and shows none as its bytes",
        arguments: ["Birdsong.mp2", "Clip.mpg", "Clip.ts", "Poster.psd", "Broken.mp4"])
    func saysItCantShowWhatWebKitCant(name: String) async throws {
        let shown = try await Self.show(
            "# Notes\n\nLychee orchard: [the file](\(name))\n", named: "Notes.md", opened: Opened())
        defer { shown.close() }
        let folder = shown.reader.documentURL.deletingLastPathComponent()
        try await Self.contents(of: name).write(to: folder.appending(path: name))
        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        let message = "Margin can’t show “\(name)”."
        let lines = await shown.lines(once: message)
        #expect(lines == [message], "the reader says so, and shows no text and no player: \(lines)")
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        try #require(shown.reader.canGoBack, "with Go Back")
        shown.reader.goBack()
        for _ in 0..<50 where shown.reader.shownName != "Notes" { try await Task.sleep(for: .milliseconds(200)) }
        #expect(shown.reader.shownName == "Notes" && !shown.reader.canGoBack, "which returns to the document at once")

        guard name == "Broken.mp4" else { return }
        try await Self.contents(of: "Clip.mp4").write(to: folder.appending(path: name))
        #expect(try await Self.follow(to: name, in: shown), "the link leads to the film that is there now")
        #expect(await Self.players(in: shown) == 1, "in WebKit's player")
    }

    /// iOS takes a `.ts` file for video by its name. The last two start with a `G`, as each packet of an MPEG transport
    /// stream does: one is longer than three packets, and in Big5, the other shorter than one.
    @Test(
        "[LINKS-5.2] shows a linked TypeScript file as its text, as it does JavaScript",
        arguments: ["main.js", "index.ts", "Generics.ts", "Guava.ts"])
    func showsTypeScriptAsText(name: String) async throws {
        let shown = try await Self.show(
            "# Notes\n\nLychee orchard: [the file](\(name))\n", named: "Notes.md", opened: Opened())
        defer { shown.close() }
        let folder = shown.reader.documentURL.deletingLastPathComponent()
        try await Self.contents(of: name).write(to: folder.appending(path: name))
        #expect(try await Self.follow(to: name, in: shown), "the reader shows \(name), not a message")
        let line = Self.line(of: name)
        let lines = await shown.lines(once: line)
        try #require(Set(lines) == [line], "its text, decoded as the reader decodes any: \(lines.prefix(2))")
        // WebKit would show the bytes too, on a page of its own and in another font.
        let family = try #require(try await shown.style("font-family", of: line))
        #expect(family.hasPrefix("ui-monospace"), "on the reader's page, in the system's monospaced font: \(family)")
    }

    /// The message is for a link that leads to such a file, not for a page that holds one.
    @Test("[HTML-1.2] keeps a page that holds a film with nothing in it and a file WebKit can't show")
    func keepsAPageThatHoldsWhatWebKitCantShow() async throws {
        let shown = try await Self.show(
            "<!doctype html><title>Page</title><p>Kumquat orchard</p>\n", named: "Page.html", opened: Opened())
        defer { shown.close() }
        let folder = shown.reader.documentURL.deletingLastPathComponent()
        for name in ["Broken.mp4", "Poster.psd"] {
            try await Self.contents(of: name).write(to: folder.appending(path: name))
        }
        _ = try await shown.evaluate(
            """
            for (const [tag, src] of [["video", "Broken.mp4"], ["iframe", "Poster.psd"]]) {
              document.body.append(Object.assign(document.createElement(tag), { src }));
            }
            return true
            """)
        // Not in the page, as `settle` waits: that never ends if a message takes the page's place.
        try await Task.sleep(for: .seconds(3))
        let lines = await shown.lines(once: "Kumquat orchard")
        #expect(lines == ["Kumquat orchard"], "the reader still shows the page: \(lines)")
        #expect(shown.reader.shownFile?.lastPathComponent == "Page.html" && !shown.reader.canGoBack, "and no other")
    }

    @Test(
        "[LINKS-14.1] leaves a document's own video and audio as written, autoplay and all",
        arguments: ["Page.html", "Notes.md"])
    func leavesADocumentsOwnMediaAsWritten(name: String) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for media in ["Clip.mp4", "Birdsong.wav"] {
            try await Self.contents(of: media).write(to: folder.appending(path: media))
        }
        let file = folder.appending(path: name)
        let markup =
            "<p>Lychee orchard</p>\n\n<video src=\"Clip.mp4\" autoplay muted></video>\n\n"
            + "<audio src=\"Birdsong.wav\" autoplay></audio>\n"
        try Data(markup.utf8).write(to: file)
        let shown = try await ShownDocument.show(file)
        defer { shown.close() }
        let found =
            try await shown.evaluate(
                """
                return [...document.querySelectorAll("video, audio")].map((media) =>
                  [media.tagName.toLowerCase(), media.hasAttribute("autoplay"), media.hasAttribute("playsinline")]);
                """) as? [[Any]]
        let rows = try #require(found, "the page's video and audio")
        let media: [String] = rows.map { row in
            let autoplay = (row[1] as? Bool) == true ? " autoplay" : ""
            let playsInline = (row[2] as? Bool) == true ? " playsinline" : ""
            return "\(row[0])\(autoplay)\(playsInline)"
        }
        #expect(
            media == ["video autoplay", "audio autoplay"],
            "\(name)'s own video and audio keep autoplay, and the video gets no playsinline: \(media)")
    }

    // MARK: Files that can't be read

    @Test(
        "[LINKS-15.1] says why a linked file in Margin's own folder can't be read, and offers no folder",
        arguments: ["Locked.md", "Locked.html", "Locked.txt", "Locked.png", "Locked.psd", "Locked.zip"])
    func saysWhyALinkedFileCantBeRead(name: String) async throws {
        // No folder is left to ask for there: Margin's own folder is the app's.
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appending(path: "Margin test \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try ShownDocument.lockedFile(named: name, in: folder)
        let notes = folder.appending(path: "Notes.md")
        try Data("# Notes\n\nLychee orchard: [the file](\(name))\n".utf8).write(to: notes)
        let shown = try await ShownDocument.show(notes)
        defer { shown.close() }
        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        // An archive is of no kind the reader shows, whether or not it can be read. What WebKit makes of an image shows
        // only once it can be read, so a `.psd` is answered as a `.png` is.
        let canShow = !name.hasSuffix(".zip")
        let message = canShow ? "Margin can’t open “\(name)”." : "Margin can’t show “\(name)”."
        let lines = await shown.lines(once: message)
        if canShow {
            #expect(lines.contains(message), "the reader says so in place of \(name): \(lines)")
            #expect(lines.contains(ShownDocument.noPermission), "with the reason: \(lines)")
        } else {
            #expect(lines == [message], "the reader says that, with no reason and no Try Again: \(lines)")
        }
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        #expect(shown.reader.canGoBack, "and Go Back")
        #expect(shown.reader.folderToOffer == nil, "and no folder to ask for")
    }

    // MARK: Fixtures

    /// The addresses the reader handed to another app, such as the browser.
    final class Opened {
        var addresses: [URL] = []
    }

    private static func show(_ text: String, named name: String, opened: Opened) async throws -> ShownDocument {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try Data(text.utf8).write(to: file)
        return try await ShownDocument.show(file, openExternally: { opened.addresses.append($0) })
    }

    /// Clicks the page's link, and answers whether the reader shows the file `name`, and no message, within 10 s.
    private static func follow(to name: String, in shown: ShownDocument) async throws -> Bool {
        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        for _ in 0..<50 where shown.reader.shownFile?.lastPathComponent != name {
            try await Task.sleep(for: .milliseconds(200))
        }
        return shown.reader.shownFile?.lastPathComponent == name
    }

    /// How many players the page holds, once it holds one, or after 5 s.
    private static func players(in shown: ShownDocument) async -> Int {
        var players = 0
        for _ in 0..<25 where players == 0 {
            // A page that is being replaced can fail to answer.
            players =
                (try? await shown.evaluate("return document.querySelectorAll('video, audio').length") as? Int) ?? 0
            if players == 0 { try? await Task.sleep(for: .milliseconds(200)) }
        }
        return players
    }

    /// The line that a text file called `name` holds, once or over and over.
    private static func line(of name: String) -> String {
        switch name {
        case "Generics.ts": "Generics.of<Guava>() // 今天天氣很好，我們去公園散步。"
        case "Guava.ts": "Guava.grow()"
        default: "export const fruit = \"番石榴\""
        }
    }

    /// A small file of the kind `name`'s extension says: a one-page PDF, a tenth of a second of WAV
    /// audio, two seconds of silence of another kind, a second of MP4 video, an MPEG transport stream for
    /// `Clip.ts`, or a text file. For any other name, and for `Broken.mp4`, a text file too.
    private static func contents(of name: String) async throws -> Data {
        switch (name as NSString).pathExtension {
        case "pdf":
            return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 100)).pdfData { context in
                context.beginPage()
                ("Pomelo leaflet" as NSString).draw(at: CGPoint(x: 10, y: 10), withAttributes: nil)
            }
        case "wav":
            let samples = 800
            var data = Data()
            func append<T: FixedWidthInteger>(_ value: T) {
                withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
            }
            data.append(contentsOf: Array("RIFF".utf8))
            append(UInt32(36 + samples))
            data.append(contentsOf: Array("WAVEfmt ".utf8))
            append(UInt32(16))
            append(UInt16(1))
            append(UInt16(1))
            append(UInt32(8000))
            append(UInt32(8000))
            append(UInt16(1))
            append(UInt16(8))
            data.append(contentsOf: Array("data".utf8))
            append(UInt32(samples))
            data.append(contentsOf: [UInt8](repeating: 128, count: samples))
            return data
        case "caf", "aifc", "m4b":
            return try silence(named: name)
        case "mp2":
            // MPEG audio, layer II, mono at 48 kHz and 32 kbit/s: frames of 96 bytes and 24 ms, all of them silent.
            let frame: [UInt8] = [0xFF, 0xFD, 0x14, 0xC0] + [UInt8](repeating: 0, count: 92)
            return Data(repeatElement(frame, count: 84).joined())
        case "mp4" where name != "Broken.mp4":
            return try await video()
        case "ts" where name == "Clip.ts":
            return transportStream()
        case "ts" where name == "Generics.ts":
            let big5 = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue))
            let lines = String(repeating: line(of: name) + "\n", count: 12)
            return try #require(lines.data(using: String.Encoding(rawValue: big5)))
        default:
            return Data((line(of: name) + "\n").utf8)
        }
    }

    /// An MPEG transport stream: packets of 188 bytes that each start with `0x47`, first the two tables that say it holds
    /// one sound, each with its checksum, then 18 packets with nothing in them, as a stream has to fill its time.
    private static func transportStream() -> Data {
        let tables: [[UInt8]] = [
            [0x47, 0x40, 0, 0x10, 0, 0, 0xB0, 13, 0, 1, 0xC1, 0, 0, 0, 1, 0xE1, 0, 0xE8, 0xF9, 0x5E, 0x7D],
            [
                0x47, 0x41, 0, 0x10, 0, 2, 0xB0, 18, 0, 1, 0xC1, 0, 0, 0xE1, 1, 0xF0, 0, 3, 0xE1, 1, 0xF0, 0, 0x8D,
                0xFF, 0x34, 0x11,
            ],
        ]
        let packets = tables + Array(repeating: [0x47, 0x1F, 0xFF, 0x10], count: 18)
        return Data(packets.flatMap { $0 + [UInt8](repeating: 0xFF, count: 188 - $0.count) })
    }

    /// Two seconds of silence in a file of the kind `name`'s extension says, written by AVFoundation: AAC for `.m4b`,
    /// which is what an audiobook holds, and otherwise the plain samples.
    private static func silence(named name: String) throws -> Data {
        let isBook = name.hasSuffix(".m4b")
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // AVFoundation writes an audiobook under the name of its twin, `.m4a`.
        let url = folder.appending(path: isBook ? "Birdsong.m4a" : name)
        let samples = try #require(
            AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44100, channels: 1, interleaved: true))
        let settings: [String: Any] =
            isBook
            ? [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1]
            : samples.settings
        let silence = try #require(AVAudioPCMBuffer(pcmFormat: samples, frameCapacity: 88200))
        silence.frameLength = silence.frameCapacity
        do {
            // The file is whole once this is gone.
            let file = try AVAudioFile(
                forWriting: url, settings: settings, commonFormat: .pcmFormatInt16, interleaved: true)
            try file.write(from: silence)
        }
        return try Data(contentsOf: url)
    }

    /// A second of 64 × 64 grey video, H.264 in MP4, written by AVFoundation, which gets up to 5 s for
    /// each frame and 10 s to finish: a writer that can't write fails the test rather than holding it up.
    nonisolated private static func video() async throws -> Data {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        nonisolated(unsafe) let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64,
            ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            for _ in 0..<500 where !input.isReadyForMoreMediaData && writer.status == .writing {
                try await Task.sleep(for: .milliseconds(10))
            }
            guard input.isReadyForMoreMediaData, writer.status == .writing else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
            var buffer: CVPixelBuffer?
            if let pool = adaptor.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) }
            guard let buffer else { throw CocoaError(.fileWriteUnknown) }
            CVPixelBufferLockBaseAddress(buffer, [])
            memset(CVPixelBufferGetBaseAddress(buffer), 128, CVPixelBufferGetDataSize(buffer))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10)) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        }
        input.markAsFinished()
        writer.finishWriting {}
        for _ in 0..<1000 where writer.status == .writing { try await Task.sleep(for: .milliseconds(10)) }
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        return try Data(contentsOf: url)
    }
}

/// A server on 127.0.0.1 that answers any connection with a small HTML page, and keeps what each
/// connection sent first: an HTTP request, or, for https:, the start of a TLS handshake, which
/// fails, as 127.0.0.1 has no certificate, unless the server is told to answer https:
/// (``LoopbackCertificate``).
nonisolated final class LoopbackServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "LoopbackServer")
    private let requests = Mutex<[String]>([])
    private let page: String

    private init(listener: NWListener, page: String) {
        self.listener = listener
        self.page = page
    }

    /// A server listening on a port of its own, over https: if it is `secure`, that answers with `page`.
    static func start(secure: Bool = false, page: String = "<!doctype html><p>Embedded</p>") async throws
        -> LoopbackServer
    {
        let parameters = secure ? NWParameters(tls: try LoopbackCertificate.options()) : .tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let server = LoopbackServer(listener: try NWListener(using: parameters), page: page)
        server.listener.newConnectionHandler = { [weak server] connection in server?.answer(connection) }
        server.listener.start(queue: server.queue)
        for _ in 0..<50 where server.port == 0 { try await Task.sleep(for: .milliseconds(100)) }
        try #require(server.port != 0, "the server listens")
        return server
    }

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    /// What each connection sent first, in order.
    var received: [String] { requests.withLock { $0 } }

    /// Whether at least `count` connections come within `seconds`.
    func connects(within seconds: Double, count: Int = 1) async -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        while received.count < count, Date.now < deadline { try? await Task.sleep(for: .milliseconds(100)) }
        return received.count >= count
    }

    func stop() {
        listener.cancel()
    }

    private func answer(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else { return connection.cancel() }
            requests.withLock { $0.append(data.map { String(decoding: $0, as: UTF8.self) } ?? "") }
            let body = page
            let response =
                "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(body.utf8.count)\r\n"
                + "Connection: close\r\n\r\n\(body)"
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
