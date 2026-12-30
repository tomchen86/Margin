# HTML

## Purpose

How the reader shows an HTML document: as its author wrote it, with its own styles, scripts, and images, the way a browser would show the file. An HTML document is a file DOCUMENTS-1.2 opens as HTML.

## Requirements

### Requirement: HTML-1.2 As its author wrote it

WHEN the owner opens an HTML document, the reader SHALL show it as written, with its own stylesheets, scripts, and images, whether inline, in files next to it, or on the web, and with no styles or scripts of the reader's own, but for one that answers a page that asks where the owner is (HTML-8.1).

#### Scenario: inline styles and scripts

- **WHEN** the document's `<style>` colors a paragraph and its inline `<script>` adds a paragraph
- **THEN** the reader shows the colored paragraph and the added one

#### Scenario: files next to the document

- **WHEN** the document links `style.css`, runs `app.js`, shows `images/photo.png`, and its script reads `data.json`, all next to it
- **THEN** the style applies, the script runs, the image shows, and the data appears on the page

#### Scenario: nothing of the reader's own

- **WHEN** the document is a single unstyled paragraph
- **THEN** the page holds no stylesheet or script from the app

#### Scenario: the web

- **WHEN** the page adds a script, a stylesheet, an image, and frames from `https:` and `http:` addresses
- **THEN** the reader lets each of them load, as a browser would

### Requirement: HTML-2.1 The device's width

WHEN an HTML document has no viewport tag, the reader SHALL lay it out as wide as the screen it is shown on, unzoomed, and SHALL otherwise follow the document's own viewport tag.

#### Scenario: no viewport tag

- **WHEN** a document without a viewport tag is shown on a page 402 points wide
- **THEN** it is laid out 402 points wide, not at a desktop width

#### Scenario: no doctype either

- **WHEN** a document of a single paragraph, with neither a doctype nor a viewport tag, is shown on a page 402 points wide
- **THEN** it is laid out 402 points wide, unzoomed

#### Scenario: the document's own viewport tag

- **WHEN** a document holds `<meta name="viewport" content="width=600">`
- **THEN** it is laid out 600 points wide

### Requirement: HTML-3.1 Its own colors

WHILE the system is in dark mode, the reader SHALL show an HTML document in its own colors: light where the document sets nothing, and dark where its own styles follow `prefers-color-scheme`.

#### Scenario: no dark styles

- **WHEN** an unstyled document is shown in dark mode
- **THEN** its text is black, as on a light page

#### Scenario: its own dark styles

- **WHEN** a document whose `@media (prefers-color-scheme: dark)` rule colors its text is shown in dark mode
- **THEN** its text takes that color

### Requirement: HTML-4.1 Its own text sizes

The reader SHALL show an HTML document's text at the sizes the document sets, and at the browser's default size where it sets none, never at a size of the reader's own.

#### Scenario: unstyled and set sizes

- **WHEN** a document holds an unstyled paragraph and a paragraph set to `20px`
- **THEN** they are 16 and 20 pixels, though the system's body text is another size

### Requirement: HTML-5.1 No dialogs

WHEN an HTML document's script calls `alert`, `confirm`, or `prompt`, the reader SHALL show nothing and let the script go on, as if the owner had dismissed it: `confirm` returns false and `prompt` returns null.

#### Scenario: all three

- **WHEN** a script calls `alert`, then `confirm`, then `prompt`, and writes down what they returned
- **THEN** no dialog appears, and the script writes `false` and `null`

#### Scenario: the browser's own functions

- **WHEN** the document's script looks at `alert`, `confirm`, and `prompt`
- **THEN** they are WebKit's own functions, not ones a script of the reader's has put in their place

### Requirement: HTML-6.2 Its own charset

WHEN an HTML document without a byte-order mark declares a charset the Encoding Standard knows, with `<meta charset>` or a `<meta http-equiv="Content-Type">` outside comments and outside a script's text, which runs to the `</script>` that ends it, past any `<!-- <script></script>` inside it, where WebKit's prescan finds it in the file as written (in the first 1024 bytes, or further on while only the head's elements, `html`, `head`, `title`, `base`, `link`, `meta`, `style`, `script`, `noscript`, and `object`, come before it), the reader SHALL decode the document, and its source (READING-6.1), in the charset of the first such declaration rather than detect one, as WebKit does: a UTF-16 label as UTF-8, `x-user-defined` as windows-1252, and a label of the `replacement` encoding, such as `iso-2022-kr`, as a single replacement mark (`�`); a declaration whose label the Encoding Standard does not know counts as none; and a `<meta>` with more than one `content` attribute declares by its last one, and declares nothing when that one names no charset.

#### Scenario: two content attributes

- **WHEN** a `<meta http-equiv="Content-Type">` has `content="text/html; charset=koi8-r"`, then `content="text/html; charset=windows-1252"`, and the text `Café` is in windows-1252; or its second `content` is `text/html`, naming no charset, and `中文 café` is in UTF-8
- **THEN** the last `content` decides: the reader shows `Café`, decoded as windows-1252, and `中文 café`, decoded as UTF-8 (DOCUMENTS-8.1), and so does each source

#### Scenario: a script that hides a declaration

- **WHEN** a document's head holds `<script><!-- <script></script> <meta charset="koi8-r"> --></script>`, and its text `中文 café` is in UTF-8
- **THEN** the `<meta>` is the script's text, not a declaration: the reader shows `中文 café`, decoded as UTF-8, and so does the source

#### Scenario: declared charsets

- **WHEN** a document declares `windows-1252` and holds `Café`, declares `iso-8859-1` through `http-equiv` and holds `Crème brûlée`, or declares `shift_jis` and holds Japanese
- **THEN** the reader shows each text as written

#### Scenario: the declaration wins

- **WHEN** a document declares `utf-8` but its bytes are Big5
- **THEN** the reader decodes it as UTF-8, with replacement marks, not as Big5

#### Scenario: a declaration that ends near byte 1024

- **WHEN** a document's body starts with a paragraph, and its `<meta charset="koi8-r">` follows it and ends between bytes 960 and 1024, before Russian text in KOI8-R
- **THEN** the reader shows the Russian text as written, and so does the source

#### Scenario: a declaration further on in the head

- **WHEN** a document's head holds a 1500-byte `<style>` element, then `<meta charset="koi8-r">`, and its body holds Russian text in KOI8-R
- **THEN** the reader shows the Russian text as written, and so does the source

#### Scenario: a declaration too far into the body

- **WHEN** a document's body starts with a paragraph, its `<meta charset="windows-1252">` starts after byte 1100, and its text `Café` is UTF-8
- **THEN** the declaration counts as none: the reader shows `Café`, decoded as UTF-8 (DOCUMENTS-8.1), and so does the source

#### Scenario: labels the Encoding Standard does not know

- **WHEN** a document declares `bogus`, then `koi8-r`, and holds Russian text in KOI8-R; or declares only `bogus` and holds `中文 café` in UTF-8
- **THEN** the reader shows the Russian text, and `中文 café`, decoded as UTF-8 (DOCUMENTS-8.1), and so does each source

#### Scenario: labels WebKit decodes as another charset

- **WHEN** a document declares `utf-16` and holds `中文 café` in UTF-8, or declares `x-user-defined` and holds `Café` in windows-1252
- **THEN** the reader shows `中文 café` and `Café`, and so does each source

#### Scenario: the replacement encoding

- **WHEN** a document declares `iso-2022-kr` and holds `<p>Kumquat</p>`
- **THEN** the page shows a single replacement mark (`�`) and not `Kumquat`, and so does the source

#### Scenario: a declaration in a comment

- **WHEN** a document's only `<meta charset="koi8-r">` is inside a comment, and it holds `中文 café` in UTF-8
- **THEN** the declaration counts as none: the reader shows `中文 café`, decoded as UTF-8 (DOCUMENTS-8.1), and so does the source

#### Scenario: a comment that pushes a declaration past byte 1024

- **WHEN** a document's body starts with a paragraph and a comment, its `<meta charset="windows-1252">` starts after byte 1100, and its text `Café` is UTF-8
- **THEN** the declaration counts as none: the reader shows `Café`, decoded as UTF-8, and so does the source

#### Scenario: a byte-order mark

- **WHEN** a document starts with a UTF-8 byte-order mark, declares `windows-1252`, and holds `Café` in UTF-8
- **THEN** the mark wins: the reader shows `Café`, decoded as UTF-8 (DOCUMENTS-10.1), and so does the source

### Requirement: HTML-7.1 An XML declaration's charset

WHEN an HTML document without a byte-order mark starts, at its first byte, with an XML declaration, `<?xml` in lowercase, whose `encoding` names in double or single quotes an encoding the Encoding Standard knows, as in `<?xml version="1.0" encoding="…"?>`, the reader SHALL decode the document, and its source (READING-6.1), in that encoding rather than detect one, as WebKit does even for HTML: a UTF-16 label as UTF-8, `x-user-defined` as itself, not as windows-1252 as for HTML-6.2, and a label of the `replacement` encoding as a single replacement mark (`�`); unless the document also declares a charset by HTML-6.2, which then wins.

#### Scenario: an XHTML file

- **WHEN** `Page.xhtml` or `Page.html` starts with `<?xml version="1.0" encoding="koi8-r"?>`, declares nothing with a `<meta>`, and holds Russian text in KOI8-R
- **THEN** the reader shows the Russian text as written, and so does each source

#### Scenario: single quotes, spaces, and any order

- **WHEN** a document starts with `<?xml version='1.0' encoding='koi8-r'?>`, or with `<?xml encoding = "koi8-r" version="1.0"?>`, and holds Russian text in KOI8-R
- **THEN** the reader shows the Russian text as written, and so does the source

#### Scenario: a `<meta>` as well

- **WHEN** a document starts with `<?xml version="1.0" encoding="koi8-r"?>`, then declares `windows-1252` with `<meta charset>`, and holds `Café` in windows-1252
- **THEN** the `<meta>` wins: the reader shows `Café`, and so does the source

#### Scenario: a UTF-16 label

- **WHEN** a document starts with `<?xml version="1.0" encoding="utf-16"?>` and holds `中文 café` in UTF-8
- **THEN** the reader shows `中文 café`, decoded as UTF-8, and so does the source

#### Scenario: x-user-defined and a replacement label

- **WHEN** a document starts with `<?xml version="1.0" encoding="x-user-defined"?>` and holds `Café au lait` in windows-1252; or starts with `<?xml version="1.0" encoding="iso-2022-kr"?>` and holds `<p>Kumquat</p>`
- **THEN** the first shows `Caf` and U+F7E9, x-user-defined's character for the byte `E9`, then ` au lait`, and so does its source; the second shows a single replacement mark (`�`) and not `Kumquat`, and so does its source

#### Scenario: not at the start, or an unknown label

- **WHEN** a document starts with a blank line, then `<?xml version="1.0" encoding="koi8-r"?>`; or starts with `<?XML version="1.0" encoding="koi8-r"?>`, `<?xml version="1.0" encoding=koi8-r?>`, or `<?xml version="1.0" encoding="bogus"?>`; and holds `中文 café` in UTF-8
- **THEN** the declaration counts as none: the reader shows `中文 café`, decoded as UTF-8 (DOCUMENTS-8.1), and so does each source

### Requirement: HTML-8.1 Where the owner is

WHEN a page, HTML or Markdown, or a frame on it asks where the owner is, with `getCurrentPosition` or `watchPosition` of `navigator.geolocation`, the reader SHALL ask the owner nothing and tell the page or the frame at once that it may not know, as if the owner had refused (`PERMISSION_DENIED`), in the app and in View in Margin's sheet, with a script of the reader's own if it takes one, as an exception to HTML-1.2; only a page that asks through a frame whose file hasn't come yet may hear nothing.

#### Scenario: a page

- **WHEN** the owner opens `Page.html`, whose script calls `getCurrentPosition` and `watchPosition`, each with a function for the position and one for an error
- **THEN** each call gets an error at once whose `code` is `PERMISSION_DENIED`, and no position, and nothing asks the owner

#### Scenario: a frame on a Markdown page

- **WHEN** the owner opens `Notes.md`, which holds a frame from the web with `allow="geolocation"`, whose script does the same
- **THEN** the frame's script gets the same two errors, and nothing asks the owner

#### Scenario: in View in Margin's sheet

- **WHEN** the owner views the same `Page.html` with `View in Margin`
- **THEN** its script gets the same two errors, and nothing asks the owner
