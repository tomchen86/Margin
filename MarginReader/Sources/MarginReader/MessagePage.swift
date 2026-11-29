/// The page that stands in for a linked file the reader can't show or can't find (LINKS-5.1,
/// LINKS-6.1): one sentence, in the system font at the owner's text size, light or dark with the
/// system (LINKS-10.1).
enum MessagePage {
    static func html(_ message: String, title: String) -> String {
        """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src \(ReaderScheme.appURL(""))">
        <title>\(TextPage.escaped(title))</title>
        <link rel="stylesheet" href="\(ReaderScheme.appURL("message.css"))">
        </head>
        <body><p class="message">\(TextPage.escaped(message))</p></body>
        </html>
        """
    }

    /// What the page says for a file that exists but isn't a kind the reader shows.
    static func cannotShow(_ name: String) -> String { "Margin can’t show “\(name)”." }

    /// What the page says for a file that doesn't exist.
    static func cannotFind(_ name: String) -> String { "Margin can’t find “\(name)”." }
}
