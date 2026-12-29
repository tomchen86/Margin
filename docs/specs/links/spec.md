# Links

## Purpose

What tapping a link in a document does: links to the web and to other apps leave Margin through the system, links to documents and files next to them stay in the reader with a way back, links to folders show the folder in the document browser, and links to headings scroll to them. When a page would open the browser or another app by itself, the app asks first. The page shown is the one the commands in the `More` menu act on.

Here and in the other capabilities, the owner taps a link when they open it themselves, by touch, with a keyboard, with VoiceOver or Voice Control, or with `Open Link` in the menu a long press shows, whatever address the link has by then; an address that a script goes to instead, even in answer to that tap, is the script's.

## Requirements

### Requirement: LINKS-1.1 (ui) Links that leave Margin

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

WHEN a page loads a frame from the web that its kind of document lets load, an `https:` frame in a Markdown document (MARKDOWN-9.1) or an `https:` or `http:` frame in an HTML document (HTML-1.2), the reader SHALL load it in the page and SHALL not hand it to the browser.

#### Scenario: an embedded page

- **WHEN** the owner opens a Markdown document holding `<iframe src="https://margin.invalid/embed">`
- **THEN** the reader asks for the frame's address in the page, and the browser does not open

#### Scenario: an HTML document's frames

- **WHEN** the owner opens an HTML document holding frames from `https://margin.invalid/embed` and `http://margin.invalid/embed`
- **THEN** the reader asks for both frames' addresses in the page, and the browser does not open

### Requirement: LINKS-3.1 (ui) Links to documents

WHEN the owner taps a link to a file DOCUMENTS-1.2 opens as Markdown or HTML, the reader SHALL show that file in place of the page, as it shows that kind of document, and name it in the title, and the app SHALL offer a `Go Back` button in the toolbar that returns to the page before, shown only while there is a page to go back to.

#### Scenario: a Markdown file and back

- **WHEN** the owner opens `Notes.md`, which shows no `Go Back`, taps a link to `Other.md`, then taps `Go Back`
- **THEN** the reader shows `Other.md` with the title `Other`, then `Notes.md` again, with no `Go Back`

#### Scenario: an HTML file

- **WHEN** the owner taps a link to `Page.html`, whose own `<title>` is `Kumquats` and whose script adds `Pomelo` to the page, then taps `Go Back`
- **THEN** the reader shows `Page.html` with the title `Page`, not `Kumquats`, and with `Pomelo`, since its script runs as HTML-1.2 says, then the page before, with no `Go Back`

#### Scenario: from an HTML document

- **WHEN** the owner opens `Page.html`, which shows no `Go Back`, taps its `<a href="Other.md">`, then taps `Go Back`
- **THEN** the reader shows `Other.md` with the title `Other`, then `Page.html` again, with no `Go Back`

#### Scenario: after going back within the page

- **WHEN** the owner taps a link to a heading of `Notes.md` in it, taps `Go Back`, and taps a link to `Other.md`
- **THEN** the reader shows `Other.md` with the title `Other`

### Requirement: LINKS-4.1 (ui) Links to headings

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

### Requirement: LINKS-5.2 Links to other files

WHEN the owner taps a link to a file that is neither Markdown nor HTML, the reader SHALL show a file DOCUMENTS-1.2 shows as text (plain text, JSON, YAML, or XML, and the formats built on them), other than an SVG file, and a `.ts` file that holds no MPEG transport stream, such as TypeScript's, though iOS counts it as video, as its text, as DOCUMENTS-6.3 and DOCUMENTS-7.3 show it and decoded as DOCUMENTS-8.1–11.1 describe; an image, PDF, audio, or video file as WebKit shows it, an SVG file included, which is shown as an image although DOCUMENTS-1.2 opens it from the document browser as XML text, and audio included that WebKit plays once it is told a type it knows, as iOS names none for it, such as `.caf`, `.aifc`, and `.m4b`; and any other file, an image of a kind that WebKit can't show and audio or video of which it can play nothing included, as a page reading `Margin can’t show “<name>”.`; each with `Go Back`, and no image, audio, or video as its bytes read as text.

#### Scenario: text files, an image, and an archive

- **WHEN** the owner taps links to `notes.txt`, `data.json`, `photo.png`, and `archive.zip`
- **THEN** the reader shows the text, then the JSON as its text, then the image, then `Margin can’t show “archive.zip”.`

#### Scenario: an SVG file

- **WHEN** the owner taps a link to `diagram.svg`, a drawing
- **THEN** the reader shows the drawing as an image, not its XML

#### Scenario: a PDF, audio, and video

- **WHEN** the owner taps a link to `Leaflet.pdf`, `Birdsong.wav`, or `Clip.mp4`
- **THEN** the reader shows the file as WebKit does, the audio and the video in WebKit's player, not a message, with `Go Back`

#### Scenario: audio that iOS names no type for

- **WHEN** the owner taps a link to `Birdsong.caf`, `Birdsong.aifc`, or `Birdsong.m4b`
- **THEN** WebKit's player shows the file, and plays it once the owner starts it (LINKS-14.1)

#### Scenario: kinds of audio, video, and image that WebKit can't show

- **WHEN** the owner taps a link to `Birdsong.mp2`, `Clip.mpg`, `Clip.ts`, an MPEG transport stream, or `Poster.psd`, none of which WebKit shows on iOS
- **THEN** the reader shows `Margin can’t show “Birdsong.mp2”.`, or the name of the file tapped, neither its bytes as text nor a player with nothing to play

#### Scenario: TypeScript, which iOS takes for video by its name

- **WHEN** the owner taps a link to `index.ts`, or to `Generics.ts`, whose text starts with `G`, the byte that every packet of an MPEG transport stream starts with
- **THEN** the reader shows its text in the system's monospaced font, as it shows a linked `main.js` (DOCUMENTS-6.3)

#### Scenario: a file that holds no film

- **WHEN** the owner taps a link to `Broken.mp4`, which holds a line of text, then taps `Go Back`
- **THEN** the reader shows `Margin can’t show “Broken.mp4”.` in place of WebKit's player, then the document again, with no `Go Back`

#### Scenario: a film put in its place

- **WHEN** `Broken.mp4` is replaced by a film after that, and the owner taps the link again
- **THEN** WebKit's player shows the film

### Requirement: LINKS-6.1 (ui) Missing files

IF the owner taps a link to a file that does not exist, THEN the reader SHALL show a page reading `Margin can’t find “<name>”.`, with `Go Back`.

#### Scenario: a link to nothing

- **WHEN** the owner taps a link to `missing.md`, which does not exist
- **THEN** the reader shows `Margin can’t find “missing.md”.`, and `Go Back` returns to the document

### Requirement: LINKS-7.3 (ui) Files out of reach

WHEN the owner taps a link to a regular file in the document's location that iOS keeps out of the app's reach, as LOCALFILES-2.3 describes them, the app SHALL show an alert over the page, titled `Allow access to “<name>”?`, with the message `Next, choose the “<folder>” folder, so its other files open too. A folder that contains it works as well.`, naming the deepest folder that holds both the page shown, be it the document or one a link led to, and the file, or the file's own folder if that page lies outside the document's location, and with the buttons `Cancel` and `Choose Folder`, which opens the folder picker as LOCALFILES-10.1 describes, and once the owner has chosen a folder that holds the file, the reader SHALL show the file, with `Go Back` to the page before.

#### Scenario: a document in a sibling folder

- **WHEN** `Trips/Notes/Trip.md` links to `../Days/Day 1.md`, iOS keeps it out of reach, and the owner taps the link
- **THEN** an alert asks `Allow access to “Day 1.md”?` and says `Next, choose the “Trips” folder, so its other files open too. A folder that contains it works as well.`, while the reader still shows `Trip.md`, with no `Allow Access` button

#### Scenario: access granted, and back

- **WHEN** the owner then taps `Choose Folder`, chooses `Trips`, reads `Day 1.md`, and taps `Go Back`
- **THEN** the reader shows `Day 1.md` as soon as `Trips` is chosen, and `Trip.md` again after `Go Back`, with no `Go Back` left

#### Scenario: a kind of file the reader doesn't show

- **WHEN** `Trip.md` links to `../Days/archive.zip`, iOS keeps it out of reach, and the owner taps the link, then `Choose Folder`, and chooses `Trips`
- **THEN** the alert asks `Allow access to “archive.zip”?` as for any other file, and once `Trips` is chosen, the reader shows `Margin can’t show “archive.zip”.` (LINKS-5.2)

### Requirement: LINKS-8.2 (ui) Commands act on the page shown

WHILE the reader shows a page the owner reached by a link, the commands in the `More` menu SHALL act on that page, as they act on a document opened from the document browser: Share (READING-7.1) and View Source (READING-6.1) on its file, and Find (READING-5.1) on the text it shows, its source's while the source shows.

#### Scenario: after following a link

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, then chooses Share, then View Source
- **THEN** the share sheet names `Other` and its size, and the source is `Other.md`'s

#### Scenario: Find after following a link

- **WHEN** `Notes.md` holds `Mango` three times and `Other.md` holds `Mango **orchard**` once, and the owner follows a link from `Notes.md` to `Other.md`, then chooses Find and types `Mango`, or chooses View Source, then Find, and types `**orchard**`
- **THEN** the find bar shows `1 of 1` each time

### Requirement: LINKS-9.1 (manual) Swiping back

WHILE the reader shows a page the owner reached by a link, a swipe from the left edge of the page SHALL go back to the page before, as `Go Back` does.

#### Scenario: on a phone

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, then swipes from the left edge
- **THEN** the reader shows `Notes.md` again, not the document browser

### Requirement: LINKS-10.2 Messages read like the reader's own pages

The reader SHALL show the pages reading `Margin can’t show “<name>”.`, `Margin can’t find “<name>”.`, and `Margin can’t open “<name>”.`, the last with its reason and its `Try Again` button (DOCUMENTS-12.1), in the system font, with their text, the button's label included, at the system's body size for the owner's text size, light in light mode and dark in dark mode, as READING-1.1, READING-2.1, and READING-4.1 describe for Markdown documents.

#### Scenario: in dark mode

- **WHEN** the owner follows a link to `missing.md` in dark mode, at the default text size
- **THEN** `Margin can’t find “missing.md”.` is light text on a dark background, in the system font, at the system's body size, 17 points

#### Scenario: in light mode, and a file it can't show

- **WHEN** the owner follows a link to `missing.md`, or to `archive.zip`, in light mode and in dark mode
- **THEN** `Margin can’t find “missing.md”.` and `Margin can’t show “archive.zip”.` are dark text on a light background in light mode and light text on a dark background in dark mode, in the system font, at the system's body size

#### Scenario: the largest text size

- **WHEN** the owner follows a link to `x.md`, which does not exist, with the phone turned sideways, at the default and at the largest text size
- **THEN** the line reading `Margin can’t find “x.md”.`, one line at either size, is more than 2.5 times as tall at the largest size, as the body size grows from 17 to 53 points

#### Scenario: a document it can't open

- **WHEN** the reader shows the page reading `Margin can’t open “Locked.md”.` in light mode, in dark mode, and at the largest text size
- **THEN** both that line and the reason below it look as the other messages do, and the label of `Try Again` is in the same font and as large as they are

### Requirement: LINKS-11.2 (ui) Nothing to share on a message

WHILE the reader shows a page reading `Margin can’t show “<name>”.`, `Margin can’t find “<name>”.`, or `Margin can’t open “<name>”.`, the `More` menu SHALL offer no Share, no View Source, and no View Rendered, since the page shows no file, and SHALL still offer Find (READING-5.1).

#### Scenario: a missing file

- **WHEN** the owner follows a link to `missing.md` and opens the `More` menu
- **THEN** it offers Find, and neither Share nor View Source

#### Scenario: a file it can't show

- **WHEN** the owner follows a link to `archive.zip` and opens the `More` menu
- **THEN** it offers Find, and neither Share nor View Source

#### Scenario: a document it can't open

- **WHEN** the owner chooses View Source, the reader shows the page reading `Margin can’t open “Notes.md”.`, and the owner opens the `More` menu
- **THEN** it offers Find, and no Share, View Source, or View Rendered

#### Scenario: a document whose file is a message by now

- **WHEN** `Notes.md`, which has a heading, links to `Other.md`, which links back to `Notes.md`, the app loses its permission to read `Notes.md` once the owner has followed the first link, and the owner follows the second, then taps `Go Back` twice
- **THEN** the page reading `Margin can’t open “Notes.md”.` offers Find alone, and the first page, which still shows the text of `Notes.md`, offers Share, View Source, and `Contents` (READING-9.2) as before

### Requirement: LINKS-12.1 (ui) One name in the navigation bar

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

WHILE the reader shows an audio or video file (LINKS-5.2), the reader SHALL show WebKit's player in the page, not in full screen, and SHALL not play the file until the owner starts it; the navigation bar, `Go Back` included, stays in reach, and the owner can still choose full screen from the player's controls; a document's own `<video>` and `<audio>`, in an HTML document (HTML-1.2) or in a Markdown document's HTML, keep their attributes and play as WebKit plays them.

#### Scenario: audio and video on a phone

- **WHEN** on an iPhone the owner taps a link to `Birdsong.wav` and waits longer than it lasts, goes back, taps a link to `Clip.mp4` and waits longer than it lasts, then taps the video, goes back, and taps a link to `Film.mov`, a QuickTime film, and waits longer than it lasts
- **THEN** none plays by itself; each video shows in the page below the navigation bar, and `Clip.mp4` plays there after the tap; `Go Back` can be tapped throughout, and goes back to the document

#### Scenario: a document's own audio and video

- **WHEN** an HTML document, and a Markdown document in its HTML, hold `<video src="Clip.mp4" autoplay muted>` and `<audio src="Birdsong.wav" autoplay>`
- **THEN** in each, both keep `autoplay`, and the video gets no `playsinline`

### Requirement: LINKS-15.1 Linked files that can't be read

IF the owner taps a link to a file that exists, is of a kind the reader shows, any image, audio, or video included, and can't be read although no folder is left to ask for, as in a granted folder or in Margin's own folder, THEN the reader SHALL show the page an opened document gets, reading `Margin can’t open “<name>”.` with the reason and `Try Again` (DOCUMENTS-12.1 to DOCUMENTS-15.1), with `Go Back`, and the app SHALL not ask for folder access; a symbolic link that leads nowhere or in a circle counts as missing here (LOCALFILES-8.1), and a file of a kind the reader doesn't show gets `Margin can’t show “<name>”.` all the same, both with no reason and no `Try Again`.

#### Scenario: no permission, in a granted folder

- **WHEN** the owner has granted `Trips` and follows a link to `Day 1.md` in it, which the app has no permission to read
- **THEN** the reader shows `Margin can’t open “Day 1.md”.`, `Margin doesn’t have permission to read it. Open it again from the Files app.`, and `Try Again`

#### Scenario: readable again

- **WHEN** the app may read `Day 1.md` again, and the owner taps `Try Again`, then `Go Back`
- **THEN** the reader shows `Day 1.md`, with `Contents` for its headings, then the document the link is in, with no `Go Back` left

#### Scenario: a text file, readable again

- **WHEN** the same happens with a link to `Packing.txt` in `Trips`
- **THEN** `Try Again` shows the text of `Packing.txt`

#### Scenario: every kind of file, in Margin's own folder

- **WHEN** a document in Margin's own folder links to `Locked.md`, `Locked.html`, `Locked.txt`, `Locked.png`, `Locked.psd`, and `Locked.zip` beside it, none of which the app has permission to read
- **THEN** each of the first five links leads to `Margin can’t open “<name>”.`, the last to `Margin can’t show “Locked.zip”.`, and the app asks for no folder

### Requirement: LINKS-16.1 (ui) Access not granted

IF the owner taps `Cancel` in a link's alert (LINKS-7.3), closes the folder picker without choosing a folder, or chooses a folder that does not hold the file, which stays granted all the same (LOCALFILES-3.1), THEN the reader SHALL stay on the page, with no `Go Back` added and no `Allow Access` button for the link's file, and the app SHALL show the alert again the next time the owner taps the link, and not before.

#### Scenario: Cancel, then a folder picker closed

- **WHEN** the owner taps the link to `Day 1.md`, then `Cancel`; taps the link again, then `Choose Folder`, then swipes the folder picker down without choosing a folder; and taps the link once more
- **THEN** both times the reader still shows `Trip.md`, with no `Allow Access` button, and each tap on the link shows the alert

#### Scenario: a folder without the file

- **WHEN** `Trip.md` shows `images/photo.png`, out of reach too, the alert names `Trips`, and the owner taps `Choose Folder` and chooses `Notes`, inside `Trips`, which holds `Trip.md` and the photo but not `Day 1.md`
- **THEN** the reader still shows `Trip.md`, now with the photo and no `Allow Access` button, and a tap on the link shows the alert again, naming `Trips`

### Requirement: LINKS-17.1 (ui) A link's file and the page's own

WHILE a page shows the `Allow Access` button for files it loads by itself (LOCALFILES-2.3), a link's alert (LINKS-7.3) SHALL leave the button where it is, each of the two alerts SHALL name a folder for its own files alone, and a folder the owner chooses from either SHALL serve both, though one chosen from the button's alert opens no link, not even one whose alert the owner cancelled before.

#### Scenario: Cancel on a link

- **WHEN** `Trips/Notes/Trip.md` shows `images/photo.png` and links to `../Days/Day 1.md`, iOS keeps both out of reach, and the owner taps the link, then `Cancel`, then `Allow Access`
- **THEN** the link's alert names the folder `Trips`, the button is there before and after it, and the button's alert names `Notes`

#### Scenario: one folder for both

- **WHEN** the owner taps the link, chooses `Trips`, which holds the photo too, reads `Day 1.md`, and taps `Go Back`
- **THEN** `Trip.md` shows the photo, with no `Allow Access` button

#### Scenario: Cancel on a link, then a folder for both from the button

- **WHEN** the owner taps the link, then `Cancel`, then `Allow Access` and `Choose Folder`, and chooses `Trips`
- **THEN** the reader still shows `Trip.md`, now with the photo, with no `Go Back` and no `Allow Access` button, and a tap on the link shows `Day 1.md` with no alert

### Requirement: LINKS-18.1 (ui) Going back from the source

WHILE the reader shows the source (READING-6.1) of a page the owner reached by a link, `Go Back` (LINKS-3.1) SHALL return to the page before that page, rendered, as it does from the rendered page: switching between the rendered page and its source adds no page to go back to.

#### Scenario: after switching back and forth

- **WHEN** the owner follows a link from `Notes.md` to `Other.md`, chooses View Source, View Rendered, and View Source again, then taps `Go Back` once
- **THEN** the reader shows `Notes.md` rendered, with no `Go Back`, and neither `Other.md` nor any source

### Requirement: LINKS-19.1 (ui) Asking before a page opens another app

IF a page would go to an address that leaves Margin (LINKS-1.1) without the owner tapping a link to it, as when its script, or the script of a frame in it, clicks a link or sets the page's location, by itself or for a button the owner taps, or when its `<meta http-equiv="refresh">` sends it there, THEN the app SHALL stay on the page and ask in an alert titled `Open in another app?` that reads `This page wants to open “<address>”.`, with the buttons `Cancel` and `Open`, and SHALL hand the whole address to the system only when the owner taps `Open`; the alert SHALL give the address percent-encoded, as WebKit does, without the user name and password an address can carry between its `//` and the site, and, if it is still longer than 300 characters, cut after 300 and ending in `…`, which leaves the site whole; the sheet `View in Margin` shows SHALL open nothing and not ask, as for a link (VIEW-12.2).

#### Scenario: as the page loads

- **WHEN** the owner opens an HTML document whose script clicks its link to `https://margin.invalid/click`, one whose script sets `location` to `https://margin.invalid/location`, one with `<meta http-equiv="refresh" content="0; url=https://margin.invalid/refresh">`, and one holding a frame whose script sets `top.location` to `https://margin.invalid/frame`
- **THEN** each time the alert `Open in another app?` names that address, no browser opens, and after `Cancel` the reader still shows the document

#### Scenario: Open

- **WHEN** an HTML document's script sets `location` to `sms:5551234` as the page loads, and the owner taps `Open` in the alert, which reads `This page wants to open “sms:5551234”.`
- **THEN** Messages opens, not before, and back in Margin the reader still shows the document

#### Scenario: a button on the page, and a link its script takes over

- **WHEN** the owner taps an HTML document's `<button>` whose script clicks a link to `https://margin.invalid/clicked`, one whose script sets `location` to `https://margin.invalid/gone`, and a link to `https://margin.invalid/shown` whose script stops the tap and sets `location` to `https://margin.invalid/instead`
- **THEN** each time the alert asks first, about the address the script goes to: only a link tells the owner where a tap leads

#### Scenario: an address that hides where it leads

- **WHEN** an HTML document's script sets `location` to `https://apple.com:login@margin.invalid/café?` followed by 400 times `x`, and another's to `mailto:kiwi@margin.invalid`
- **THEN** the first alert reads `This page wants to open “https://margin.invalid/caf%C3%A9?xxx…”.`, with 300 characters of the address before the `…`, and the second `This page wants to open “mailto:kiwi@margin.invalid”.`

#### Scenario: a tapped link

- **WHEN** the owner taps a link to `https://margin.invalid/page` in an HTML document
- **THEN** the browser opens at once, with no alert (LINKS-1.1)

#### Scenario: in View in Margin

- **WHEN** the owner views `Page.html` with `View in Margin`, and its script sets `location` to `sms:5551234` as the page loads
- **THEN** the sheet shows the page and no alert, and Messages does not open

### Requirement: LINKS-20.1 (ui) One question, and no more after Cancel

WHILE an alert of the app's (LINKS-19.1, LINKS-7.3, LOCALFILES-10.1), the folder picker, the share sheet, or the table of contents shows, the app SHALL drop every other address leaving Margin (LINKS-1.1) that a page goes to without the owner's tap, and once the owner taps `Cancel` in the alert of LINKS-19.1, the app SHALL neither open nor ask about any more of them until a page the owner asked for takes the place of the one shown: one opened from the document browser, by tapping a link to a file, or with the app's `Go Back`; a page that loads itself again, or goes to another file by itself, by a script, a refresh, or the page history, is not one the owner asked for, and neither is the page a swipe goes back to (LINKS-9.1), so no page can hold the owner in alerts.

#### Scenario: several at once

- **WHEN** an HTML document's script sets `location` to `sms:5551111` as the page loads, and within the next second sets it to `https://margin.invalid/second` and clicks a link to `https://margin.invalid/third`, and the owner taps `Open` 3 seconds later
- **THEN** the one alert names `sms:5551111`, Messages opens, and back in Margin no alert asks about the other two, and no browser opens

#### Scenario: again and again

- **WHEN** an HTML document's script clicks a link to `https://margin.invalid/again` every second, but not in the 2 seconds after a tap on the page, and the owner taps `Open` in the alert, comes back to Margin, and taps `Cancel` when the alert asks again
- **THEN** no alert shows after that and no browser opens, while a link the owner taps still opens the browser at once; and once the owner follows a link to `Second.html`, whose script clicks a link to `https://margin.invalid/second` as it loads, the alert asks about that, and after its `Cancel` and `Go Back`, about `https://margin.invalid/again` once more

#### Scenario: a page that loads itself again

- **WHEN** an HTML document's script clicks a link to `https://margin.invalid/loop` each time the page shows, and 2 seconds later the page loads itself again, or goes by its script's `location` to a second page, whose script clicks a link to `https://margin.invalid/back` and comes back by `history.back()`, or goes by a script's click on a link to a page that comes back by a `<meta>` refresh, and the owner taps `Cancel` in the alert
- **THEN** no alert shows again, on either page, although they show again and again

#### Scenario: beside the alert of a link

- **WHEN** the owner taps `Cancel` in the alert about `https://margin.invalid/again`, which `Trips/Notes/Page.html`'s script clicks a link to every second, but not in the 2 seconds after a tap on the page, then taps the page's link to `../Days/Day 1.md`, which iOS keeps out of reach, and then `Cancel` in the alert that asks for the folder (LINKS-7.3)
- **THEN** that alert shows alone, and no alert asks about `https://margin.invalid/again` while it shows or after it

#### Scenario: under the alert of a link, and under the folder picker

- **WHEN** the owner taps `Page.html`'s link to `../Days/Day 1.md`, out of reach, and the page's script clicks a link to `https://margin.invalid/late` 4 seconds later, while the alert that asks for the folder shows, or 20 seconds later, while the folder picker its `Choose Folder` opened shows
- **THEN** no browser opens, the alert or the folder picker stays alone, and once the owner has closed it, no alert asks about `https://margin.invalid/late`

#### Scenario: under the share sheet

- **WHEN** the owner taps an HTML document's `<button>` whose script clicks a link to `https://margin.invalid/late` 20 seconds later, then chooses `Share` in the `More` menu, and the share sheet shows by then
- **THEN** no browser opens, no alert shows, and once the owner has closed the share sheet, no alert asks about `https://margin.invalid/late`

### Requirement: LINKS-21.1 (ui) Links that ask for a new window

WHEN the owner taps a link that asks for a new window, such as one with `target="_blank"`, the app SHALL follow it as it follows the same link without it: to a file in place of the page, with `Go Back` (LINKS-3.1), after the alert that asks for a folder if iOS keeps the file out of reach (LINKS-7.3); to a folder in the document browser (LINKS-23.1); to a heading on the page by scrolling to it (LINKS-4.1); and to the web or another app through the system, at once (LINKS-1.1).

#### Scenario: another document

- **WHEN** the owner taps `<a href="Other.md" target="_blank">` in `Page.html`, then taps `Go Back`
- **THEN** the reader shows `Other.md` with the title `Other`, then `Page.html` again, with no `Go Back`

#### Scenario: a heading on the page

- **WHEN** the owner taps `<a href="#later" target="_blank">` near the top of a long HTML document whose `<h2 id="later">` is far down
- **THEN** `Later` sits just below the toolbar

#### Scenario: the web

- **WHEN** the owner taps `<a href="https://margin.invalid/page" target="_blank">` in `Page.html`
- **THEN** the default browser opens at once, and back in Margin the reader still shows the page

#### Scenario: a file and a folder out of reach

- **WHEN** `Trips/Notes/Page.html` holds `<a href="../Days/Day 1.md" target="_blank">` and `<a href="../Days/" target="_blank">`, iOS keeps both out of reach, and the owner taps the first, then `Cancel`, then the second
- **THEN** the alert asks `Allow access to “Day 1.md”?`, with no `Allow Access` button, and then the document browser shows `Trips` with `Days` in it

### Requirement: LINKS-22.1 (ui) What a page can't open

WHEN a page's script opens a new window (`window.open`) or, other than in answer to a tap, clicks a link that asks for one, when a page sends a form to an address that leaves Margin, for the owner or by its script, when a page goes to an address only the page itself can use, which no app can take, such as the `blob:` or `data:` address of a file it made, or when a frame in a page goes to another app's address without the owner tapping a link to it, the app SHALL stay on the page, open nothing, and not ask, and SHALL still ask about the next address the page goes to that LINKS-19.1 covers, unless LINKS-20.1 keeps it from asking.

#### Scenario: two buttons, and a script's click on a link that asks for a window

- **WHEN** an HTML document's script clicks its `<a href="https://margin.invalid/blank" target="_blank">` as the page loads, and the owner then taps its `<button>` whose script calls `window.open("https://margin.invalid/window")`, then the button of a `<form action="https://margin.invalid/form">`
- **THEN** each time no browser opens, no alert shows, and the reader still shows the document

#### Scenario: a file the page made

- **WHEN** the owner taps an HTML document's `Download` and `Export`, whose scripts click `<a download="list.txt">` with a `blob:` address and with `data:text/plain,Persimmon`, then its `Preview`, whose script sets `location` to a `blob:` address, then its `Subscribe`, whose script sets `location` to `https://margin.invalid/subscribe`
- **THEN** the first three open nothing, no alert shows, and the reader still shows the document; the last brings up the alert about `https://margin.invalid/subscribe`

#### Scenario: a frame that goes to an app

- **WHEN** an HTML document holds `<iframe src="sms:5551234">` and a frame whose script sets its own `location` to `sms:5555678`, and the owner then taps the document's `Subscribe`
- **THEN** Messages does not open and no alert names either address; the alert asks about `https://margin.invalid/subscribe`

### Requirement: LINKS-23.1 (ui) Links to folders

WHEN the owner taps a link to a folder, the app SHALL close the document and show the folder in the document browser, in the folder that holds it, where a tap opens it, and SHALL ask for no folder access; here and in LINKS-24.1, a link leads to a folder if the app can see one at its address or, where iOS keeps the app from looking, if the address ends in `/` or is that of a folder the document lies in; any other folder out of reach can't be told from a file, so the app SHALL ask for access to it as to a file (LINKS-7.3) and, once the owner has chosen a folder that holds it, show it in the document browser in the same way; and a package, a folder iOS shows as one file, such as `Report.pages`, counts as a file (LINKS-5.2).

#### Scenario: a folder beside the document's own

- **WHEN** `Trips/Notes/Trip.md` links to `../Days`, a folder that holds `Day 1.md`, and the owner taps the link, then `Days`, then `Day 1`
- **THEN** the document browser shows `Trips`, with `Days` and `Notes` in it, then `Days`, and the reader shows `Day 1.md`

#### Scenario: a folder beside the document, and the document's own

- **WHEN** the owner taps a link to `Photos`, beside `Trip.md`, or to `./`
- **THEN** the document browser shows `Notes`, with `Photos` and `Trip` in it, or `Trips`, with `Notes` in it

#### Scenario: a folder out of the app's reach

- **WHEN** iOS keeps `../Days/` out of the app's reach, and the owner taps the link
- **THEN** the app asks for no folder access, and the document browser shows `Trips` with `Days` in it

#### Scenario: a folder out of reach that looks like a file

- **WHEN** iOS keeps `../Days` out of the app's reach, and the owner taps the link, then `Choose Folder`, and chooses `Trips`
- **THEN** an alert asks `Allow access to “Days”?` as for a file, naming `Trips`, and once `Trips` is chosen, the document closes and the document browser shows `Trips` with `Days` in it

#### Scenario: a folder the document lies in

- **WHEN** iOS keeps `Trips` and the folders above it out of the app's reach, and the owner taps `Trips/Notes/Trip.md`'s link to `../../Trips`, or one to the top folder of the document's location (LOCALFILES-2.3), which lies in no folder the owner could choose, whether or not its address ends in `/`
- **THEN** the app asks for no folder access either time; for `Trips` the document browser shows the folder that holds it, with `Trips` in it, and for the top folder it shows what iOS shows for it, or the reader shows the page of LINKS-24.1

#### Scenario: a package

- **WHEN** the owner taps a link to `Report.pages`, a folder on disk that iOS shows as one file
- **THEN** the document stays open, and the reader shows `Margin can’t show “Report.pages”.` (LINKS-5.2)

### Requirement: LINKS-24.1 (ui) Folders the document browser doesn't show

IF iOS can't show a folder in the document browser, or a page goes to one without the owner tapping a link to it, as when a script sets the page's location or clicks the link, THEN the app SHALL keep the document open and ask for no folder access, and the reader SHALL show a page reading `Margin can’t show “<folder>”.`, with `Go Back`, wherever the folder is, although LOCALFILES-8.1 answers everything else that is neither a regular file nor a package (LINKS-23.1) as if it did not exist.

#### Scenario: a folder of the system's

- **WHEN** the owner taps a link to `/System/Library/CoreServices`, a folder the document browser can't show, then `Go Back`
- **THEN** the reader shows `Margin can’t show “CoreServices”.`, then the document again

#### Scenario: a script

- **WHEN** the owner taps an HTML document's `<button>` whose script sets `location` to `Photos/`, a folder beside the document, then `Go Back`, then one whose script clicks a link to `Photos/`, once with the folder in the app's reach and once with iOS keeping it out of reach
- **THEN** each time the document stays open, the app asks for no folder access, and the reader shows `Margin can’t show “Photos”.`, with `Go Back`

### Requirement: LINKS-25.1 (manual) Opening a link without touch

WHEN the owner opens a link with the Return key of a hardware keyboard, with VoiceOver, with Voice Control, or with `Open Link` in the menu a long press shows for a link to the web, the app SHALL do what it does for a tap (LINKS-1.1, LINKS-3.1, LINKS-7.3, LINKS-23.1), with no alert of LINKS-19.1, except that a way iOS reports to the app as it reports a script's click SHALL be treated as a script's, which is the safe side.

#### Scenario: on a device with iOS 27

- **WHEN** `Trips/Notes/Page.html`, on a device with iOS 27, holds a link to `https://margin.invalid/page` and one to `../Days/`, and the owner opens each by touch, with Return, with VoiceOver, and with Voice Control, and the first with `Open Link` too
- **THEN** each time the browser opens at once, or the document browser shows `Trips` with `Days` in it; only for a way that iOS reports as a script's does the alert of LINKS-19.1 ask about the first, and the reader show `Margin can’t show “Days”.` for the second

#### Scenario: a script's click on a device with iOS 27

- **WHEN** the same page's script clicks a link to `https://margin.invalid/click` as the page loads
- **THEN** no browser opens, and the alert of LINKS-19.1 asks

### Requirement: LINKS-26.1 (manual) Folders out of reach on a device

WHEN the owner, on a device, taps a link to a folder that Margin has no access to, the app SHALL show the folder in the document browser as LINKS-23.1 describes, asking for access first only where LINKS-23.1 does, or, if iOS doesn't show it, the page of LINKS-24.1.

#### Scenario: in On My iPhone and in iCloud Drive

- **WHEN** `Trips/Notes/Trip.md`, in On My iPhone and again in iCloud Drive, links to `../Days/` and to `../Days`, no folder has been granted, and the owner taps each link, choosing `Trips` when asked
- **THEN** for `../Days/` the app asks for nothing, and for `../Days` it asks `Allow access to “Days”?` first; each time the document browser then shows `Trips` with `Days` in it
