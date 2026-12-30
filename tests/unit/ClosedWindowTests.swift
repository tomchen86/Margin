import SwiftUI
import Testing
import UIKit

@testable import Margin

/// A document in a window that iOS closes. SwiftUI says nothing of that to the document's view, only the scene does. No
/// test can end the app's own scene, so this one says that it has.
@MainActor
@Suite(.serialized) struct ClosedWindowTests {
    @Test func theDocumentGoesWithItsWindow() async throws {
        let server = try await ScriptServer.start()
        defer { server.stop() }
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).html")
        try Data("<script>setInterval(() => fetch('\(server.address)/on').catch(() => {}), 250)</script>".utf8).write(
            to: file)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: DocumentView(fileURL: file))
        window.makeKeyAndVisible()
        try #require(try await server.hears("/on"), "the page runs")

        NotificationCenter.default.post(name: UIScene.didDisconnectNotification, object: nil)
        try await Task.sleep(for: .seconds(1))
        let before = server.paths.count
        try await Task.sleep(for: .seconds(1))
        #expect(server.paths.count > before && !window.isHidden, "another window's end is none of its own")

        NotificationCenter.default.post(name: UIScene.didDisconnectNotification, object: scene)
        #expect(window.isHidden && window.windowScene !== scene)
        try await Task.sleep(for: .seconds(2))
        let after = server.paths.count
        try await Task.sleep(for: .seconds(2))
        #expect(server.paths.count == after, "the page runs no more")
    }
}
