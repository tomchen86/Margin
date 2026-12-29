# Reading

## Purpose

How the reader's own pages read like system text, the system font at the owner's text size in light and dark mode, and what the owner can do with a document from the toolbar: the `More` menu and the table of contents. The reader's own pages are those of Markdown documents and of documents shown as their text. An HTML document keeps its own fonts, sizes, and colors (HTML-3.1, HTML-4.1).

## Requirements

### Requirement: READING-1.1 System font

The reader SHALL show a Markdown document's text in the system font.

#### Scenario: paragraphs, headings, and lists

- **WHEN** the owner opens a Markdown document with a heading, a paragraph, and a list
- **THEN** each is in the system font

### Requirement: READING-2.1 The owner's text size

The reader SHALL size the text of Markdown documents and of documents shown as their text by the owner's text size, with body text at the system's body size for that setting.

#### Scenario: the default size

- **WHEN** the owner's text size is the default
- **THEN** a Markdown paragraph and a plain-text file's text are at the system's body size, 17 points

#### Scenario: the largest size

- **WHEN** the owner's text size is the largest accessibility size
- **THEN** a Markdown paragraph and a plain-text file's text are more than twice as tall as at the default size

### Requirement: READING-3.1 (manual) A text size change at once

WHEN the owner changes the text size while a document is open, the reader SHALL show the document at the new size at once, without reopening it.

#### Scenario: from Control Center

- **WHEN** the owner raises the text size in Control Center while reading a Markdown document
- **THEN** the page's text grows as soon as Control Center closes

### Requirement: READING-4.1 Light and dark

The reader SHALL show Markdown documents and documents shown as their text with dark text on a light background in light mode, and light text on a dark background in dark mode, switching at once when the mode changes.

#### Scenario: each mode

- **WHEN** a Markdown document and a plain-text file are shown in light mode, then in dark mode
- **THEN** each has dark text on a light background, then light text on a dark background

#### Scenario: switching while open

- **WHEN** the mode changes from light to dark while a document is shown
- **THEN** the page turns dark without reopening

#### Scenario: quotes and inline code

- **WHEN** a Markdown document's quote and its inline `code` are shown in light mode, then in dark mode
- **THEN** each takes another color in dark mode than in light mode, and in each mode contrasts with the background behind it at least 3 to 1

### Requirement: READING-5.1 (ui) Find

WHEN the owner chooses Find in the `More` menu, or presses ⌘F on a hardware keyboard, the reader SHALL show the system find bar, which finds what the owner types on the page.

#### Scenario: from the menu

- **WHEN** a document holds `Lychee` three times, and the owner chooses Find and types `Lychee`
- **THEN** the find bar shows `1 of 3`

#### Scenario: with the keyboard

- **WHEN** a hardware keyboard is attached, and the owner presses ⌘F and types `Mango`, which the document holds once
- **THEN** the find bar shows `1 of 1`

#### Scenario: on a rendered page

- **WHEN** a Markdown document, and then an HTML document, each hold `Lychee` three times, one of them in bold and one in italics, and the owner chooses Find and types `Lychee`
- **THEN** the find bar shows `1 of 3` on each

### Requirement: READING-6.1 View Source

WHEN the owner chooses View Source in the `More` menu for a Markdown or HTML document, the reader SHALL show the file's text unrendered, as written, decoded exactly as its rendered page is (an HTML document's declared charset wins, as in HTML-6.2; otherwise DOCUMENTS-8.1–11.1 apply), in the system's monospaced font at the owner's text size, with long lines wrapped, starting at the top of the page, and the menu SHALL offer View Rendered, which switches back to the top of the rendered page.

#### Scenario: Markdown

- **WHEN** the owner chooses View Source for a Markdown document holding `# Title` and `**bold**`
- **THEN** the reader shows `# Title` and `**bold**` as typed, and View Rendered shows the heading and bold text again

#### Scenario: HTML

- **WHEN** the owner chooses View Source for an HTML document whose script would add `Pomelo` to the page
- **THEN** the reader shows the markup and the script as typed, and `Pomelo` does not appear

#### Scenario: a declared charset

- **WHEN** the owner chooses View Source for an HTML document that declares `windows-1252` and holds `Café au lait` in Windows-1252 bytes
- **THEN** the source shows `Café au lait`, as the rendered page does

#### Scenario: plain text

- **WHEN** the owner opens the `More` menu for a plain-text document
- **THEN** it offers no View Source

#### Scenario: the top of the page

- **WHEN** the owner has scrolled far down a long document and chooses View Source, then View Rendered
- **THEN** each shows the top of the page

#### Scenario: Find in the source

- **WHEN** the source of a document holding `**Lychee**` is shown and the owner finds `**`
- **THEN** the find bar shows `1 of 2`, finding the source's characters

### Requirement: READING-7.1 (ui) Share

WHEN the owner chooses Share in the `More` menu, the app SHALL open the system share sheet with the document's file itself, not a rendering of it.

#### Scenario: a Markdown file

- **WHEN** the owner shares `Notes.md`, a file of 24 bytes
- **THEN** the share sheet names `Notes` and shows the file's size, 24 bytes

#### Scenario: an HTML file

- **WHEN** the owner shares `Page.html`
- **THEN** the share sheet names `Page` and shows the file's size in bytes

#### Scenario: a text, JSON, YAML, or XML file

- **WHEN** the owner shares `Notes.txt`, `Data.json`, `Config.yaml`, or `Feed.xml`
- **THEN** the share sheet names `Notes`, `Data`, `Config`, or `Feed`, and shows the file's size in bytes

### Requirement: READING-8.1 (ui) The page under the find bar

WHILE the system find bar is shown, the reader SHALL run the page down to the bottom of the window, under the find bar and any on-screen keyboard, as it runs under the navigation bar, leaving no blank band above the find bar, and SHALL scroll the current match into view above the find bar.

#### Scenario: either keyboard

- **WHEN** the find bar is shown, with a hardware keyboard attached or above the on-screen keyboard
- **THEN** the page reaches the bottom of the window and shows through the find bar, with no blank band above it

#### Scenario: the last match

- **WHEN** a long document holds `Mango` once, in its last paragraph, and the owner finds `Mango`
- **THEN** the find bar shows `1 of 1`, and that paragraph shows above the find bar, not under it

#### Scenario: an HTML page, the source, and sideways

- **WHEN** the long document is an HTML document, or its source shows (READING-6.1), or the phone is turned sideways, or the device is an iPad, and the owner finds `Mango`
- **THEN** the page reaches the bottom of the window, and the last paragraph shows above the find bar

### Requirement: READING-9.2 (ui) Table of contents

WHEN the reader shows a Markdown document with headings, the app SHALL offer a `Contents` button in the toolbar that opens a list of the page's headings: every heading the page shows or can show, of every level and in page order, those inside a closed `<details>` included, but neither a heading with no text, such as an empty or image-only one, nor one the page never shows, with the `hidden` attribute or styled `display: none`; each by its text without formatting and without footnote marks, with a formula as its TeX source, and indented one step further for each level it is deeper than the shallowest level the document uses.

#### Scenario: levels

- **WHEN** a document's headings are `# Lychees`, `## Limes`, `### Lemons`, `## Loquats`, and `#### Longans`
- **THEN** the list shows `Lychees`, `Limes`, `Lemons`, `Loquats`, and `Longans` in that order, with `Limes` and `Loquats` one step in, `Lemons` two, and `Longans` three, a step for each level, although no level-3 heading comes between `Loquats` and `Longans`

#### Scenario: the shallowest level

- **WHEN** a document's headings are `## Limes` and `### Lemons`
- **THEN** `Limes` is not indented, and `Lemons` is one step in

#### Scenario: a heading's text

- **WHEN** headings read ``Use `code` here``, `Hello *world*`, `Energy $E=mc^2$`, and `中文標題`, a raw `<h2>Raw heading</h2>` and a `### Quoted` inside a block quote follow, and a fenced code block holds `# not a heading`
- **THEN** the list shows `Use code here`, `Hello world`, `Energy E=mc^2`, `中文標題`, `Raw heading`, and `Quoted`, and not `not a heading`

#### Scenario: which headings

- **WHEN** a document's headings are `## Limes`; `## Lemons inside`, within a closed `<details>`; `<h2 hidden>Loquats hidden</h2>`; `<h2 style="display: none">Longans styled away</h2>`; an empty `##`; `## ![leaf](leaf.png)`, an image alone; and `## Footnoted[^1]`, with its note
- **THEN** the list shows `Limes`, `Lemons inside`, and `Footnoted`, and nothing else: the closed `<details>` can open to show its heading, the page never shows the hidden two, the empty and the image-only heading have no text, and the footnote's `1` is a mark, not part of the heading's words

#### Scenario: a linked document

- **WHEN** the owner taps `Contents` on `Notes.md`, then follows its link to `Other.md` (LINKS-3.1) and taps `Contents` again
- **THEN** the list shows `Notes.md`'s headings, then `Other.md`'s and none of `Notes.md`'s

#### Scenario: dark mode and the largest text size

- **WHEN** the owner taps `Contents` in dark mode, and again at the largest text size
- **THEN** each entry is light text on a dark row, and at the largest size each entry is more than half as tall again as at the default size

### Requirement: READING-10.2 Going to a heading

WHEN the owner taps a heading in the table of contents, the app SHALL close the table of contents, and the reader SHALL open each closed `<details>` that hides the heading, the one it is in and any around that one, leaving them open and every other `<details>` as it was, but for one that HTML itself closes when another of the same `name` opens, and SHALL scroll the page so that the heading is at the top, below the toolbar, as a link to it does (LINKS-4.1), or as far as the page scrolls for a heading too near its end, without adding a page for `Go Back` (LINKS-3.1) to return to.

#### Scenario: far down

- **WHEN** the owner taps `Later`, a heading far down a long document
- **THEN** the table of contents closes, `Later` sits just below the toolbar, and there is no `Go Back`

#### Scenario: a repeated heading

- **WHEN** a long document has two headings `Notes`, far apart, and the owner taps the second `Notes` in the list
- **THEN** the second `Notes` sits just below the toolbar, and the first is above the top of the page

#### Scenario: near the end

- **WHEN** the owner taps `End`, a heading with only one line after it, at the end of a long document
- **THEN** the page scrolls to its end, with `End` and the line after it in view

#### Scenario: on a linked page

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, taps a heading of `Other.md` in the list, then taps `Go Back`
- **THEN** the reader shows `Notes.md`, with no `Go Back`, and the list shows `Notes.md`'s headings again

#### Scenario: inside a closed `<details>`

- **WHEN** a long document holds, far down, a closed `<details>` summarized `Outer`, in it a closed `<details>` summarized `Inner`, and in that `## Lemons inside`, and beside them a closed `<details>` summarized `Beside`, and the owner taps `Lemons inside`
- **THEN** `Outer` and `Inner` are open, `Lemons inside` sits just below the toolbar, `Beside` is still closed, and there is no `Go Back`; and `Outer` and `Inner` stay open when the owner then taps another heading, or `Lemons inside` again

#### Scenario: in a `<summary>`

- **WHEN** a closed `<details>` summarized `Outer` holds a closed `<details>` whose `<summary>` is the heading `<h2>Loquats</h2>`, and the owner taps `Loquats`
- **THEN** `Outer` is open and `Loquats` sits just below the toolbar, while its own `<details>`, which shows it without being open, stays closed

### Requirement: READING-11.1 (ui) No table of contents without headings

WHILE the reader shows anything other than a Markdown document with headings, the app SHALL not offer the `Contents` button: not for a Markdown document without headings, an HTML document even with headings, a document shown as its text, the source of a document (READING-6.1), or a page reading `Margin can’t find “<name>”.` (LINKS-6.1).

#### Scenario: a Markdown document without headings

- **WHEN** the owner opens a Markdown document of paragraphs only, then follows its link to `missing.md`
- **THEN** neither page offers `Contents`

#### Scenario: an image and a page that can't show a file

- **WHEN** the owner opens a Markdown document with headings, follows its link to `photo.png`, goes back, then follows its link to `archive.zip`
- **THEN** the photo's page and the page reading `Margin can’t show “archive.zip”.` (LINKS-5.2) offer no `Contents`, while the document does

#### Scenario: an audio and a video file

- **WHEN** the owner opens a Markdown document with headings, follows its link to `Birdsong.wav`, goes back, then follows its link to `Clip.mp4`
- **THEN** neither file's page, which WebKit shows as a player (LINKS-5.2), offers `Contents`, while the document does

#### Scenario: HTML and plain text

- **WHEN** the owner opens an HTML document holding `<h1>` and `<h2>` headings, then a plain-text file whose lines include `# Heading`
- **THEN** neither offers `Contents`

#### Scenario: the source

- **WHEN** the owner chooses View Source for a Markdown document with headings, then View Rendered
- **THEN** `Contents` is gone while the source shows, and back once the rendered page is

### Requirement: READING-12.1 (manual) A sheet or a popover

WHEN the owner taps `Contents`, the app SHALL show the table of contents as a sheet in a compact-width window, as on iPhone or in a narrow iPad Split View, and as a popover from the `Contents` button in a regular-width window on iPad.

#### Scenario: on iPhone

- **WHEN** the owner taps `Contents` on an iPhone
- **THEN** the list rises from the bottom as a sheet, and swiping it down closes it with the page where it was

#### Scenario: on iPad

- **WHEN** the owner taps `Contents` on an iPad in full screen, then again with Margin in a narrow Split View
- **THEN** the list shows in a popover pointing at the button, then as a sheet

### Requirement: READING-13.1 (ui) Heading levels for VoiceOver

The app SHALL give each entry in the table of contents the accessibility value `Heading level <n>`, where `<n>` is its heading's level, 1 to 6, so that VoiceOver says the level after the heading's text, as it says it for a heading on a web page.

#### Scenario: four levels

- **WHEN** a document's headings are `# Lychees`, `## Limes`, `### Lemons`, and `#### Longans`, and VoiceOver reads the table of contents
- **THEN** the entries' values are `Heading level 1`, `Heading level 2`, `Heading level 3`, and `Heading level 4`, and their labels are still the headings' text

### Requirement: READING-14.1 The source reads like the reader's own pages

WHILE the reader shows a document's source (READING-6.1), it SHALL show it light or dark as READING-4.1 describes, and, on a page wider than 80 characters of text, wrapped at 80 characters in a column centered on the page, as DOCUMENTS-7.3 shows a text file.

#### Scenario: dark mode

- **WHEN** the owner chooses View Source for a Markdown or an HTML document in dark mode
- **THEN** the source shows light text on a dark background, an HTML document's included, whatever colors its page has

#### Scenario: iPad in landscape

- **WHEN** the source of a document holding a 200-character line is shown on a page 1194 points wide
- **THEN** the line wraps after 80 characters, with as much space left of the column as right of it

### Requirement: READING-15.1 (ui) View Rendered in place of View Source

WHILE the reader shows a document's source, the `More` menu SHALL offer View Rendered in place of View Source, and View Source again once the rendered page shows.

#### Scenario: there and back

- **WHEN** the owner opens the `More` menu on a Markdown document, chooses View Source, opens it again, chooses View Rendered, and opens it once more
- **THEN** the menu offers View Source and no View Rendered, then View Rendered and no View Source, then View Source again

### Requirement: READING-16.1 (ui) Closing the table of contents

WHILE the table of contents shows, the app SHALL show it under its title, `Contents`, with no button but the headings, neither one of the app's own that closes it nor the system's `Back`, and SHALL close it, with the page where it was, when the owner swipes it down where it is a sheet (READING-12.1), or taps outside it where it is a popover.

#### Scenario: on iPhone

- **WHEN** the owner has scrolled down a long document on an iPhone, taps `Contents`, and swipes the list down by its top
- **THEN** the list has its title, `Contents`, and no `Back`, `Close`, or `Done`, only the headings; the swipe closes it; and the page is where it was, with no `Go Back`

#### Scenario: on iPad

- **WHEN** the owner has scrolled down a long document on an iPad in full screen, taps `Contents`, and taps the page beside the popover
- **THEN** the popover has its title, `Contents`, and no `Back`, `Close`, or `Done`, only the headings; the tap closes it; and the page is where it was, with no `Go Back`

### Requirement: READING-17.1 (manual) Closing the table of contents with VoiceOver

WHEN the table of contents shows and the owner, with VoiceOver on, makes the two-finger scrub, a quick Z, the app SHALL close it, as a sheet and as a popover, with the page where it was.

#### Scenario: on iPhone and iPad

- **WHEN** VoiceOver is on, and the owner taps `Contents` and makes the two-finger scrub, on an iPhone and on an iPad in full screen
- **THEN** on each the list closes, and VoiceOver is back on the page or its toolbar
