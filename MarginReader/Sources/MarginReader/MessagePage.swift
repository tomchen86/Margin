/// The page that stands in for a file the reader can't show, can't find, or can't open (LINKS-5.2,
/// LINKS-6.1, DOCUMENTS-12.1): one sentence, and for a file that can't be opened the reason and a
/// `Try Again` button, in the system font at the owner's text size, light or dark with the system
/// (LINKS-10.2).
enum MessagePage {
    /// The page that says `message`, and with a `reason`, why, above `Try Again`.
    static func html(_ message: String, reason: String? = nil, title: String) -> String {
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
        <body><p class="message">\(TextPage.escaped(message))</p>\(reason.map(why) ?? "")</body>
        </html>
        """
    }

    /// The reason and the button. The button is a form's, which works where page scripts are off, as
    /// they are for a text file: the page's decider takes its address for a tap (``ReaderScheme/tryAgain``).
    private static func why(_ reason: String) -> String {
        """

        <p class="message">\(TextPage.escaped(reason))</p>
        <form class="message" action="\(ReaderScheme.tryAgain)"><button>Try Again</button></form>
        """
    }

    /// What the page says for a file that exists but isn't a kind the reader shows, or that WebKit can't show or play.
    static func cannotShow(_ name: String) -> String { "Margin can’t show “\(name)”." }

    /// What the page says for a file that doesn't exist.
    static func cannotFind(_ name: String) -> String { "Margin can’t find “\(name)”." }

    /// What the page says for a file that exists and can't be read, above the reason (DOCUMENTS-12.1).
    static func cannotOpen(_ name: String) -> String { "Margin can’t open “\(name)”." }

    /// The reason when iOS refuses Margin the file (DOCUMENTS-13.1).
    static let noPermission = "Margin doesn’t have permission to read it. Open it again from the Files app."

    /// The reason when the file's contents aren't on the device and can't be downloaded (DOCUMENTS-14.1).
    static let notDownloaded = "It couldn’t be downloaded. Check your internet connection and try again."

    /// What the page says when the share sheet hands over no file, above the reason (VIEW-17.1).
    static let cannotOpenSharedFile = "Margin can’t open this file."

    /// The reason when the share sheet hands over no file and iOS names no file error.
    static let notProvided = "The app you shared it from didn’t provide it."
}
