import SwiftUI
import Testing
import UIKit

@testable import Margin

/// The alert about an address a page goes to by itself, over the app's own view of the document.
@MainActor
@Suite(.serialized) struct QuestionTests {
    let address = "https://margin.invalid/" + String(repeating: "x", count: 400)

    @Test func opensTheWholeAddressItShowsCut() async throws {
        let opened = Opened()
        let window = try show(opened)
        defer { window.isHidden = true }
        let alert = try await question()
        #expect(alert.message == "This page wants to open “\(address.prefix(300))…”.")
        try tap("Open", in: alert)
        #expect(opened.addresses == [address])
        #expect(questions.isEmpty)
    }

    @Test func goesWithItsDocument() async throws {
        let window = try show(Opened())
        defer { window.isHidden = true }
        _ = try await question()
        window.rootViewController = UIViewController()
        for _ in 0..<50 where !questions.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        #expect(questions.isEmpty)
    }

    // MARK: Helpers

    /// The addresses handed to the system, which gets none of them.
    @MainActor
    final class Opened {
        var addresses: [String] = []
    }

    /// Shows a document whose script goes to ``address`` as it loads, in a window of its own.
    private func show(_ opened: Opened) throws -> UIWindow {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "Page.html")
        try Data("<p>Kiwi grove</p><script>location = '\(address)'</script>".utf8).write(to: file)
        let openURL = OpenURLAction {
            opened.addresses.append($0.absoluteString)
            return .handled
        }
        let window = UIWindow(windowScene: try #require(scenes.first))
        window.rootViewController = UIHostingController(
            rootView: DocumentView(fileURL: file).environment(\.openURL, openURL))
        window.isHidden = false
        return window
    }

    private var scenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    }

    /// The alerts that show.
    private var questions: [UIAlertController] {
        scenes.flatMap(\.windows).filter { !$0.isHidden }
            .compactMap { $0.rootViewController?.presentedViewController as? UIAlertController }
    }

    /// The alert, once it shows, within 10 s.
    private func question() async throws -> UIAlertController {
        for _ in 0..<100 where questions.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        return try #require(questions.first)
    }

    /// Does what a tap on the button `title` does: no test inside the app can tap it, so this calls its handler, which
    /// UIKit has no public name for.
    private func tap(_ title: String, in alert: UIAlertController) throws {
        let button = try #require(alert.actions.first { $0.title == title })
        try #require(button.responds(to: NSSelectorFromString("handler")))
        let handler = try #require(button.value(forKey: "handler"))
        unsafeBitCast(handler as AnyObject, to: (@convention(block) (UIAlertAction) -> Void).self)(button)
    }
}
