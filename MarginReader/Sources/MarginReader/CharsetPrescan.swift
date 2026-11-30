import Foundation

/// The charset an HTML document declares, found in the file as written the way WebKit's prescan
/// (`HTMLMetaCharsetParser`) finds it, and decoded the way WebKit decodes it (HTML-6.2).
///
/// The prescan reads tags as WebKit's tokenizer does, skipping comments and the text of `script`,
/// `style`, `title`, `textarea`, and the other elements whose text holds no tags. It reads the
/// whole head, as long as only `html`, `head`, `title`, `base`, `link`, `meta`, `style`, `script`,
/// `noscript`, and `object` tags have come; once any other tag, or an end tag of `html` or `head`,
/// has come, it stops at the first token, a tag, text, a comment, or a doctype, that ends 1024
/// bytes or more in.
/// The first `<meta charset>`, or `<meta http-equiv="Content-Type" content="…; charset=…">`, whose
/// label the Encoding Standard knows wins; one it doesn't know counts as none. Unlike WebKit's
/// tokenizer, it decodes no character references in attributes and doesn't read `<!--` inside a
/// script as hiding a later `</script>`.
enum CharsetPrescan {
    /// How many bytes the prescan reads once the head is over.
    static let length = 1024

    /// The elements that keep the prescan in the head. An end tag of `html` or `head` ends it.
    private static let headElements: Set<String> = [
        "html", "head", "title", "base", "link", "meta", "style", "script", "noscript", "object",
    ]
    /// The elements whose text holds no tags, up to their end tag.
    private static let textElements: Set<String> = [
        "script", "style", "title", "textarea", "xmp", "iframe", "noembed", "noframes",
    ]

    /// The encoding the document's first known declaration names, as WebKit decodes it: the
    /// Encoding Standard's name, lowercased, with UTF-16 read as `utf-8`, `x-user-defined` as
    /// `windows-1252`, and the labels of the `replacement` encoding as `replacement`. Nil when the
    /// prescan finds no declaration it knows.
    static func declaredEncoding(_ document: Data) -> String? {
        let bytes = [UInt8](document)
        var scanner = Scanner(bytes: bytes)
        var inHead = true
        while let token = scanner.next() {
            if case .tag(let name, let isEnd, let attributes) = token {
                if !isEnd, name == "meta", let encoding = encoding(ofMeta: attributes) {
                    return encoding
                }
                if !isEnd, name == "plaintext" {
                    return nil
                }
                if !isEnd, textElements.contains(name) {
                    scanner.skipText(of: name)
                }
                let keepsHead =
                    headElements.contains(name) && !(isEnd && (name == "html" || name == "head"))
                if !keepsHead { inHead = false }
            }
            if !inHead, scanner.offset >= length { return nil }
        }
        return nil
    }

    /// What a `<meta>` tag's attributes declare, as WebKit reads them: a `charset` attribute,
    /// wherever it is and even when empty, or else the first `content` attribute's `charset=`
    /// together with `http-equiv="content-type"`; nil when it declares no charset the Encoding
    /// Standard knows.
    static func encoding(ofMeta attributes: [(name: String, value: String)]) -> String? {
        var isPragma = false
        var label: String?
        var fromCharsetAttribute = false
        for (name, value) in attributes {
            if name == "http-equiv" {
                if value.lowercased() == "content-type" { isPragma = true }
            } else if name == "charset" {
                label = value
                fromCharsetAttribute = true
                break
            } else if name == "content", label == nil, let charset = charset(inContent: value), !charset.isEmpty {
                label = charset
            }
        }
        guard let label, fromCharsetAttribute || isPragma else { return nil }
        guard let encoding = EncodingLabels.encoding(forLabel: label) else { return nil }
        switch encoding {
        case "utf-16be", "utf-16le": return "utf-8"
        case "x-user-defined": return "windows-1252"
        default: return encoding
        }
    }

    /// The charset a `content` attribute names after `charset=`, quoted or not, as WebKit finds it.
    static func charset(inContent value: String) -> String? {
        let text = Array(value.unicodeScalars)
        var index = 0
        while index < text.count {
            guard let found = find("charset", in: text, from: index) else { return nil }
            index = found + 7
            while index < text.count, text[index].value <= 0x20 { index += 1 }
            guard index < text.count, text[index] == "=" else { continue }
            index += 1
            while index < text.count, text[index].value <= 0x20 { index += 1 }
            var quote: Unicode.Scalar?
            if index < text.count, text[index] == "\"" || text[index] == "'" {
                quote = text[index]
                index += 1
            }
            guard index < text.count else { return nil }
            var end = index
            while end < text.count {
                let scalar = text[end]
                if let quote {
                    if scalar == quote { break }
                } else if scalar.value <= 0x20 || scalar == "\"" || scalar == "'" || scalar == ";" {
                    break
                }
                end += 1
            }
            if quote != nil, end == text.count { return nil }
            return String(String.UnicodeScalarView(text[index..<end]))
        }
        return nil
    }

    private static func find(_ word: String, in text: [Unicode.Scalar], from start: Int) -> Int? {
        let word = Array(word.unicodeScalars)
        guard text.count >= word.count, start <= text.count - word.count else { return nil }
        for index in start...(text.count - word.count)
        where zip(text[index...], word).allSatisfy({ asciiLowercased($0) == $1 }) {
            return index
        }
        return nil
    }

    private static func asciiLowercased(_ scalar: Unicode.Scalar) -> Unicode.Scalar {
        ("A"..."Z").contains(scalar) ? Unicode.Scalar(scalar.value + 0x20)! : scalar
    }

    /// A token of the document's markup.
    enum Token {
        case text
        case tag(name: String, isEnd: Bool, attributes: [(name: String, value: String)])
    }

    /// Reads the document's bytes as tags and text, as WebKit's tokenizer does before it knows the
    /// charset: one character per byte, so ASCII markup reads the same in any charset it can declare.
    struct Scanner {
        let bytes: [UInt8]
        /// How many bytes the tokens so far took.
        private(set) var offset = 0

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        /// The next tag or run of text, skipping comments, doctypes, and processing instructions;
        /// nil at the end, or where a tag or comment runs to the end unclosed.
        mutating func next() -> Token? {
            while offset < bytes.count {
                guard bytes[offset] == ascii("<") else {
                    offset = bytes[offset...].firstIndex(of: ascii("<")) ?? bytes.count
                    return .text
                }
                let next = byte(at: offset + 1)
                if next == ascii("!") {
                    // A comment or doctype is a token of its own, after which the prescan may stop.
                    guard skipComment() else { return nil }
                    return .text
                } else if next == ascii("/"), let first = byte(at: offset + 2), isLetter(first) {
                    return tag(isEnd: true)
                } else if next == ascii("/"), byte(at: offset + 2) == ascii(">") {
                    offset += 3
                } else if next == ascii("/") || next == ascii("?") {
                    // A bogus comment, also a token of its own. "</>" above is none, in WebKit too.
                    guard skip(through: ascii(">"), from: offset + 2) else { return nil }
                    return .text
                } else if let next, isLetter(next) {
                    return tag(isEnd: false)
                } else {
                    // A "<" that starts no tag is text.
                    offset = bytes[(offset + 1)...].firstIndex(of: ascii("<")) ?? bytes.count
                    return .text
                }
            }
            return nil
        }

        /// Moves past the text of a `script`, `style`, or other element whose text holds no tags,
        /// to its end tag: `</name` followed by a space, `/`, or `>`.
        mutating func skipText(of name: String) {
            let end = [ascii("<"), ascii("/")] + name.utf8
            var index = offset
            while index + end.count <= bytes.count {
                if zip(bytes[index...], end).allSatisfy({ lowercased($0) == $1 }) {
                    let after = byte(at: index + end.count)
                    if after == nil || isSpace(after!) || after == ascii("/") || after == ascii(">") {
                        offset = index
                        return
                    }
                }
                index += 1
            }
            offset = bytes.count
        }

        /// `<!--…-->`, which `--!>` also closes, or `<!…>`, such as a doctype. False when it runs
        /// to the end.
        private mutating func skipComment() -> Bool {
            if byte(at: offset + 2) == ascii("-"), byte(at: offset + 3) == ascii("-") {
                var index = offset + 4
                // "<!-->" and "<!--->" are empty comments.
                if byte(at: index) == ascii(">") {
                    offset = index + 1
                    return true
                }
                if byte(at: index) == ascii("-"), byte(at: index + 1) == ascii(">") {
                    offset = index + 2
                    return true
                }
                while index < bytes.count {
                    if bytes[index] == ascii("-"), byte(at: index + 1) == ascii("-") {
                        if byte(at: index + 2) == ascii(">") {
                            offset = index + 3
                            return true
                        }
                        if byte(at: index + 2) == ascii("!"), byte(at: index + 3) == ascii(">") {
                            offset = index + 4
                            return true
                        }
                    }
                    index += 1
                }
                return false
            }
            return skip(through: ascii(">"), from: offset + 2)
        }

        private mutating func skip(through byte: UInt8, from start: Int) -> Bool {
            guard start <= bytes.count, let found = bytes[start...].firstIndex(of: byte) else { return false }
            offset = found + 1
            return true
        }

        /// A start or end tag with its attributes, names lowercased; nil when it runs to the end.
        private mutating func tag(isEnd: Bool) -> Token? {
            var index = offset + (isEnd ? 2 : 1)
            let nameStart = index
            while index < bytes.count, !isSpace(bytes[index]), bytes[index] != ascii("/"), bytes[index] != ascii(">") {
                index += 1
            }
            let name = text(nameStart..<index)
            var attributes: [(name: String, value: String)] = []
            while true {
                while index < bytes.count, isSpace(bytes[index]) || bytes[index] == ascii("/") { index += 1 }
                guard index < bytes.count else { return nil }
                if bytes[index] == ascii(">") {
                    offset = index + 1
                    return .tag(name: name, isEnd: isEnd, attributes: attributes)
                }
                // A name's first character may be "=".
                let attributeStart = index
                index += 1
                while index < bytes.count, !isSpace(bytes[index]), bytes[index] != ascii("/"),
                    bytes[index] != ascii(">"), bytes[index] != ascii("=")
                {
                    index += 1
                }
                let attributeName = text(attributeStart..<index)
                while index < bytes.count, isSpace(bytes[index]) { index += 1 }
                var value = ""
                if index < bytes.count, bytes[index] == ascii("=") {
                    index += 1
                    while index < bytes.count, isSpace(bytes[index]) { index += 1 }
                    guard index < bytes.count else { return nil }
                    let quote = bytes[index]
                    if quote == ascii("\"") || quote == ascii("'") {
                        guard let close = bytes[(index + 1)...].firstIndex(of: quote) else { return nil }
                        value = text((index + 1)..<close, lowercased: false)
                        index = close + 1
                    } else {
                        let valueStart = index
                        while index < bytes.count, !isSpace(bytes[index]), bytes[index] != ascii(">") { index += 1 }
                        value = text(valueStart..<index, lowercased: false)
                    }
                }
                attributes.append((attributeName, value))
            }
        }

        private func byte(at index: Int) -> UInt8? {
            index < bytes.count ? bytes[index] : nil
        }

        /// The bytes as text, one character per byte.
        private func text(_ range: Range<Int>, lowercased: Bool = true) -> String {
            String(String.UnicodeScalarView(bytes[range].map { Unicode.Scalar(lowercased ? self.lowercased($0) : $0) }))
        }

        private func lowercased(_ byte: UInt8) -> UInt8 {
            (ascii("A")...ascii("Z")).contains(byte) ? byte + 0x20 : byte
        }

        private func isLetter(_ byte: UInt8) -> Bool {
            (ascii("a")...ascii("z")).contains(lowercased(byte))
        }

        private func isSpace(_ byte: UInt8) -> Bool {
            byte == 0x09 || byte == 0x0A || byte == 0x0C || byte == 0x0D || byte == 0x20
        }
    }
}

private func ascii(_ character: Unicode.Scalar) -> UInt8 {
    UInt8(character.value)
}
