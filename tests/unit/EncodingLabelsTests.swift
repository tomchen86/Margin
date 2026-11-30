import Foundation
import Testing
import WebKit

@testable import MarginReader

/// The Encoding Standard's labels the prescan knows, checked against WebKit's own.
@MainActor
@Suite struct EncodingLabelsTests {
    @Test func everyLabelNamesTheEncodingWebKitsTextDecoderNames() async throws {
        let decoded = try await Self.textDecoderEncodings(of: EncodingLabels.labels.values.flatMap { $0 })
        for (name, labels) in EncodingLabels.labels {
            for label in labels {
                // TextDecoder refuses the replacement encoding's labels, as the Encoding Standard says.
                let expected = name == "replacement" ? "" : name
                #expect(decoded[label] == expected, "\(label): WebKit \(decoded[label] ?? "?"), table \(name)")
                #expect(EncodingLabels.encoding(forLabel: " \(label.uppercased())\n") == name)
            }
        }
    }

    @Test func knowsNoOtherLabels() async throws {
        let others = ["bogus", "utf-7", "utf-32", "ebcdic", "latin-1", "koi8 r", ""]
        let decoded = try await Self.textDecoderEncodings(of: others)
        for label in others {
            #expect(EncodingLabels.encoding(forLabel: label) == nil)
            #expect(decoded[label] == "", "WebKit doesn't know \(label) either")
        }
    }

    /// What WebKit's TextDecoder names each label's encoding, or "" for a label it refuses.
    private static func textDecoderEncodings(of labels: [String]) async throws -> [String: String] {
        let webView = WKWebView()
        let result = try await webView.callAsyncJavaScript(
            """
            const found = {};
            for (const label of labels) {
              try { found[label] = new TextDecoder(label).encoding; } catch { found[label] = ""; }
            }
            return JSON.stringify(found);
            """, arguments: ["labels": labels], contentWorld: .page)
        let json = try #require(result as? String)
        return try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
    }
}
