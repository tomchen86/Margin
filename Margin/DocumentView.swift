import MarginReader
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// An open document, shown by the reader, with an offer of folder access when its page tries to
/// load files iOS keeps out of reach, and a `More` menu in the toolbar that finds in the page, shares
/// the file shown, and switches a Markdown or HTML page between its rendered page and its source,
/// and, for a Markdown page with headings, `Contents`, which lists them and goes to the one tapped.
/// Links to the web and other apps go to the system; after a link to a file, the title names the
/// page shown and `Go Back` returns to the page before.
struct DocumentView: View {
    let fileURL: URL?

    @Environment(\.openURL) private var openURL

    @State private var reader: Reader?
    @State private var isPickingFolder = false
    @State private var offeredFolder: URL?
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
                        // the web view scrolls the current match above the find bar itself. The offer
                        // below stays above the keyboard but can sit behind the find bar, as on main
                        // before this; a follow-up will move it. Nor does the match clear the
                        // offer: a match on the page's last line can sit behind it.
                        .ignoresSafeArea(.keyboard)
                        .safeAreaInset(edge: .bottom) {
                            if let folder = reader.folderToOffer {
                                Button("Allow Access to “\(folder.lastPathComponent)”") {
                                    offeredFolder = folder
                                    isPickingFolder = true
                                }
                                .buttonStyle(.borderedProminent)
                                .padding(.bottom, 8)
                            }
                        }
                }
                // The page runs under the bars, as on its own. The controller inside passes the safe
                // area, the offer below included, on to the web view.
                .ignoresSafeArea()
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
        .fileImporter(isPresented: $isPickingFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result, let reader else { return }
            try? FolderGrants.shared.grant(folder)
            Task { try? await reader.reload() }
        }
        .fileDialogDefaultDirectory(offeredFolder)
        .task {
            guard reader == nil, let fileURL else { return }
            let reader = Reader(documentURL: fileURL)
            reader.openExternally = { openURL($0) }
            self.reader = reader
            try? await reader.load()
        }
    }

    /// Shows the source of the page shown, or its rendered page, from the top. The find bar closes,
    /// as what it found is on the other page.
    private func show(source: Bool, of reader: Reader) {
        isFinding = false
        Task { try? await reader.showSource(source) }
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
