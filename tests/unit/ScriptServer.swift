import Foundation
import Network
import Synchronization
import Testing

/// A server on 127.0.0.1 for a page's script to talk to. It keeps each path it is asked for and answers with nothing:
/// at once, a path that starts with `/late` a second later, and one that starts with `/never` not at all.
nonisolated final class ScriptServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "ScriptServer")
    private let heard = Mutex<[String]>([])
    /// The connections with an answer still to come, which would end without a holder.
    private let waiting = Mutex<[NWConnection]>([])

    private init(listener: NWListener) {
        self.listener = listener
    }

    static func start() async throws -> ScriptServer {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let server = ScriptServer(listener: try NWListener(using: parameters))
        server.listener.newConnectionHandler = { [weak server] connection in server?.answer(connection) }
        server.listener.start(queue: server.queue)
        for _ in 0..<50 where server.port == 0 { try await Task.sleep(for: .milliseconds(100)) }
        try #require(server.port != 0, "the server listens")
        return server
    }

    private var port: UInt16 { listener.port?.rawValue ?? 0 }

    /// Its address, to which a page adds a path.
    var address: String { "http://127.0.0.1:\(port)" }

    /// The paths it was asked for, in order.
    var paths: [String] { heard.withLock { $0 } }

    /// Waits up to 15 s until it has been asked for `path`.
    func hears(_ path: String) async throws -> Bool {
        for _ in 0..<150 where !paths.contains(path) { try await Task.sleep(for: .milliseconds(100)) }
        return paths.contains(path)
    }

    func stop() {
        listener.cancel()
        for connection in waiting.withLock({ $0 }) { connection.cancel() }
    }

    private func answer(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            // `GET /on HTTP/1.1`, then the headers.
            let words = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ", maxSplits: 2)
            guard let self, words.count > 1 else { return connection.cancel() }
            heard.withLock { $0.append(String(words[1])) }
            waiting.withLock { $0.append(connection) }
            if words[1].hasPrefix("/never") { return }
            queue.asyncAfter(deadline: .now() + (words[1].hasPrefix("/late") ? 1 : 0)) {
                let response = "HTTP/1.1 204 No Content\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
                connection.send(
                    content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
    }
}
