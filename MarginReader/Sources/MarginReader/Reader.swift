import Foundation
import Observation
import WebKit

/// Shows one document, read from its file, in a `WebPage`, and the files its links lead to, until ``close()``.
///
/// The app and the `View in Margin` extension put ``page`` in a `WebView`.
@MainActor
@Observable
public final class Reader {
    /// The file this reader opened.
    public let documentURL: URL
    /// The page that shows the document, or the file a link led to.
    public let page: WebPage

    /// Called with the web address, or other app's address, of each link the owner taps, to hand it to
    /// the system (LINKS-1.1). The reader stays on its page.
    public var openExternally: ((URL) -> Void)?

    /// Called with each such address a page goes to without the owner tapping a link to it, to ask the
    /// owner before the system gets it (LINKS-19.1), but not after ``stopAsking()``. The reader stays on
    /// its page.
    public var askToOpen: ((URL) -> Void)?

    /// Shows the folder a link the owner taps leads to in the document browser behind the document, or
    /// answers false, and the reader says that it can't (LINKS-23.1, LINKS-24.1).
    public var showFolder: ((URL) async -> Bool)?

    /// Closes the document, once the document browser behind it shows that folder.
    public var closeDocument: (() -> Void)?

    /// Called with each link the owner taps whose file iOS keeps out of the app's reach, to ask for a
    /// folder that holds the file (LINKS-7.3). The reader stays on its page.
    public var askForFolder: ((LinkOutOfReach) -> Void)?

    /// The page shown, as of the last navigation that finished.
    private var shown: Shown
    /// Whether there is a page before the one shown to go back to (LINKS-3.1).
    public private(set) var canGoBack = false

    /// The file the page shown shows: the document, or a file a link led to. Nil while the page is a
    /// message in place of a file the reader can't show, find, or open (LINKS-11.2).
    public var shownFile: URL? { shown.isMessage ? nil : shown.file }
    /// The name of the page shown, for the title: its file's name without the extension (LINKS-3.1).
    public var shownName: String { shown.file.deletingPathExtension().lastPathComponent }
    /// Whether the page shown is a Markdown or HTML document, which has a source to show apart from
    /// its page.
    public var hasSource: Bool { shownFile.map { DocumentKind(documentURL: $0) != .text } ?? false }
    /// Whether ``page`` shows the source of the page shown.
    public var isShowingSource: Bool { shown.isSource && hasSource }
    /// The headings of the page shown, h1 to h6 in page order, for the table of contents
    /// (READING-9.2). Empty for anything but a rendered Markdown page (READING-11.1), and until the
    /// page shown is read.
    public private(set) var headings: [Heading] = []
    /// The page ``headings`` were read from: its ``ReaderScheme/resourceKey(_:)``, which keeps the
    /// source query.
    private var headingsPage: String?

    /// Whether the document has closed (``close()``), which ends the reader's waits.
    private var isClosed = false
    private let gate = Gate()
    private let pageDelegate = PageDelegate()

    private let grants: FolderGrants
    private let outOfReach: OutOfReachFiles
    let navigation: Navigation
    /// The waits for the pages the owner asked for, in turn (``endSilence(onArrivalOf:if:)``).
    @ObservationIgnored private var arrivals: [Task<Void, any Error>] = []
    /// Whether the page is a message, wherever on it the owner goes: that changes only as a page comes.
    @ObservationIgnored private var isMessage = false
    /// The places in the history whose page is a message, for a page that WebKit brings back without asking the reader.
    /// They are WebKit's own items: on iOS 26 `WebPage` gives one of its items a new ID each time it is asked.
    @ObservationIgnored private let messages = NSHashTable<WKBackForwardListItem>.weakObjects()

    public convenience init(documentURL: URL) {
        self.init(documentURL: documentURL, grants: .shared)
    }

    /// A reader for a file another app shared, which loads nothing but that file: no file next to
    /// it, by the page or by a link, and so nothing out of reach and no folder to offer (VIEW-11.1,
    /// VIEW-12.2).
    public convenience init(sharedFile: URL) {
        self.init(documentURL: sharedFile, grants: .none, onlyTheDocument: true)
    }

    init(documentURL: URL, grants: FolderGrants, onlyTheDocument: Bool = false) {
        self.documentURL = documentURL
        self.grants = grants
        shown = Shown(page: ReaderScheme.pageURL(for: documentURL), file: documentURL)
        let outOfReach = OutOfReachFiles()
        self.outOfReach = outOfReach
        let messages = MessagePages()
        let navigation = Navigation(
            documentURL: documentURL, grants: grants, messages: messages, onlyTheDocument: onlyTheDocument)
        self.navigation = navigation
        var configuration = WebPage.Configuration()
        if let scheme = URLScheme(ReaderScheme.name) {
            configuration.urlSchemeHandlers[scheme] = ReaderSchemeHandler(
                documentURL: documentURL, grants: grants, onlyTheDocument: onlyTheDocument, messages: messages,
                gate: gate,
                outOfReach: { file, page, asPage in
                    Task { @MainActor in navigation.onOutOfReach?(file, page, asPage) }
                })
        }
        // A Markdown page runs the app's renderer, and its policy lets nothing else run; an HTML
        // page runs its own scripts; a page that shows a document's text has nothing to run. Each
        // page a link leads to gets the setting for its kind (``LinkDecider``).
        configuration.defaultNavigationPreferences.allowsContentJavaScript =
            DocumentKind(documentURL: documentURL) != .text
        // An audio or video file a link leads to shows in WebKit's player in the page, not in full
        // screen, and waits for the owner to start it (LINKS-14.1). WebKit's page for such a file
        // holds a `<video>` that autoplays and lacks `playsinline`, so inline playback alone would
        // still go full screen on an iPhone. The script reaches only that page, known by the type
        // the scheme handler serves the file with, whatever its extension; every document's page is
        // `text/html`, and a document's own `<video>` and `<audio>` keep their attributes (HTML-1.2).
        // It runs in the app's own world, so it runs where page scripts are off.
        configuration.mediaPlaybackBehavior = .allowsInlinePlayback
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: Self.mediaScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true,
                in: .defaultClient))
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: Self.locationScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
        pageDelegate.attach(to: configuration.userContentController)
        page = WebPage(configuration: configuration, navigationDecider: LinkDecider(navigation: navigation))
        pageDelegate.onPage = { [weak self] in self?.noteMessage() }
        navigation.onPageStart = { [weak outOfReach] page in outOfReach?.files[page] = nil }
        navigation.onOutOfReach = { [weak self] file, page, asPage in
            self?.note(file, outOfReachFor: page, asPage: asPage)
        }
        navigation.tryAgain = { [weak self] in self?.tryAgain() }
        navigation.openExternally = { [weak self] url in self?.openExternally?(url) }
        navigation.askToOpen = { [weak self] url in self?.askToOpen?(url) }
        navigation.openFolder = { [weak self] url in self?.openFolder(at: url) }
        navigation.loadInPlace = { [weak self] url in self?.page.load(URLRequest(url: url)) }
        navigation.replacePage = { [weak self] url in self?.replacePage(with: url) }
        navigation.address = { [weak self] in self?.page.url }
        navigation.onTappedLoad = { [weak self] load in
            guard let self else { return }
            endSilence(onArrivalOf: page.navigations) { $0 == load }
        }
        watchThePage()
    }

    /// Nothing else ends a wait for a page that never comes.
    deinit {
        for arrival in arrivals { arrival.cancel() }
    }

    /// Makes the player on an audio or video file's own page play in the page and wait for the
    /// owner (LINKS-14.1), and puts the page that says the reader can't show the file in its place if it can
    /// play nothing of it (LINKS-5.2). A film that breaks off once it has played stays. It does nothing on
    /// any other page.
    private static let mediaScript = """
        if (/^(audio|video)\\//.test(document.contentType)) {
          for (const media of document.querySelectorAll("video, audio")) {
            media.playsInline = true;
            media.autoplay = false;
            const giveUp = () => {
              if (!media.played.length) location.replace("?\(ReaderScheme.unshowableQuery)");
            };
            if (media.error) giveUp();
            media.addEventListener("error", giveUp, true);
          }
        }
        """

    /// Refuses a page, and any frame of one, that asks where the owner is, as a browser does whose owner says no
    /// (HTML-8.1). WebKit would pass the question on to iOS, which neither asks the owner nor answers, as Margin has no
    /// words for it (`NSLocationWhenInUseUsageDescription`), and would hold the web view until iOS does, so for good: the
    /// page would live on after its document has closed (DOCUMENTS-17.1).
    ///
    /// WebKit runs no script of the app's in the empty document that a frame has until its own comes, so a question asked
    /// from there gets through; ``close()`` ends such a page. iOS 27 has a better way, for once CI builds with its SDK:
    /// `WKUIDelegate`'s `webView(_:requestGeolocationPermissionFor:initiatedBy:decisionHandler:)`, answered with `.deny`.
    private static let locationScript = """
        {
          const { Geolocation, GeolocationPositionError, setTimeout } = window;
          const refuse = (onError) => {
            if (!onError) return;
            const error = Object.create(GeolocationPositionError.prototype, {
              code: { value: GeolocationPositionError.PERMISSION_DENIED },
              message: { value: "User denied Geolocation" },
            });
            setTimeout(() => onError(error));
          };
          let watches = 0;
          Object.assign(Geolocation.prototype, {
            getCurrentPosition(onPosition, onError) { refuse(onError); },
            watchPosition(onPosition, onError) {
              refuse(onError);
              return ++watches;
            },
          });
        }
        """

    /// Loads the document into ``page`` and returns once the page shows it: its text as written
    /// when `showingSource` is true and it is Markdown or HTML, otherwise the document itself. Throws a
    /// `CancellationError` if it is cancelled or the document closes first.
    public func load(showingSource: Bool = false) async throws {
        let source = showingSource && DocumentKind(documentURL: documentURL) != .text
        page.load(URLRequest(url: ReaderScheme.pageURL(for: documentURL, showingSource: source)))
        try await loadEnds()
        update()
    }

    /// Waits until the load just begun is over, whether or not it has failed, and drawn. Throws a `CancellationError` if
    /// the document closes first, or if the wait is cancelled, which stops the load.
    ///
    /// WebKit's news of the load wouldn't do: ``PageDelegate`` keeps its end from `WebPage`, none come of a load
    /// stopped before it starts, and to cancel a wait for them stops whatever the page loads by then, be it a file its
    /// script reads.
    private func loadEnds() async throws {
        do {
            try await wait { [page] in !page.isLoading }
        } catch {
            // Not the empty page that ``close()`` loads.
            if !isClosed { page.stopLoading() }
            throw error
        }
        let drawing = Drawing()
        run(Self.drawingScript) { _ in drawing.isOver = true }
        try await wait { drawing.isOver }
    }

    /// Waits until `condition` holds. Throws a `CancellationError` if the document closes first or the wait is cancelled.
    private func wait(until condition: @escaping @MainActor @Sendable () -> Bool) async throws {
        for await isOver in Observations({ [self] in isClosed || condition() }) where isOver { break }
        if isClosed { throw CancellationError() }
        try Task.checkCancellation()
    }

    /// Returns once the page has drawn two frames, the first of which can have begun before it had all it loaded. A
    /// page that isn't on screen draws none, and one that is gets a second at most.
    private static let drawingScript = """
        const frame = () => new Promise(requestAnimationFrame);
        const second = new Promise((done) => setTimeout(done, 1000));
        if (!document.hidden) await Promise.race([frame().then(frame), second]);
        """

    /// Ends the page, as its document has closed for good (DOCUMENTS-17.1, VIEW-20.1): from now on it gets no file,
    /// whoever still holds it, and nothing in the reader waits for it or holds it, once the caller has let go of the
    /// reader. An empty page takes its place, for when WebKit or iOS holds the web view: that ends it as well, unless it
    /// has a script that never ends.
    public func close() {
        gate.close()
        isClosed = true
        page.stopLoading()
        for arrival in arrivals { arrival.cancel() }
        Task { [arrivals, page] in
            // Not sooner: a cancelled wait for a load stops whatever the page loads by then.
            for arrival in arrivals { _ = await arrival.result }
            page.load(html: "")
        }
        // They hold what shows the page, which holds the reader.
        openExternally = nil
        askToOpen = nil
        showFolder = nil
        closeDocument = nil
        askForFolder = nil
    }

    /// Shows the source of the page shown, or its rendered page, from the top, in place of the page
    /// shown, so `Go Back` still returns to the page before it. Returns once the page shows it.
    public func showSource(_ source: Bool) async throws {
        guard let file = shownFile, hasSource, source != isShowingSource else { return }
        let target = ReaderScheme.pageURL(for: isPage(file) ? documentURL : file, showingSource: source)
        replacePage(with: target)
        for _ in 0..<150 where !isClosed {
            try await Task.sleep(for: .milliseconds(100))
            update()
            if !page.isLoading, shown.isSource == source, ReaderScheme.sameResource(shown.page, target) { return }
        }
    }

    /// Loads `address` in place of the page shown, from its top or at the heading it names, so `Go Back` still returns to
    /// the page before that one.
    private func replacePage(with address: URL) {
        if address == page.url {
            // WebKit adds no page for the address it is at, and `location.replace` would only go to its heading.
            page.load(URLRequest(url: address))
        } else {
            run("location.replace(url)", ["url": address.absoluteString])
        }
    }

    /// Runs `script` in the page, in the app's own world, and calls `answer` with what it returns, or nil if it can't.
    /// That can take for good, as a script of the page's that never ends lets no other run. To wait for `WebPage`'s own
    /// `callJavaScript` then is to hold the page (DOCUMENTS-17.1), and this holds nothing of it.
    private func run(
        _ script: String, _ arguments: [String: Any] = [:],
        answer: @escaping @MainActor @Sendable (Any?) -> Void = { _ in }
    ) {
        guard let webView = pageDelegate.webView else { return answer(nil) }
        webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .defaultClient) {
            answer(try? $0.get())
        }
    }

    /// Scrolls the page shown so that `heading` is at its top, below the toolbar, as a link to it
    /// does (LINKS-4.1), without adding a page to go back to (READING-10.2).
    public func go(to heading: Heading) async {
        guard ReaderScheme.resourceKey(page.url ?? shown.page) == headingsPage else { return }
        run(Self.goScript, ["selector": Self.headingSelector, "index": heading.id])
    }

    /// Opens each `<details>` that hides the heading, and scrolls to it. A heading in a `<summary>` shows
    /// without its own `<details>` being open.
    private static let goScript = """
        const heading = document.querySelectorAll(selector)[index];
        for (let details = heading?.closest("details"); details; details = details.parentElement.closest("details")) {
          if (!details.querySelector(":scope > summary")?.contains(heading)) details.open = true;
        }
        heading?.scrollIntoView();
        """

    /// Goes back to the page before the one shown (LINKS-3.1).
    public func goBack() {
        guard let item = page.backForwardList.backList.last else { return }
        endSilence(onArrivalOf: page.load(item)) { $0.url == item.url }
    }

    /// Lets no page ask to open an address, now that the owner has said no to one, until a page the owner
    /// asked for takes the place of the one shown (LINKS-20.1).
    public func stopAsking() {
        navigation.isSilent = true
    }

    /// Waits for a load the owner asked for, and lets pages ask again once its page has taken the place of the one
    /// shown (LINKS-20.1). The page's address doesn't show that: a script can give its page any other's.
    ///
    /// `news` are WebKit's: the load's own for one the app begins, and none come if that goes back to another place on
    /// the page shown; for a tapped link, whose load WebKit begins, the page's from the tap on. Both can turn into the
    /// news of a load that overtakes this one, so `isAskedFor` says whether this is still the last to have begun. The
    /// wait ends with the load, but WebKit says nothing of one stopped before it starts. That wait goes on to the next
    /// page, which `isAskedFor` refuses. A wait that nothing has ended goes on beside the next one: to cancel it would
    /// stop the load the owner has just asked for, as `WebPage` takes that for cancelling a load.
    private func endSilence(
        onArrivalOf news: some AsyncSequence<WebPage.NavigationEvent, any Error>,
        if isAskedFor: @escaping (Navigation.Load) -> Bool
    ) {
        arrivals.append(
            Task { [navigation] in
                for try await event in news where event == .committed {
                    if isAskedFor(navigation.lastLoad) { navigation.isSilent = false }
                    return
                }
            })
    }

    /// `address` as the question about it shows it: without the user name and password it can carry between
    /// its `//` and the site, which could look like the site, and cut after 300 characters (LINKS-19.1).
    public nonisolated static func shownAddress(_ address: URL) -> String {
        let shown = address.absoluteString.replacing(/^([^:\/?#]+:\/\/)[^\/?#]*@/) { $0.1 }
        return shown.count > 300 ? shown.prefix(300) + "…" : shown
    }

    /// Shows the folder at `url`, a page's, in the document browser in place of the document, or else the page
    /// that says it can't, unless the owner has asked for another page, and so begun another wait, or closed the
    /// document before iOS answers.
    private func openFolder(at url: URL) {
        let arrival = arrivals.last
        Task { [weak self, showFolder] in
            let isShown = await showFolder?(ReaderScheme.file(for: url)) == true
            guard let self, !isClosed, arrival == arrivals.last else { return }
            if isShown { closeDocument?() } else { page.load(URLRequest(url: url)) }
        }
    }

    /// Loads what waited for a folder, once the owner has chosen one: the file of `link`, whose alert
    /// asked for it, if the folder holds the file (LINKS-7.3), and otherwise the page shown again, with
    /// the files the folder holds (LOCALFILES-3.1, LINKS-16.1). No other link opens (LINKS-17.1). What
    /// looked like a file can turn out to be a folder now that the app can look (LINKS-23.1).
    public func reload(for link: LinkOutOfReach? = nil) async throws {
        if let link, grants.covers(link.file) {
            if FileReading.isFolder(link.file, document: documentURL, grants: grants) {
                openFolder(at: link.page)
                return
            }
            endSilence(onArrivalOf: page.load(URLRequest(url: link.page))) { $0.url == link.page }
        } else {
            forgetFiles()
            page.reload()
        }
        try await loadEnds()
        update()
    }

    /// Reads the file a message page stands for again and shows it, or the page that says why not, in
    /// the message's place, with no page to go back to (DOCUMENTS-15.1).
    private func tryAgain() {
        // A reload would keep the place on the page, and a file just opened shows from its top.
        if shown.isMessage { replacePage(with: shown.page) }
    }

    /// A link the owner tapped whose file iOS keeps out of the app's reach (LINKS-7.3).
    public struct LinkOutOfReach: Sendable {
        /// The file the link leads to.
        public let file: URL
        /// The folder to ask the owner for: the deepest one that holds the page shown and the file.
        public let folder: URL
        /// The page to load once a folder that holds the file is granted.
        let page: URL
    }

    /// Notes that `page` tried to load `file`, which iOS keeps out of the app's reach. For a link the
    /// owner tapped, the app asks for the folder at once (LINKS-7.3). Any other file counts for the
    /// `Allow Access` button (LOCALFILES-2.3): of the page that shows it, or, when a script tried to go
    /// to it, of the page the script is on.
    private func note(_ file: URL, outOfReachFor page: String, asPage: Bool) {
        guard asPage, let pending = navigation.pending, ReaderScheme.resourceKey(pending.page) == page else {
            outOfReach.add(file, page: page)
            return
        }
        navigation.pending = nil
        if !pending.isTap {
            outOfReach.add(file, page: pending.source ?? page)
        } else if let folder = folder(holding: [file]) {
            askForFolder?(LinkOutOfReach(file: file, folder: folder, page: pending.page))
        }
    }

    /// The files the page shown tried to load that iOS keeps out of the app's reach, other than through
    /// a link the owner tapped (LOCALFILES-2.3).
    public var filesOutOfReach: [URL] {
        (outOfReach.files[ReaderScheme.resourceKey(shown.page)] ?? []).filter(isLeftToGrant)
    }

    /// Whether a folder the owner could still grant holds `file`: not once one does, nor once a grant lets
    /// the app see that a symbolic link leads out of the document's location (LOCALFILES-2.3).
    private func isLeftToGrant(_ file: URL) -> Bool {
        !grants.covers(file) && FileReading.isInLocation(file, of: documentURL)
    }

    /// Whether a folder granted since settles a file of the page shown (``isLeftToGrant(_:)``), so whether
    /// loading the page again could show more of it.
    private var hasSettledFiles: Bool {
        !(outOfReach.files[ReaderScheme.resourceKey(shown.page)] ?? []).allSatisfy(isLeftToGrant)
    }

    /// Forgets the files of the page shown before it loads again, as it names again those it still needs:
    /// its document may no longer show them (LOCALFILES-4.1), or no longer open (DOCUMENTS-12.1).
    private func forgetFiles() {
        outOfReach.files[ReaderScheme.resourceKey(shown.page)] = nil
    }

    /// The folder to ask the owner for: the deepest one that holds the file shown and every file out
    /// of reach, by the place a symbolic link leads to. Nil while nothing is out of reach.
    public var folderToOffer: URL? {
        folder(holding: filesOutOfReach)
    }

    /// The deepest folder that holds the page shown and `files`.
    private func folder(holding files: [URL]) -> URL? {
        Self.folder(holding: shown.file, and: files, inLocationOf: documentURL)
    }

    /// The deepest folder that holds `page` and `files`, which lie in the location of `document`. A page
    /// elsewhere, which a link led to through another grant, is left out, as no folder the owner can choose
    /// holds both locations.
    nonisolated static func folder(holding page: URL, and files: [URL], inLocationOf document: URL) -> URL? {
        var folders = files.compactMap { FolderGrants.canonicalComponents($0)?.dropLast() }
        guard !folders.isEmpty else { return nil }
        // The page's own files are beside its address, also when that is a link.
        if let folder = FolderGrants.canonicalComponents(page.deletingLastPathComponent()),
            let documentsFolder = FolderGrants.canonicalComponents(document.deletingLastPathComponent()),
            folder.starts(with: FileReading.location(ofDocumentIn: documentsFolder))
        {
            folders.append(folder[...])
        }
        let common = folders.dropFirst().reduce(folders[0]) { common, folder in
            common.prefix(zip(common, folder).prefix { $0 == $1 }.count)
        }
        return URL(filePath: NSString.path(withComponents: Array(common)), directoryHint: .isDirectory)
    }

    private func isPage(_ file: URL) -> Bool {
        file.standardizedFileURL == documentURL.standardizedFileURL
    }

    /// Updates what the reader says about the page shown whenever the page's address changes or a
    /// load ends. The back list is up to date only once a load ends, so nothing changes mid-load.
    private func watchThePage() {
        withObservationTracking {
            _ = page.url
            _ = page.isLoading
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.watchThePage()
            }
        }
    }

    func update() {
        guard !isClosed, !page.isLoading, let url = page.url, url.scheme == ReaderScheme.name,
            url.host() == ReaderScheme.fileHost
        else { return }
        let file = ReaderScheme.file(for: url)
        let isDocument = isPage(file)
        // At another place on the page now. WebKit's list alone doesn't show that: it can be at the next page already,
        // before its load has begun.
        if url != self.shown.page, url == place?.url { notePlace() }
        let shown = Shown(
            page: url, file: isDocument ? documentURL : file, isMessage: isMessage,
            isSource: url.query() == ReaderScheme.sourceQuery)
        if shown != self.shown { self.shown = shown }
        let canGoBack = !page.backForwardList.backList.isEmpty
        if canGoBack != self.canGoBack { self.canGoBack = canGoBack }
        if let pending = navigation.pending, ReaderScheme.sameResource(pending.page, url) { navigation.pending = nil }
        // WebKit brings a page back as it was, without the files a folder granted since holds (LINKS-17.1).
        if hasSettledFiles {
            forgetFiles()
            page.reload()
            return
        }
        readHeadings(of: url)
    }

    /// Notes whether the page that has just taken the place of the one before it is a message: by the reader's answer, or
    /// by its place in the history if WebKit has brought it back as it was, which it does without asking the reader.
    private func noteMessage() {
        isMessage = navigation.isMessage ?? messages.contains(place)
        notePlace()
    }

    /// Notes whether the page is a message at the place in the history it is at, which a heading of it has of its own.
    private func notePlace() {
        guard let place else { return }
        if isMessage { messages.add(place) } else { messages.remove(place) }
    }

    private var place: WKBackForwardListItem? { pageDelegate.webView?.backForwardList.currentItem }

    /// The elements the table of contents lists: a Markdown page's headings, all rendered into its
    /// article, raw HTML and block quotes included.
    private static let headingSelector = "article :is(h1, h2, h3, h4, h5, h6)"

    /// Each heading's level and text: without formatting or footnote marks, whitespace as it reads,
    /// and a formula as its TeX source, which KaTeX keeps in an annotation (READING-9.2). A heading
    /// the page never shows, `hidden` or styled `display: none` itself or within such an element of
    /// the article, has no text, so it isn't listed; one in a closed `<details>` can show, and is.
    private static let headingsScript = """
        const article = document.querySelector("article");
        const neverShown = (heading) => {
          for (let element = heading; element && element !== article; element = element.parentElement) {
            if (element.hidden || getComputedStyle(element).display === "none") return true;
          }
          return false;
        };
        return [...document.querySelectorAll(selector)].map((heading) => {
          const level = Number(heading.tagName.slice(1));
          if (neverShown(heading)) return [level, ""];
          const copy = heading.cloneNode(true);
          for (const mark of copy.querySelectorAll("sup.footnote-ref")) mark.remove();
          for (const formula of copy.querySelectorAll(".katex")) {
            const tex = formula.querySelector('annotation[encoding="application/x-tex"]');
            formula.replaceWith(tex ? tex.textContent : formula.textContent);
          }
          return [level, copy.textContent.replace(/\\s+/g, " ").trim()];
        });
        """

    /// Reads the headings of the page at `url` once it is shown, unless they were read for it. A message
    /// has none, and its file can take its place at the same address (DOCUMENTS-15.1).
    private func readHeadings(of url: URL) {
        let key = shown.isMessage ? nil : ReaderScheme.resourceKey(url)
        guard key != headingsPage else { return }
        headingsPage = key
        if !headings.isEmpty { headings = [] }
        guard key != nil, !shown.isSource, DocumentKind(documentURL: shown.file) == .markdown else { return }
        run(Self.headingsScript, ["selector": Self.headingSelector]) { [weak self] found in
            guard let self, headingsPage == key, let rows = found as? [[Any]] else { return }
            headings = rows.enumerated().compactMap { index, row in
                guard row.count == 2, let level = (row[0] as? NSNumber)?.intValue, let text = row[1] as? String,
                    !text.isEmpty
                else { return nil }
                return Heading(id: index, level: level, text: text)
            }
        }
    }

    /// A heading of the page shown, as the table of contents lists it.
    public struct Heading: Identifiable, Equatable, Sendable {
        /// Its place among the page's headings, counting from 0, which also tells two alike apart.
        public let id: Int
        /// 1 for an h1, up to 6 for an h6.
        public let level: Int
        public let text: String
    }

    /// The page shown.
    private struct Shown: Equatable {
        /// Its `margin://file/` URL.
        var page: URL
        /// The file it shows, or would show if it isn't a message.
        var file: URL
        var isMessage = false
        var isSource = false
    }
}

/// What the reader's navigation decider shares with the reader.
@MainActor
final class Navigation {
    let documentURL: URL
    let grants: FolderGrants
    let messages: MessagePages
    /// Whether links to files other than the document go nowhere (``Reader/init(sharedFile:)``).
    let onlyTheDocument: Bool
    /// The last page a link or a script led to, while it isn't shown yet.
    var pending: Pending?
    /// The address of a link the owner tapped that asks for a new window, or of the message for a file behind a tapped
    /// link, until the page loads it.
    var tappedForNewWindow: URL?
    /// Called with each file iOS keeps out of the app's reach, as ``ReaderSchemeHandler/outOfReach`` is.
    var onOutOfReach: ((_ file: URL, _ page: String, _ asPage: Bool) -> Void)?
    /// Called when the owner taps `Try Again` on a message page.
    var tryAgain: (() -> Void)?
    /// Called when the page starts loading a page other than the one shown, with that page's key.
    var onPageStart: ((String) -> Void)?
    var openExternally: ((URL) -> Void)?
    var askToOpen: ((URL) -> Void)?
    /// Called with the page of each folder a link the owner tapped leads to.
    var openFolder: ((URL) -> Void)?
    var loadInPlace: ((URL) -> Void)?
    /// Called with the message for a file whose page would have taken the place of the one shown.
    var replacePage: ((URL) -> Void)?
    /// The address of the page.
    var address: (() -> URL?)?

    /// Whether no page may ask to open an address (``Reader/stopAsking()``).
    var isSilent = false
    /// The last load the page has begun, by whomever, be it to go to a heading of its own. It stops the one before it,
    /// if that is still on its way.
    var lastLoad = Load()
    /// Whether its page is a message in place of a file, once the reader has answered for it. Nil for a page that
    /// WebKit brings back as it was, which it doesn't ask for.
    var isMessage: Bool?
    /// Called with it if the owner's tap on a link has begun it.
    var onTappedLoad: ((Load) -> Void)?

    /// Notes that the page has begun to load `url`.
    func noteLoad(of url: URL, isNewPage: Bool = true) {
        lastLoad = Load(number: lastLoad.number + 1, url: url, isNewPage: isNewPage)
        isMessage = nil
    }

    init(documentURL: URL, grants: FolderGrants, messages: MessagePages, onlyTheDocument: Bool = false) {
        self.documentURL = documentURL
        self.grants = grants
        self.messages = messages
        self.onlyTheDocument = onlyTheDocument
    }

    /// Asks the owner about `url`, which a page goes to by itself, unless pages are to be silent.
    func ask(toOpen url: URL) async {
        if isSilent {
            // The page the owner asked for can try before the news that it is here has come. Once another load has
            // begun, this try is over: the page it came from is gone, or as good as gone.
            let load = lastLoad
            try? await Task.sleep(for: .milliseconds(100))
            guard load == lastLoad else { return }
        }
        if !isSilent { askToOpen?(url) }
    }

    /// Whether the owner tapped a link to start `action`, rather than a script clicking one or going
    /// elsewhere by itself (LINKS-7.3, LOCALFILES-2.3). `action.navigationType` is `.linkActivated` for
    /// a script's click too, but only a tap has a button, as a tap on a form's button also has. A link
    /// that asks for a new window comes twice, tapped and then loaded in the page by the app
    /// (``loadInPlace``), and is the owner's both times.
    func isOwnersTap(_ action: WebPage.NavigationAction) -> Bool {
        action.navigationType == .linkActivated && !action.buttonNumber.isEmpty
            || action.request.url.map { $0 == tappedForNewWindow } ?? false
    }

    /// A load the page has begun.
    struct Load: Equatable {
        /// Its place among them all, which tells two of one address apart.
        var number = 0
        var url: URL?
        /// Whether it is for another page than the one shown, and not for that page again or a heading of it.
        var isNewPage = true
    }

    /// A page on its way.
    struct Pending {
        /// Its URL, fragment included.
        let page: URL
        /// The page it was asked for on, by its ``ReaderScheme/resourceKey(_:)``.
        let source: String?
        /// Whether the owner tapped a link to it (``Navigation/isOwnersTap(_:)``).
        let isTap: Bool
    }
}

/// Decides where each navigation of the page goes: a link to the web or another app's address
/// leaves Margin through the system (LINKS-1.1), once the owner agrees if they didn't tap it
/// (LINKS-19.1); a frame stays in the page (LINKS-2.1); a tapped link to a folder goes to the document
/// browser (LINKS-23.1); a link to a file loads in the page, with scripts as its kind of page runs them
/// (LINKS-3.1, LINKS-5.2), unless the reader shows only its document, which a link to a file or a folder
/// then leaves in place (VIEW-12.2); and a message takes the place of a file WebKit can't show.
struct LinkDecider: WebPage.NavigationDeciding {
    let navigation: Navigation

    func decidePolicy(
        for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences
    ) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        // A frame loads what its page's policy lets it load, in the page. One at the page's own address is answered as
        // the page is (``ReaderSchemeHandler``), so a script that gives its page a folder's address could read there
        // whether the folder exists (LOCALFILES-8.1). A page that frames itself is a file the reader has shown.
        if let target = action.target, !target.isMainFrame {
            let isThePages = action.request.mainDocumentURL.map { ReaderScheme.sameResource($0, url) } ?? false
            return isThePages && !navigation.messages.hasShown(ReaderScheme.file(for: url)) ? .cancel : .allow
        }
        guard url.scheme == ReaderScheme.name else {
            if url.scheme == "about" {
                // A blank page takes the place of the one on its way as any other does.
                if action.target != nil { navigation.noteLoad(of: url) }
                return .allow
            }
            await leave(for: url, by: action)
            return .cancel
        }
        if ReaderScheme.isTryAgain(url) {
            navigation.tryAgain?()
            return .cancel
        }
        if navigation.onlyTheDocument, url.host() == ReaderScheme.fileHost,
            !ReaderScheme.isPage(url, of: navigation.documentURL)
        {
            return .cancel
        }
        let isTap = navigation.isOwnersTap(action)
        if isTap, url.host() == ReaderScheme.fileHost,
            FileReading.isFolder(
                ReaderScheme.file(for: url), document: navigation.documentURL, grants: navigation.grants)
        {
            navigation.openFolder?(url)
            return .cancel
        }
        guard let target = action.target else {
            // A link that asks for a new window opens in the page.
            navigation.tappedForNewWindow = isTap ? url : nil
            navigation.loadInPlace?(url)
            return .cancel
        }
        navigation.tappedForNewWindow = nil
        // The page to leave, also for a link in one of its frames, whose source is the frame. WebKit
        // names no page for such a link to a heading of the page itself.
        let left = target.request.url
        let current = left?.scheme == ReaderScheme.name ? left : navigation.address?()
        let isNewPage = current.map { !ReaderScheme.sameResource($0, url) } ?? true
        navigation.noteLoad(of: url, isNewPage: isNewPage)
        if url.host() == ReaderScheme.fileHost {
            let file = ReaderScheme.file(for: url)
            let isDocument = file.standardizedFileURL == navigation.documentURL.standardizedFileURL
            preferences.allowsContentJavaScript =
                isDocument ? DocumentKind(documentURL: file) != .text : LinkedFile(file).runsScripts
            if isNewPage, action.navigationType != .backForward {
                navigation.pending = Navigation.Pending(
                    page: url, source: current.map(ReaderScheme.resourceKey), isTap: isTap)
                navigation.onPageStart?(ReaderScheme.resourceKey(url))
            }
            // A link to a heading of the page itself loads nothing.
            if isTap, isNewPage || url.fragment() == nil { navigation.onTappedLoad?(navigation.lastLoad) }
        }
        return .allow
    }

    /// What WebKit can't show, it would show as its bytes read as text, so the page that says so comes in its place
    /// (LINKS-5.2), as the owner's if they tapped the link, and also where the page shown is loaded again, as by `Try
    /// Again` (DOCUMENTS-15.1). What a frame loads is its page's own affair (HTML-1.2).
    func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy {
        guard let url = response.response.url, url.host() == ReaderScheme.fileHost,
            let load = navigation.lastLoad.url, ReaderScheme.sameResource(load, url)
        else { return .allow }
        // WebKit asks about the answer to a frame at that address too, and doesn't say whose it is. A message stays one.
        if navigation.isMessage != true {
            navigation.isMessage = ReaderSchemeHandler.Resource.isMessage(response.response)
        }
        if response.canShowMimeType { return .allow }
        let message = ReaderScheme.pageURL(for: ReaderScheme.file(for: url), query: ReaderScheme.unshowableQuery)
        if navigation.lastLoad.isNewPage {
            navigation.tappedForNewWindow = navigation.pending?.isTap == true ? message : nil
            navigation.loadInPlace?(message)
        } else {
            navigation.replacePage?(message)
        }
        return .cancel
    }

    /// Hands `url`, an address outside Margin, to the system if the owner tapped a link to it (LINKS-1.1), and
    /// has the owner asked about any other (LINKS-19.1). Nothing comes of a form's address, or of one only the
    /// page itself can use, which no app takes (LINKS-22.1).
    @MainActor
    private func leave(for url: URL, by action: WebPage.NavigationAction) async {
        if ["blob", "data", "file"].contains(url.scheme) { return }
        if navigation.isOwnersTap(action) {
            navigation.openExternally?(url)
        } else if action.target == nil, navigation.isSilent {
            // A try for a new window, unlike any other, seldom stops a load that has started, so it could outlast its
            // page (``Navigation/ask(toOpen:)``). The page the owner asked for makes none before the news that it is
            // here: on iOS such a try only comes of a tap (LINKS-22.1).
            return
        } else if ![.formSubmitted, .formResubmitted].contains(action.navigationType) {
            await navigation.ask(toOpen: url)
        }
    }
}

/// Whether the page has drawn what it has loaded (``Reader/loadEnds()``).
@MainActor
@Observable
final class Drawing {
    var isOver = false
}

/// The files pages found out of reach, by the page that tried to load them, collected on the main
/// actor as the page's requests fail.
@MainActor
@Observable
final class OutOfReachFiles {
    /// By ``ReaderScheme/resourceKey(_:)`` of the page.
    var files: [String: [URL]] = [:]

    func add(_ file: URL, page: String) {
        if !(files[page] ?? []).contains(file) { files[page, default: []].append(file) }
    }
}
