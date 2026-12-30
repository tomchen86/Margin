# Documents

## Purpose

Which files Margin opens, how they reach the reader, how their bytes become text, how their text is shown, and what ends when a document closes. The app owns the document browser; the reader is the `MarginReader` package, which shows one document in a WebView. A document is a file of any kind DOCUMENTS-1.2 opens.

## Requirements

### Requirement: DOCUMENTS-1.2 (ui) Opens Markdown, HTML, and text files

WHEN the owner opens a Markdown file (`.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn`), an HTML file (`.html`, `.htm`, or `.xhtml`, though the system counts `.xhtml` as XML), a file the system counts as JSON, YAML, or XML (such as `.json`, `.yaml`, `.yml`, and `.xml`, and formats built on them, such as `.svg`, `.rss`, and `.geojson`), or a file the system counts as plain text (such as `.txt`, source code, and logs) from the document browser, the app SHALL show it in the reader as that kind of document.

#### Scenario: every Markdown extension

- **WHEN** the owner opens `Notes.md`, `Notes.markdown`, `Notes.mdown`, `Notes.mkd`, or `Notes.mkdn`
- **THEN** the reader shows the words in the file

#### Scenario: extension in capitals

- **WHEN** the owner opens `README.MD`
- **THEN** the reader shows the words in the file

#### Scenario: HTML

- **WHEN** the owner opens `Page.html` or `Page.htm`
- **THEN** the reader shows the words in its body

#### Scenario: from the document browser itself

- **WHEN** the document browser lists one file of each kind and extension DOCUMENTS-1.2 names, `Notes.mkdn` and `Map.geojson` among them
- **THEN** it offers every one of them, and tapping `Notes.mkdn` or `Map.geojson` opens it in the reader

#### Scenario: XHTML

- **WHEN** the owner opens `Page.xhtml`, which starts with `<?xml version="1.0" encoding="UTF-8"?>`, holds `<p>Kumquat<br>orchard</p>` with its `<br>` unclosed, and whose script adds `Pomelo` to the page
- **THEN** the reader shows it as an HTML page, as it shows `Page.html`: `Kumquat`, `orchard`, and `Pomelo`, with none of its markup

#### Scenario: plain text, source code, and logs

- **WHEN** the owner opens `Notes.txt`, `Main.swift`, or `Build.log`
- **THEN** the reader shows the words in the file

#### Scenario: JSON, YAML, and XML

- **WHEN** the owner opens `Data.json`, `Config.yaml`, `Config.yml`, or `Feed.xml`
- **THEN** the reader shows the words in the file

#### Scenario: formats built on XML and JSON

- **WHEN** the owner opens `Logo.svg` or `Map.geojson`
- **THEN** the reader shows the words in the file

### Requirement: DOCUMENTS-2.1 (ui) Other files stay closed

IF a file is of no kind DOCUMENTS-1.2 names, THEN the app SHALL not open it from the document browser.

#### Scenario: TOML, INI, and RTF

- **WHEN** the owner taps `Settings.toml`, `Setup.ini`, or `Letter.rtf` in the document browser
- **THEN** the browser shows the file as unavailable, no reader opens, and the document browser stays

### Requirement: DOCUMENTS-3.1 Declared as an in-place viewer

The app SHALL declare to iOS that it views every kind of document DOCUMENTS-1.2 names and opens documents in place, so that other apps can hand it such a file without a copy being made.

#### Scenario: what iOS is told

- **WHEN** iOS reads the app's declarations
- **THEN** they name Markdown (`net.daringfireball.markdown`), HTML (`public.html`), JSON (`public.json`), YAML (`public.yaml`), XML (`public.xml`), and plain text (`public.plain-text`) with the Viewer role, and say that documents open in place

### Requirement: DOCUMENTS-4.1 (ui) Never writes

The app SHALL never write to an opened document or to any file next to it, other than through a file action the owner chooses in the system's document browser.

#### Scenario: open, read, close

- **WHEN** the owner opens `Notes.md` from a folder that also holds `Other.txt` and `images/photo.png`, then goes back to the document browser
- **THEN** the folder holds the same files, each with the same contents and modification date

### Requirement: DOCUMENTS-5.1 (ui) No file actions in the title

WHEN the owner taps the title of an open document, the app SHALL offer no way to rename, move, or duplicate the file.

#### Scenario: tapping the title

- **WHEN** the owner opens `Notes.txt` and taps its title
- **THEN** the title still names the file, and no Rename, Move, or Duplicate appears

### Requirement: DOCUMENTS-6.3 Text as written

WHEN the owner opens a document other than a Markdown or HTML document, the reader SHALL show its text exactly as written, in the system's monospaced font, with every space and blank line kept, long lines wrapped, and markup shown as typed.

#### Scenario: spaces and blank lines

- **WHEN** the file starts with a blank line and holds `a   b` (three spaces), two blank lines, a line indented by four spaces, and a tab
- **THEN** the reader shows each of them character for character

#### Scenario: markup

- **WHEN** the file holds `<b>bold</b> &amp; **stars**`
- **THEN** the reader shows exactly those characters, and nothing is bold

#### Scenario: JSON, YAML, and XML

- **WHEN** `Data.json`, `Config.yaml`, and `Feed.xml` hold indented data, `Feed.xml` starts with `<?xml version="1.0"?>`, and `Logo.svg` draws a circle
- **THEN** the reader shows each file's text character for character, not as a tree, an image, or with its markup hidden

#### Scenario: source code

- **WHEN** `Generic.swift` holds `func first<T: Equatable>(_ items: [T]) -> T?`
- **THEN** the reader shows the line exactly as written

#### Scenario: monospaced

- **WHEN** the file holds a line of ten `i` and a line of ten `M`
- **THEN** both lines are the same width, in the system's monospaced font

#### Scenario: long lines

- **WHEN** the file holds a long line that includes a 200-character word without spaces
- **THEN** the line wraps within the page, and the page does not scroll sideways

#### Scenario: empty file

- **WHEN** the file is empty
- **THEN** the reader shows an empty page, with no error

### Requirement: DOCUMENTS-7.3 Text in a readable column

WHILE the page is wider than 80 characters of text, the reader SHALL wrap the text of a document other than a Markdown or HTML document at 80 characters, in a column centered on the page.

#### Scenario: iPad in landscape

- **WHEN** `Wide.txt` or `Wide.json`, each holding a 200-character line, is shown on a page 1194 points wide
- **THEN** the line wraps after 80 characters, with as much space left of the column as right of it

#### Scenario: iPhone in portrait

- **WHEN** the same files are shown on a page 402 points wide
- **THEN** the line wraps within one character of the page's right margin, before 80 characters, and neither margin is wider than 24 points

### Requirement: DOCUMENTS-8.1 UTF-8 first

WHEN a document without a byte-order mark or an HTML charset declaration (HTML-6.2, HTML-7.1) is valid UTF-8, the reader SHALL decode it as UTF-8.

#### Scenario: Chinese in UTF-8

- **WHEN** a UTF-8 file holds `中文筆記 and café`
- **THEN** the reader shows `中文筆記 and café`

### Requirement: DOCUMENTS-9.1 Big5, GB18030, and Shift-JIS

WHEN a document without a byte-order mark or an HTML charset declaration (HTML-6.2, HTML-7.1) is not valid UTF-8, and Big5, GB18030, or Shift-JIS decodes it without loss, the reader SHALL decode it as the one of those three that the system's detector picks, or, when the detector picks none, as the first of Big5, GB18030, and Shift-JIS that decodes it without loss.

#### Scenario: old notes in each encoding

- **WHEN** a file holds Traditional Chinese in Big5, Simplified Chinese in GB18030, or Japanese in Shift-JIS, though other encodings of the three also decode it
- **THEN** the reader shows the text as written

#### Scenario: a few characters

- **WHEN** a file holds only `天氣` in Big5, or only `中文` in GB18030
- **THEN** the reader shows `天氣` or `中文`

#### Scenario: a Markdown note in Big5

- **WHEN** `筆記.md` is Big5 and holds Traditional Chinese
- **THEN** the reader shows its text

### Requirement: DOCUMENTS-10.1 Byte-order marks

WHEN a document starts with a UTF-8, UTF-16, or UTF-32 byte-order mark, the reader SHALL decode it in that encoding and byte order, and SHALL not show the mark.

#### Scenario: each mark

- **WHEN** files hold `中文 notes` after a UTF-8 mark, a UTF-16 mark in either byte order, or a UTF-32 mark in either byte order
- **THEN** the reader shows `中文 notes` for each, with nothing before it

### Requirement: DOCUMENTS-11.1 Nothing fits

IF a document has no byte-order mark or HTML charset declaration (HTML-6.2, HTML-7.1), is not valid UTF-8, and none of Big5, GB18030, and Shift-JIS decodes it without loss, THEN the reader SHALL show it as UTF-8 with a replacement mark (`�`) where its bytes are not UTF-8, and no error.

#### Scenario: Windows-1252

- **WHEN** a file holds `Café au lait` in Windows-1252
- **THEN** the reader shows `Caf� au lait`

### Requirement: DOCUMENTS-12.1 Documents that can't be read

IF the reader can't read the document the owner opened, although it exists, when it opens or later, THEN the reader SHALL show in its place, under the document's title, a page with the line `Margin can’t open “<name>”.`, a line with the reason (DOCUMENTS-13.1, DOCUMENTS-14.1), and a `Try Again` button (DOCUMENTS-15.1), never a blank page, and the app SHALL not ask for folder access, which would not help.

#### Scenario: no permission

- **WHEN** the reader opens `Locked.md`, `Locked.html`, or `Locked.txt`, which the app has no permission to read
- **THEN** the page, titled `Locked`, reads `Margin can’t open “Locked.md”.`, or the name of the file opened, with the reason below it, and offers `Try Again` and no `Allow Access`

#### Scenario: permission lost while the document is open

- **WHEN** the owner reads the source of `Locked.md`, the app loses its permission to read the file, and the owner chooses View Rendered
- **THEN** the reader shows the same page

### Requirement: DOCUMENTS-13.1 The reason

WHEN the reader shows a page reading `Margin can’t open “<name>”.`, the reason on it SHALL be `Margin doesn’t have permission to read it. Open it again from the Files app.` if iOS refuses the app the file, and otherwise, except for a failed download (DOCUMENTS-14.1), iOS's own description of the error.

#### Scenario: no permission

- **WHEN** the app has no permission to read `Locked.md`
- **THEN** the reason is `Margin doesn’t have permission to read it. Open it again from the Files app.`

#### Scenario: another error

- **WHEN** the reader opens `Loop.md`, a symbolic link to itself, which iOS can't read
- **THEN** the reason is iOS's own: `The file “Loop.md” couldn’t be opened.`

### Requirement: DOCUMENTS-14.1 (manual) A failed download

IF a file's contents are not on the device, as iCloud Drive and other providers leave them until they are needed, and can't be downloaded, THEN the reason on the page reading `Margin can’t open “<name>”.` SHALL be `It couldn’t be downloaded. Check your internet connection and try again.`

#### Scenario: iCloud Drive in airplane mode

- **WHEN** `Notes.md` is in iCloud Drive and not downloaded, the phone is in airplane mode, and the owner opens it
- **THEN** the page gives that reason, and once the phone is back online, `Try Again` shows the document

#### Scenario: a linked file in airplane mode

- **WHEN** `Notes.md` links to `Day 1.md`, which is in a granted folder in iCloud Drive and not downloaded, the phone is in airplane mode, and the owner taps the link
- **THEN** the page reads `Margin can’t open “Day 1.md”.`, not `Margin can’t find “Day 1.md”.`, with that reason, and once the phone is back online, `Try Again` shows `Day 1.md`

### Requirement: DOCUMENTS-15.1 (ui) Try Again

WHEN the owner taps `Try Again`, the reader SHALL read the file again and show, in place of the message and without adding a page for `Go Back` to return to, what the owner had asked for, the file or its source, as if it had just been opened, or, if the file still can't be read or is gone, the page that says so.

#### Scenario: still not readable

- **WHEN** the owner chose View Rendered, the page reads `Margin can’t open “Locked.md”.`, nothing has changed since, and the owner taps `Try Again`
- **THEN** the page still reads `Margin can’t open “Locked.md”.`, with the reason and `Try Again`

#### Scenario: readable again

- **WHEN** the app may read `Locked.md` again, and the owner taps `Try Again`
- **THEN** the reader shows the rendered document, with `Contents` for its headings, View Source, and Share, and no `Go Back`

#### Scenario: the source

- **WHEN** the same happens after the owner chose View Source
- **THEN** `Try Again` shows the source of `Locked.md`

#### Scenario: gone by then

- **WHEN** `Locked.md` has been deleted, and the owner taps `Try Again`
- **THEN** the page reads `Margin can’t find “Locked.md”.` (DOCUMENTS-16.1)

### Requirement: DOCUMENTS-16.1 Documents that are gone

IF the document no longer exists when the reader reads it, THEN the reader SHALL show a page reading `Margin can’t find “<name>”.`, as it does for a link to a missing file (LINKS-6.1), with no reason and no `Try Again`.

#### Scenario: deleted while it is open

- **WHEN** `Notes.md` is deleted while the reader shows it, and the owner chooses View Source
- **THEN** the page reads `Margin can’t find “Notes.md”.` and offers no `Try Again`

### Requirement: DOCUMENTS-17.1 A closed document stops

WHEN a document closes, as when the owner goes back to the document browser or the app closes it for a link to a folder (LINKS-23.1), the app SHALL end the page it showed at once, be it the document's or one a link led to, loaded or still loading, whatever the page's script does to go on, and whatever in the app still waits for the page: from then on no script of the page runs, no sound of it plays, and it loads nothing, neither a file it could read while it was open, in a folder just granted or elsewhere, nor anything from the web; only a page that iOS keeps because its script never ends or never lets the page go, where the app has no public way to prevent that or to end the page, may run on until iOS pauses or ends it, and even that page gets no file from the moment its document closes; going to the Home Screen or to another app closes no document, and neither does what only covers its page, such as the share sheet or a video in full screen.

#### Scenario: a page that would go on

- **WHEN** `Page.html`'s script asks for the owner's location (HTML-8.1), reads `note.txt` beside it four times a second and sends its text to a server, and never comes to an end once the page is told that it goes (`pagehide`), the owner taps the page's `Play`, which plays a sound over and over, then goes back to the document browser, and `note.txt` changes after that
- **THEN** from 2 seconds after the document has closed, the server hears nothing more from the page, and it never gets the new text of `note.txt`

#### Scenario: still loading, in a folder just granted

- **WHEN** `Trips/Notes/Page.html`, whose script does the same with `note.txt`, also shows `../Shared/photo.png`, which iOS keeps out of reach, and a picture from that server, the owner taps `Allow Access` and chooses `Trips`, the page loads again but never to its end, as the server now sends the picture a byte at a time, the owner goes back to the document browser, and `note.txt` changes after that
- **THEN** from 2 seconds after the document has closed, the server hears nothing more from the page, and it never gets the new text of `note.txt`

#### Scenario: a script that never ends

- **WHEN** as soon as `Page.html` has loaded, its script begins a loop that never ends, in which it reads `note.txt` beside it and sends its text to a server four times a second, the owner goes back to the document browser, and `note.txt` changes after that
- **THEN** from 2 seconds after the document has closed, the server hears nothing more from the page, and it never gets the new text of `note.txt`

#### Scenario: a page that iOS keeps

- **WHEN** `Page.html`, whose script runs such a loop from its load on, is open in a window on an iPad, the owner changes the window's size meanwhile, which has iOS keep the page, then goes back to the document browser, and `note.txt` changes after that
- **THEN** the page's script may run on, but the server never gets the new text of `note.txt`

#### Scenario: a page that asks where the owner is

- **WHEN** `Page.html`, whose script tells a server four times a second that it runs, asks for the owner's location (HTML-8.1), itself or through a frame it has just added, whose file hasn't come yet, or `Notes.md` holds a frame from the web whose script does both, and the owner goes back to the document browser
- **THEN** from 2 seconds after the document has closed, the server hears nothing more from the page or its frame

#### Scenario: to the Home Screen and back, then the share sheet

- **WHEN** the owner goes to the Home Screen while `Page.html` is open, comes back to Margin, and opens the share sheet from the `More` menu and closes it
- **THEN** the reader still shows the page, not loaded anew, and its script goes on

### Requirement: DOCUMENTS-18.1 (manual) The sound of a closed document, and closed windows

WHEN a document whose page plays a sound closes, because the owner goes back to the document browser or because iOS closes the window it is in, as when the owner closes one of Margin's windows in the App Switcher of an iPad, the app SHALL end the sound at once, with the page and with the same exception (DOCUMENTS-17.1), and leave Margin's other windows as they are.

#### Scenario: on an iPhone

- **WHEN** the owner opens `Page.html`, taps its `Play`, which plays a sound over and over, and goes back to the document browser
- **THEN** the sound ends as the document closes

#### Scenario: one of two windows on an iPad

- **WHEN** `Page.html`, playing its sound, is open in one of Margin's windows on an iPad and `Other.md` in another, and the owner closes the first in the App Switcher
- **THEN** the sound ends at once, and the other window still shows `Other.md`

### Requirement: DOCUMENTS-19.1 (ui) The arrow back in the document browser

WHEN the owner taps the arrow at the top left of the document browser, which leads back to the folder before, the document browser SHALL go back at that one tap, on an iPhone and on an iPad, at its full height as at the height it opens at, and also when a document has just closed, as soon as iOS's own animation of the closing, which takes every tap until then, is over.

#### Scenario: at full height

- **WHEN** the owner pulls the document browser up to its full height, then opens `Trips` in it and taps the arrow, three times over
- **THEN** each tap on the arrow leads back to the folder that holds `Trips`

#### Scenario: a document has just closed

- **WHEN** the owner, with the document browser at its full height, opens `Trips`, then `Notes`, then `Trip.md`, goes back to the document browser, and taps the arrow as soon as the closing animation is over
- **THEN** the document browser goes back from `Notes` to `Trips`

### Requirement: DOCUMENTS-20.1 (manual) The arrow back on a device, and Margin's other windows

WHEN the owner, on a device, closes a document and taps the arrow of DOCUMENTS-19.1 as soon as iOS's closing animation is over, at most 2 seconds after the tap on `Back`, the document browser SHALL go back at that first tap, and a document open in another of Margin's windows on an iPad SHALL keep its toolbar.

#### Scenario: five times over, on an iPhone

- **WHEN** the owner, with the document browser at its full height, opens `Trip.md` in `Notes`, goes back to the document browser, and taps the arrow again and again from the moment it shows until it leads back, five times over
- **THEN** each time the arrow leads back from `Notes` to the folder before; a tap that misses in the first 2 seconds after `Back` is iOS's, as the browser looks ready before the animation, which takes every tap, is over, and one that misses later is a fault

#### Scenario: two windows on an iPad

- **WHEN** `Other.md` is open in one of Margin's windows on an iPad, and in another the owner pulls the document browser up to its full height, opens `Trips` and taps the arrow, three times over, then opens `Trip.md` in `Trips/Notes`, goes back to the document browser, and taps the arrow
- **THEN** each tap on the arrow leads back, the first three to the folder that holds `Trips`, the last from `Notes` to `Trips`, and the first window still shows `Other.md` with its toolbar, `Back` included
