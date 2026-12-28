import Foundation
import WebKit

/// The page `View in Margin` shows while the share sheet has handed it no file, so there is nothing for
/// a ``Reader`` to read: a message with the reason and `Try Again`, which asks for the file again
/// (VIEW-17.1, VIEW-18.1).
@MainActor
public final class NoFilePage {
    public let page: WebPage

    /// `tryAgain` is called when the owner taps `Try Again`.
    public init(tryAgain: @escaping @MainActor () -> Void) {
        var configuration = WebPage.Configuration()
        configuration.defaultNavigationPreferences.allowsContentJavaScript = false
        if let scheme = URLScheme(ReaderScheme.name) {
            // For the page's stylesheet, which is bundled: there is no document, and the page asks for none.
            configuration.urlSchemeHandlers[scheme] = ReaderSchemeHandler(
                documentURL: URL(filePath: "/"), grants: .none, onlyTheDocument: true, messages: MessagePages(),
                gate: Gate(), outOfReach: { _, _, _ in })
        }
        page = WebPage(configuration: configuration, navigationDecider: TryAgainDecider(tryAgain: tryAgain))
    }

    /// Says that no file came, because of `error`.
    public func show(because error: any Error) {
        page.load(
            html: MessagePage.html(MessagePage.cannotOpenSharedFile, reason: Self.reason(for: error), title: ""))
    }

    /// Why no file came: a failed download as the reader says it, and otherwise iOS's own description of
    /// the file error in `error`, which the share sheet wraps in one of its own that names no file.
    nonisolated static func reason(for error: any Error) -> String {
        if FileReading.isFailedDownload(error) { return MessagePage.notDownloaded }
        let fileError = FileReading.chain(error).first {
            ($0 as? CocoaError)?.isFileError ?? ($0.domain == NSPOSIXErrorDomain)
        }
        return fileError?.localizedDescription ?? MessagePage.notProvided
    }
}

/// Takes the page's one way to go anywhere, its `Try Again` button, for a tap on it.
private struct TryAgainDecider: WebPage.NavigationDeciding {
    let tryAgain: @MainActor () -> Void

    func decidePolicy(
        for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences
    ) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, ReaderScheme.isTryAgain(url) else { return .allow }
        tryAgain()
        return .cancel
    }
}
