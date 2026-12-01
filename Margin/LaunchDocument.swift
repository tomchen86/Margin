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

        /// The UI tests' way to share a file as a copy, as Mail and Messages share an attachment
        /// (VIEW-16.2): with `-ShareCopy <path>`, the app opens the system share sheet for the file at
        /// `path` once the document browser shows. The file is offered as data, so a receiver gets a
        /// file the system writes for it rather than the file in place, and as its URL too, which
        /// `View in Margin`'s activation rule asks for.
        static func shareCopyIfAsked() {
            let arguments = ProcessInfo.processInfo.arguments
            guard let flag = arguments.firstIndex(of: "-ShareCopy"), flag + 1 < arguments.count else { return }
            let url = URL(filePath: arguments[flag + 1])
            Task {
                var browser = shownBrowser()
                while browser == nil {
                    try? await Task.sleep(for: .milliseconds(100))
                    browser = shownBrowser()
                }
                guard let browser else { return }
                let type = UTType(filenameExtension: url.pathExtension) ?? .data
                let provider = NSItemProvider()
                provider.suggestedName = url.deletingPathExtension().lastPathComponent
                provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { done in
                    do { done(try Data(contentsOf: url), nil) } catch { done(nil, error) }
                    return nil
                }
                provider.registerObject(url as NSURL, visibility: .all)
                let sheet = UIActivityViewController(activityItems: [provider], applicationActivities: nil)
                // On an iPhone the system's own actions fill the row and leave `View in Margin` behind
                // View More, where the UI tests can't see it; without these it shows in the row.
                sheet.excludedActivityTypes = [.copyToPasteboard, .addToReadingList, .print, .markupAsPDF]
                sheet.popoverPresentationController?.sourceView = browser.view
                browser.present(sheet, animated: true)
            }
        }

        /// The UI tests' way to run the app in dark mode, whatever mode the simulator is in, which a
        /// running simulator can ignore a change of until it reboots: with `-Appearance dark`, every
        /// window of the app takes the dark interface style as it appears, the first one included,
        /// so the document browser, the reader, its page (READING-4.1), and any sheet or popover
        /// presented in the window are dark. The simulator's or device's own mode doesn't change.
        /// Without the argument, or with another value, the app follows the system's mode.
        static func appearanceIfAsked() {
            let arguments = ProcessInfo.processInfo.arguments
            guard let flag = arguments.firstIndex(of: "-Appearance"), flag + 1 < arguments.count,
                arguments[flag + 1] == "dark"
            else { return }
            // Called from the app's init, before its first scene connects, so no window has shown yet.
            NotificationCenter.default.addObserver(
                forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main
            ) { notification in
                nonisolated(unsafe) let window = notification.object as? UIWindow
                MainActor.assumeIsolated { window?.overrideUserInterfaceStyle = .dark }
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
