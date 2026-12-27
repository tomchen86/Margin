import Foundation
import Testing

@testable import MarginReader

/// How an HTML document is served: which charset declarations the prescan finds, and where the
/// viewport tag goes when a document has none.
@Suite struct HTMLPageTests {
    /// Heads that declare a charset, and the encoding the prescan finds. Typed, as the compiler gives
    /// up on a list this long that it has to find the type of.
    static let declaring: [(String, String)] = [
        (#"<!doctype html><meta charset="windows-1252">"#, "windows-1252"),
        (#"<META CHARSET=shift_jis>"#, "shift_jis"),
        (#"<meta http-equiv="Content-Type" content="text/html; charset=iso-8859-1">"#, "windows-1252"),
        (#"<meta content='text/html; charset=utf-8' http-equiv='content-type'>"#, "utf-8"),
        (#"<meta charset=" KOI8-R ">"#, "koi8-r"),
        (#"<meta http-equiv="content-type" content="text/html;charset='gbk'">"#, "gbk"),
        (#"<meta charset="utf-16">"#, "utf-8"),
        (#"<meta charset="UTF-16BE">"#, "utf-8"),
        (#"<meta charset="x-user-defined">"#, "windows-1252"),
        (#"<meta charset="iso-2022-kr">"#, "replacement"),
        (
            #"<meta content="text/html; charset=koi8-r" charset="windows-1251" http-equiv="content-type">"#,
            "windows-1251"
        ),
        // A comment inside the head doesn't end it, however long.
        ("<head><!--" + String(repeating: "z", count: 1100) + #"--><meta charset=koi8-r>"#, "koi8-r"),
        // Text is not an element: the prescan goes on while only head elements have come.
        (String(repeating: " ", count: 1100) + #"<meta charset="windows-1252">"#, "windows-1252"),
        (
            #"<title>a</title><style>"# + String(repeating: "p{}", count: 500) + #"</style><meta charset="koi8-r">"#,
            "koi8-r"
        ),
        // A tag that starts before byte 1024 and ends after it counts.
        ("<p>" + String(repeating: "a", count: 1000) + #"<meta charset="koi8-r">"#, "koi8-r"),
        // The last content attribute decides.
        (
            #"<meta http-equiv="content-type" content="text/html; charset=koi8-r" content="text/html; charset=windows-1252">"#,
            "windows-1252"
        ),
        // A script's text ends at its own end tag, through the escaped and double-escaped states.
        (#"<script><!-- <script></script> --></script><meta charset="koi8-r">"#, "koi8-r"),
        (#"<script><!-- </script><meta charset="koi8-r">"#, "koi8-r"),
        (#"<script><!--></script><meta charset="koi8-r">"#, "koi8-r"),
        (#"<script><!---></script><meta charset="koi8-r">"#, "koi8-r"),
        (#"<SCRIPT><!-- <Script/> </SCRIPT > --></script><meta charset="koi8-r">"#, "koi8-r"),
        // An XML declaration at the first byte.
        (#"<?xml version="1.0" encoding="koi8-r"?><p>Text</p>"#, "koi8-r"),
        (#"<?xml version='1.0' encoding='koi8-r'?>"#, "koi8-r"),
        (#"<?xml encoding = "KOI8-R" version="1.0"?>"#, "koi8-r"),
        (#"<?xml version="1.0" encoding=" koi8-r "?>"#, "koi8-r"),
        (#"<?xml version="1.0" encoding="koi8-r"><p>Text</p>"#, "koi8-r"),
        (#"<?xml version="1.0" encoding="utf-16"?>"#, "utf-8"),
        (#"<?xml version="1.0" encoding="UTF-16BE"?>"#, "utf-8"),
        (#"<?xml version="1.0" encoding="x-user-defined"?>"#, "x-user-defined"),
        (#"<?xml version="1.0" encoding="iso-2022-kr"?>"#, "replacement"),
        // A <meta> wins over it, and an unknown <meta> label leaves it standing.
        (#"<?xml version="1.0" encoding="koi8-r"?><meta charset="windows-1252">"#, "windows-1252"),
        (#"<?xml version="1.0" encoding="koi8-r"?><meta charset="bogus">"#, "koi8-r"),
    ]

    @Test(arguments: declaring)
    func findsADeclaredCharset(_ head: String, _ encoding: String) {
        #expect(HTMLPage.declaredEncoding(Data(head.utf8)) == encoding)
    }

    /// Heads in which the prescan finds no charset it knows.
    static let declaringNothing: [String] = [
        "<!doctype html><p>No declaration</p>",
        #"<meta name="description" content="Notes">"#,
        #"<meta http-equiv="refresh" content="5">"#,
        #"<meta content="text/html; charset=koi8-r">"#,
        #"<meta charset="bogus">"#,
        #"<meta charset="">"#,
        #"<!-- <meta charset="windows-1252"> --><p>Text</p>"#,
        #"<!-- unclosed <meta charset="windows-1252">"#,
        #"<script>document.write('<meta charset="koi8-r">')</script>"#,
        #"<title><meta charset="koi8-r"></title>"#,
        #"<meta charset="koi8-r""#,
        "<p>" + String(repeating: "a", count: 1030) + #"<meta charset="koi8-r">"#,
        "<head></head>" + String(repeating: " ", count: 1030) + #"<meta charset="koi8-r">"#,
        // A comment, doctype, or bogus comment is a token too, after which the prescan stops.
        "<body><!--" + String(repeating: "z", count: 1100) + #"--><meta charset=koi8-r>"#,
        "<p>" + "<!doctype " + String(repeating: "z", count: 1100) + #"><meta charset=koi8-r>"#,
        "<p>" + "<?" + String(repeating: "z", count: 1100) + #"?><meta charset=koi8-r>"#,
        "<p>" + "</ " + String(repeating: "z", count: 1100) + #"><meta charset=koi8-r>"#,
        // A charset attribute wins, even when empty.
        #"<meta charset="" content="text/html; charset=koi8-r" http-equiv="content-type">"#,
        // A last content attribute naming no charset cancels an earlier one.
        #"<meta http-equiv="content-type" content="text/html; charset=koi8-r" content="text/html">"#,
        // A <meta> in a script's double-escaped text.
        #"<script><!-- <script></script> <meta charset="koi8-r"> --></script>"#,
        #"<script><!-- <script> </script> <meta charset="koi8-r"> </script>"#,
        #"<script><!-- <script> --> <meta charset="koi8-r"> </script>"#,
        // An XML declaration that isn't at the first byte, isn't lowercase, or has no quoted label.
        "\n" + #"<?xml version="1.0" encoding="koi8-r"?>"#,
        #"<?XML version="1.0" encoding="koi8-r"?>"#,
        #"<?xml version="1.0" encoding=koi8-r?>"#,
        #"<?xml version="1.0" encoding="bogus"?>"#,
        #"<?xml version="1.0" encoding="koi8-r?>"#,
        #"<?xml version="1.0"?><p encoding="koi8-r">"#,
    ]

    @Test(arguments: declaringNothing)
    func findsNoDeclaration(_ head: String) {
        #expect(HTMLPage.declaredEncoding(Data(head.utf8)) == nil)
    }

    @Test func takesTheFirstLabelTheEncodingStandardKnows() {
        let head = #"""
            <meta charset = 'bogus'><meta charset=""><meta name="x" content="y">
            <meta http-equiv="Content-Type" content="text/html; charset=Shift_JIS"><meta charset=utf-8/>
            """#
        #expect(HTMLPage.declaredEncoding(Data(head.utf8)) == "shift_jis")
    }

    @Test func servesADeclaredDocumentAsItIsInItsCharset() throws {
        let document = try #require(#"<meta charset="windows-1252"><p>Café</p>"#.data(using: .windowsCP1252))
        let (page, encoding) = HTMLPage.page(document)
        #expect(encoding == "windows-1252")
        #expect(page.suffix(document.count) == document, "the document's bytes are unchanged")
    }

    @Test func servesTheReplacementEncodingAsOneReplacementMark() {
        let (page, encoding) = HTMLPage.page(Data(#"<meta charset="iso-2022-kr"><p>Kumquat</p>"#.utf8))
        #expect(encoding == "utf-8")
        #expect(String(decoding: page, as: UTF8.self) == HTMLPage.viewport + "\u{FFFD}")
    }

    @Test func decodesAnUndeclaredDocumentAndServesItAsUTF8() throws {
        let big5 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue)))
        let document = try #require("<p>今天天氣很好，我們去公園散步。</p>".data(using: big5))
        let (page, encoding) = HTMLPage.page(document)
        #expect(encoding == "utf-8")
        #expect(String(decoding: page, as: UTF8.self).hasSuffix("<p>今天天氣很好，我們去公園散步。</p>"))
    }

    @Test func aByteOrderMarkOutranksADeclaration() {
        let document = Data([0xEF, 0xBB, 0xBF]) + Data(#"<meta charset="windows-1252"><p>Café</p>"#.utf8)
        let (page, encoding) = HTMLPage.page(document)
        #expect(encoding == "utf-8")
        #expect(String(decoding: page, as: UTF8.self).hasSuffix("<p>Café</p>"))
    }

    @Test func putsTheViewportTagAfterTheDoctype() {
        let page = HTMLPage.withViewport(Data("<!-- note -->\n<!DOCTYPE html>\n<p>Text</p>".utf8))
        #expect(
            String(decoding: page, as: UTF8.self)
                == "<!-- note -->\n<!DOCTYPE html>\(HTMLPage.viewport)\n<p>Text</p>")
    }

    @Test func putsTheViewportTagFirstWithoutADoctype() {
        let page = HTMLPage.withViewport(Data("<p>Text</p>".utf8))
        #expect(String(decoding: page, as: UTF8.self) == HTMLPage.viewport + "<p>Text</p>")
    }

    @Test func keepsTheDocumentsOwnViewportTag() {
        let document = Data(#"<!doctype html><meta name="viewport" content="width=600"><p>Text</p>"#.utf8)
        #expect(HTMLPage.withViewport(document) == document)
    }
}
