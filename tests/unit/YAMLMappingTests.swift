import Foundation
import JavaScriptCore
import Testing

@testable import MarginReader

/// `yaml-mapping.js`, which decides whether a Markdown document's first lines are front matter:
/// YAML whose root is a mapping, read strictly.
@Suite struct YAMLMappingTests {
    @Test(arguments: [
        "title: Notes\ntags: [a, b]",
        "title: Notes\ntags:\n  - a\n  - b",
        "Note: bring the map.",
        "tags:\n- a\n- b\ntitle: Notes",
        "# A comment\ntitle: Notes # and another\n\n",
        "description: >\n  Folded\n  text\n\nnext: 1",
        "body: |-\n  A line\n\n    indented\nnext: 1",
        "title: \"Quoted: yes\"\nother: 'it''s'\nescaped: \"tab\\there \\u00e9\"",
        "summary: A long\n  sentence over\n\n  three lines\nnext: 1",
        "authors:\n  - name: A\n    email: a@example.com\n  -  name: B\n     email: b@example.com",
        "map: {a: 1, b: [x, y], 'c': \"d\"}\nempty:\nnull value: ~",
        "url: https://example.com/a:b?c#d\ntime: 12:30\nneg: -1\ncolon: :x",
        "nested:\n  deeper:\n    key: value\n  back: 1",
        "list: [a,\n  b, # a comment\n  c]\nmap: {a: 1,\n  b: 2}",
        "quote: \"line one\n  line two\"\nsingle: 'one\n  two'",
        "title: Notes\n...\n# after the end",
        "\"quoted key\": 1\n'single': 2",
        "  indented: 1\n  root: 2",
        "{a: 1, b: 2}",
        "seq:\n  - [a, b]\n  - {c: d}\n  - - nested\n    - list",
        "json: {\"a\":1, \"b\":[2]}",
        "key:\n  |\n    literal on its own line",
        "\"tab\\there\": 1\n\"\\u00e9t\\u00e9\": 2",
        "a: |\n  \n  text\nb: |2\n      \n  text",
        // Keys that differ once YAML 1.2's core schema resolves them.
        "a: 1\nA: 2",
        "\"1\": a\n1: b",
        "1: a\n1.0: b",
        "{\"1\": a, 1: b}",
        "~: a\n\"~\": b",
        "true: a\nfalse: b",
        "0x1: a\n0x2: b",
    ])
    func readsAMapping(_ text: String) throws {
        #expect(try Self.isMapping(text), "\(text)")
    }

    @Test(arguments: [
        "",
        "\n\n# only a comment\n",
        "\nAn opening paragraph.\n",
        "- first item\n- second item",
        "[a, b]",
        "just: text: here",
        "Note: see: below\n",
        "title: \"Notes",
        "title: 'Notes",
        "title: Notes\n\ttags: a",
        "\ttitle: Notes",
        "a: 1\na: 2",
        "a: {b: 1, b: 2}",
        "a: &anchor 1\nb: *anchor",
        "a: !!str 1",
        "? a\n: b",
        "[a]: b",
        "a: b\n  c: d",
        "a:\n  - x\n  y: z",
        "a: 1\n b: 2",
        "a: [b",
        "a: {b: 1",
        "a: \"bad \\q escape\"",
        "a: \"closed\" trailing",
        "a: @reserved",
        "a: %directive",
        "a: - b",
        "a: 1\n--- \nb: 2",
        "a: 1\n...\nb: 2",
        "a:b",
        "plain words\nover lines",
        "a: |\n  text\n bad",
        "a: b # comment\n  more",
        "\"a\\qb\": c",
        "a: |\n      \n  text",
        "a: >-\n\n     \n   text",
        // Keys that are equal once YAML 1.2's core schema resolves them.
        "1: a\n01: b",
        "0x1: a\n1: b",
        "0o1: a\n1: b",
        "+1: a\n1: b",
        "true: a\nTrue: b",
        "~: a\nnull: b",
        "1.0: a\n1.00: b",
        ".inf: a\n+.INF: b",
        "{1: a, 0x1: b}",
    ])
    func readsNoMapping(_ text: String) throws {
        #expect(try !Self.isMapping(text), "\(text)")
    }

    private static func isMapping(_ text: String) throws -> Bool {
        let context = try #require(JSContext())
        var exception: String?
        context.exceptionHandler = { _, value in exception = value?.toString() }
        let url = try #require(Bundle.module.url(forResource: "yaml-mapping", withExtension: "js", subdirectory: "Web"))
        context.evaluateScript(try String(contentsOf: url, encoding: .utf8))
        let result = context.objectForKeyedSubscript("MarginYAML").invokeMethod("isMapping", withArguments: [text])
        #expect(exception == nil, "no script error: \(exception ?? "")")
        return result?.toBool() ?? false
    }
}
