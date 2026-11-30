import Foundation

/// The page that shows an HTML document as its author wrote it (HTML-1.1): the document itself,
/// with nothing of the reader's own, decoded as a browser would decode the file.
enum HTMLPage {
    /// The bytes to serve for an HTML document and the text encoding to serve them in.
    ///
    /// A document without a byte-order mark that declares a charset WebKit's prescan finds in the
    /// file as written (``CharsetPrescan``) is served as it is, in that charset, so nothing added to
    /// it, such as the viewport tag, can move the declaration out of the prescan's reach (HTML-6.2).
    /// A declaration of the `replacement` encoding decodes to a single replacement mark. Any other
    /// document is decoded by ``TextDecoding`` and served as UTF-8, which then also outranks a
    /// declaration the prescan doesn't find.
    static func page(_ document: Data) -> (data: Data, textEncoding: String) {
        switch declaredEncoding(document) {
        case "replacement"?: (withViewport(Data(replacement.utf8)), "utf-8")
        case let encoding?: (withViewport(document), encoding)
        case nil: (withViewport(Data(TextDecoding.string(from: document).utf8)), "utf-8")
        }
    }

    /// What a document of the `replacement` encoding decodes to.
    static let replacement = "\u{FFFD}"

    /// The charset a document without a byte-order mark declares, as ``CharsetPrescan`` finds it;
    /// nil when it has a byte-order mark or declares none the prescan finds.
    static func declaredEncoding(_ document: Data) -> String? {
        guard TextDecoding.decodingByteOrderMark(document) == nil else { return nil }
        return CharsetPrescan.declaredEncoding(document)
    }

    /// Lays a document without a viewport tag out as wide as the screen, unzoomed (HTML-2.1).
    static let viewport = #"<meta name="viewport" content="width=device-width, initial-scale=1">"#

    /// How far into a document the viewport tag's doctype is looked for.
    static let prescanLength = CharsetPrescan.length

    /// `document` with `viewport` right after its doctype, or at its start when it has none,
    /// unless it already has a viewport tag. After the doctype, the tag doesn't change the
    /// document's mode, and the parser puts it in the document's head.
    static func withViewport(_ document: Data) -> Data {
        if latin1(document).contains(/(?i)<meta\b[^>]*\bname\s*=\s*["']?\s*viewport\b/) {
            return document
        }
        let head = latin1(document.prefix(prescanLength))
        let offset =
            head.firstMatch(of: /(?i)<!doctype\b[^>]*>/).map {
                head.unicodeScalars.distance(from: head.startIndex, to: $0.range.upperBound)
            } ?? 0
        var page = Data(document.prefix(offset))
        page.append(Data(viewport.utf8))
        page.append(document.dropFirst(offset))
        return page
    }

    /// The bytes as ISO Latin-1 text: one character per byte, so offsets are byte offsets and
    /// ASCII markup reads the same in any ASCII-compatible encoding.
    private static func latin1(_ bytes: Data) -> String {
        String(String.UnicodeScalarView(bytes.map { Unicode.Scalar($0) }))
    }
}
