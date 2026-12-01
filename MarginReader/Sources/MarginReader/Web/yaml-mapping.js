// Whether a text is YAML whose root is a mapping, which is when a Markdown document's first lines
// are front matter (MARKDOWN-7.2). A strict reader of the YAML 1.2 that front matter is written
// in, made for Margin, that keeps no values:
//
// - block mappings and sequences, a sequence written at its key's indentation included
// - plain, single-quoted, double-quoted, literal (|), and folded (>) scalars, over several lines too
// - flow sequences and mappings ([a, b], {a: 1}), over several lines too
// - comments, and a final `...` line
//
// Text that is not valid YAML, such as a plain value holding a second ": ", an unclosed quote, a
// tab in an indentation, a line indented where nothing can continue, or a key twice in one mapping,
// is not a mapping. Two keys are the same key when they resolve to the same value in YAML 1.2's
// core schema, so `1` and `0x1`, or `~` and `null`, are one key; `"1"` and `1` are not. Nor is YAML this reader leaves out: anchors, aliases, tags, explicit `?` keys,
// and keys that are collections. A document with those shows as Markdown, as one whose first
// lines are not YAML does.
"use strict";
globalThis.MarginYAML = (() => {
  class NotAMapping extends Error {}

  function fail(why) {
    throw new NotAMapping(why);
  }

  const isSpace = (c) => c === " " || c === "\t";
  const isBlank = (line) => /^[ \t]*$/.test(line);
  const isCommentLine = (line) => /^[ \t]*#/.test(line);
  const indentOf = (line) => /^ */.exec(line)[0].length;
  // The characters that start something other than a plain scalar.
  const indicators = "-?:,[]{}#&*!|>'\"%@`";
  const flowIndicators = ",[]{}";

  // A plain scalar starts with a character that is not an indicator, or with "-", "?", or ":"
  // followed by a character it may hold.
  function startsPlain(text, inFlow) {
    const first = text[0];
    if (first === undefined || isSpace(first)) return false;
    if (!indicators.includes(first)) return true;
    const next = text[1];
    return "-?:".includes(first) && next !== undefined && !isSpace(next) && !(inFlow && flowIndicators.includes(next));
  }

  // Whether a ":" at index is a mapping's separator: followed by a space, a line end, or, in a
  // flow collection, a flow indicator.
  function separatesAt(text, index, inFlow) {
    const next = text[index + 1];
    return text[index] === ":" && (next === undefined || isSpace(next) || (inFlow && flowIndicators.includes(next)));
  }

  // The end of a quoted scalar that starts at text[start] and closes on the same line, or -1.
  function closingQuote(text, start) {
    const quote = text[start];
    for (let index = start + 1; index < text.length; index++) {
      if (quote === '"' && text[index] === "\\") {
        index++;
      } else if (text[index] === quote) {
        if (quote === "'" && text[index + 1] === "'") {
          index++;
        } else {
          return index;
        }
      }
    }
    return -1;
  }

  // A key and ":" at the start of text, a mapping entry's line: { name, end }, where end is the
  // index after the ":", or null when the line holds no such key.
  function implicitKey(text) {
    const first = text[0];
    if (first === '"' || first === "'") {
      const close = closingQuote(text, 0);
      if (close < 0) return null;
      if (first === '"') {
        for (let index = 1; index < close; index++) {
          if (text[index] !== "\\") continue;
          const length = escapeLength(text.slice(index + 1));
          if (length <= 0) fail("an unknown escape");
          index += length;
        }
      }
      let index = close + 1;
      while (isSpace(text[index])) index++;
      if (!separatesAt(text, index, false)) return null;
      return { name: unquoted(text.slice(0, close + 1)), quoted: true, end: index + 1 };
    }
    if (separatesAt(text, 0, false)) return { name: "", end: 1 };
    if (!startsPlain(text, false)) return null;
    for (let index = 1; index < text.length; index++) {
      if (text[index] === "#" && isSpace(text[index - 1])) return null;
      if (separatesAt(text, index, false)) return { name: text.slice(0, index).trimEnd(), end: index + 1 };
    }
    return null;
  }

  // A key as YAML 1.2's core schema resolves it, a tag and a value, so that two keys YAML reads as
  // equal compare equal: null, a bool, an int (decimal, 0o octal, or 0x hex), or a float, which
  // stays apart from an int of the same number. A quoted key is a string.
  function resolvedKey(name, quoted) {
    if (quoted) return "str:" + name;
    if (/^(?:~|null|Null|NULL|)$/.test(name)) return "null";
    if (/^(?:true|True|TRUE)$/.test(name)) return "bool:true";
    if (/^(?:false|False|FALSE)$/.test(name)) return "bool:false";
    if (/^[-+]?[0-9]+$/.test(name) || /^0o[0-7]+$/.test(name) || /^0x[0-9a-fA-F]+$/.test(name)) {
      return "int:" + BigInt(name).toString();
    }
    if (/^[-+]?(?:\.[0-9]+|[0-9]+(?:\.[0-9]*)?)(?:[eE][-+]?[0-9]+)?$/.test(name)) return "float:" + Number(name);
    if (/^[-+]?\.(?:inf|Inf|INF)$/.test(name)) return name[0] === "-" ? "float:-inf" : "float:inf";
    if (/^\.(?:nan|NaN|NAN)$/.test(name)) return "float:nan";
    return "str:" + name;
  }

  // A quoted key's text, enough to tell two keys apart.
  function unquoted(quoted) {
    const inner = quoted.slice(1, -1);
    if (quoted[0] === "'") return inner.replace(/''/g, "'");
    try {
      return JSON.parse(`"${inner}"`);
    } catch {
      return inner;
    }
  }

  class Reader {
    constructor(text) {
      this.lines = text.split("\n");
      // A `---` line would start another document, and text after a `...` line too.
      if (this.lines.some((line) => /^---(?:[ \t]|$)/.test(line))) fail("a second document");
      const end = this.lines.findIndex((line) => /^\.\.\.(?:[ \t]|$)/.test(line));
      if (end >= 0) {
        const after = [this.lines[end].slice(3), ...this.lines.slice(end + 1)];
        if (!after.every((line) => isBlank(line) || isCommentLine(line))) fail("text after the document's end");
        this.lines = this.lines.slice(0, end);
      }
      this.line = 0;
    }

    // The kind of the root node: "mapping", or something else.
    document() {
      if (!this.nextContent()) return "empty";
      const kind = this.blockNode(-1);
      if (this.nextContent()) fail("more than one root");
      return kind;
    }

    // Moves to the next line that holds more than a comment; false at the end.
    nextContent() {
      while (this.line < this.lines.length) {
        const line = this.lines[this.line];
        if (!isBlank(line) && !isCommentLine(line)) return true;
        this.line++;
      }
      return false;
    }

    current() {
      return this.lines[this.line];
    }

    // A line of block structure may not have a tab in its indentation.
    checkIndentation(line) {
      if (/^ *\t/.test(line)) fail("a tab in an indentation");
    }

    // The node that starts on the current line, more indented than parent.
    blockNode(parent) {
      const line = this.current();
      this.checkIndentation(line);
      const indent = indentOf(line);
      const text = line.slice(indent);
      if (/^-(?:[ \t]|$)/.test(text)) return this.sequence(indent);
      if (implicitKey(text)) return this.mapping(indent);
      return this.inlineNode(indent, parent);
    }

    // A block mapping whose keys are indented by indent.
    mapping(indent) {
      const keys = new Set();
      while (this.nextContent()) {
        const line = this.current();
        const lineIndent = indentOf(line);
        if (lineIndent < indent) break;
        if (lineIndent > indent) fail("a line indented where nothing continues");
        this.checkIndentation(line);
        const key = implicitKey(line.slice(indent));
        if (!key) fail("a line that is not a key and a value");
        const resolved = resolvedKey(key.name, key.quoted);
        if (keys.has(resolved)) fail("a key twice");
        keys.add(resolved);
        this.value(indent + key.end, indent);
      }
      return "mapping";
    }

    // A block sequence whose dashes are indented by indent.
    sequence(indent) {
      while (this.nextContent()) {
        const line = this.current();
        const lineIndent = indentOf(line);
        if (lineIndent !== indent || !/^-(?:[ \t]|$)/.test(line.slice(indent))) {
          if (lineIndent > indent) fail("a line indented where nothing continues");
          break;
        }
        const separator = /^[ \t]*/.exec(line.slice(indent + 1))[0];
        const rest = line.slice(indent + 1 + separator.length);
        if (rest === "" || rest.startsWith("#")) {
          this.line++;
          if (this.nextContent() && indentOf(this.current()) > indent) this.blockNode(indent);
          continue;
        }
        // The entry's node is read as if the dash were a space, so a mapping or sequence written
        // on the dash's line continues on lines indented as far as its first key or dash.
        if (separator.includes("\t") && (implicitKey(rest) || /^-(?:[ \t]|$)/.test(rest))) {
          fail("a tab in an indentation");
        }
        this.lines[this.line] = " ".repeat(indent + 1 + separator.length) + rest;
        this.blockNode(indent);
      }
      return "sequence";
    }

    // A mapping's value, starting at column on the current line, for a key indented by indent.
    value(column, indent) {
      const line = this.current();
      let start = column;
      while (isSpace(line[start])) start++;
      if (start === line.length || line[start] === "#") {
        this.line++;
        if (!this.nextContent()) return;
        const next = this.current();
        const nextIndent = indentOf(next);
        if (nextIndent > indent) {
          this.blockNode(indent);
        } else if (nextIndent === indent && /^-(?:[ \t]|$)/.test(next.slice(indent))) {
          this.sequence(indent);
        }
        return;
      }
      this.inlineNode(start, indent);
    }

    // A scalar or flow collection that starts at column on the current line, inside a node
    // indented by parent: its further lines must be indented more than parent. Returns its kind.
    inlineNode(column, parent) {
      const text = this.current().slice(column);
      const first = text[0];
      if ("&*!".includes(first)) fail("an anchor, alias, or tag");
      if (first === "|" || first === ">") {
        this.blockScalar(text, parent);
        return "scalar";
      }
      if (/^[-?](?:[ \t]|$)/.test(text)) fail("a block collection where a value goes");
      if (first === '"' || first === "'" || first === "[" || first === "{") {
        const cursor = new Cursor(this, column, parent);
        cursor.flowNode();
        cursor.endOfLine();
        this.line = cursor.line + 1;
        return { "{": "mapping", "[": "sequence" }[first] ?? "scalar";
      }
      this.plain(column, parent);
      return "scalar";
    }

    // A plain scalar in a block, over as many lines as are indented more than parent.
    plain(column, parent) {
      if (!startsPlain(this.current().slice(column), false)) fail("a value that starts with an indicator");
      let text = this.current().slice(column);
      for (;;) {
        for (let index = 0; index < text.length; index++) {
          if (separatesAt(text, index, false)) fail("a plain value that holds ': '");
          // A comment ends the value, and with it the lines it may take.
          if (text[index] === "#" && index > 0 && isSpace(text[index - 1])) {
            this.line++;
            return;
          }
        }
        let next = this.line + 1;
        while (next < this.lines.length && isBlank(this.lines[next])) next++;
        if (next >= this.lines.length || isCommentLine(this.lines[next]) || indentOf(this.lines[next]) <= parent) {
          this.line++;
          return;
        }
        this.line = next;
        text = this.current().trimStart();
      }
    }

    // A literal or folded scalar: its header, then the lines indented more than parent.
    blockScalar(header, parent) {
      const match = /^[|>](?:([1-9])[+-]?|[+-]([1-9])?)?(?:[ \t]+#.*|[ \t]*)$/.exec(header);
      if (!match) fail("a block scalar's header");
      const explicit = match[1] ?? match[2];
      this.line++;
      let contentIndent = explicit ? Math.max(parent, 0) + Number(explicit) : null;
      // Without an indicator, no blank line before the first line of text may be indented more
      // than that line (YAML 1.2, 8.1.1.1).
      let widestBlank = 0;
      while (this.line < this.lines.length) {
        const line = this.lines[this.line];
        if (isBlank(line)) {
          if (contentIndent === null) widestBlank = Math.max(widestBlank, indentOf(line));
          this.line++;
          continue;
        }
        const indent = indentOf(line);
        if (contentIndent === null) {
          if (indent <= parent) break;
          if (widestBlank > indent) fail("a blank line indented more than the text after it");
          contentIndent = indent;
        }
        if (indent < contentIndent) break;
        this.line++;
      }
    }
  }

  // Reads flow collections and quoted scalars, which may go on over several lines, each indented
  // more than parent.
  class Cursor {
    constructor(reader, column, parent) {
      this.reader = reader;
      this.line = reader.line;
      this.column = column;
      this.parent = parent;
    }

    text() {
      return this.reader.lines[this.line];
    }

    peek() {
      return this.text()[this.column];
    }

    // Moves to the next line, which must be indented more than parent.
    nextLine() {
      this.line++;
      if (this.line >= this.reader.lines.length) fail("an unclosed quote or collection");
      const line = this.text();
      if (!isBlank(line) && indentOf(line) <= this.parent) fail("a line not indented enough");
      this.column = 0;
    }

    // Skips spaces, line ends, and comments. Returns whether it skipped a comment.
    skip() {
      let comment = false;
      for (;;) {
        const text = this.text();
        while (isSpace(text[this.column])) this.column++;
        const atLineStart = /^[ \t]*$/.test(text.slice(0, this.column));
        if (text[this.column] === "#" && (atLineStart || isSpace(text[this.column - 1]))) {
          comment = true;
          this.nextLine();
        } else if (this.column >= text.length) {
          this.nextLine();
        } else {
          return comment;
        }
      }
    }

    // After the node that ends a block value, only spaces and a comment may follow on its line.
    endOfLine() {
      const rest = this.text().slice(this.column);
      if (!/^(?:[ \t]*|[ \t]+#.*)$/.test(rest)) fail("text after a value");
    }

    // A node inside a flow collection, or a quoted scalar or flow collection that is a block value.
    // Returns the node's text when it is a scalar, to tell keys apart.
    flowNode() {
      const first = this.peek();
      if (first === "[") return this.flowSequence();
      if (first === "{") return this.flowMapping();
      if (first === '"' || first === "'") return this.quoted();
      if ("&*!".includes(first)) fail("an anchor, alias, or tag");
      return this.flowPlain();
    }

    flowSequence() {
      this.column++;
      this.skip();
      while (this.peek() !== "]") {
        // An entry, or a pair of a key and a value, as in [a: 1].
        let pair = this.isSeparator();
        if (!pair) {
          const first = this.peek();
          if (first === "?" && /^\?(?:[ \t]|$)/.test(this.text().slice(this.column))) fail("an explicit key");
          this.flowNode();
          this.skip();
          pair = this.isSeparator();
          if (pair && (first === "[" || first === "{")) fail("a collection as a key");
        }
        if (pair) {
          this.column++;
          this.skip();
          if (this.peek() !== "," && this.peek() !== "]") this.flowNode();
          this.skip();
        }
        this.afterEntry("]");
      }
      this.column++;
      return null;
    }

    flowMapping() {
      this.column++;
      this.skip();
      const keys = new Set();
      while (this.peek() !== "}") {
        const quoted = this.peek() === '"' || this.peek() === "'";
        const key = resolvedKey(this.isSeparator() ? "" : this.entryKey(), quoted);
        if (keys.has(key)) fail("a key twice");
        keys.add(key);
        this.skip();
        if (this.isSeparator()) {
          this.column++;
          this.skip();
          if (this.peek() !== "," && this.peek() !== "}") this.flowNode();
          this.skip();
        }
        this.afterEntry("}");
      }
      this.column++;
      return null;
    }

    // A key in a flow collection: a scalar, as this reader reads no collections as keys.
    entryKey() {
      const first = this.peek();
      if (first === "[" || first === "{") fail("a collection as a key");
      if (first === "?" && /^\?(?:[ \t]|$)/.test(this.text().slice(this.column))) fail("an explicit key");
      return this.flowNode();
    }

    // After an entry: a "," and maybe the end, or the end itself.
    afterEntry(end) {
      if (this.peek() === ",") {
        this.column++;
        this.skip();
      } else if (this.peek() !== end) {
        fail("a missing ','");
      }
    }

    // A ":" that separates a key from its value. After a quoted key it may touch the value.
    isSeparator() {
      if (this.peek() !== ":") return false;
      const before = this.text()[this.column - 1];
      return separatesAt(this.text(), this.column, true) || before === '"' || before === "'";
    }

    quoted() {
      const quote = this.peek();
      let value = "";
      this.column++;
      for (;;) {
        const text = this.text();
        if (this.column >= text.length) {
          this.nextLine();
          value += " ";
          continue;
        }
        const c = text[this.column];
        if (quote === '"' && c === "\\") {
          const escape = text.slice(this.column + 1);
          const length = escapeLength(escape);
          if (length < 0) fail("an unknown escape");
          if (length === 0) {
            // An escaped line break.
            this.nextLine();
            continue;
          }
          value += text.slice(this.column, this.column + 1 + length);
          this.column += 1 + length;
        } else if (c === quote) {
          if (quote === "'" && text[this.column + 1] === "'") {
            value += "'";
            this.column += 2;
          } else {
            this.column++;
            break;
          }
        } else {
          value += c;
          this.column++;
        }
      }
      return value;
    }

    // A plain scalar inside a flow collection: it ends at a flow indicator, a ": ", or a comment.
    flowPlain() {
      if (!startsPlain(this.text().slice(this.column), true)) fail("a value that starts with an indicator");
      let value = "";
      for (;;) {
        const text = this.text();
        while (this.column < text.length) {
          const c = text[this.column];
          if (flowIndicators.includes(c) || separatesAt(text, this.column, true)) return value.trim();
          if (c === "#" && isSpace(text[this.column - 1])) return value.trim();
          value += c;
          this.column++;
        }
        // The value may go on over the next lines, unless a comment ended it.
        const comment = this.skip();
        const c = this.peek();
        if (comment || flowIndicators.includes(c) || separatesAt(this.text(), this.column, true)) {
          return value.trim();
        }
        value += " ";
      }
    }
  }

  // The length of a double-quoted escape after its backslash: 0 for an escaped line break, -1 for
  // an escape YAML does not know.
  function escapeLength(rest) {
    if (rest === "") return 0;
    if ("0abtnvfre \"/\\N_LP\t".includes(rest[0])) return 1;
    const hex = { x: 2, u: 4, U: 8 }[rest[0]];
    if (hex && new RegExp(`^[0-9A-Fa-f]{${hex}}`).test(rest.slice(1))) return 1 + hex;
    return -1;
  }

  function isMapping(text) {
    try {
      return new Reader(text).document() === "mapping";
    } catch (error) {
      if (error instanceof NotAMapping) return false;
      throw error;
    }
  }

  return { isMapping };
})();
