import Foundation
import Testing
import WebKit

@testable import MarginReader

/// What ends as the reader closes, whatever waits for the page by then, and when a load the app has begun is over,
/// although `WebPage` never hears of its end. What a server still hears shows whether a page runs on: it can outlive
/// its reader. A wrong app could wait for good, so each test has its time.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1))) struct ReaderClosingTests {
    let folder = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString, directoryHint: .isDirectory)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    // MARK: Closing

    /// A page whose script never ends answers no script of the app's either, and would be held by whoever waits for
    /// that.
    @Test(arguments: ["View Source", "Contents"])
    func aPageWhoseScriptNeverEndsGoesWhileTheAppAsksItForSomething(_ what: String) async throws {
        let server = try await ScriptServer.start()
        defer { server.stop() }
        let file = try write("# Lychees\n\nKumquat orchard\n", to: "Notes.md")
        try await closeAndExpectSilence(server) {
            let reader = Reader(documentURL: file, grants: FolderGrants(defaultsKey: nil))
            try await reader.load()
            try await wait("the reader reads the page's headings") { !reader.headings.isEmpty }
            // No script of a Markdown document runs, but one of a frame from the web does, in the same process.
            _ = try await reader.page.callJavaScript(
                """
                setTimeout(() => {
                  while (true) {
                    navigator.sendBeacon(address + "/on");
                    const next = performance.now() + 250;
                    while (performance.now() < next);
                  }
                }, 200);
                return true;
                """, arguments: ["address": server.address], contentWorld: .defaultClient)
            try #require(try await server.hears("/on"), "a script on the page never ends")
            // As the app does it.
            if what == "Contents" {
                Task { await reader.go(to: reader.headings[0]) }
            } else {
                Task { try? await reader.showSource(true) }
            }
            try await Task.sleep(for: .milliseconds(500))
            return reader
        }
    }

    /// Each of these waits for a page that never finishes loading.
    @Test(arguments: ["the document", "the page again"])
    func aPageStillLoadingGoes(_ what: String) async throws {
        let server = try await ScriptServer.start()
        defer { server.stop() }
        let file = try write(
            """
            <!doctype html><p>Kumquat orchard</p><p id="end"></p>
            <script>setInterval(() => fetch("\(server.address)/on").catch(() => {}), 250)</script>
            """, to: "Page.html")
        var load: Task<Void, any Error>?
        try await closeAndExpectSilence(server) {
            let reader = Reader(documentURL: file, grants: FolderGrants(defaultsKey: nil))
            let slow = #"<img src="\#(server.address)/never">"#
            if what == "the document" {
                try Data((try String(contentsOf: file, encoding: .utf8) + slow).utf8).write(to: file)
                load = Task { try await reader.load() }
            } else {
                try await reader.load()
                try Data((try String(contentsOf: file, encoding: .utf8) + slow).utf8).write(to: file)
                load = Task { try await reader.reload() }
            }
            try #require(try await server.hears("/never"), "the page waits for its image")
            #expect(reader.page.isLoading)
            return reader
        }
        // Would never end if the app still waited.
        await expectCancelled(try #require(load))
    }

    /// A file on its way as the document closes, however far it has got, be it that the page waits for the next piece.
    @Test(arguments: [0, 1], [false, true])
    func nothingGoesThroughAClosedGate(resultsBefore: Int, isWaiting: Bool) async throws {
        let gate = Gate()
        let (results, continuation) = AsyncThrowingStream<URLSchemeTaskResult, any Error>.makeStream()
        let all: [URLSchemeTaskResult] = [.response(URLResponse()), .data(Data("Kumquat orchard".utf8))]
        for result in all.prefix(isWaiting ? resultsBefore : all.count) { continuation.yield(result) }
        var replies = ReaderSchemeHandler.Replies(results: results, gate: gate).makeAsyncIterator()
        for _ in 0..<resultsBefore {
            let result = try await replies.next(isolation: MainActor.shared)
            #expect(result != nil)
        }
        let closing = Task {
            // The main actor is free once the page waits below.
            gate.close()
            if isWaiting { continuation.yield(all[resultsBefore]) }
            continuation.finish()
        }
        if !isWaiting { await closing.value }
        await #expect(throws: URLError(.cancelled)) { try await replies.next(isolation: MainActor.shared) }
    }

    @Test func aClosedReaderAnswersNothing() async throws {
        let file = try write("Kumquat orchard", to: "Notes.txt")
        let gate = Gate()
        let handler = ReaderSchemeHandler(
            documentURL: file, grants: .none, onlyTheDocument: false, messages: MessagePages(), gate: gate,
            outOfReach: { _, _, _ in })
        for isClosed in [false, true] {
            if isClosed { gate.close() }
            for url in [ReaderScheme.pageURL(for: file), ReaderScheme.appURL("text.css")] {
                var results = 0
                do {
                    for try await _ in handler.reply(for: URLRequest(url: url)) { results += 1 }
                } catch {
                    #expect(isClosed, "\(error)")
                }
                #expect(results == (isClosed ? 0 : 2), "\(url)")
            }
        }
    }

    // MARK: The end of a load

    /// The page's own requests go on once the page has loaded, and the app no longer waits.
    @Test func aLoadsEndStopsNothing() async throws {
        let server = try await ScriptServer.start()
        defer { server.stop() }
        let reader = try reader(
            for: """
                <!doctype html><p>Kumquat orchard</p>
                <script>
                addEventListener("load", () => {
                  fetch("\(server.address)/late").then(() => { window.answer = "came" }, () => { window.answer = "stopped" });
                });
                </script>
                """)
        for again in [false, true] {
            if again { try await reader.reload() } else { try await reader.load() }
            #expect(!reader.page.isLoading)
            var answer: String?
            for _ in 0..<30 where answer == nil {
                try await Task.sleep(for: .milliseconds(100))
                answer = try await reader.page.callJavaScript("return window.answer") as? String
            }
            #expect(answer == "came", "loaded again: \(again)")
        }
    }

    @Test func aLoadThatAnotherOvertakesIsOver() async throws {
        let server = try await ScriptServer.start()
        defer { server.stop() }
        try write("<!doctype html><p>Kiwi grove</p>", to: "Other.html")
        let reader = try reader(
            for: "<!doctype html><a href='Other.html'>other</a><img src='\(server.address)/never'>")
        let load = Task { try await reader.load() }
        try #require(try await server.hears("/never"), "the page waits for its image")
        _ = try await reader.page.callJavaScript("document.querySelector('a').click(); return true")
        // Whether it was over once the other page began or once that was there is WebKit's to say.
        try await end(of: load)
        try await wait("the link leads to Other.html") { reader.shownName == "Other" }
    }

    @Test func aWaitThatIsCancelledStopsTheLoad() async throws {
        let server = try await ScriptServer.start()
        defer { server.stop() }
        let reader = try reader(for: "<!doctype html><p>Kumquat orchard</p><img src='\(server.address)/never'>")
        let load = Task { try await reader.load() }
        try #require(try await server.hears("/never"), "the page waits for its image")
        #expect(reader.page.isLoading)
        load.cancel()
        await expectCancelled(load)
        try await wait("nothing loads any more") { !reader.page.isLoading }
    }

    // MARK: Helpers

    /// Lets go of the reader `open` returns as the app does when its document closes, and checks that its page tells
    /// `server` nothing from 2 s on, for 3 s.
    private func closeAndExpectSilence(_ server: ScriptServer, open: () async throws -> Reader) async throws {
        try await open().close()
        try await Task.sleep(for: .seconds(2))
        let before = server.paths.count
        try await Task.sleep(for: .seconds(3))
        #expect(Array(server.paths.dropFirst(before)) == [], "the closed page runs no more")
    }

    /// Waits until `load` ends. The time of a test that is up cancels only the test itself, not a task it has begun.
    private func end(of load: Task<Void, any Error>) async throws {
        try await withTaskCancellationHandler {
            try await load.value
        } onCancel: {
            load.cancel()
        }
    }

    private func expectCancelled(_ load: Task<Void, any Error>) async {
        await #expect(throws: CancellationError.self) { try await end(of: load) }
        #expect(!Task.isCancelled, "it has ended by itself")
    }

    private func reader(for page: String) throws -> Reader {
        Reader(documentURL: try write(page, to: "Page.html"), grants: FolderGrants(defaultsKey: nil))
    }

    @discardableResult
    private func write(_ text: String, to name: String) throws -> URL {
        let file = folder.appending(path: name)
        try Data(text.utf8).write(to: file)
        return file
    }

    /// Waits up to 10 s for `condition`.
    private func wait(_ what: Comment, for condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
        try #require(condition(), what)
    }
}
