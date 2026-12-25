# Links

## Purpose

What tapping a link in a document does: links to the web and to other apps leave Margin through the system, links to documents and files next to them stay in the reader with a way back, and links to headings scroll to them. The page shown is the one the commands in the `More` menu act on.

## Requirements

### Requirement: LINKS-1.1 Links that leave Margin

WHEN the owner taps a link to a web address, or to an address another app handles such as `sms:`, the app SHALL hand it to the system, which opens the default browser or that app, and the reader SHALL stay on the page.

#### Scenario: a web link

- **WHEN** the owner taps a link to `https://margin.invalid/page`
- **THEN** the default browser opens, and back in Margin the reader still shows the document

#### Scenario: another app's address

- **WHEN** the owner taps a link to `sms:5551234`
- **THEN** Messages opens

#### Scenario: from an HTML document

- **WHEN** the owner taps `<a href="https://margin.invalid/page">` in an HTML document
- **THEN** the default browser opens, and back in Margin the reader still shows the page

### Requirement: LINKS-2.1 Web frames stay in the page

WHEN a page loads a frame from the web that its kind of document lets load, an `https:` frame in a Markdown document (MARKDOWN-9.1) or an `https:` or `http:` frame in an HTML document (HTML-1.1), the reader SHALL load it in the page and SHALL not hand it to the browser.

#### Scenario: an embedded page

- **WHEN** the owner opens a Markdown document holding `<iframe src="https://margin.invalid/embed">`
- **THEN** the reader asks for the frame's address in the page, and the browser does not open

#### Scenario: an HTML document's frames

- **WHEN** the owner opens an HTML document holding frames from `https://margin.invalid/embed` and `http://margin.invalid/embed`
- **THEN** the reader asks for both frames' addresses in the page, and the browser does not open

### Requirement: LINKS-3.1 Links to documents

WHEN the owner taps a link to a file DOCUMENTS-1.2 opens as Markdown or HTML, the reader SHALL show that file in place of the page, as it shows that kind of document, and name it in the title, and the app SHALL offer a `Go Back` button in the toolbar that returns to the page before, shown only while there is a page to go back to.

#### Scenario: a Markdown file and back

- **WHEN** the owner opens `Notes.md`, which shows no `Go Back`, taps a link to `Other.md`, then taps `Go Back`
- **THEN** the reader shows `Other.md` with the title `Other`, then `Notes.md` again, with no `Go Back`

#### Scenario: an HTML file

- **WHEN** the owner taps a link to `Page.html`, whose own `<title>` is `Kumquats` and whose script adds `Pomelo` to the page, then taps `Go Back`
- **THEN** the reader shows `Page.html` with the title `Page`, not `Kumquats`, and with `Pomelo`, since its script runs as HTML-1.1 says, then the page before, with no `Go Back`

#### Scenario: from an HTML document

- **WHEN** the owner opens `Page.html`, which shows no `Go Back`, taps its `<a href="Other.md">`, then taps `Go Back`
- **THEN** the reader shows `Other.md` with the title `Other`, then `Page.html` again, with no `Go Back`

### Requirement: LINKS-4.1 Links to headings

WHEN the owner taps a link to a heading's id, on the same page (`#later`) or in another document (`Other.md#deep`), the reader SHALL scroll so that the heading is at the top of the page, below the toolbar.

#### Scenario: on the same page

- **WHEN** the owner taps `[Later](#later)` near the top of a long Markdown document whose heading `## Later` has the id `later` (MARKDOWN-16.1)
- **THEN** `Later` sits just below the toolbar

#### Scenario: in another document

- **WHEN** the owner taps `[Deep](Other.md#deep)`, and `Other.md` has the heading `## Deep` far down
- **THEN** the reader shows `Other.md` with `Deep` just below the toolbar

#### Scenario: on an HTML page

- **WHEN** the owner taps `<a href="#later">` near the top of a long HTML document whose `<h2 id="later">` is far down
- **THEN** `Later` sits just below the toolbar

### Requirement: LINKS-5.1 Links to other files

WHEN the owner taps a link to a file that is neither Markdown nor HTML, the reader SHALL show a file DOCUMENTS-1.2 shows as text (plain text, JSON, YAML, or XML, and the formats built on them), other than an SVG file, as its text, as DOCUMENTS-6.3 and DOCUMENTS-7.3 show it and decoded as DOCUMENTS-8.1–11.1 describe; an image, PDF, audio, or video file as WebKit shows it, an SVG file included, which is shown as an image although DOCUMENTS-1.2 opens it from the document browser as XML text; and any other file as a page reading `Margin can’t show “<name>”.`; each with `Go Back`.

#### Scenario: text files, an image, and an archive

- **WHEN** the owner taps links to `notes.txt`, `data.json`, `photo.png`, and `archive.zip`
- **THEN** the reader shows the text, then the JSON as its text, then the image, then `Margin can’t show “archive.zip”.`

#### Scenario: an SVG file

- **WHEN** the owner taps a link to `diagram.svg`, a drawing
- **THEN** the reader shows the drawing as an image, not its XML

#### Scenario: a PDF, audio, and video

- **WHEN** the owner taps a link to `Leaflet.pdf`, `Birdsong.wav`, or `Clip.mp4`
- **THEN** the reader shows the file as WebKit does, the audio and the video in WebKit's player, not a message, with `Go Back`

### Requirement: LINKS-6.1 Missing files

IF the owner taps a link to a file that does not exist, THEN the reader SHALL show a page reading `Margin can’t find “<name>”.`, with `Go Back`.

#### Scenario: a link to nothing

- **WHEN** the owner taps a link to `missing.md`, which does not exist
- **THEN** the reader shows `Margin can’t find “missing.md”.`, and `Go Back` returns to the document

### Requirement: LINKS-7.2 Files out of reach

WHEN the owner taps a link to a file that LOCALFILES-2.2 offers a folder for, a regular file in the document's location that iOS keeps out of the app's reach, the app SHALL offer access to that folder as LOCALFILES-2.2 describes, and once the owner grants it (LOCALFILES-3.1), the reader SHALL show the file.

#### Scenario: a document in a sibling folder

- **WHEN** `Trips/Notes/Trip.md` links to `../Days/Day 1.md`, iOS keeps it out of reach, and the owner taps the link
- **THEN** the button `Allow Access to “Trips”` appears, and once the owner grants `Trips`, the reader shows `Day 1.md`

### Requirement: LINKS-8.2 Commands act on the page shown

WHILE the reader shows a page the owner reached by a link, the commands in the `More` menu SHALL act on that page, as they act on a document opened from the document browser: Share (READING-7.1) and View Source (READING-6.1) on its file, and Find (READING-5.1) on the text it shows, its source's while the source shows.

#### Scenario: after following a link

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, then chooses Share, then View Source
- **THEN** the share sheet names `Other` and its size, and the source is `Other.md`'s

#### Scenario: Find after following a link

- **WHEN** `Notes.md` holds `Mango` three times and `Other.md` holds `Mango **orchard**` once, and the owner follows a link from `Notes.md` to `Other.md`, chooses Find, and types `Mango`, then chooses View Source, chooses Find, and types `**`
- **THEN** the find bar shows `1 of 1`, then `1 of 2`

### Requirement: LINKS-9.1 (manual) Swiping back

WHILE the reader shows a page the owner reached by a link, a swipe from the left edge of the page SHALL go back to the page before, as `Go Back` does.

#### Scenario: on a phone

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, then swipes from the left edge
- **THEN** the reader shows `Notes.md` again, not the document browser

### Requirement: LINKS-10.1 Messages read like the reader's own pages

The reader SHALL show the pages reading `Margin can’t show “<name>”.` and `Margin can’t find “<name>”.` in the system font, with their text at the system's body size for the owner's text size, light in light mode and dark in dark mode, as READING-1.1, READING-2.1, and READING-4.1 describe for Markdown documents.

#### Scenario: in dark mode

- **WHEN** the owner follows a link to `missing.md` in dark mode, at the default text size
- **THEN** `Margin can’t find “missing.md”.` is light text on a dark background, in the system font, at the system's body size, 17 points

#### Scenario: in light mode, and a file it can't show

- **WHEN** the owner follows a link to `missing.md`, or to `archive.zip`, in light mode and in dark mode
- **THEN** `Margin can’t find “missing.md”.` and `Margin can’t show “archive.zip”.` are dark text on a light background in light mode and light text on a dark background in dark mode, in the system font, at the system's body size

#### Scenario: the largest text size

- **WHEN** the owner follows a link to `x.md`, which does not exist, with the phone turned sideways, at the default and at the largest text size
- **THEN** the line reading `Margin can’t find “x.md”.`, one line at either size, is more than 2.5 times as tall at the largest size, as the body size grows from 17 to 53 points

### Requirement: LINKS-11.1 Nothing to share on a message

WHILE the reader shows a page reading `Margin can’t show “<name>”.` or `Margin can’t find “<name>”.`, the `More` menu SHALL offer neither Share nor View Source, since the page shows no file, and SHALL still offer Find (READING-5.1).

#### Scenario: a missing file

- **WHEN** the owner follows a link to `missing.md` and opens the `More` menu
- **THEN** it offers Find, and neither Share nor View Source

#### Scenario: a file it can't show

- **WHEN** the owner follows a link to `archive.zip` and opens the `More` menu
- **THEN** it offers Find, and neither Share nor View Source

### Requirement: LINKS-12.1 One name in the navigation bar

WHILE the reader shows a page, the navigation bar SHALL name only that page, to VoiceOver as on screen: after a link, nothing in it names the page the owner came from, and after `Go Back`, nothing names the page the owner left.

#### Scenario: there and back

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, then taps `Go Back`
- **THEN** on `Other.md` the navigation bar names `Other` and nothing in it is labelled `Notes`, and back on `Notes.md` it names `Notes` and nothing in it is labelled `Other`, as VoiceOver reads it and as its text shows on screen

### Requirement: LINKS-13.1 Frames a document can't have

IF a page holds a frame its kind of document does not let load, such as an `http:` frame in a Markdown document (MARKDOWN-8.1), THEN the reader SHALL not load it and SHALL not hand it to the browser.

#### Scenario: an http: frame in Markdown

- **WHEN** the owner opens a Markdown document holding `<iframe src="http://margin.invalid/embed">`, and an `https:` frame beside it
- **THEN** the reader asks for the `https:` frame's address and not the `http:` one's, and the browser does not open

### Requirement: LINKS-14.1 Audio and video in the page

WHILE the reader shows an audio or video file (LINKS-5.1), the reader SHALL show WebKit's player in the page, not in full screen, and SHALL not play the file until the owner starts it; the navigation bar, `Go Back` included, stays in reach, and the owner can still choose full screen from the player's controls; a document's own `<video>` and `<audio>`, in an HTML document (HTML-1.1) or in a Markdown document's HTML, keep their attributes and play as WebKit plays them.

#### Scenario: audio and video on a phone

- **WHEN** on an iPhone the owner taps a link to `Birdsong.wav` and waits longer than it lasts, goes back, taps a link to `Clip.mp4` and waits longer than it lasts, then taps the video, goes back, and taps a link to `Film.mov`, a QuickTime film, and waits longer than it lasts
- **THEN** none plays by itself; each video shows in the page below the navigation bar, and `Clip.mp4` plays there after the tap; `Go Back` can be tapped throughout, and goes back to the document

#### Scenario: a document's own audio and video

- **WHEN** an HTML document, and a Markdown document in its HTML, hold `<video src="Clip.mp4" autoplay muted>` and `<audio src="Birdsong.wav" autoplay>`
- **THEN** in each, both keep `autoplay`, and the video gets no `playsinline`

### Requirement: LINKS-18.1 Going back from the source

WHILE the reader shows the source (READING-6.1) of a page the owner reached by a link, `Go Back` (LINKS-3.1) SHALL return to the page before that page, rendered, as it does from the rendered page: switching between the rendered page and its source adds no page to go back to.

#### Scenario: after switching back and forth

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, chooses View Source, View Rendered, and View Source again, then taps `Go Back` once
- **THEN** the reader shows `Notes.md` rendered, with no `Go Back`, and neither `Other.md` nor any source
