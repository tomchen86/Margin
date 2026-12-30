import Foundation
import MarginReader
import SwiftUI
import Testing
import UIKit
import WebKit

/// More ways to show a document and to ask its page what it shows and what it allows.
extension ShownDocument {
    /// Writes `files` (name → contents) into a new folder of their own, then shows the one called `name`.
    static func show(files: [String: Data], opening name: String, in size: CGSize = phone) async throws
        -> ShownDocument
    {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString, directoryHint: .isDirectory)
        for (path, contents) in files {
            let file = folder.appending(path: path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file)
        }
        return try await show(folder.appending(path: name), in: size)
    }

    /// Shows `file` in a phone-sized window in `style`, whether or not the reader can read it: what a
    /// load that fails leaves on the page is the test's to check.
    static func tryToShow(_ file: URL, style: UIUserInterfaceStyle = .light) async throws -> ShownDocument {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let reader = Reader(documentURL: file)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: phone)
        window.overrideUserInterfaceStyle = style
        window.rootViewController = UIHostingController(rootView: WebView(reader.page).ignoresSafeArea())
        window.makeKeyAndVisible()
        try? await reader.load()
        return ShownDocument(reader: reader, window: window)
    }

    /// What Margin says of a file iOS refuses it (DOCUMENTS-13.1).
    static let noPermission = "Margin doesn’t have permission to read it. Open it again from the Files app."

    /// A new file called `name`, by default in a new folder of its own, which the app, like any
    /// program, has no permission to read.
    static func lockedFile(named name: String, in folder: URL? = nil) throws -> URL {
        let folder =
            folder
            ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try Data("Lychee orchard".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        return file
    }

    /// The lines of text the page shows once `line` is one of them, or after 10 s.
    func lines(once line: String) async -> [String] {
        var lines: [String] = []
        for _ in 0..<50 where !lines.contains(line) {
            // A page that is being replaced, or that never loaded, can fail to answer.
            lines = (await textIfAnswered() ?? "").components(separatedBy: .newlines).filter { !$0.isEmpty }
            if !lines.contains(line) { try? await Task.sleep(for: .milliseconds(200)) }
        }
        return lines
    }

    /// The text the page shows, or nil if it can't say or hasn't within 2 s: WebKit may never answer a call whose page
    /// goes away in that moment.
    private func textIfAnswered() async -> String? {
        let (answers, answer) = AsyncStream.makeStream(of: String?.self)
        Task { answer.yield(try? await visibleText()) }
        let limit = Task {
            try await Task.sleep(for: .seconds(2))
            answer.yield(nil)
        }
        defer { limit.cancel() }
        for await text in answers { return text }
        return nil
    }

    /// Whether `state` holds of the reader, once it does, or after 10 s. The reader takes note of a page only as its load
    /// ends, a moment after the page's text shows, so a look at the reader right after `lines(once:)` can come too soon.
    func notes(_ state: (Reader) -> Bool) async -> Bool {
        for _ in 0..<50 where !state(reader) { try? await Task.sleep(for: .milliseconds(200)) }
        return state(reader)
    }

    /// Runs `body` as a JavaScript function in the page and decodes the JSON it returns.
    func json<Value: Decodable>(
        _ type: Value.Type, _ body: String, _ arguments: [String: Any] = [:]
    ) async throws -> Value {
        let script = "return JSON.stringify(await (async () => { \(body) })());"
        let text = try #require(try await evaluate(script, arguments) as? String)
        return try JSONDecoder().decode(Value.self, from: Data(text.utf8))
    }

    /// Whether the page's policy refuses an element `tag` with `attributes` once it is added to
    /// the page: true when adding it reports a Content Security Policy violation for the address
    /// in its `src`, `data`, or `href` within half a second. The element is removed again afterwards.
    func policyRefuses(_ tag: String, _ attributes: [String: String]) async throws -> Bool {
        let script = """
            return await new Promise(resolve => {
              const element = document.createElement(tag);
              const address = new URL(attributes.src ?? attributes.data ?? attributes.href, location.href).href;
              const finish = refused => {
                document.removeEventListener("securitypolicyviolation", onViolation);
                element.remove();
                resolve(refused);
              };
              const onViolation = event => {
                if (event.blockedURI && address.startsWith(event.blockedURI)) finish(true);
              };
              document.addEventListener("securitypolicyviolation", onViolation);
              for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
              (document.body ?? document.documentElement).append(element);
              setTimeout(() => finish(false), 500);
            });
            """
        let refused = try await evaluate(script, ["tag": tag, "attributes": attributes]) as? Bool
        return try #require(refused as Bool?)
    }

    /// Whether the page's policy refuses what `action`, JavaScript run in the page, tries to load:
    /// true when it reports a violation of `directive`, such as `font-src`, within half a second.
    func policyRefuses(running action: String, under directive: String) async throws -> Bool {
        let script = """
            return await new Promise(resolve => {
              const finish = refused => {
                document.removeEventListener("securitypolicyviolation", onViolation);
                resolve(refused);
              };
              const onViolation = event => {
                if ((event.effectiveDirective || event.violatedDirective).startsWith(directive)) finish(true);
              };
              document.addEventListener("securitypolicyviolation", onViolation);
              try { \(action) } catch {}
              setTimeout(() => finish(false), 500);
            });
            """
        let refused = try await evaluate(script, ["directive": directive]) as? Bool
        return try #require(refused as Bool?)
    }

    /// Waits `seconds` in the page, so that what the page might run on its own gets the chance.
    func settle(_ seconds: Double = 0.5) async throws {
        _ = try await evaluate(
            "await new Promise(resolve => setTimeout(resolve, seconds * 1000)); return true", ["seconds": seconds])
    }
}
