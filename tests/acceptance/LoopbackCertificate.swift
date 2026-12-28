import Foundation
import Network
import Security
import Testing
import UIKit
import WebKit

/// A certificate for 127.0.0.1 that nobody has signed, so that a ``LoopbackServer`` can answer https:, the one kind of
/// frame a Markdown page may hold. Its key is no secret: only a web view that a test has told to trust it
/// (``TrustingDelegate``) takes it.
nonisolated enum LoopbackCertificate {
    static func options() throws -> NWProtocolTLS.Options {
        let file = try #require(Data(base64Encoded: certificateAndKey, options: .ignoreUnknownCharacters))
        var items: CFArray?
        let status = SecPKCS12Import(file as CFData, [kSecImportExportPassphrase: "margin"] as CFDictionary, &items)
        try #require(status == errSecSuccess, "the certificate can be read: \(status)")
        let item = try #require((items as? [[String: Any]])?.first?[kSecImportItemIdentity as String])
        let identity = try #require(sec_identity_create(item as! SecIdentity))
        let options = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(options.securityProtocolOptions, identity)
        return options
    }

    /// Made with `openssl req -x509 -subj /CN=127.0.0.1 -days 36500`, then `openssl pkcs12 -export`.
    private static let certificateAndKey = """
        MIIDGgIBAzCCAuAGCSqGSIb3DQEHAaCCAtEEggLNMIICyTCCAb8GCSqGSIb3DQEHBqCCAbAwggGsAgEAMIIBpQYJKoZIhvcNAQcB
        MBwGCiqGSIb3DQEMAQYwDgQIxg/mZ+1SfUcCAggAgIIBeFKy+KEhd4uvHxQA66fBUo/+gYYVGBMNygsxxiUG5Neu9IsFhUBbITqG
        1AfAAdM3jwrV2KBb9KOeWTVyyOrVIidOuzmS3Acthg9VGdTIfZ6YLkM/WakP54+I/W6WaC80kp8PuWuZpFTvZxT4aMO1A/uVOWI7
        ndUcGcrgKlHfMJQoWkT3BEdwP9bMa9tmDv37TZukTCtGZvQ8jTfGhIZxDgsp+KLDE+PPKYh7fHoNjJcmxqsIfhls/6UHfV4R3OFq
        srtE3khEHJVmJ1z7c1fkhLUDtyX++p+AQz/xRKwAHcEoB0l+557Qt58rRxPRbu7uvJXpzvLkQgUPc20bOCgW7hxLj8U4NpxQkK+E
        cLs8XJ1JNXtADxh7RZyyXExIWv6DPUpbh8cxhrZJEk2yjHMseYJNj45cJDIq8snnhLlfUKPb7Kbo1/hgo6ysgnd8zujgd2nJ/DIp
        1WdxToszCqD6PvaguzYeIvV5pZhOZjYRUdXIGX+o0rqG6mcwggECBgkqhkiG9w0BBwGggfQEgfEwge4wgesGCyqGSIb3DQEMCgEC
        oIG0MIGxMBwGCiqGSIb3DQEMAQMwDgQItFdCYhmpAKoCAggABIGQRTagpKiNe2pcwktGL6eQGdhFSUjlDAkXj95ClLqt5fIMGLVt
        JAfB0yHYGR5+MyXKV199fN/XzBdSW1JTc0N83Uzp+F5fae/e8LA7xayyW8ULM5D4bAl36F+pT+GbMT9q0wP4b6/8RRI/CvrR73XO
        q3g1HJDYBMsfv0a/iDLUPOfY/8AUFhJT5Tx5aJsoblXdMSUwIwYJKoZIhvcNAQkVMRYEFFbC/AIHICziBQIFdTV7sUsFg6jmMDEw
        ITAJBgUrDgMCGgUABBTjw7JfN6VNNB0AqGLFHTWvdJTxQwQIEZpbaShWzrkCAggA
        """
}

/// Has a web view trust any certificate, and passes on all else to the navigation delegate it had.
@MainActor
final class TrustingDelegate: NSObject, WKNavigationDelegate {
    /// Held weakly, as the web view holds it. WebKit asks what a delegate answers to on the main thread, as it calls it.
    nonisolated(unsafe) private weak var before: (any WKNavigationDelegate)?

    /// Stands in for `webView`'s delegate for as long as the test holds it.
    init(standingInFor webView: WKWebView) {
        before = webView.navigationDelegate
        super.init()
        webView.navigationDelegate = self
    }

    /// Loads the frame of the Markdown page in `window` once more, now that the page's web view trusts its server.
    static func reloadFrame(in window: UIWindow) async throws -> TrustingDelegate {
        let find = "return document.querySelector('iframe') !== null"
        for _ in 0..<150 {
            // While the page changes, a script can fail: then the next round asks again.
            if let webView = webView(in: window), !webView.isLoading,
                (try? await webView.callAsyncJavaScript(find, contentWorld: .defaultClient)) as? Bool == true
            {
                let trusting = TrustingDelegate(standingInFor: webView)
                let again = "const frame = document.querySelector('iframe'); frame.src = frame.src"
                _ = try await webView.callAsyncJavaScript(again, contentWorld: .defaultClient)
                return trusting
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "the page shows no frame"])
    }

    static func webView(in view: UIView) -> WKWebView? {
        (view as? WKWebView) ?? view.subviews.lazy.compactMap(webView(in:)).first
    }

    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?)
    {
        guard let trust = challenge.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
        return (.useCredential, URLCredential(trust: trust))
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || before?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { before }
}
