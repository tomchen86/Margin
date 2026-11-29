import Foundation

/// The page that shows a Markdown or HTML document's source: its text as written, unrendered,
/// decoded exactly as its rendered page is (READING-6.1), shown as ``TextPage`` shows a text file.
enum SourcePage {
    static func html(_ document: Data, kind: DocumentKind, title: String) -> String {
        // An HTML document served as it is, because it declares its charset (``HTMLPage``), is
        // decoded in the page by WebKit's own decoders, the ones that decode its rendered page.
        guard kind == .html, TextDecoding.decodingByteOrderMark(document) == nil else {
            return TextPage.html(TextDecoding.string(from: document), title: title)
        }
        // Labels hold no spaces, so the page splits them at spaces.
        let charsets = HTMLPage.declaredCharsets(document)
        guard !charsets.isEmpty else {
            return TextPage.html(TextDecoding.string(from: document), title: title)
        }
        return """
            <!doctype html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src \(ReaderScheme.appURL("")); script-src \(ReaderScheme.appURL("source.js"))">
            <title>\(TextPage.escaped(title))</title>
            <link rel="stylesheet" href="\(ReaderScheme.appURL("text.css"))">
            </head>
            <body><pre class="text" data-charsets="\(TextPage.escaped(charsets.joined(separator: " ")))" data-source="\(document.base64EncodedString())"></pre>
            <script src="\(ReaderScheme.appURL("source.js"))"></script></body>
            </html>
            """
    }
}
