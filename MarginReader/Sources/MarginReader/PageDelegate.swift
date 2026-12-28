import ObjectiveC
import WebKit

/// Stands between the page's web view and the navigation delegate `WebPage` has given it, and passes on everything
/// but the news that a load has finished.
///
/// On that news `WebPage` waits for the page to draw once more, and WebKit holds the web view until it has. A script
/// that never ends never lets the page draw, so its page would live on after its document has closed, for as long as
/// the app runs (DOCUMENTS-17.1). The price: `WebPage` calls no load `.finished`, so the reader goes by
/// `WebPage.isLoading` (``Reader/loadEnds()``).
///
/// `WebPage` shows nobody its web view, but a message from a page's script names it. WebKit delivers the one from the
/// script that ``attach(to:)`` adds, which runs before any of the page's own, ahead of the news that the page has
/// loaded.
@MainActor
final class PageDelegate: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    /// The page's web view, once its first page has begun.
    private(set) weak var webView: WKWebView?
    /// Why the load that began last has failed, if it has.
    private(set) var failure: (any Error)?
    /// `WebPage`'s delegate. WebKit asks what a delegate answers to on the main thread, as it calls it.
    nonisolated(unsafe) private var webPages: (any WKNavigationDelegate)?

    private weak var controller: WKUserContentController?

    /// Has the first page of `controller`'s web view send the message.
    func attach(to controller: WKUserContentController) {
        self.controller = controller
        controller.add(self, contentWorld: .defaultClient, name: "page")
        controller.addUserScript(
            WKUserScript(
                source: "window.webkit?.messageHandlers?.page?.postMessage(null)", injectionTime: .atDocumentStart,
                forMainFrameOnly: true, in: .defaultClient))
    }

    /// Stops listening for the message. A controller and what listens to it hold each other until then.
    func detach() {
        controller?.removeScriptMessageHandler(forName: "page", contentWorld: .defaultClient)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        detach()
        guard webView == nil, let webView = message.webView else { return }
        self.webView = webView
        webPages = webView.navigationDelegate
        webView.navigationDelegate = self
        // A web view doesn't hold its delegate, and without one it would let its page go anywhere.
        objc_setAssociatedObject(webView, &Self.key, self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static var key = 0

    // MARK: What the reader hears too

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        failure = nil
        webPages?.webView?(webView, didStartProvisionalNavigation: navigation)
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
    ) {
        failure = error
        webPages?.webView?(webView, didFailProvisionalNavigation: navigation, withError: error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        failure = error
        webPages?.webView?(webView, didFail: navigation, withError: error)
    }

    // MARK: The rest

    nonisolated override func responds(to selector: Selector!) -> Bool {
        if selector == #selector(WKNavigationDelegate.webView(_:didFinish:)) { return false }
        return super.responds(to: selector) || webPages?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { webPages }
}
