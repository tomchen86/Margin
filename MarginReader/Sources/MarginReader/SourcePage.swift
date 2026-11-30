import Foundation

/// The page that shows a Markdown or HTML document's source: its text as written, unrendered,
/// decoded exactly as its rendered page is (READING-6.1), shown as ``TextPage`` shows a text file.
enum SourcePage {
    static func html(_ document: Data, kind: DocumentKind, title: String) -> String {
        // An HTML document served in the charset it declares (``HTMLPage``) is decoded in the page
        // by WebKit's own decoder for that charset, the one that decodes its rendered page.
        guard kind == .html, let encoding = HTMLPage.declaredEncoding(document) else {
            return TextPage.html(TextDecoding.string(from: document), title: title)
        }
        if encoding == "replacement" {
            return TextPage.html(HTMLPage.replacement, title: title)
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
            <body><pre class="text" data-encoding="\(TextPage.escaped(encoding))" data-source="\(document.base64EncodedString())"></pre>
            <script src="\(ReaderScheme.appURL("source.js"))"></script></body>
            </html>
            """
    }
}
