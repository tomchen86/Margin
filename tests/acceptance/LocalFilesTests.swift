import Foundation
import MarginReader
import Testing
import UIKit

/// docs/specs/local-files/spec.md, through the reader: a `Reader` showing a Markdown file in a window.
@MainActor
@Suite(.serialized)
struct LocalFilesTests {
    @Test("[LOCALFILES-1.2] shows images beside and below the document, SVG included")
    func showsImagesNextToTheDocument() async throws {
        let markdown = "![photo](images/photo.png)\n\n![diagram](diagram.svg)\n"
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data(markdown.utf8),
                "Notes/images/photo.png": Self.png(width: 120, height: 60),
                "Notes/diagram.svg": Data(Self.svg.utf8),
            ],
            opening: "Notes/Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["photo": 120, "diagram": 60])
    }

    @Test("[LOCALFILES-1.2] shows images whose names have spaces or other scripts")
    func showsImagesWithAnyName() async throws {
        let markdown = """
            ![spaced](<images/my photo.png>)

            ![chinese](%E5%9C%96%E7%89%87/%E7%9B%B8%E7%89%87.png)
            """
        let shown = try await ShownDocument.showing(
            files: [
                "Trip.md": Data(markdown.utf8),
                "images/my photo.png": Self.png(width: 120, height: 60),
                "圖片/相片.png": Self.png(width: 90, height: 45),
            ],
            opening: "Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["spaced": 120, "chinese": 90])
    }

    @Test("[LOCALFILES-1.2] ignores a query after the file name")
    func ignoresAQuery() async throws {
        let shown = try await ShownDocument.showing(
            files: [
                "Trip.md": Data("![query](images/photo.png?raw=true)\n".utf8),
                "images/photo.png": Self.png(width: 120, height: 60),
            ],
            opening: "Trip.md")
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["query": 120])
    }

    @Test("[LOCALFILES-5.1] answers a script only with files in the document's folder and Margin's own folder")
    func servesAScriptOnlyTheDocumentsFolder() async throws {
        let secret = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "margin-secret-\(UUID().uuidString).txt")
        try Data("Container secret".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }
        let owners = Self.marginsOwnFolder.appending(path: "margin-shared-\(UUID().uuidString).txt")
        try Data("Owner's note".utf8).write(to: owners)
        defer { try? FileManager.default.removeItem(at: owners) }
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Page.html": Data("<!doctype html><title>Page</title><p>Kiwi grove</p>".utf8),
                "Notes/data.json": Data(#"{"fruit": "Guava"}"#.utf8),
                "secret.txt": Data("Folder secret".utf8),
            ],
            opening: "Notes/Page.html")
        defer { shown.close() }
        let notes = shown.reader.documentURL.deletingLastPathComponent()
        try FileManager.default.createSymbolicLink(
            at: notes.appending(path: "link.txt"),
            withDestinationURL: notes.deletingLastPathComponent().appending(path: "secret.txt"))
        let outside = [
            Bundle.main.bundleURL.appending(path: "Info.plist"), secret,
            URL(filePath: "/System/Library/CoreServices/SystemVersion.plist"),
        ]
        for file in outside {
            #expect((try? Data(contentsOf: file)) != nil, "the app can read \(file.path)")
        }
        let addresses =
            [
                "data.json", Self.pageAddress(of: owners).absoluteString, "../secret.txt",
                // WebKit resolves `..` and `%2e%2e/` before the request, but not a `/` written as `%2F`.
                "..%2Fsecret.txt", "..%2fsecret.txt", "%2E%2E%2Fsecret.txt", "link.txt",
            ] + outside.map { Self.pageAddress(of: $0).absoluteString }
        let loaded = try await shown.json(
            [String?].self,
            """
            return await Promise.all(addresses.map(address =>
              fetch(address).then(response => response.text(), () => null)));
            """, ["addresses": addresses])
        #expect(loaded.count == addresses.count)
        for (address, text) in zip(addresses, loaded) {
            if address == "data.json" {
                #expect(text == #"{"fruit": "Guava"}"#, "the file beside the document loads")
            } else if address.hasSuffix(owners.lastPathComponent) {
                #expect(text == "Owner's note", "the file in Margin's own folder loads")
            } else {
                // Only the size, so a binary file's bytes stay out of the report.
                let bytes = text.map { $0.utf8.count }
                #expect(bytes == nil, "\(address) does not load")
            }
        }
        #expect(shown.reader.filesOutOfReach.isEmpty, "nothing is out of reach: \(shown.reader.filesOutOfReach)")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test("[LOCALFILES-8.1] offers no folder for a device or a pipe a script fetches, or a link to /dev/null")
    func offersNoFolderForWhatIsNotARegularFile() async throws {
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Page.html": Data(
                    #"<!doctype html><title>Page</title><p>Kiwi grove</p><a href="/dev/null">nothing</a>"#.utf8)
            ],
            opening: "Notes/Page.html")
        defer { shown.close() }
        let notes = shown.reader.documentURL.deletingLastPathComponent()
        let pipe = notes.appending(path: "pipe")
        try #require(mkfifo(pipe.path, 0o644) == 0, "a pipe beside the document")
        let loaded = try await shown.json(
            [Bool].self,
            """
            return await Promise.all(["/dev/null", "pipe"].map(address =>
              fetch(address).then(() => true, () => false)));
            """)
        #expect(loaded == [false, false], "neither /dev/null nor the pipe loads: \(loaded)")
        try await shown.settle()
        #expect(shown.reader.filesOutOfReach.isEmpty, "nothing counts as out of reach: \(shown.reader.filesOutOfReach)")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")

        _ = try await shown.evaluate(#"document.querySelector('a').click(); return true"#)
        let message = "Margin can’t find “null”."
        var text = ""
        for _ in 0..<50 where !text.contains(message) {
            try await Task.sleep(for: .milliseconds(200))
            // The page is replaced while the link loads, and asking it then can fail.
            text = (try? await shown.visibleText()) ?? ""
        }
        #expect(text.contains(message), "the link to /dev/null finds nothing: \(text)")
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        #expect(shown.reader.folderToOffer == nil, "and no folder is offered")
    }

    @Test("[LOCALFILES-8.1] answers a symbolic link that loops as missing, and offers no folder")
    func answersALoopAsMissing() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        let notes = folder.appending(path: "Notes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        // loop.png leads to itself; loop.md leads to there.md, which leads back.
        for (link, target) in [("loop.png", "loop.png"), ("loop.md", "there.md"), ("there.md", "loop.md")] {
            try FileManager.default.createSymbolicLink(
                atPath: notes.appending(path: link).path, withDestinationPath: target)
        }
        let shown = try await ShownDocument.showing(
            files: ["Notes/Page.md": Data("# Page\n\nKiwi grove\n\n![loop](loop.png)\n\n[the loop](loop.md)\n".utf8)],
            opening: "Notes/Page.md", in: folder)
        defer { shown.close() }
        try await shown.settle()
        #expect(try await shown.imageWidths()["loop"] == 0, "the image that loops shows nothing")
        #expect(shown.reader.filesOutOfReach.isEmpty, "nothing counts as out of reach: \(shown.reader.filesOutOfReach)")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")

        _ = try await shown.evaluate(#"document.querySelector('a[href="loop.md"]').click(); return true"#)
        let message = "Margin can’t find “loop.md”."
        var text = ""
        for _ in 0..<50 where !text.contains(message) {
            try await Task.sleep(for: .milliseconds(200))
            // The page is replaced while the link loads, and asking it then can fail.
            text = (try? await shown.visibleText()) ?? ""
        }
        #expect(text.contains(message), "the link leads nowhere, as to a missing file: \(text)")
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        #expect(shown.reader.folderToOffer == nil, "and no folder is offered")
    }

    @Test("[LOCALFILES-8.1] offers no folder for a symbolic link that leads outside the document's location")
    func offersNoFolderForALinkThatLeadsOutside() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        // The app may look at a file in Elsewhere but not read it. In Hidden it can't even look: it
        // sees only the path the link holds.
        _ = try ShownDocument.lockedFile(named: "photo.png", in: folder.appending(path: "Elsewhere"))
        _ = try ShownDocument.lockedFile(named: "x.md", in: folder.appending(path: "Elsewhere"))
        _ = try ShownDocument.lockedFile(named: "photo.png", in: folder.appending(path: "Hidden"))
        try Self.setPermissions(0, of: folder.appending(path: "Hidden"))
        defer { try? Self.setPermissions(0o755, of: folder.appending(path: "Hidden")) }
        for (link, target) in [
            ("locked.png", "../Elsewhere/photo.png"), ("hidden.png", "../Hidden/photo.png"),
            ("x.md", "../Elsewhere/x.md"), ("album", "../Hidden"),
        ] {
            try Self.link(folder.appending(path: "Notes/\(link)"), to: target)
        }
        let markdown = """
            # Page

            ![locked](locked.png)

            ![hidden](hidden.png)

            ![album](album/photo.png)

            [the note](x.md)
            """
        let shown = try await ShownDocument.showing(
            files: ["Notes/Page.md": Data(markdown.utf8)], opening: "Notes/Page.md", in: folder)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["locked": 0, "hidden": 0, "album": 0], "no image shows")
        try await shown.settle()
        let files = shown.reader.filesOutOfReach.map(\.lastPathComponent)
        #expect(files.isEmpty, "nothing counts as out of reach: \(files)")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")

        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        let message = "Margin can’t find “x.md”."
        let lines = await shown.lines(once: message)
        #expect(lines == [message], "the link finds nothing: \(lines)")
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        #expect(shown.reader.folderToOffer == nil, "and no folder is offered")
    }

    @Test(
        "[LOCALFILES-2.3] offers the document's folder for a symbolic link that leads into it",
        arguments: ["Notes/Page.md", "Alias/Page.md"])
    func offersTheFolderForALinkThatLeadsInside(opening path: String) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        _ = try ShownDocument.lockedFile(named: "photo.png", in: folder.appending(path: "Notes/images"))
        _ = try ShownDocument.lockedFile(named: "photo.png", in: folder.appending(path: "Elsewhere"))
        try Self.link(folder.appending(path: "Notes/inside.png"), to: "images/photo.png")
        try Self.link(folder.appending(path: "Notes/outside.png"), to: "../Elsewhere/photo.png")
        try Self.link(folder.appending(path: "Alias"), to: "Notes")
        let shown = try await ShownDocument.showing(
            files: ["Notes/Page.md": Data("![inside](inside.png)\n\n![outside](outside.png)\n".utf8)],
            opening: path, in: folder)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["inside": 0, "outside": 0], "neither image shows")
        try await shown.settle()
        let files = shown.reader.filesOutOfReach.map(\.path)
        #expect(files.count == 1, "only the link that leads into Notes counts as out of reach: \(files)")
        #expect(
            shown.reader.folderToOffer?.lastPathComponent == "Notes",
            "Notes is offered, not the folder that holds Elsewhere too")
    }

    /// `permissions` are those of the folder the link leads to: with none, the app can't see whether
    /// the file is there, only the path the link holds.
    @Test(
        "[LOCALFILES-2.3] offers the folder that holds the document and the place a symbolic link leads to",
        arguments: [0o755, 0])
    func offersTheFolderForALinkThatLeadsBesideIt(permissions: Int) async throws {
        // The reader uses the app's own grants, which outlast the test: put them back.
        let key = "grantedFolderBookmarks"
        let kept = UserDefaults.standard.array(forKey: key)
        defer { UserDefaults.standard.set(kept, forKey: key) }
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        // The name of On My iPhone's folder on disk, so all of Trips is in the document's location.
        let trips = folder.appending(path: "File Provider Storage/Trips", directoryHint: .isDirectory)
        let shared = trips.appending(path: "Shared")
        _ = try ShownDocument.lockedFile(named: "photo.png", in: shared)
        try Self.link(trips.appending(path: "Notes/photo.png"), to: "../Shared/photo.png")
        try Self.setPermissions(permissions, of: shared)
        defer { try? Self.setPermissions(0o755, of: shared) }
        let shown = try await ShownDocument.showing(
            files: ["Notes/Page.md": Data("![photo](photo.png)\n".utf8)], opening: "Notes/Page.md", in: trips)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["photo": 0], "the image doesn't show")
        try await shown.settle()
        #expect(
            shown.reader.folderToOffer?.lastPathComponent == "Trips",
            "the folder that holds Shared too is offered, not the link's own")

        // The owner chooses Notes, which holds the link and not the photo.
        try FolderGrants.shared.grant(trips.appending(path: "Notes", directoryHint: .isDirectory))
        try await shown.reader.reload()
        #expect(try await shown.imageWidths() == ["photo": 0], "the image still doesn't show")
        try await shown.settle()
        #expect(
            shown.reader.folderToOffer?.lastPathComponent == "Trips", "Notes isn't enough: Trips is offered again")
    }

    @Test("[LOCALFILES-2.3] offers the folder of a symbolic link it can't follow, until it can")
    func offersTheFolderOfALinkItCantFollow() async throws {
        // The reader uses the app's own grants, which outlast the test: put them back.
        let key = "grantedFolderBookmarks"
        let kept = UserDefaults.standard.array(forKey: key)
        defer { UserDefaults.standard.set(kept, forKey: key) }
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        _ = try ShownDocument.lockedFile(named: "photo.png", in: folder.appending(path: "Elsewhere"))
        let hidden = folder.appending(path: "Notes/private")
        try Self.link(hidden.appending(path: "photo.png"), to: "../../Elsewhere/photo.png")
        // Without permission for the folder that holds the link, the app can't see that it is one.
        try Self.setPermissions(0, of: hidden)
        defer { try? Self.setPermissions(0o755, of: hidden) }
        let shown = try await ShownDocument.showing(
            files: ["Notes/Page.md": Data("![photo](private/photo.png)\n".utf8)], opening: "Notes/Page.md", in: folder)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["photo": 0], "the image doesn't show")
        try await shown.settle()
        #expect(shown.reader.folderToOffer?.lastPathComponent == "Notes", "the link's own place counts")

        // The owner chooses Notes, so iOS lets the app look at what is in it.
        try Self.setPermissions(0o755, of: hidden)
        try FolderGrants.shared.grant(folder.appending(path: "Notes", directoryHint: .isDirectory))
        try await shown.reader.reload()
        #expect(try await shown.imageWidths() == ["photo": 0], "the image is missing")
        try await shown.settle()
        #expect(shown.reader.folderToOffer == nil, "the link leads outside, so there is nothing more to ask for")
    }

    @Test("[LOCALFILES-10.1] offers the folder that holds the files alone for a page in another location")
    func offersTheFilesFolderForAPageInAnotherLocation() async throws {
        // The reader uses the app's own grants, which outlast the test: put them back.
        let key = "grantedFolderBookmarks"
        let kept = UserDefaults.standard.array(forKey: key)
        defer { UserDefaults.standard.set(kept, forKey: key) }
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        // The names on disk of On My iPhone's folder and iCloud Drive's: two locations.
        let trips = folder.appending(path: "File Provider Storage/Trips", directoryHint: .isDirectory)
        let cloud = folder.appending(path: "Mobile Documents/Cloud", directoryHint: .isDirectory)
        let shared = trips.appending(path: "Shared", directoryHint: .isDirectory)
        let images = [shared.appending(path: "photos/photo.png"), shared.appending(path: "maps/map.png")]
        let plan = """
            <!doctype html><title>Plan</title><p>Mango orchard</p>
            <img alt="photo" src="\(images[0].path(percentEncoded: true))">
            <img alt="map" src="\(images[1].path(percentEncoded: true))">
            """
        let address = cloud.appending(path: "Plan.html").path(percentEncoded: true)
        let page = "<!doctype html><title>Page</title><p>Kiwi grove</p><a href=\"\(address)\">the plan</a>"
        let shown = try await ShownDocument.showing(
            files: [
                "File Provider Storage/Trips/Notes/Page.html": Data(page.utf8),
                "File Provider Storage/Trips/Shared/photos/photo.png": Self.png(width: 120, height: 60),
                "File Provider Storage/Trips/Shared/maps/map.png": Self.png(width: 90, height: 45),
                "Mobile Documents/Cloud/Plan.html": Data(plan.utf8),
            ],
            opening: "File Provider Storage/Trips/Notes/Page.html", in: folder)
        defer { shown.close() }
        for image in images { try Self.setPermissions(0, of: image) }
        try FolderGrants.shared.grant(cloud)

        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        let lines = await shown.lines(once: "Mango orchard")
        #expect(lines.contains("Mango orchard"), "the link shows Plan.html: \(lines)")
        #expect(await shown.notes { $0.shownName == "Plan" }, "under its title")
        #expect(try await shown.imageWidths() == ["photo": 0, "map": 0], "neither image shows")
        try await shown.settle()
        #expect(
            shown.reader.folderToOffer?.lastPathComponent == "Shared",
            "the folder that holds both images is offered, not one that holds Plan.html too")

        // The owner chooses Shared, so iOS lets the app read what is in it.
        for image in images { try Self.setPermissions(0o644, of: image) }
        try FolderGrants.shared.grant(shared)
        try await shown.reader.reload()
        #expect(try await shown.imageWidths() == ["photo": 120, "map": 90], "both images show")
        try await shown.settle()
        #expect(shown.reader.folderToOffer == nil, "nothing more is offered")
    }

    @Test("[LOCALFILES-15.1] offers the folder that holds a document in another app's folder and a file beside its own")
    func offersTheFolderInAnotherAppsFolder() async throws {
        let trips = Self.newAppsStorage().appending(path: "Documents/Trips", directoryHint: .isDirectory)
        _ = try ShownDocument.lockedFile(named: "photo.png", in: trips.appending(path: "Shared"))
        let shown = try await ShownDocument.showing(
            files: ["Notes/Trip.md": Data("![photo](../Shared/photo.png)\n".utf8)], opening: "Notes/Trip.md", in: trips)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["photo": 0], "the image doesn't show")
        #expect(
            try await shown.folderOffered() == "Trips", "the folder that holds the document and the image is offered")
    }

    /// A page can guess where iOS keeps the app its document came from, and other apps, whose folders are named alike.
    /// Of the folder of the document's app itself, the app can see here that it is no file, but not on a device, as
    /// `LocalFilesUITests` has it.
    @Test("[LOCALFILES-15.1] [LOCALFILES-8.1] offers nothing outside another app's folder, and says nothing is there")
    func offersNothingOutsideAnotherAppsFolder() async throws {
        let storage = Self.newAppsStorage()
        let other = Self.newAppsStorage(beside: storage)
        for folder in [
            storage, storage.appending(path: "Library"), storage.appending(path: "Documents 2"),
            other.appending(path: "Documents"), storage.deletingLastPathComponent(),
        ] {
            for name in ["photo.png", "Note.md"] { _ = try ShownDocument.lockedFile(named: name, in: folder) }
        }
        let notes = storage.appending(path: "Documents/Notes")
        try Self.link(notes.appending(path: "photo.png"), to: "../../Library/photo.png")
        try Self.link(notes.appending(path: "album"), to: "../../Library")
        let addresses = [
            "../../Library/photo.png", "..%2F..%2FLibrary%2Fphoto.png", "../../photo.png",
            "../../Documents%202/photo.png",
            "../../../\(other.lastPathComponent)/Documents/photo.png", "../../../photo.png", "photo.png",
            "album/photo.png", "../../Documents",
        ]
        let images = addresses.map { "<img alt=\"\($0)\" src=\"\($0)\">\n" }.joined()
        let page = "<!doctype html><title>Page</title><p>Kiwi grove</p>\n<a href=\"../../Library/Note.md\">a note</a>\n"
        let shown = try await ShownDocument.showing(
            files: ["Page.html": Data((page + images).utf8)], opening: "Page.html", in: notes)
        defer { shown.close() }
        #expect(
            try await shown.imageWidths() == Dictionary(uniqueKeysWithValues: addresses.map { ($0, 0) }),
            "no image shows")
        try await shown.settle()
        let files = shown.reader.filesOutOfReach.map(\.path)
        #expect(files.isEmpty, "nothing counts as out of reach: \(files)")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")

        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        let message = "Margin can’t find “Note.md”."
        let lines = await shown.lines(once: message)
        #expect(lines == [message], "the link finds nothing: \(lines)")
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        #expect(shown.reader.folderToOffer == nil, "and no folder is offered")
    }

    @Test("[LOCALFILES-15.1] offers a folder in another app's folder for the files there alone")
    func offersAFolderForTheFilesInAnotherAppsFolderAlone() async throws {
        let storage = Self.newAppsStorage()
        let trips = storage.appending(path: "Documents/Trips", directoryHint: .isDirectory)
        _ = try ShownDocument.lockedFile(named: "photo.png", in: trips.appending(path: "Shared"))
        _ = try ShownDocument.lockedFile(named: "private.png", in: storage.appending(path: "Library"))
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data(
                    "![private](../../../Library/private.png)\n\n![top](../../../Documents)\n\n![photo](../Shared/photo.png)\n"
                        .utf8)
            ],
            opening: "Notes/Trip.md", in: trips)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["private": 0, "top": 0, "photo": 0], "none of them shows")
        try await shown.settle()
        #expect(
            try await shown.folderOffered() == "Trips",
            "the folder that holds the document and the photo is offered, not the one that holds Documents and Library")
    }

    /// iCloud Drive has a folder of that name on many devices, as a Mac keeps its Documents folder there.
    @Test(
        "[LOCALFILES-15.1] takes no folder the owner named Documents for another app's folder",
        arguments: ["File Provider Storage", "Mobile Documents/com~apple~CloudDocs"])
    func takesNoOtherDocumentsFolderForAnAppsFolder(location: String) async throws {
        let trips = FileManager.default.temporaryDirectory.appending(
            path: "\(UUID().uuidString)/\(location)/Trips", directoryHint: .isDirectory)
        _ = try ShownDocument.lockedFile(named: "photo.png", in: trips.appending(path: "Shared"))
        let shown = try await ShownDocument.showing(
            files: ["Documents/Page.md": Data("![photo](../Shared/photo.png)\n".utf8)], opening: "Documents/Page.md",
            in: trips)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["photo": 0], "the image doesn't show")
        #expect(try await shown.folderOffered() == "Trips", "the folder that holds Documents and Shared is offered")
    }

    @Test("[LOCALFILES-11.1] offers a folder for a script's link again only once the script clicks it again")
    func offersAgainOnceAScriptClicksItsLinkAgain() async throws {
        // The reader uses the app's own grants, which outlast the test: put them back.
        let key = "grantedFolderBookmarks"
        let kept = UserDefaults.standard.array(forKey: key)
        defer { UserDefaults.standard.set(kept, forKey: key) }
        // The name of On My iPhone's folder on disk, so all of Trips is in the document's location.
        let trips = FileManager.default.temporaryDirectory.appending(
            path: "\(UUID().uuidString)/File Provider Storage/Trips", directoryHint: .isDirectory)
        _ = try ShownDocument.lockedFile(named: "Day 1.md", in: trips.appending(path: "Days"))
        let page = """
            <!doctype html><title>Page</title><p>Kiwi grove</p><p><a href="../Days/Day%201.md">day one</a></p>
            """
        let shown = try await ShownDocument.showing(
            files: ["Notes/Page.html": Data(page.utf8)], opening: "Notes/Page.html", in: trips)
        defer { shown.close() }
        let click = "document.querySelector('a').click(); return true"
        _ = try await shown.evaluate(click)
        #expect(try await shown.folderOffered() == "Trips", "the folder that holds the document and Days is offered")

        // The owner chooses Notes, which doesn't hold Day 1.md.
        try FolderGrants.shared.grant(trips.appending(path: "Notes", directoryHint: .isDirectory))
        try await shown.reader.reload()
        try await shown.settle()
        #expect(try await shown.visibleText().contains("Kiwi grove"), "the reader still shows Page.html")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered, as the page hasn't asked for Day 1.md again")

        _ = try await shown.evaluate(click)
        #expect(try await shown.folderOffered() == "Trips", "Trips is offered again")
        #expect(try await shown.visibleText().contains("Kiwi grove"), "and the reader still shows Page.html")
    }

    @Test("[LOCALFILES-5.1] shows no image above the document's folder, and a link there finds nothing")
    func showsNothingAboveTheDocumentsFolder() async throws {
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data(
                    "![secret](../secret.png)\n\n![encoded](..%2Fsecret.png)\n\n[secret note](../Secret.md)\n".utf8),
                "secret.png": Self.png(width: 80, height: 40),
                "Secret.md": Data("# Secret\n\nQuince grove\n".utf8),
            ],
            opening: "Notes/Trip.md")
        defer { shown.close() }
        #expect(
            try await shown.imageWidths() == ["secret": 0, "encoded": 0], "the image above the folder does not show")
        _ = try await shown.evaluate(#"document.querySelector('a[href="../Secret.md"]').click(); return true"#)
        let message = "Margin can’t find “Secret.md”."
        var text = ""
        for _ in 0..<50 where !text.contains(message) && !text.contains("Quince grove") {
            try await Task.sleep(for: .milliseconds(200))
            // The page is replaced while the link loads, and asking it then can fail.
            text = (try? await shown.visibleText()) ?? ""
        }
        #expect(text.contains(message), "the link finds nothing: \(text)")
        #expect(!text.contains("Quince grove"), "Secret.md does not show")
        #expect(await shown.notes { $0.shownFile == nil }, "with no file to share")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test("[LOCALFILES-1.2] shows an image above the document's folder when both are in Margin's own folder")
    func showsAnImageAboveTheDocumentInMarginsOwnFolder() async throws {
        let folder = Self.marginsOwnFolder.appending(
            path: "Margin test \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data("![logo](../assets/logo.png)\n".utf8),
                "assets/logo.png": Self.png(width: 80, height: 40),
            ],
            opening: "Notes/Trip.md", in: folder)
        defer { shown.close() }
        #expect(try await shown.imageWidths() == ["logo": 80], "the image above the document's folder shows")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test("[LOCALFILES-5.1] follows a link above the document's folder when both are in Margin's own folder")
    func followsALinkAboveTheDocumentInMarginsOwnFolder() async throws {
        let folder = Self.marginsOwnFolder.appending(
            path: "Margin test \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shown = try await ShownDocument.showing(
            files: [
                "Notes/Trip.md": Data("[day one](<../Days/Day 1.md>)\n".utf8),
                "Days/Day 1.md": Data("# Day 1\n\nMango orchard\n".utf8),
            ],
            opening: "Notes/Trip.md", in: folder)
        defer { shown.close() }
        _ = try await shown.evaluate("document.querySelector('a').click(); return true")
        var text = ""
        for _ in 0..<50 where !text.contains("Mango orchard") && !text.contains("can’t find") {
            try await Task.sleep(for: .milliseconds(200))
            // The page is replaced while the link loads, and asking it then can fail.
            text = (try? await shown.visibleText()) ?? ""
        }
        #expect(text.contains("Mango orchard"), "the link shows Day 1.md: \(text)")
        #expect(await shown.notes { $0.shownName == "Day 1" }, "under its title")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test("[LOCALFILES-1.2] [LOCALFILES-5.1] decides by where files really are, through a link to the folder")
    func decidesByWhereFilesReallyAreThroughALinkToTheFolder() async throws {
        let outer = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        let files = [
            outer.appending(path: "Real/Notes/Trip.md"): Data("![photo](photo.png)\n\n![secret](../secret.png)\n".utf8),
            outer.appending(path: "Real/Notes/photo.png"): Self.png(width: 120, height: 60),
            outer.appending(path: "secret.png"): Self.png(width: 80, height: 40),
        ]
        for (file, contents) in files {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file)
        }
        // The owner opens Link/Trip.md, where Link is a link to Real/Notes. The page's addresses then
        // name Link, but the document and its photo really are in Real/Notes.
        let link = outer.appending(path: "Link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outer.appending(path: "Real/Notes"))
        let shown = try await ShownDocument.show(link.appending(path: "Trip.md"))
        defer { shown.close() }
        #expect(
            try await shown.imageWidths() == ["photo": 120, "secret": 0],
            "the image beside the document shows; the one above it does not")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test("[LOCALFILES-1.2] [LOCALFILES-5.1] decides by where files really are, through a link into Margin's folder")
    func decidesByWhereFilesReallyAreThroughALinkIntoMarginsOwnFolder() async throws {
        let target = Self.marginsOwnFolder.appending(
            path: "Margin test \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: target) }
        let outer = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        let files = [
            target.appending(path: "Notes/Trip.md"): Data(
                "![photo](photo.png)\n\n![logo](../assets/logo.png)\n\n![outside](../../outside.png)\n".utf8),
            target.appending(path: "Notes/photo.png"): Self.png(width: 120, height: 60),
            target.appending(path: "assets/logo.png"): Self.png(width: 80, height: 40),
            outer.appending(path: "outside.png"): Self.png(width: 90, height: 45),
        ]
        for (file, contents) in files {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file)
        }
        // The owner opens Alias/Notes/Trip.md, where Alias is a link to the folder in Margin's own folder.
        // The page's addresses then name Alias, but the files really are in Margin's own folder.
        let alias = outer.appending(path: "Alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: target)
        let shown = try await ShownDocument.show(alias.appending(path: "Notes/Trip.md"))
        defer { shown.close() }
        #expect(
            try await shown.imageWidths() == ["photo": 120, "logo": 80, "outside": 0],
            "the image beside the document and the one in Margin's own folder show; the one outside does not")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    @Test(
        "[LOCALFILES-1.2] [LOCALFILES-5.1] serves a document that is a symbolic link from the folder that holds the link"
    )
    func servesALinkedDocumentFromTheLinksFolder() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        let files = [
            root.appending(path: "Other/Real.md"): Data("![a](a.png)\n\n![b](../Other/b.png)\n".utf8),
            root.appending(path: "Other/b.png"): Self.png(width: 90, height: 45),
            root.appending(path: "Notes/a.png"): Self.png(width: 80, height: 40),
        ]
        for (file, contents) in files {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file)
        }
        // Notes/Link.md is a link to Other/Real.md: the owner opens the link.
        let link = root.appending(path: "Notes/Link.md")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root.appending(path: "Other/Real.md"))
        let shown = try await ShownDocument.show(link)
        defer { shown.close() }
        #expect(
            try await shown.imageWidths() == ["a": 80, "b": 0],
            "a.png beside the link shows; b.png beside the link's target does not")
        #expect(shown.reader.folderToOffer == nil, "no folder is offered")
    }

    /// Margin's own folder, which Files shows as On My iPhone › Margin.
    private static var marginsOwnFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Where iOS keeps another app's files, by an ID of the app's own: its `Documents` is the folder the owner sees in
    /// On My iPhone under the app's name, and the rest is the app's alone. `beside` another app's, or apart from all.
    private static func newAppsStorage(beside other: URL? = nil) -> URL {
        let apps =
            other?.deletingLastPathComponent()
            ?? FileManager.default.temporaryDirectory.appending(
                path: "\(UUID().uuidString)/Containers/Data/Application", directoryHint: .isDirectory)
        return apps.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    /// Makes `link` a symbolic link that holds the path `target`, in a folder made if it isn't there.
    private static func link(_ link: URL, to target: String) throws {
        try FileManager.default.createDirectory(
            at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: target)
    }

    private static func setPermissions(_ permissions: Int, of file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }

    /// The address a page uses for `file`.
    private static func pageAddress(of file: URL) -> URL {
        var components = URLComponents()
        components.scheme = "margin"
        components.host = "file"
        components.path = file.path(percentEncoded: false)
        return components.url!
    }

    private static let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="60" height="30"><rect width="60" height="30" fill="teal"/></svg>
        """

    private static func png(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData {
            context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }
}

extension ShownDocument {
    /// Writes `files` (path → contents) into `folder`, by default a new folder of their own, then
    /// shows the one at `path`.
    fileprivate static func showing(files: [String: Data], opening path: String, in folder: URL? = nil) async throws
        -> ShownDocument
    {
        let folder =
            folder
            ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        for (name, contents) in files {
            let file = folder.appending(path: name)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file)
        }
        return try await show(folder.appending(path: path))
    }

    /// The name of the folder the reader offers, once it offers one, or nil after 10 s.
    fileprivate func folderOffered() async throws -> String? {
        for _ in 0..<50 where reader.folderToOffer == nil {
            try await Task.sleep(for: .milliseconds(200))
        }
        return reader.folderToOffer?.lastPathComponent
    }

    /// Each image on the page, by its alternative text, with the width of the picture it loaded,
    /// or 0 when it loaded nothing.
    fileprivate func imageWidths() async throws -> [String: Int] {
        let script = """
            const images = [...document.images];
            await Promise.all(images.map(image => image.decode().catch(() => {})));
            return JSON.stringify(Object.fromEntries(
              images.map(image => [image.alt, image.complete ? image.naturalWidth : 0])));
            """
        let json = try #require(try await evaluate(script) as? String)
        return try JSONDecoder().decode([String: Int].self, from: Data(json.utf8))
    }
}
