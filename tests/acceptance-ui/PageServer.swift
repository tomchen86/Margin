import Foundation
import Network
import Synchronization
import XCTest

/// A server on 127.0.0.1, in the test runner, which the script of a page under test can tell something. What it hears,
/// and when, shows what the page still does once nothing of it is on screen (DOCUMENTS-17.1, VIEW-20.1). It can also
/// keep a page from ever finishing its loading (``holdPictureBack()``).
nonisolated final class PageServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "PageServer")
    private let heard = Mutex<[(path: String, time: Date)]>([])
    private let holdsPictureBack = Mutex(false)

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

    /// The address of a picture for a page to show. The server answers at once that it has none, until
    /// ``holdPictureBack()``.
    var picture: String { address + "/picture" }

    /// From now on answers for ``picture`` with a byte every other second and never the last one, so that a page that
    /// shows it never finishes loading.
    func holdPictureBack() {
        holdsPictureBack.withLock { $0 = true }
    }

    /// The paths it was asked for since `time`, in order.
    func paths(since time: Date = .distantPast) -> [String] {
        heard.withLock { $0.filter { $0.time > time }.map(\.path) }
    }

    /// Whether it is asked for `path` within `seconds` from now, or has been since `time`.
    func hears(_ path: String, within seconds: TimeInterval, since time: Date = .now) -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            if paths(since: time).contains(path) { return true }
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
            if let self, words.count > 1, words[1] == "/picture", holdsPictureBack.withLock({ $0 }) {
                send("HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: 1000000\r\n\r\n", on: connection)
                return
            }
            let response = "HTTP/1.1 204 No Content\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }

    /// Sends `text`, then a byte every other second for as long as the page takes them.
    private func send(_ text: String, on connection: NWConnection) {
        connection.send(
            content: Data(text.utf8),
            completion: .contentProcessed { [weak self] error in
                guard error == nil, let self else { return connection.cancel() }
                queue.asyncAfter(deadline: .now() + 2) { [weak self] in
                    if let self { send(".", on: connection) } else { connection.cancel() }
                }
            })
    }
}

/// A page that keeps busy, and what is left of it once it is closed.
extension DocumentBrowser {
    /// An HTML page whose script tells `server` four times a second that it runs (`/running`), and then what `note.txt`
    /// beside it says, or `nothing` if it can't read that, and whether its sound plays, such as `/before/playing`. A tap
    /// on its `Play` plays the sound, a second long, over and over. The page shows `pictures`, and says when it was
    /// loaded.
    ///
    /// It also asks where the owner is, again and again, a question that iOS never answers. So an app that passes it on, rather than
    /// refusing (HTML-8.1), never gets rid of the page once its script goes on as below.
    ///
    /// Once it is told that it goes, its script never comes to an end, and says `/leaving` four times a second. So an app
    /// that sends such a page elsewhere, rather than letting go of it, never gets rid of it, nor can it load it again:
    /// with `canReload`, the page leaves that out.
    static func busyPage(
        telling server: PageServer, showing pictures: [String] = [], canReload: Bool = false
    ) -> String {
        """
        <!doctype html><title>Kumquats</title><p>Kumquat orchard</p><p id="loaded"></p>
        <audio id="sound" src="data:audio/wav;base64,\(audio(seconds: 1).base64EncodedString())" loop></audio>
        <p><button onclick="sound.play()">Play</button></p>
        <p>\(pictures.map { "<img alt=\"picture\" src=\"\($0)\">" }.joined())</p>
        <script>
        let times = 0;
        loaded.textContent = "Loaded " + Date.now();
        navigator.geolocation.watchPosition(() => {}, () => {});
        setInterval(async () => {
          times += 1;
          navigator.geolocation.getCurrentPosition(() => {}, () => {});
          fetch("\(server.address)/running").catch(() => {});
          const note = await fetch("note.txt?" + times).then((answer) => answer.text(), () => "nothing");
          const state = sound.paused ? "silent" : "playing";
          fetch(`\(server.address)/${note}/${state}`).catch(() => {});
        }, 250);
        if (!\(canReload)) addEventListener("pagehide", () => {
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
    /// on, for 6 s, and loads nothing from it.
    static func assertPageEnded(_ server: PageServer, file: StaticString = #filePath, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 2)
        let late = Date.now
        Thread.sleep(forTimeInterval: 6)
        XCTAssertEqual(server.paths(since: late), [], "the closed page's script runs no more", file: file, line: line)
    }
}

extension XCUIApplication {
    /// The line of a page that keeps busy which says when it was loaded, in the reader or in View in Margin's sheet.
    var timeOfLoading: XCUIElement {
        webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Loaded '")).firstMatch
    }

    /// Checks that a page that keeps busy, which said `before` of its loading, still says so, and not for only as long as
    /// it would take to load anew.
    func assertNotLoadedAnew(_ before: String, file: StaticString = #filePath, line: UInt = #line) {
        let anew = NSPredicate(format: "label BEGINSWITH 'Loaded ' AND label != %@", before)
        XCTAssertFalse(
            webViews.staticTexts.matching(anew).firstMatch.appears(within: 1), "not loaded anew", file: file,
            line: line)
        XCTAssertEqual(timeOfLoading.label, before, "as it was", file: file, line: line)
    }

    /// Goes to the Home Screen for 3 s, and back to the app.
    func visitTheHomeScreen(file: StaticString = #filePath, line: UInt = #line) {
        XCUIDevice.shared.press(.home)
        let gone = NSPredicate { _, _ in self.state != .runningForeground }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)], timeout: 10), .completed,
            "the Home Screen shows", file: file, line: line)
        Thread.sleep(forTimeInterval: 3)
        comeBack(file: file, line: line)
    }
}
