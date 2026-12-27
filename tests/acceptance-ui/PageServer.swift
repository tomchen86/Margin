import Foundation
import Network
import Synchronization
import XCTest

/// A server on 127.0.0.1, in the test runner, which the script of a page under test can tell something. What it hears,
/// and when, shows what the page still does once nothing of it is on screen (DOCUMENTS-17.1, VIEW-20.1).
nonisolated final class PageServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "PageServer")
    private let heard = Mutex<[(path: String, time: Date)]>([])

    /// Starts a server on a port of its own.
    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in self?.answer(connection) }
        listener.start(queue: queue)
        for _ in 0..<50 where port == 0 { Thread.sleep(forTimeInterval: 0.1) }
        guard port != 0 else { throw URLError(.cannotConnectToHost) }
    }

    private var port: UInt16 { listener.port?.rawValue ?? 0 }

    /// Its address, to which a page adds what it has to tell, such as `/before`.
    var address: String { "http://127.0.0.1:\(port)" }

    /// The paths it was asked for since `time`, in order.
    func paths(since time: Date = .distantPast) -> [String] {
        heard.withLock { $0.filter { $0.time > time }.map(\.path) }
    }

    /// Whether it is asked for `path` within `seconds` from now.
    func hears(_ path: String, within seconds: TimeInterval) -> Bool {
        let start = Date.now
        while Date.now < start.addingTimeInterval(seconds) {
            if paths(since: start).contains(path) { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    func stop() {
        listener.cancel()
    }

    private func answer(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            // `GET /before HTTP/1.1`, then the headers.
            let words = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ", maxSplits: 2)
            if words.count > 1 { self?.heard.withLock { $0.append((String(words[1]), .now)) } }
            let response = "HTTP/1.1 204 No Content\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}

/// A page that keeps busy, and what is left of it once it is closed.
extension DocumentBrowser {
    /// An HTML page whose script tells `server` four times a second what `note.txt` beside it says, or `nothing` if it
    /// can't read that, and whether its sound plays, such as `/before/playing`. A tap on its `Play` plays the sound, a
    /// second long, over and over. The page says when it was loaded.
    ///
    /// Once it is told that it goes, its script never comes to an end, and says `/leaving` four times a second. So an app
    /// that sends such a page elsewhere, rather than letting go of it, never gets rid of it.
    static func busyPage(telling server: PageServer) -> String {
        """
        <!doctype html><title>Kumquats</title><p>Kumquat orchard</p><p id="loaded"></p>
        <audio id="sound" src="data:audio/wav;base64,\(audio(seconds: 1).base64EncodedString())" loop></audio>
        <p><button onclick="sound.play()">Play</button></p>
        <script>
        let times = 0;
        loaded.textContent = "Loaded " + Date.now();
        setInterval(async () => {
          times += 1;
          const note = await fetch("note.txt?" + times).then((answer) => answer.text(), () => "nothing");
          const state = sound.paused ? "silent" : "playing";
          fetch(`\(server.address)/${note}/${state}`).catch(() => {});
        }, 250);
        addEventListener("pagehide", () => {
          while (true) {
            navigator.sendBeacon("\(server.address)/leaving");
            const next = performance.now() + 250;
            while (performance.now() < next);
          }
        });
        </script>

        """
    }

    /// Checks that a page that told `server` something four times a second tells it nothing from 2 s after it was closed
    /// on, for 6 s.
    static func assertPageEnded(_ server: PageServer, file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 2)
        let late = Date.now
        Thread.sleep(forTimeInterval: 6)
        XCTAssertEqual(server.paths(since: late), [], "the closed page's script runs no more", file: file, line: line)
    }
}
