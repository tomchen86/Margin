import FileProvider
import Foundation
import Testing

@testable import MarginReader

/// Files that are there and can't be read: which of them count as out of reach, what the page says of
/// the others, and that neither they nor a grant let a page read any other file.
@Suite struct UnreadableFileTests {
    let outer: URL
    let notes: URL
    let document: URL
    let grants = FolderGrants(defaultsKey: nil)

    init() throws {
        outer = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        notes = outer.appending(path: "Notes", directoryHint: .isDirectory)
        document = notes.appending(path: "Trip.md")
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        try Data("# Trip".utf8).write(to: document)
    }

    @Test func aDocumentIOSRefusesIsNeverOutOfReach() throws {
        try lock(document)
        let thrown = try #require(error(reading: document))
        #expect((thrown as? UnreadableFile)?.reason == MessagePage.noPermission)
        #expect(!FileReading.isOutOfReach(thrown) && !FileReading.isMissing(thrown))
        for source in [false, true] {
            let page = try ReaderSchemeHandler.contents(
                of: ReaderScheme.pageURL(for: document, showingSource: source), documentURL: document, grants: grants,
                asPage: true)
            #expect(page.isMessage)
            let html = String(decoding: page.data, as: UTF8.self)
            #expect(html.contains("Margin can’t open “Trip.md”.") && html.contains("Try Again"))
        }
    }

    @Test func aFileIOSRefusesIsOutOfReachOnlyWhileAFolderIsLeftToGrant() throws {
        let day = notes.appending(path: "Day 1.md")
        try Data("# Day 1".utf8).write(to: day)
        try lock(day)
        #expect(FileReading.isOutOfReach(try #require(error(reading: day))), "its folder can be offered")
        #expect(throws: CocoaError.self, "so its page is not a message") { try page(for: day) }

        try grants.grant(notes)
        let thrown = try #require(error(reading: day))
        #expect((thrown as? UnreadableFile)?.reason == MessagePage.noPermission, "the grant leaves nothing to ask for")
        #expect(!FileReading.isOutOfReach(thrown) && !FileReading.isMissing(thrown))
        #expect(try page(for: day).contains("Margin can’t open “Day 1.md”."))
    }

    @Test func aFolderOrAKindTheReaderDoesNotShowStaysThatWhenItCantBeRead() throws {
        let archive = notes.appending(path: "archive.zip")
        try Data([0x50, 0x4B]).write(to: archive)
        try lock(archive)
        let folder = notes.appending(path: "Days", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try lock(folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        try grants.grant(notes)
        let shown = try page(for: archive)
        #expect(shown.contains("Margin can’t show “archive.zip”.") && !shown.contains("Try Again"))
        #expect(FileReading.isMissing(try #require(error(reading: folder))), "a folder is no file to say this of")
    }

    /// A refusal, a grant, and the same address read again: where the file really is decides each time.
    @Test func checksAnAddressAgainAfterAGrant() throws {
        let secret = outer.appending(path: "secret.md")
        try Data("secret".utf8).write(to: secret)
        let link = notes.appending(path: "Day 1.md")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: secret)
        try lock(secret)
        #expect(error(reading: link) != nil && error(reading: secret) != nil, "while iOS refuses it")

        try grants.grant(notes)
        #expect(error(reading: link).map { $0 is UnreadableFile } == false, "nothing is said of a file elsewhere")
        try unlock(secret)
        for file in [link, secret, notes.appending(path: "../secret.md")] {
            let thrown = try #require(error(reading: file), "\(file.path): Notes doesn't hold it")
            #expect(FileReading.isMissing(thrown), "\(file.path)")
        }

        // A readable file in the granted folder, then a link out of it in its place, at one address.
        try FileManager.default.removeItem(at: link)
        try Data("# Day 1".utf8).write(to: link)
        #expect(error(reading: link) == nil)
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: secret)
        #expect(FileReading.isMissing(try #require(error(reading: link))))

        try grants.grant(outer)
        #expect(error(reading: link) == nil, "a folder that holds the file itself serves it")
    }

    /// Following a link by hand decides what to ask for, never what a page may read (LOCALFILES-5.1).
    @Test func aLinkToAPlaceItCantSeeIsMissingAndNeverRead() throws {
        let hidden = outer.appending(path: "Hidden", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: hidden, withIntermediateDirectories: true)
        try Data("secret".utf8).write(to: hidden.appending(path: "secret.md"))
        let link = notes.appending(path: "Day 1.md")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "../Hidden/secret.md")
        try lock(hidden)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hidden.path) }
        #expect(FileReading.isMissing(try #require(error(reading: link))), "no folder is offered")
        try grants.grant(notes)
        #expect(FileReading.isMissing(try #require(error(reading: link))), "the folder of the link isn't enough")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hidden.path)
        #expect(FileReading.isMissing(try #require(error(reading: link))), "nor once iOS would let the app read it")
    }

    static let failedDownloads: [NSError] = [
        NSError(domain: NSPOSIXErrorDomain, code: Int(ETIMEDOUT)),
        NSError(domain: NSPOSIXErrorDomain, code: Int(EDEADLK)),
        NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet),
        NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.serverUnreachable.rawValue),
        NSError(domain: NSCocoaErrorDomain, code: CocoaError.ubiquitousFileUnavailable.rawValue),
    ]

    @Test(arguments: failedDownloads)
    func saysThatADownloadFailed(_ cause: NSError) {
        let error = CocoaError(.fileReadUnknown, userInfo: [NSUnderlyingErrorKey: cause])
        #expect(!FileReading.isMissing(error) && !FileReading.isOutOfReach(error))
        #expect(UnreadableFile(document, because: error).reason == MessagePage.notDownloaded)
        #expect(NoFilePage.reason(for: Self.fromTheShareSheet(error)) == MessagePage.notDownloaded)
    }

    /// An error of `open` that means neither "no permission" nor "nothing there", as when a disk fails or
    /// a download does.
    @Test func aFileThatDoesntOpenForAnotherReasonIsNamedOnlyWhereAPageMayRead() throws {
        let day = notes.appending(path: "Day 1.md")
        let secret = outer.appending(path: "secret.md")
        for file in [day, secret] { try Data("text".utf8).write(to: file) }
        func error(_ code: Int32, opening file: URL) -> any Error {
            FileReading.notOpened(file, code, document: document, grants: grants)
        }
        let failed = try #require(error(EIO, opening: day) as? UnreadableFile)
        #expect(failed.reason.contains("Day 1.md") && failed.reason != MessagePage.notDownloaded)
        #expect((error(ETIMEDOUT, opening: day) as? UnreadableFile)?.reason == MessagePage.notDownloaded)
        #expect(FileReading.isMissing(error(EIO, opening: secret)), "nothing is said of a file elsewhere")
        #expect(FileReading.isMissing(error(EIO, opening: notes)), "a folder is no file to say this of")
        #expect(FileReading.isMissing(error(ELOOP, opening: day)))
    }

    @Test func givesIOSsOwnReasonForAnyOtherError() {
        let cause = NSError(domain: NSPOSIXErrorDomain, code: Int(EIO))
        let error = CocoaError(
            .fileReadUnknown, userInfo: [NSFilePathErrorKey: document.path, NSUnderlyingErrorKey: cause])
        #expect(UnreadableFile(document, because: error).reason == error.localizedDescription)
        #expect(error.localizedDescription.contains("Trip.md"))
    }

    @Test func givesTheFileErrorUnderTheShareSheetsOwn() {
        // The refusal of the app that shares the file is iOS's to describe: Margin isn't the one refused.
        for code in [CocoaError.fileReadNoSuchFile, .fileReadNoPermission, .fileWriteOutOfSpace] {
            let error = CocoaError(code, userInfo: [NSFilePathErrorKey: document.path])
            #expect(NoFilePage.reason(for: Self.fromTheShareSheet(error)) == error.localizedDescription)
            #expect(NoFilePage.reason(for: error) == error.localizedDescription, "as when the copy can't be kept")
        }
        let nothing = NSError(domain: "NSItemProviderErrorDomain", code: -1000)
        #expect(NoFilePage.reason(for: nothing) == MessagePage.notProvided)
    }

    @Test func offersTryAgainOnlyWithAReasonAndEscapesBoth() {
        let gone = MessagePage.html(MessagePage.cannotFind("<b>.md"), title: "<b>.md")
        #expect(gone.contains("&lt;b&gt;.md") && !gone.contains("<b>") && !gone.contains("<button"))
        let closed = MessagePage.html(MessagePage.cannotOpen("a.md"), reason: "<i>why</i>", title: "a.md")
        #expect(closed.contains("&lt;i&gt;why&lt;/i&gt;") && closed.contains("<button>Try Again</button>"))
    }

    @Test func knowsTheAddressOfTryAgain() throws {
        #expect(ReaderScheme.isTryAgain(ReaderScheme.tryAgain))
        #expect(ReaderScheme.isTryAgain(try #require(URL(string: "margin://app/try-again?"))), "as its form sends it")
        #expect(!ReaderScheme.isTryAgain(ReaderScheme.appURL("text.css")))
        #expect(!ReaderScheme.isTryAgain(try #require(URL(string: "margin://file/try-again"))))
    }

    // MARK: Helpers

    private func error(reading file: URL) -> (any Error)? {
        do {
            _ = try FileReading.data(of: file, document: document, grants: grants)
            return nil
        } catch {
            return error
        }
    }

    /// The page a link to `file` leads to.
    private func page(for file: URL) throws -> String {
        let resource = try ReaderSchemeHandler.contents(
            of: ReaderScheme.pageURL(for: file), documentURL: document, grants: grants, asPage: true)
        return String(decoding: resource.data, as: UTF8.self)
    }

    private func lock(_ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
    }

    private func unlock(_ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
    }

    /// `error` as the share sheet hands it on.
    private static func fromTheShareSheet(_ error: any Error) -> NSError {
        NSError(domain: "NSItemProviderErrorDomain", code: -1000, userInfo: [NSUnderlyingErrorKey: error])
    }
}
