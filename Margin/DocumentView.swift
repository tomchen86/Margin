import Combine
import MarginReader
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// An open document, shown by the reader, with a button that offers folder access when its page tries
/// to load files iOS keeps out of reach, and an alert that asks for a folder before the folder picker
/// opens, for the button or for a tapped link to such a file. A `More` menu in the toolbar finds in the
/// page, shares the file shown, and switches a Markdown or HTML page between its rendered page and its
/// source; for a Markdown page with headings, `Contents` lists them and goes to the one tapped. Links to
/// the web and other apps go to the system, and another alert asks first when a page goes there by itself;
/// a link to a folder closes the document and shows it in the document browser; after a link to a file, the
/// title names the page shown and `Go Back` returns to the page before. The page ends as the document closes.
struct DocumentView: View {
    let fileURL: URL?

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var reader: Reader?
    @State private var folderRequest: FolderRequest?
    @State private var isAskingForFolder = false
    @State private var isPickingFolder = false
    /// Whether the owner is asked about an address a page wants to open.
    @State private var isAskingToOpen = false
    @State private var place = DocumentPlace()
    /// How much of the page's end the `Allow Access` button covers.
    @State private var offerHeight: CGFloat = 0
    @State private var isFinding = false
    @State private var isShowingContents = false

    var body: some View {
        Group {
            if let reader {
                FindKeyCommand(find: { isFinding = true }) {
                    WebView(reader.page)
                        .webViewBackForwardNavigationGestures(.enabled)
                        .findNavigator(isPresented: $isFinding)
                        // The page runs on under the find bar and any keyboard, as in Safari, and
                        // the web view scrolls the current match above the find bar itself.
                        .ignoresSafeArea(.keyboard)
                        .background { PageEndMargin(height: offerHeight) }
                }
                // The page runs under the bars, as on its own, and under the button, whose glass shows
                // it (LOCALFILES-13.1): a safe area for the button would cut the page off above it.
                .ignoresSafeArea()
                .overlay(alignment: .bottom) {
                    offer(of: reader).onGeometryChange(for: CGFloat.self, of: \.size.height) { offerHeight = $0 }
                }
            } else {
                Color(.systemBackground)
            }
        }
        // The system's title menu offers Rename, and Margin never changes a file.
        .toolbarTitleMenu { EmptyView() }
        // DocumentGroup's own title element, which VoiceOver reads beside the principal item below,
        // keeps the document's name unless the navigation item's title changes with the page
        // (LINKS-12.1). The toolbar's other items come along, as a toolbar change can set it back.
        .background {
            if let reader {
                NavigationItemTitle(
                    title: reader.shownName,
                    toolbar: [reader.canGoBack, reader.headings.isEmpty, reader.hasSource, reader.isShowingSource])
            }
            DocumentPlaceView(place: place)
        }
        .toolbar {
            if let reader {
                // The page shown, which a link can change, rather than the document opened.
                ToolbarItem(placement: .principal) {
                    Text(reader.shownName).font(.headline).lineLimit(1)
                }
                if reader.canGoBack {
                    // Not a chevron: the system's chevron beside it goes back to the document browser.
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Go Back", systemImage: "arrow.uturn.backward") {
                            isFinding = false
                            reader.goBack()
                        }
                    }
                }
            }
            if let reader, !reader.headings.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Contents", systemImage: "list.bullet") { isShowingContents = true }
                        // A popover from the button in a regular-width window, a sheet in a compact
                        // one (READING-12.1).
                        .popover(isPresented: $isShowingContents) {
                            TableOfContents(headings: reader.headings) { heading in
                                isShowingContents = false
                                Task { await reader.go(to: heading) }
                            }
                            .frame(minWidth: 320, idealWidth: 360, minHeight: 320, idealHeight: 520)
                            .presentationCompactAdaptation(.sheet)
                            .presentationDetents([.medium, .large])
                        }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Find", systemImage: "magnifyingglass") { isFinding = true }
                    // The file itself, as it is on disk, not the page rendered from it; none for a
                    // message in place of a file.
                    if let file = reader.map(\.shownFile) ?? fileURL { ShareLink(item: file) }
                    if let reader, reader.hasSource {
                        if reader.isShowingSource {
                            Button("View Rendered", systemImage: "doc.richtext") { show(source: false, of: reader) }
                        } else {
                            Button("View Source", systemImage: "chevron.left.forwardslash.chevron.right") {
                                show(source: true, of: reader)
                            }
                        }
                    }
                }
            }
        }
        .alert(
            "Allow access to “\(folderRequest?.name ?? "")”?", isPresented: showsFolderAlert,
            presenting: folderRequest
        ) { _ in
            Button("Cancel", role: .cancel) {}
            Button("Choose Folder") { isPickingFolder = true }
        } message: { request in
            let folder = request.folder.lastPathComponent
            if request.link == nil {
                Text(
                    "Next, choose the “\(folder)” folder, so this page can load its files. A folder that contains it works as well."
                )
            } else {
                Text(
                    "Next, choose the “\(folder)” folder, so its other files open too. A folder that contains it works as well."
                )
            }
        }
        .fileImporter(isPresented: $isPickingFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result, let reader else { return }
            try? FolderGrants.shared.grant(folder)
            let link = folderRequest?.link
            Task { try? await reader.reload(for: link) }
        }
        .fileDialogDefaultDirectory(folderRequest?.folder)
        // This comes for none of what only covers the document: the share sheet, the folder picker, a video in full
        // screen, the Home Screen.
        .onDisappear { close() }
        // It doesn't come for a window iOS closes either, as in the App Switcher of an iPad (DOCUMENTS-18.1).
        .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) {
            guard let scene = $0.object as? UIScene, scene === place.scene else { return }
            close()
            place.leave(scene)
        }
        .task {
            guard reader == nil, let fileURL else { return }
            let reader = Reader(documentURL: fileURL)
            reader.openExternally = { openURL($0) }
            reader.askToOpen = { ask(toOpen: $0) }
            reader.askForFolder = { ask(FolderRequest(folder: $0.folder, link: $0)) }
            // iOS can take its time, and the document can close meanwhile.
            reader.showFolder = { [place] in await place.reveal($0) }
            reader.closeDocument = { dismiss() }
            self.reader = reader
            try? await reader.load()
        }
    }

    /// Ends the page, as the document has closed for good (DOCUMENTS-17.1), and what the app shows with it.
    private func close() {
        reader?.close()
        reader = nil
        closeQuestion()
        BrowserBar.of(place.window)?.isHidden = true
    }

    /// The button for the files the page shown can't load, but not while the find bar shows, which would
    /// cover it, as it would cover a match (LOCALFILES-12.1).
    private func offer(of reader: Reader) -> some View {
        ZStack {
            if !isFinding, let folder = reader.folderToOffer {
                Button("Allow Access") { ask(FolderRequest(folder: folder)) }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .padding(.bottom, 8)
            }
        }
    }

    /// Asks the owner for a folder in an alert, whose `Choose Folder` opens the folder picker.
    private func ask(_ request: FolderRequest) {
        folderRequest = request
        // SwiftUI drops an alert that meets something else coming up, and shows none until this has been false again.
        // After a tap on the button it sees that; after one on a link it mostly doesn't, and the alert still stays away.
        if isAskingForFolder, !place.isCovered {
            isAskingForFolder = false
            Task { isAskingForFolder = true }
        } else {
            isAskingForFolder = true
        }
    }

    /// Whether the alert for a folder shows. One asked for just as a page's question comes up waits for the
    /// answer to that, so that one alert shows at a time.
    private var showsFolderAlert: Binding<Bool> {
        Binding(get: { isAskingForFolder && !isAskingToOpen }, set: { isAskingForFolder = $0 })
    }

    /// Asks the owner in an alert whether a page may open `address` (LINKS-19.1), unless another question, the
    /// folder picker, the table of contents, or the share sheet shows, which drops it (LINKS-20.1).
    private func ask(toOpen address: URL) {
        guard !isAskingToOpen, !isAskingForFolder, !isPickingFolder, !isShowingContents, !place.isSharing else {
            return
        }
        let alert = UIAlertController(
            title: String(localized: "Open in another app?"),
            message: String(localized: "This page wants to open “\(Reader.shownAddress(address))”."),
            preferredStyle: .alert)
        alert.addAction(
            UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in
                closeQuestion()
                reader?.stopAsking()
            })
        alert.addAction(
            UIAlertAction(title: String(localized: "Open"), style: .default) { _ in
                closeQuestion()
                openURL(address)
            })
        isAskingToOpen = place.show(alert)
    }

    /// Takes the question about an address away, once it is answered or the document closes.
    private func closeQuestion() {
        place.hideAlert()
        isAskingToOpen = false
    }

    /// Shows the source of the page shown, or its rendered page, from the top. The find bar closes,
    /// as what it found is on the other page.
    private func show(source: Bool, of reader: Reader) {
        isFinding = false
        Task { try? await reader.showSource(source) }
    }
}

/// A folder the app asks the owner for: for the files the page shown loads by itself (LOCALFILES-10.1),
/// or for the file of a link the owner tapped (LINKS-7.3).
private struct FolderRequest {
    /// The folder to name, and to ask the folder picker to start in.
    let folder: URL
    var link: Reader.LinkOutOfReach?

    /// What the alert asks for access to: the link's file, or the folder.
    var name: String { (link?.file ?? folder).lastPathComponent }
}

/// Lets the page beside it scroll `height` past its end, so that its last lines can clear a button drawn
/// over it. SwiftUI's `WebView` has no such margin of its own, so this sets it on the scroll view inside.
private struct PageEndMargin: UIViewRepresentable {
    let height: CGFloat

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ view: UIView, context: Context) {
        // After this update, when both views are in the window.
        DispatchQueue.main.async {
            var ancestor = view.superview
            while let views = ancestor {
                if let page = Self.webView(in: views) {
                    page.scrollView.contentInset.bottom = height
                    return
                }
                ancestor = views.superview
            }
        }
    }

    private static func webView(in view: UIView) -> WKWebView? {
        (view as? WKWebView) ?? view.subviews.lazy.compactMap(webView).first
    }
}

/// Sets the UIKit navigation item's title of the view controller the navigation controller shows
/// this view in to `title`, each time `title` or `toolbar` changes. DocumentGroup's title element
/// reads it; neither `.navigationTitle` nor removing the toolbar's title changes that element.
private struct NavigationItemTitle: UIViewControllerRepresentable {
    let title: String
    /// What the toolbar shows besides the title, so the title is set again after it changes.
    let toolbar: [Bool]

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.wanted = title
        controller.apply()
        // Once more after this update, in case SwiftUI sets the item's title as it updates the bar.
        DispatchQueue.main.async { controller.apply() }
    }

    final class Controller: UIViewController {
        var wanted = ""

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }

        /// Sets the title on the navigation controller's child that holds this one: the controller
        /// whose navigation item the bar shows.
        func apply() {
            guard !wanted.isEmpty, let navigation = navigationController else { return }
            var controller: UIViewController = self
            while let parent = controller.parent, parent !== navigation { controller = parent }
            let item = (controller.parent === navigation ? controller : navigation.topViewController)?.navigationItem
            if let item, item.title != wanted { item.title = wanted }
        }
    }
}

/// Where the document shows among UIKit's view controllers, for what SwiftUI neither says nor does.
private final class DocumentPlace {
    /// One of the view controllers the document shows in.
    weak var controller: UIViewController?
    weak var window: UIWindow?
    weak var scene: UIScene?

    /// Whether the share sheet shows, or comes or goes, which `ShareLink` doesn't say.
    var isSharing: Bool { controller?.presentedViewController is UIActivityViewController }

    /// Whether anything shows over the document in its window: an alert, a sheet, or a menu.
    var isCovered: Bool { controller?.presentedViewController != nil }

    /// The window ``show(_:)`` shows an alert in.
    private var alertWindow: UIWindow?

    /// Shows `alert` over the document, in a window of its own, and answers whether it could. A page can bring it up
    /// at any moment, also just as the share sheet comes. Should the two meet in one window, SwiftUI would drop the
    /// second, an alert of its own or `ShareLink`'s sheet, and never show it again.
    func show(_ alert: UIAlertController) -> Bool {
        guard let scene = controller?.view.window?.windowScene else { return false }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        window.rootViewController?.present(alert, animated: true)
        alertWindow = window
        return true
    }

    func hideAlert() {
        alertWindow?.isHidden = true
        alertWindow = nil
    }

    /// Lets go of the page in a window whose `scene` has ended. UIKit keeps the document's view then, and with it the
    /// page, as SwiftUI updates no view in such a scene. It does in the scene of another window, where this one stays
    /// hidden.
    func leave(_ scene: UIScene) {
        let window = window
        window?.isHidden = true
        window?.windowScene =
            UIApplication.shared.connectedScenes.first { $0 !== scene && $0 is UIWindowScene } as? UIWindowScene
        // Not before SwiftUI has taken note that the reader is gone.
        DispatchQueue.main.async { window?.layoutIfNeeded() }
    }

    /// Shows `folder`, in the folder that holds it, in the document browser behind the document, or answers false if
    /// iOS can't (LINKS-23.1). Meanwhile this holds the browser alone, not the document, which can close.
    func reveal(_ folder: URL) async -> Bool {
        guard let browser else { return false }
        return await withCheckedContinuation { continuation in
            // Without importing, the browser copies nothing it shows (DOCUMENTS-4.1).
            browser.revealDocument(at: folder, importIfNeeded: false) {
                @Sendable url, error in continuation.resume(returning: url != nil && error == nil)
            }
        }
    }

    /// The document browser behind the document: SwiftUI shows a `DocumentGroup`'s document in UIKit's document view
    /// controller, which knows its browser.
    private var browser: UIDocumentBrowserViewController? {
        var parent = controller
        while let controller = parent, !(controller is UIDocumentViewController) { parent = controller.parent }
        return (parent as? UIDocumentViewController)?.launchOptions.browserViewController
    }
}

/// Tells `place` a view controller the document shows in, and its window, whose bar shows from then on
/// (``BrowserBar``).
private struct DocumentPlaceView: UIViewControllerRepresentable {
    let place: DocumentPlace

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = Controller(place: place)
        place.controller = controller
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    private final class Controller: UIViewController {
        private let place: DocumentPlace

        init(place: DocumentPlace) {
            self.place = place
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            place.window = view.window
            place.scene = view.window?.windowScene
            BrowserBar.of(view.window)?.isHidden = false
        }
    }
}
