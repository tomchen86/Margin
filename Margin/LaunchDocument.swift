#if DEBUG
    import UIKit
    import UniformTypeIdentifiers

    /// The UI tests' way past the document browser: with the launch argument
    /// `-OpenDocument <path>`, the app opens the file at `path` once the document browser shows,
    /// handing it to the browser's delegate as the browser does when the owner taps a file, so it
    /// opens in the same document scene. A file the browser shows as unavailable is not handed over.
    /// Debug builds only (`#if DEBUG`); a Release build ignores the argument.
    @MainActor
    enum LaunchDocument {
        static func openIfAsked() {
            let arguments = ProcessInfo.processInfo.arguments
            guard let flag = arguments.firstIndex(of: "-OpenDocument"), flag + 1 < arguments.count else { return }
            let url = URL(filePath: arguments[flag + 1])
            Task {
                // The browser shows a moment after launch, later on a slow runner.
                for _ in 0..<300 {
                    if let browser = shownBrowser() {
                        hand(url, to: browser)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
        }

        private static func hand(_ url: URL, to browser: UIDocumentBrowserViewController) {
            let type = UTType(filenameExtension: url.pathExtension) ?? .data
            guard browser.contentTypesForRecentDocuments.contains(where: type.conforms(to:)) else { return }
            browser.delegate?.documentBrowser?(browser, didPickDocumentsAt: [url])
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
