import Foundation
import UniformTypeIdentifiers

/// How the reader shows a file a link leads to (LINKS-3.1, LINKS-5.2).
enum LinkedFile: Equatable {
    /// A page of the kind the document browser would open it as: Markdown, HTML, or text.
    case document(DocumentKind)
    /// The file as it is on disk, for WebKit to show, if it can: an image, an SVG file included, a PDF,
    /// audio, or video.
    case media
    /// Anything else, which gets a message in its place.
    case unshowable

    init(_ file: URL) {
        let pathExtension = file.pathExtension.lowercased()
        if DocumentKind.markdownExtensions.contains(pathExtension) {
            self = .document(.markdown)
            return
        }
        if DocumentKind.htmlExtensions.contains(pathExtension) {
            self = .document(.html)
            return
        }
        guard let type = UTType(filenameExtension: pathExtension) else {
            self = .unshowable
            return
        }
        // An SVG file is XML, which the document browser opens as text, but a link shows the drawing.
        if type.conforms(to: .svg) || [UTType.image, .pdf, .audiovisualContent].contains(where: type.conforms) {
            self = .media
        } else if [UTType.json, .yaml, .xml, .plainText].contains(where: type.conforms) {
            // The types DOCUMENTS-1.2 opens as text, and the formats built on them.
            self = .document(.text)
        } else {
            self = .unshowable
        }
    }

    /// How the reader shows `file`, which holds `data`: as its name says, but for a `.ts` file. iOS takes any for
    /// video, and most are TypeScript.
    init(_ file: URL, holding data: Data) {
        self.init(file)
        if file.pathExtension.lowercased() == "ts", !Self.isTransportStream(data) { self = .document(.text) }
    }

    /// Whether `data` is an MPEG transport stream: packets of 188 bytes, each of which starts with the byte `0x47`.
    /// That is also the letter G, with which a text can start, so the first packet proves nothing.
    private static func isTransportStream(_ data: Data) -> Bool {
        let packets = Array(stride(from: data.startIndex, to: data.endIndex, by: 188).prefix(16))
        return packets.count > 3 && packets.allSatisfy { data[$0] == 0x47 }
    }

    /// Whether the page shown for the file runs scripts: the renderer of a Markdown page, an HTML
    /// page's own.
    var runsScripts: Bool {
        switch self {
        case .document(.markdown), .document(.html): true
        default: false
        }
    }
}
