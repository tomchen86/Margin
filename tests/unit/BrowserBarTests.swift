import SwiftUI
import Testing
import UIKit

@testable import Margin

/// The bar that would take the taps on the document browser's arrow, in windows built as `DocumentGroup` builds the
/// app's: a navigation controller, in which the document takes the browser's place.
@MainActor
@Suite(.serialized) struct BrowserBarTests {
    @Test func eachWindowShowsItsBarWhileItShowsADocument() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try Data("Kumquat orchard".utf8).write(to: file)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let windows = [UIWindow(windowScene: scene), UIWindow(windowScene: scene)]
        defer { for window in windows { window.isHidden = true } }
        let controllers = windows.map { window in
            let navigation = UINavigationController(rootViewController: UIViewController())
            window.rootViewController = navigation
            window.makeKeyAndVisible()
            return navigation
        }
        let bars = controllers.map(\.navigationBar)
        #expect(bars.map(\.isHidden) == [true, true], "from the start")
        for navigation in controllers {
            navigation.pushViewController(UIHostingController(rootView: DocumentView(fileURL: file)), animated: false)
        }
        await wait { bars.map(\.isHidden) == [false, false] }
        #expect(bars.map(\.isHidden) == [false, false], "with a document")
        for window in windows {
            window.isHidden = true
            window.isHidden = false
        }
        #expect(bars.map(\.isHidden) == [false, false], "still, once it has been hidden and comes back")
        controllers[0].popViewController(animated: false)
        await wait { bars.map(\.isHidden) == [true, false] }
        #expect(bars.map(\.isHidden) == [true, false], "once it has closed, in its window alone")
    }

    /// Waits up to 10 s for `condition`.
    private func wait(for condition: () -> Bool) async {
        for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(100)) }
    }
}
