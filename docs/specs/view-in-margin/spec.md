# View in Margin

## Purpose

`View in Margin`, an action in the system share sheet, which shows a document another app shares, such as Files, Mail, or Messages, in a sheet over that app, so the owner reads it without leaving that app (ADR-0006). The sheet shows the document with the reader the app uses (ADR-0003), so how a page looks follows the rules of its kind of document (documents, markdown, html, reading). This capability says when the action is offered and what the sheet offers. The extension is given only the shared file: unlike the app, it reaches no file next to it and keeps no folder grants. It opens no other app, Margin included; the share sheet offers Margin itself for that (ADR-0006).

## Requirements

### Requirement: VIEW-1.1 (ui) Offered for one document

WHEN the owner shares one file of a kind DOCUMENTS-1.2 opens, the share sheet SHALL offer `View in Margin` among its actions.

#### Scenario: every kind of document

- **WHEN** the owner shares `Notes.md`, `Lychee.markdown`, `Page.html`, `Plain.txt`, `Data.json`, `Config.yaml`, or `Feed.xml` from the document browser
- **THEN** the share sheet offers `View in Margin`

#### Scenario: in Files

- **WHEN** the owner selects `Notes.md` in the Files app and taps Share
- **THEN** the share sheet offers `View in Margin`

### Requirement: VIEW-2.1 (ui) Not offered for other files

IF the owner shares a file of no kind DOCUMENTS-1.2 names, THEN the share sheet SHALL not offer `View in Margin`.

#### Scenario: an image and a TOML file

- **WHEN** the owner shares `photo.png` or `Settings.toml`
- **THEN** the share sheet does not offer `View in Margin`

### Requirement: VIEW-3.1 (manual) Not offered for text or a web address

IF the owner shares something other than a file, such as selected text or a web page, THEN the share sheet SHALL not offer `View in Margin`.

#### Scenario: from Safari

- **WHEN** the owner shares a web page from Safari, then text selected on it
- **THEN** neither share sheet offers `View in Margin`

### Requirement: VIEW-4.1 (ui) Shown as the reader shows it

WHEN the owner chooses `View in Margin`, the extension SHALL show the shared file in a sheet over the app that shared it, titled with the file's name without its extension, as the reader shows that kind of document: a Markdown document rendered as the markdown capability describes, an HTML document as its author wrote it (HTML-1.2), and any other document as its text (DOCUMENTS-6.3), each decoded as DOCUMENTS-8.1–11.1 describe.

#### Scenario: Markdown

- **WHEN** the owner views `Notes.md`, holding `# Lychee Title` and `Some *emphasis* here.`
- **THEN** the sheet is titled `Notes` and shows the heading `Lychee Title` and the words `emphasis here`, with no `#` or `*`

#### Scenario: HTML

- **WHEN** the owner views `Page.html`, whose own `<title>` is `Kumquats` and whose script adds `Pomelo` to the page
- **THEN** the sheet is titled `Page`, not `Kumquats`, and shows `Pomelo`

#### Scenario: plain text

- **WHEN** the owner views `Notes.txt`, holding `<b>bold</b> &amp; **stars**`
- **THEN** the sheet shows exactly those characters

#### Scenario: Big5

- **WHEN** the owner views `筆記.md`, a Big5 file holding `# 天氣` and `今天很好`
- **THEN** the sheet is titled `筆記` and shows `天氣` and `今天很好`

### Requirement: VIEW-5.1 (manual) Light and dark

WHILE the system is in dark mode, the sheet SHALL show a Markdown document and a document shown as its text with light text on a dark background, and an HTML document in its own colors, as READING-4.1 and HTML-3.1 describe.

#### Scenario: from Files in dark mode

- **WHEN** the owner views `Notes.md`, `Notes.txt`, and `Page.html` from Files in dark mode
- **THEN** `Notes.md` and `Notes.txt` are light text on a dark background, and `Page.html` keeps its own colors

### Requirement: VIEW-6.1 (ui) Done

WHEN the owner taps `Done` in the sheet, the extension SHALL close the sheet, and the app that shared the file SHALL show what it showed before, with the file unchanged.

#### Scenario: back in Files

- **WHEN** the owner views `Notes.md` from the Files app and taps `Done`
- **THEN** Files shows the folder with `Notes.md` again, and the folder holds the same files, each with the same contents and modification date

### Requirement: VIEW-7.1 (manual) Find

WHEN the owner chooses Find in the sheet's `More` menu, the sheet SHALL show the system find bar, which finds what the owner types on the page, as READING-5.1 describes.

#### Scenario: three matches

- **WHEN** the shared document holds `Lychee` three times, and the owner chooses Find and types `Lychee`
- **THEN** the find bar shows `1 of 3`

### Requirement: VIEW-8.1 (ui) View Source

WHEN the owner chooses View Source in the sheet's `More` menu for a Markdown or HTML document, the sheet SHALL show the file's text unrendered, and View Rendered SHALL switch back, as READING-6.1 describes.

#### Scenario: Markdown

- **WHEN** the owner views `Notes.md`, holding `# Lychee Title` and `**bold**`, and chooses View Source, then View Rendered
- **THEN** the sheet shows `# Lychee Title` and `**bold**` as typed, then the heading and bold text again

### Requirement: VIEW-9.1 (ui) Contents

WHILE the sheet shows a Markdown document with headings, the sheet SHALL offer `Contents`, which lists the headings and goes to the one tapped, as READING-9.2 and READING-10.2 describe, and SHALL offer no `Contents` for any other page, as READING-11.1 describes.

#### Scenario: going to a heading

- **WHEN** a long shared document has the headings `Lychees` and, far down, `Limes`, and the owner taps `Contents`, then `Limes`
- **THEN** the list shows `Lychees` and `Limes`, closes, and `Limes` sits just below the sheet's toolbar

#### Scenario: a heading inside a closed `<details>`

- **WHEN** a long shared document holds, far down, a closed `<details>` with the heading `## Lemons inside`, and the owner taps `Contents`, then `Lemons inside`
- **THEN** the list closes, the `<details>` is open, and `Lemons inside` sits just below the sheet's toolbar

#### Scenario: plain text

- **WHEN** the owner views `Notes.txt`
- **THEN** the sheet offers no `Contents`

### Requirement: VIEW-10.1 (ui) Nothing that leaves the sheet

The sheet SHALL offer no Share, no `Go Back`, and no folder access, and its `More` menu SHALL offer Find and, for a Markdown or HTML document, View Source or View Rendered.

#### Scenario: a Markdown document

- **WHEN** the owner views `Notes.md` and opens the sheet's `More` menu
- **THEN** it offers Find and View Source, and no Share

#### Scenario: plain text

- **WHEN** the owner views `Notes.txt` and opens the sheet's `More` menu
- **THEN** it offers Find only

### Requirement: VIEW-11.1 (ui) Only the shared file

The extension SHALL load no file but the shared one: no image, stylesheet, script, or frame from a file next to it, and SHALL not offer folder access.

#### Scenario: an image beside a Markdown document

- **WHEN** the owner views `Notes.md`, which shows `![photo](photo.png)`, and `photo.png` lies next to it
- **THEN** the sheet shows the document's text but not the image, and no button offers access

#### Scenario: an image beside an HTML document

- **WHEN** the owner views `Page.html`, which shows `<img src="photo.png" alt="photo">`, and `photo.png` lies next to it
- **THEN** the sheet shows the page's text but not the image, and no button offers access

#### Scenario: a script beside an HTML document

- **WHEN** the owner views `Page.html`, which loads `<script src="extra.js">`, and `extra.js`, next to it, would add `Pomelo` to the page
- **THEN** the sheet shows the page's text but not `Pomelo`, and no button offers access

### Requirement: VIEW-12.2 (ui) Links in the sheet

WHEN the owner taps a link in the sheet, the sheet SHALL scroll to its heading for a link to a heading on the page, as LINKS-4.1 describes, and for any other link, to a file, a folder, the web, or another app, SHALL stay on the page and open nothing (ADR-0006); a long press on a web link SHALL still show iOS's own menu, whose `Open Link` opens the browser.

#### Scenario: a heading on the page

- **WHEN** the owner taps `[Jump to later](#later)`, and `## Later` is far down the page
- **THEN** `Later` sits just below the sheet's toolbar, and there is no `Go Back`

#### Scenario: another document, and a folder

- **WHEN** the owner taps `[Other](Other.md)`, then `[Photos](Photos/)`, a file and a folder next to the document
- **THEN** each time the sheet still shows the document, titled `Notes`, with no `Go Back`

#### Scenario: a web link

- **WHEN** the owner taps `[Web](https://margin.invalid/page)`
- **THEN** the sheet still shows the document, and the browser does not open

### Requirement: VIEW-13.2 (ui) A file gone

IF the share sheet hands over a file that no longer exists, as can happen with one shared in place, THEN the sheet SHALL show a page reading `Margin can’t find “<name>”.`, with `Done`.

#### Scenario: deleted while the share sheet is open

- **WHEN** the owner shares `Notes.md` from the document browser, which hands it over in place, the file is deleted, and the owner then chooses `View in Margin`
- **THEN** the sheet, titled `Notes`, shows `Margin can’t find “Notes.md”.`, and `Done` closes it

### Requirement: VIEW-14.1 (manual) From Mail and Messages

WHEN the owner shares a Markdown, HTML, or text attachment from Mail or Messages on an iPhone, the share sheet SHALL offer `View in Margin`, and the sheet SHALL show the attachment as VIEW-4.1 describes.

#### Scenario: an attachment in Mail

- **WHEN** the owner opens a mail with `Notes.md` attached, shares the attachment, and chooses `View in Margin`
- **THEN** the sheet shows `Notes.md` rendered, and `Done` returns to the mail

#### Scenario: a file in Messages

- **WHEN** the owner shares `Notes.md` received in Messages and chooses `View in Margin`
- **THEN** the sheet shows `Notes.md` rendered, and `Done` returns to the conversation

### Requirement: VIEW-15.1 (manual) Several files at once

WHEN the share sheet offers `View in Margin` for several files shared at once and the owner chooses it, the sheet SHALL show the first of them of a kind DOCUMENTS-1.2 opens, as VIEW-4.1 describes.

#### Scenario: two documents from Files

- **WHEN** the owner selects `Notes.md`, then `Other.md`, in the Files app, taps Share, and the share sheet offers `View in Margin`, which the owner chooses
- **THEN** the sheet shows `Notes.md`, titled `Notes`

### Requirement: VIEW-16.2 (ui) No copies left behind

WHEN the share sheet hands the extension a copy of the file rather than the file in place, as Mail and Messages do, the extension SHALL remove the copy it kept once the owner taps `Done`, SHALL remove at its start any copy an earlier run made more than 24 hours before, as its file dates tell, as after a crash or after its sheet closed another way, such as by a tap beside it on iPad, which leaves its copy until then, and SHALL leave everything else in its storage as it was, a newer copy another run kept included, since another sheet may still show it, as two can at once on iPad.

#### Scenario: the owner taps Done

- **WHEN** an app shares `Mailed.md` as a copy, the owner chooses `View in Margin`, and the sheet shows the file
- **THEN** the extension's storage holds a copy of `Mailed.md` while the sheet shows it, and none once the owner taps `Done`

#### Scenario: a tap beside the sheet on iPad

- **WHEN** on an iPad, where the sheet is a form sheet with room beside it, the sheet shows a copy of `Mailed.md` and the owner taps beside it
- **THEN** the sheet closes, and the copy stays, for a run more than 24 hours later to remove

#### Scenario: an old copy an earlier run left

- **WHEN** the sheet showing a copy of `First.md` ended without closing, as when the app behind it quits, more than 24 hours ago, and then another app shares `Second.md` as a copy and the owner chooses `View in Margin`
- **THEN** once the sheet shows `Second.md`, no copy of `First.md` is left

#### Scenario: a newer copy another run keeps

- **WHEN** the sheet showing a copy of `First.md` ended without closing a moment ago, and the owner views `Second.md`, shared as a copy, and taps `Done`
- **THEN** the copy of `First.md` is still there while the sheet shows `Second.md`, and after `Done` too, and no copy of `Second.md` is left

#### Scenario: everything else stays

- **WHEN** the extension's temporary folder and its caches folder each hold a file the extension did not make, made more than 24 hours before, and the owner views shared copies, both after an old copy was left and on its own, and taps `Done`
- **THEN** both files are still there

### Requirement: VIEW-17.1 (ui) No file handed over

IF the share sheet hands the extension no file, or a copy it can't keep (VIEW-16.2), THEN the sheet SHALL show, with no title, a page with the line `Margin can’t open this file.`, a line with the reason, and a `Try Again` button, looking as LINKS-10.2 describes, with `Done` in the toolbar and Find alone in the `More` menu; the reason is iOS's own description of the file error that kept the app that shared the file from handing it over, its lack of permission included, or the extension from keeping the copy it was handed, except that a failed download reads as in DOCUMENTS-14.1; if iOS names no such error, it is `The app you shared it from didn’t provide it.`

#### Scenario: the file goes while the share sheet is open

- **WHEN** an app shares `Mailed.md` as a copy, and the file is deleted before the owner chooses `View in Margin`, so the app hands over nothing
- **THEN** the sheet reads `Margin can’t open this file.`, then iOS's own `The file “Mailed.md” couldn’t be opened because there is no such file.`, offers `Try Again` and `Done`, and has no title

#### Scenario: an app that may not read the file

- **WHEN** an app shares `Mailed.md` as a copy, has no permission to read it, and so hands over nothing
- **THEN** the reason is iOS's own, `The file “Mailed.md” couldn’t be opened because you don’t have permission to view it.`, not that Margin has no permission

### Requirement: VIEW-18.1 (ui) Asking for the file again

WHEN the owner taps `Try Again` on a page reading `Margin can’t open this file.`, the extension SHALL ask the share sheet for the file again, and the sheet SHALL show the file as VIEW-4.1 describes if it is handed over now, or the page with the reason if not.

#### Scenario: not yet, then handed over

- **WHEN** the owner taps `Try Again` while `Mailed.md` is still gone, then again once it is back
- **THEN** the sheet still reads `Margin can’t open this file.`, then shows `Mailed.md`, titled `Mailed`

### Requirement: VIEW-19.1 (ui) A shared file that can't be read

IF the share sheet hands over a file that exists and can't be read, THEN the sheet, titled with the file's name without its extension, SHALL show the page the app shows for such a document, reading `Margin can’t open “<name>”.` with the reason and a `Try Again` that reads the file again (DOCUMENTS-12.1 to DOCUMENTS-15.1), with `Done`.

#### Scenario: no permission, then readable again

- **WHEN** the owner shares `Notes.md`, which the extension has no permission to read, chooses `View in Margin`, and, once it may be read, taps `Try Again`
- **THEN** the sheet, titled `Notes`, reads `Margin can’t open “Notes.md”.` and `Margin doesn’t have permission to read it. Open it again from the Files app.`, then shows the document

### Requirement: VIEW-20.1 (ui) A closed sheet stops

WHEN the sheet closes, as after `Done` or, on an iPad, after a tap beside it, the extension SHALL end the page it showed at once, loaded or still loading, as the app ends that of a closed document and with the same exception (DOCUMENTS-17.1), and whatever in the extension still waits for the page or for its file: no script of the page runs on, no sound of it plays on, and it loads nothing more; going to the Home Screen doesn't close the sheet, and neither does what only covers it, such as `Contents` or a video in full screen.

#### Scenario: a page that would go on

- **WHEN** the owner views `Page.html`, whose script asks for the owner's location (HTML-8.1), tells a server four times a second that it runs, and never comes to an end once the page is told that it goes, taps the page's `Play`, which plays a sound over and over, and then `Done`, or, on an iPad, beside the sheet
- **THEN** from 2 seconds after the sheet has closed, the server hears nothing more from the page

#### Scenario: still loading, after Try Again

- **WHEN** the share sheet hands over no file at first, the owner taps `Try Again` and gets `Page.html` (VIEW-18.1), whose script tells a server four times a second that it runs, and which never finishes loading, as the server sends a picture on it a byte at a time, and the owner taps `Done`
- **THEN** from 2 seconds after the sheet has closed, the server hears nothing more from the page

#### Scenario: to the Home Screen and back

- **WHEN** the owner goes to the Home Screen while the sheet shows `Page.html`, and comes back
- **THEN** the sheet still shows the page, not loaded anew, and its script goes on

### Requirement: VIEW-21.1 (manual) The sound of a closed sheet, and a video in full screen

WHEN the sheet closes while its page plays a sound, after `Done` or, on an iPad, after a tap beside it, the extension SHALL end the sound at once, with the page and with the same exception (VIEW-20.1); a video of the page that the owner plays in full screen and closes again closes nothing else.

#### Scenario: Done, and a tap beside the sheet

- **WHEN** the owner views `Page.html`, taps its `Play`, which plays a sound over and over, and taps `Done`, and on an iPad does so once more but taps beside the sheet
- **THEN** each time the sound ends as the sheet closes

#### Scenario: a video in full screen

- **WHEN** the owner views `Film.html`, which shows a video from the web and has a text field, types a word into the field, plays the video in full screen, and closes it
- **THEN** the sheet still shows the page, with the word in the field
