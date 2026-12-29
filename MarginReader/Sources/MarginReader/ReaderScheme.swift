import Foundation
import Synchronization
import UniformTypeIdentifiers
import WebKit

/// The `margin://` URLs a reader's page loads (ADR-0004).
///
/// - `margin://file/<absolute path>`: the document's page, rendered Markdown, the HTML as written,
///   or the text as written; with the query `source`, its source; a file a link leads to, as a
///   page of its own (LINKS-3.1, LINKS-5.2, LINKS-6.1), or with the query `margin-cannot-show`, which
///   nobody would write in a link, the page that says the reader can't show it; or a file next to it that
///   the page loads, as it is on disk.
/// - `margin://app/<name>`: a file bundled in `Web/`, such as a stylesheet or the Markdown renderer.
enum ReaderScheme {
    static let name = "margin"
    static let fileHost = "file"
    static let appHost = "app"

    static let sourceQuery = "source"
    static let unshowableQuery = "margin-cannot-show"

    static func pageURL(for documentURL: URL, showingSource: Bool = false) -> URL {
        pageURL(for: documentURL, query: showingSource ? sourceQuery : nil)
    }

    static func pageURL(for file: URL, query: String?) -> URL {
        var components = URLComponents()
        components.scheme = name
        components.host = fileHost
        components.path = file.standardizedFileURL.path(percentEncoded: false)
        components.query = query
        return components.url!
    }

    static func isPage(_ url: URL, of documentURL: URL) -> Bool {
        url.host() == fileHost && file(for: url).standardizedFileURL == documentURL.standardizedFileURL
    }

    /// The file a `margin://file/` URL names; a query or fragment after the name is ignored.
    static func file(for url: URL) -> URL {
        URL(filePath: url.path(percentEncoded: false))
    }

    /// A URL without its fragment, which names a page apart from the place on it.
    static func resourceKey(_ url: URL) -> String {
        String(url.absoluteString.prefix { $0 != "#" })
    }

    /// Whether two URLs name the same page, apart from a fragment.
    static func sameResource(_ first: URL, _ second: URL) -> Bool {
        resourceKey(first) == resourceKey(second)
    }

    /// The source of every file a page loads from disk, for a page's policy.
    static let fileURL = "\(name)://\(fileHost)/"

    static func appURL(_ name: String) -> URL {
        URL(string: "\(Self.name)://\(appHost)/\(name)")!
    }

    /// Where the `Try Again` button of a ``MessagePage`` goes. Nothing is there: the page's navigation
    /// decider reads the file again instead (DOCUMENTS-15.1, VIEW-18.1).
    static let tryAgain = appURL("try-again")

    /// Whether `url` is ``tryAgain``, to which the button's form adds an empty query.
    static func isTryAgain(_ url: URL) -> Bool {
        url.scheme == name && url.host() == appHost && url.path() == tryAgain.path()
    }
}

/// Answers the page's `margin://` requests in the process that shows it, which holds the access to
/// the document and the granted folders.
struct ReaderSchemeHandler: URLSchemeHandler {
    let documentURL: URL
    let grants: FolderGrants
    /// Whether the handler serves the document and the bundled files only (``Reader/init(sharedFile:)``).
    let onlyTheDocument: Bool
    /// The pages served in place of a linked file, which show a message rather than a file.
    let messages: MessagePages
    /// What every answer passes on its way to the page.
    let gate: Gate
    /// Called with each file a page tried to load that iOS keeps out of the app's reach, the
    /// ``ReaderScheme/resourceKey(_:)`` of that page, and whether the file was to be the page itself, as
    /// for a link, so that the page before it still shows.
    let outOfReach: @Sendable (_ file: URL, _ page: String, _ asPage: Bool) -> Void

    func reply(for request: URLRequest) -> Replies {
        let documentURL = documentURL
        let grants = grants
        let onlyTheDocument = onlyTheDocument
        let messages = messages
        let gate = gate
        let outOfReach = outOfReach
        let results = AsyncThrowingStream<URLSchemeTaskResult, any Error> { continuation in
            let task = Task.detached {
                do {
                    guard let url = request.url else { throw URLError(.badURL) }
                    if gate.isClosed { throw URLError(.cancelled) }
                    // A page load, as opposed to a file a page loads, such as an image: a missing
                    // image stays a broken image, a missing page gets a message.
                    let asPage = request.mainDocumentURL.map { ReaderScheme.sameResource($0, url) } ?? false
                    let resource: Resource
                    do {
                        resource = try Self.contents(
                            of: url, documentURL: documentURL, grants: grants, onlyTheDocument: onlyTheDocument,
                            asPage: asPage)
                    } catch let error where url.host() == ReaderScheme.fileHost && FileReading.isOutOfReach(error) {
                        outOfReach(
                            ReaderScheme.file(for: url), ReaderScheme.resourceKey(request.mainDocumentURL ?? url),
                            asPage)
                        throw error
                    }
                    if asPage, url.host() == ReaderScheme.fileHost {
                        messages.record(url, isMessage: resource.isMessage)
                    }
                    let response = URLResponse(
                        url: url, mimeType: resource.mimeType, expectedContentLength: resource.data.count,
                        textEncodingName: resource.textEncoding)
                    continuation.yield(.response(response))
                    continuation.yield(.data(resource.data))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return Replies(results: results, gate: gate)
    }

    /// What WebKit reads of `results`: all of it, unless the gate closes first, and no error once it has stopped
    /// the request, as when the page goes elsewhere in that moment. WebKit would hand the error to the stopped
    /// request, which raises an exception and ends the app.
    struct Replies: AsyncSequence {
        let results: AsyncThrowingStream<URLSchemeTaskResult, any Error>
        let gate: Gate

        func makeAsyncIterator() -> Iterator { Iterator(results: results.makeAsyncIterator(), gate: gate) }

        // Both checks run where WebKit takes the result, on the main actor, where the document closes and WebKit
        // stops the request, so nothing comes in between.
        struct Iterator: AsyncIteratorProtocol {
            var results: AsyncThrowingStream<URLSchemeTaskResult, any Error>.Iterator
            let gate: Gate

            mutating func next(isolation actor: isolated (any Actor)?) async throws -> URLSchemeTaskResult? {
                do {
                    let result = try await results.next(isolation: actor)
                    if gate.isClosed { throw URLError(.cancelled) }
                    return result
                } catch {
                    if Task.isCancelled { return nil }
                    throw error
                }
            }
        }
    }

    /// What the handler answers a request with.
    struct Resource {
        let data: Data
        let mimeType: String
        /// The encoding of a text resource, or nil to let WebKit find it, as a browser does for a file.
        let textEncoding: String?
        /// Whether this is a message in place of a linked file, rather than the file.
        var isMessage = false
    }

    /// What the handler answers for `url`. With `asPage`, a `margin://file/` URL for a file other
    /// than the document is a link the page follows, answered with a page for that file. With
    /// `onlyTheDocument`, no file but the document is read. A document that is gone or can't be read
    /// gets a message.
    static func contents(
        of url: URL, documentURL: URL, grants: FolderGrants, onlyTheDocument: Bool = false, asPage: Bool = false
    ) throws -> Resource {
        switch url.host() {
        case ReaderScheme.appHost:
            return try bundledFile(url.path(percentEncoded: false))
        case ReaderScheme.fileHost where ReaderScheme.isPage(url, of: documentURL):
            let name = documentURL.lastPathComponent
            let document: Data
            do {
                document = try FileReading.data(of: documentURL, document: documentURL, grants: grants)
            } catch let error as UnreadableFile {
                return message(MessagePage.cannotOpen(name), reason: error.reason, title: name)
            } catch let error where FileReading.isMissing(error) {
                return message(MessagePage.cannotFind(name), title: name)
            }
            return page(
                for: document, kind: DocumentKind(documentURL: documentURL), title: name,
                showingSource: url.query() == ReaderScheme.sourceQuery)
        case ReaderScheme.fileHost where onlyTheDocument:
            // Reported as missing, not out of reach, so no folder is offered.
            throw URLError(.fileDoesNotExist)
        case ReaderScheme.fileHost where asPage:
            return try linkedPage(
                ReaderScheme.file(for: url), documentURL: documentURL, grants: grants, query: url.query())
        case ReaderScheme.fileHost:
            // A file the page loads, such as an image, a stylesheet, or data next to the document,
            // read only and served as it is, so WebKit finds a text file's encoding as a browser does.
            let file = ReaderScheme.file(for: url)
            let data = try FileReading.data(of: file, document: documentURL, grants: grants)
            return Resource(data: data, mimeType: mimeType(of: file), textEncoding: nil)
        default:
            throw URLError(.fileDoesNotExist)
        }
    }

    /// The page that shows `document`'s bytes as a document of `kind`, or its source.
    private static func page(for document: Data, kind: DocumentKind, title: String, showingSource: Bool) -> Resource {
        if showingSource, kind != .text {
            let page = SourcePage.html(document, kind: kind, title: title)
            return Resource(data: Data(page.utf8), mimeType: "text/html", textEncoding: "utf-8")
        }
        switch kind {
        case .markdown:
            let page = MarkdownPage.html(TextDecoding.string(from: document), title: title)
            return Resource(data: Data(page.utf8), mimeType: "text/html", textEncoding: "utf-8")
        case .html:
            let (page, textEncoding) = HTMLPage.page(document)
            return Resource(data: page, mimeType: "text/html", textEncoding: textEncoding)
        case .text:
            let page = TextPage.html(TextDecoding.string(from: document), title: title)
            return Resource(data: Data(page.utf8), mimeType: "text/html", textEncoding: "utf-8")
        }
    }

    /// The page for a file a link leads to: a document as the document browser would show it, an
    /// image or other media as it is, or a message for a file the reader can't show, find, or open.
    /// A file out of reach throws, so the page stays and the app asks for its folder (LINKS-7.3).
    private static func linkedPage(_ file: URL, documentURL: URL, grants: FolderGrants, query: String?) throws
        -> Resource
    {
        let name = file.lastPathComponent
        // WebKit has looked at the file already (``LinkDecider``, ``Reader/mediaScript``).
        if query == ReaderScheme.unshowableQuery { return message(MessagePage.cannotShow(name), title: name) }
        // Wherever it is, unlike anything else outside the folders a page may read (LINKS-24.1).
        if FileReading.isFolder(file, document: documentURL, grants: grants) {
            return message(MessagePage.cannotShow(name), title: name)
        }
        let data: Data
        do {
            data = try FileReading.data(of: file, document: documentURL, grants: grants)
        } catch let error where FileReading.isOutOfReach(error) {
            throw error
        } catch let error where FileReading.isMissing(error) {
            return message(MessagePage.cannotFind(name), title: name)
        } catch let error as UnreadableFile where LinkedFile(file) != .unshowable {
            return message(MessagePage.cannotOpen(name), reason: error.reason, title: name)
        } catch {
            // A package, or a file of a kind the reader doesn't show, which reading it wouldn't change.
            return message(MessagePage.cannotShow(name), title: name)
        }
        switch LinkedFile(file, holding: data) {
        case .document(let kind):
            return page(for: data, kind: kind, title: name, showingSource: query == ReaderScheme.sourceQuery)
        case .media:
            return Resource(data: data, mimeType: mimeType(of: file), textEncoding: nil)
        case .unshowable:
            return message(MessagePage.cannotShow(name), title: name)
        }
    }

    private static func message(_ text: String, reason: String? = nil, title: String) -> Resource {
        let page = MessagePage.html(text, reason: reason, title: title)
        return Resource(data: Data(page.utf8), mimeType: "text/html", textEncoding: "utf-8", isMessage: true)
    }

    private static func mimeType(of file: URL) -> String {
        UTType(filenameExtension: file.pathExtension)?.preferredMIMEType
            ?? audioTypes[file.pathExtension.lowercased()] ?? "application/octet-stream"
    }

    /// The types of audio that iOS names none for and WebKit plays once it is told one it knows (LINKS-5.2).
    private static let audioTypes = ["caf": "audio/x-caf", "aifc": "audio/aiff", "m4b": "audio/x-m4b"]

    /// A file directly in `Web/`, or in `Web/fonts/`, where KaTeX's stylesheet looks for its fonts;
    /// any other path, such as one with `..` or another folder, is not found.
    private static func bundledFile(_ path: String) throws -> Resource {
        let components = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        let folder = components.count == 2 && components.first == "fonts" ? "Web/fonts" : "Web"
        guard path.hasPrefix("/"), components.count == 1 || folder == "Web/fonts",
            let name = components.last.map(String.init), !name.isEmpty, name != ".", name != "..",
            let file = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: folder)
        else { throw URLError(.fileDoesNotExist) }
        let mimeType = mimeType(of: file)
        // The reader's own stylesheets and scripts are UTF-8.
        return Resource(
            data: try Data(contentsOf: file), mimeType: mimeType,
            textEncoding: mimeType.hasPrefix("text/") ? "utf-8" : nil)
    }
}

/// The way of every file to the page, open until its document closes. From then on the page gets none, whoever still
/// holds it (DOCUMENTS-17.1).
final class Gate: Sendable {
    private let closed = Mutex(false)

    var isClosed: Bool { closed.withLock { $0 } }

    func close() { closed.withLock { $0 = true } }
}

/// Whether each page, the last time the reader answered for it, was a message in place of its file. It goes by the
/// address, as a document and its source can have had different answers.
final class MessagePages: Sendable {
    /// By the file, then by the page's ``ReaderScheme/resourceKey(_:)``.
    private let answers = Mutex<[URL: [String: Bool]]>([:])

    func record(_ page: URL, isMessage: Bool) {
        answers.withLock { $0[Self.file(of: page), default: [:]][ReaderScheme.resourceKey(page)] = isMessage }
    }

    func contains(_ page: URL) -> Bool {
        answers.withLock { $0[Self.file(of: page)]?[ReaderScheme.resourceKey(page)] == true }
    }

    /// Whether a page of the file `page` names was the file, and not a message or no page at all. A script can give its
    /// page an address the reader has never answered for, such as one with a query.
    func hasShownFile(of page: URL) -> Bool {
        answers.withLock { $0[Self.file(of: page)]?.values.contains(false) == true }
    }

    private static func file(of page: URL) -> URL { ReaderScheme.file(for: page).standardizedFileURL }
}
