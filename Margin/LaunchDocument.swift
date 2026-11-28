#if DEBUG
    import UIKit
    import UniformTypeIdentifiers

    /// The UI tests' way past the document browser: with the launch argument
    /// `-OpenDocument <path>`, the app opens the file at `path` once the document browser shows,
    /// handing it to the browser's delegate as the browser does when the owner taps a file, so it
    /// opens in the same document scene. With the argument given more than once, the next file opens
    /// each time the owner closes a document and the browser shows again. A file the browser shows as
    /// unavailable is not handed over. Debug builds only (`#if DEBUG`); a Release build ignores the
    /// argument.
    @MainActor
    enum LaunchDocument {
        static func openIfAsked() {
            let arguments = ProcessInfo.processInfo.arguments
            let urls = arguments.indices.dropLast().filter { arguments[$0] == "-OpenDocument" }
                .map { URL(filePath: arguments[$0 + 1]) }
            guard !urls.isEmpty else { return }
            Task {
                for url in urls {
                    // The browser shows a moment after launch, later on a slow runner, and again
                    // once the owner closes the document before.
                    var browser = shownBrowser()
                    while browser == nil {
                        try? await Task.sleep(for: .milliseconds(100))
                        browser = shownBrowser()
                    }
                    guard let browser, hand(url, to: browser) else { return }
                    // The open document takes the browser's place on screen.
                    while shownBrowser() != nil { try? await Task.sleep(for: .milliseconds(100)) }
                }
            }
        }

        /// Hands `url` to `browser`'s delegate, unless the browser shows the file as unavailable.
        private static func hand(_ url: URL, to browser: UIDocumentBrowserViewController) -> Bool {
            let type = UTType(filenameExtension: url.pathExtension) ?? .data
            guard browser.contentTypesForRecentDocuments.contains(where: type.conforms(to:)) else { return false }
            browser.delegate?.documentBrowser?(browser, didPickDocumentsAt: [url])
            return true
        }

        /// The document browser, once it is on screen in an active scene with no transition running.
        /// A file handed over earlier, while the launch transition runs, opens with a blank reader.
        private static func shownBrowser() -> UIDocumentBrowserViewController? {
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
            var controllers = windows.compactMap(\.rootViewController)
            while let controller = controllers.popLast() {
                if let browser = controller as? UIDocumentBrowserViewController,
                    browser.viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive,
                    browser.transitionCoordinator == nil
                {
                    return browser
                }
                controllers += controller.children
                if let presented = controller.presentedViewController { controllers.append(presented) }
            }
            return nil
        }
    }
#endif
