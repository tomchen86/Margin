# Local files

## Purpose

How a page loads the files next to its document, such as images, through `margin://file/` (ADR-0004), which files it may load at all, and how the reader asks for access to a folder when iOS keeps a file out of reach. A page's document is the one the owner opened, also after following links (LINKS-3.1), and its folder is the folder that holds it, with that folder's subfolders; for a document that is itself a symbolic link, the folder that holds the link, not the one that holds its target. Margin's own folder, the app's Documents folder that Files shows as On My iPhone › Margin, holds only the owner's files, so the reader serves it as it serves a granted folder. Whether a file is in a folder is decided by where both really are: their paths with percent-escapes decoded, `.` and `..` resolved, and symbolic links followed, so that two spellings of one place, such as `/var` and `/private/var` on a device, count as the same place. What a page tries to load at all is its own kind's rule: a Markdown page loads none of the document's scripts or frames (MARKDOWN-8.1), and an HTML page loads what its author wrote (HTML-1.2). Opening a document grants access to that one file; a folder the owner grants covers every file in it and its subfolders, for every document, until Margin is deleted.

## Requirements

### Requirement: LOCALFILES-1.2 Images next to the document load

WHEN a page shows an image that the app can read and that, where it really is, is in its document's folder, in a granted folder, or in Margin's own folder, the reader SHALL load it.

#### Scenario: beside and below the document

- **WHEN** a Markdown document shows `images/photo.png` and `diagram.svg`
- **THEN** the reader shows both images

#### Scenario: above the document, in Margin's own folder

- **WHEN** `Notes/Trip.md` in Margin's own folder shows `../assets/logo.png`, also in Margin's own folder
- **THEN** the reader shows the image, with no offer

#### Scenario: a document opened through a symbolic link to its folder

- **WHEN** the owner opens `Link/Trip.md`, where `Link` is a symbolic link to the folder that holds `Trip.md`, and the document shows `photo.png` beside it and `../secret.png`
- **THEN** the reader shows `photo.png`, which really is in the document's folder, and not `secret.png`

#### Scenario: a document opened through a symbolic link into Margin's own folder

- **WHEN** the owner opens `Alias/Notes/Trip.md`, where `Alias` is a symbolic link to a folder in Margin's own folder, and the document shows `photo.png` beside it, `../assets/logo.png` in that folder, and `../../outside.png`, which is outside every folder the reader serves
- **THEN** the reader shows `photo.png` and `logo.png`, since where they really are is in the document's folder and in Margin's own folder, and does not show `outside.png`

#### Scenario: names with spaces and other scripts

- **WHEN** a Markdown document shows `<images/my photo.png>` and `圖片/相片.png`, the second written percent-encoded
- **THEN** the reader shows both images

#### Scenario: a query after the name

- **WHEN** a Markdown document shows `images/photo.png?raw=true`
- **THEN** the reader shows `images/photo.png`

### Requirement: LOCALFILES-2.3 Offer access to the folder

WHEN a page tries to load, other than through a link the owner taps (LINKS-7.3), a regular file that iOS keeps out of the app's reach and that lies in the document's location, the top folder the system folder picker shows for the place the document is in, such as On My iPhone, iCloud Drive, or a provider's folder (for a document in another app's folder, LOCALFILES-15.1), a symbolic link, be it the file or a folder on the way to it, counting as the place it leads to, as far as iOS lets the app follow it, and otherwise as its own place, the app SHALL show a button at the bottom of the page that reads `Allow Access` and names no folder, and SHALL show no alert until the owner taps it.

#### Scenario: an image beside the document

- **WHEN** `Notes/Trip.md` shows `images/photo.png`, and iOS keeps `images/photo.png` out of reach
- **THEN** the page shows without the image, with the button `Allow Access` at the bottom and no alert

#### Scenario: a script that clicks a link

- **WHEN** a script in `Trips/Notes/Page.html` clicks the page's link to `../Days/Day 1.md`, which iOS keeps out of reach, with no tap by the owner
- **THEN** the reader still shows `Page.html`, with the button `Allow Access` and no alert, and the button's alert (LOCALFILES-10.1) names `Trips`

#### Scenario: a form's button

- **WHEN** the owner taps the button of a form in `Trips/Notes/Page.html` that leads to `../Days/Day 1.md`, which iOS keeps out of reach
- **THEN** the reader still shows `Page.html`, with the button `Allow Access` and no alert, and the button's alert (LOCALFILES-10.1) names `Trips`

#### Scenario: a symbolic link to a file in the location

- **WHEN** `Notes/Page.md` shows `photo.png`, a symbolic link beside it to `images/photo.png`, which iOS keeps out of reach
- **THEN** the page shows the button `Allow Access`, and its alert (LOCALFILES-10.1) names `Notes`, also when the owner opened the page through a symbolic link to `Notes`

#### Scenario: a symbolic link to another folder in the location

- **WHEN** `Trips/Notes/Page.md` shows `photo.png`, a symbolic link beside it to `../Shared/photo.png`, in the same location, and iOS keeps that file out of reach, whether or not it lets the app see that it exists
- **THEN** the button's alert (LOCALFILES-10.1) names `Trips`, which holds both the document and the place the link leads to, and names `Trips` again if the owner chooses `Notes` instead

#### Scenario: a symbolic link the app can't follow yet

- **WHEN** `Notes/Page.md` shows `private/photo.png`, a symbolic link to a file outside the document's location, and iOS keeps the app from seeing where the link leads
- **THEN** the button's alert names `Notes`, for the link's own place; once the owner has chosen `Notes` and the app can follow the link, the image is missing and the button is gone

### Requirement: LOCALFILES-3.1 (ui) Granted folders

WHEN the owner chooses a folder in the folder picker, the reader SHALL reload the page, and the app SHALL keep the grant for that folder and its subfolders across launches.

#### Scenario: grant, reload, relaunch

- **WHEN** the owner taps `Allow Access`, then `Choose Folder`, and chooses `Notes`
- **THEN** the page shows the image and no longer offers access; after Margin is closed and opened again, `Trip.md` shows the image without an offer

#### Scenario: a missing image in the granted folder

- **WHEN** `Trip.md` also shows `images/missing.png`, which does not exist, and the owner has granted `Notes`
- **THEN** the image is missing, and the reader does not offer access again

#### Scenario: another document in the granted folder

- **WHEN** the owner has granted `Notes` and opens `Notes/Days/Day 1.md`, which shows `../images/photo.png`
- **THEN** the reader shows the image without an offer

### Requirement: LOCALFILES-4.1 (ui) No offer without a blocked file

WHILE nothing a page tries to load is out of the app's reach, the app SHALL not offer folder access.

#### Scenario: images the app can read

- **WHEN** the owner opens a document whose images the app can read
- **THEN** the reader shows the images, and no button offers access

#### Scenario: a document that references nothing

- **WHEN** the owner opens a document that shows no image
- **THEN** no button offers access

### Requirement: LOCALFILES-5.1 Only the owner's folders

IF a page asks for a file that the app can read but that, where it really is, with its path decoded and standardized and its symbolic links followed, is in none of its document's folder, a granted folder, and Margin's own folder, each compared the same way, THEN the reader SHALL answer as if the file did not exist, so that no page reads Margin's private files, such as its bundle, other than the reader's own files, and the rest of its container, or the system's.

#### Scenario: a folder swapped for a link while the reader reads

- **WHEN** a folder on the way to `images/photo.png`, beside the document, is swapped for a symbolic link to a folder outside the document's folder after the reader has checked where `photo.png` really is and before it reads it
- **THEN** the reader reads the file it checked, or none: never a file outside the folders it serves

#### Scenario: an HTML document's script

- **WHEN** `Notes/Page.html`'s script fetches `data.json` beside it, a file in Margin's own folder, `../secret.txt` above its folder, also spelled `..%2Fsecret.txt`, `..%2fsecret.txt`, and `%2E%2E%2Fsecret.txt`, Margin's `Info.plist`, a file in Margin's caches, and a file of the system's, all of which the app can read
- **THEN** only `data.json` and the file in Margin's own folder load, and the reader offers no folder access

#### Scenario: a symbolic link

- **WHEN** the document's folder holds a symbolic link to `../secret.txt`, and the document's script fetches the link
- **THEN** it does not load

#### Scenario: a Markdown image and link

- **WHEN** `Notes/Trip.md` shows `../secret.png`, also spelled `..%2Fsecret.png`, and links to `../Secret.md`, all of which the app can read and none of which is in Margin's own folder, and the owner follows the link
- **THEN** neither image shows, the link leads to a page reading `Margin can’t find “Secret.md”.` (LINKS-6.1), and the reader offers no folder access

#### Scenario: a link above the document, in Margin's own folder

- **WHEN** `Notes/Trip.md` in Margin's own folder links to `../Days/Day 1.md`, also in Margin's own folder, and the owner follows the link
- **THEN** the reader shows `Day 1.md` (LINKS-3.1), not a page reading `Margin can’t find “Day 1.md”.`

#### Scenario: a document that is a symbolic link

- **WHEN** the owner opens `Notes/Link.md`, a symbolic link to `Other/Real.md`, which shows `a.png` and `../Other/b.png`, and `a.png` is beside the link and `b.png` beside its target
- **THEN** the reader shows `a.png`, in the link's folder, and not `b.png`, which is outside it

### Requirement: LOCALFILES-6.1 A grant follows its folder

WHEN a granted folder's saved bookmark resolves as stale, as after the folder is moved or renamed, the app SHALL save a fresh bookmark for the folder where it now is, in place of the stale one, so that the grant keeps working.

#### Scenario: renamed, then replaced

- **WHEN** the owner granted `Notes`, `Notes` was renamed `Notes 2` and Margin opened again, and later `Notes 2` was replaced by a copy of itself, as a sync service can do
- **THEN** once Margin opens again, the grant still covers `Notes 2` and its files

### Requirement: LOCALFILES-7.1 One grant per folder

WHEN the owner grants a folder that is already granted, the app SHALL keep the one bookmark it saved for that folder and save no other, comparing the folders where they really are, with their paths standardized and symbolic links followed.

#### Scenario: twice, and by another path

- **WHEN** the owner grants `Notes`, grants `Notes` again, grants it as `Notes/../Notes` and through a symbolic link to it, and grants it once more after Margin opens again
- **THEN** the app keeps one bookmark, for `Notes`, and the grant still covers `Notes` once Margin opens again

### Requirement: LOCALFILES-8.1 No offer the owner couldn't take

IF a page tries to load something that is not a regular file, such as `/dev/null` or a pipe, whether or not the app can open it, or a regular file that iOS keeps out of the app's reach and that lies outside the document's location (LOCALFILES-2.3), such as a system file, THEN the app SHALL offer no folder access for it, and the reader SHALL answer as if it did not exist.

#### Scenario: a device and a pipe

- **WHEN** `Notes/Page.html`'s script fetches `/dev/null` and a pipe beside it, or follows a link to `/dev/null`
- **THEN** none of them loads, the link leads to a page reading `Margin can’t find “null”.` (LINKS-6.1), and the app offers no folder access

#### Scenario: a symbolic link that loops

- **WHEN** `Notes/Page.md` shows `loop.png`, a symbolic link to itself, and links to `loop.md`, a symbolic link to `there.md`, which links back to `loop.md`
- **THEN** the image shows nothing, the link leads to a page reading `Margin can’t find “loop.md”.` (LINKS-6.1), as a link that leads nowhere does, and the app offers no folder access

#### Scenario: a symbolic link that leads outside the location

- **WHEN** `Notes/Page.md` shows `photo.png`, a symbolic link beside it to a file outside the document's location, such as in `/private/etc`, and `album/photo.png`, where `album` is a symbolic link to a folder outside it, and links to `x.md`, another link like `photo.png`, and iOS keeps all these files out of reach, whether or not it lets the app see that they exist
- **THEN** neither image shows, the link leads to a page reading `Margin can’t find “x.md”.` (LINKS-6.1), and the app offers no folder access, so no alert names a folder the owner can't choose, such as `/`

#### Scenario: beside a file it can offer

- **WHEN** `Notes/Trip.md` shows `images/photo.png`, which iOS keeps out of reach, and also `/dev/null` and `/System/Library/CoreServices/SystemVersion.plist`
- **THEN** the button's alert (LOCALFILES-10.1) names `Notes`, the folder that holds the document and the photo, not a folder that also holds `/dev` or `/System`, also once the page has settled

### Requirement: LOCALFILES-9.1 Bookmarks saved twice before

WHEN Margin opens with more than one bookmark saved for a folder, as a version before LOCALFILES-7.1 could save them, the app SHALL keep the first of them, as it was, and drop the others, comparing the folders where they really are, as LOCALFILES-7.1 does, and SHALL keep the bookmarks of other folders.

#### Scenario: Notes three times

- **WHEN** Margin opens with bookmarks saved for `Notes`, `Notes` again, a symbolic link to `Notes`, and `Other`
- **THEN** the app keeps the first bookmark for `Notes` and the one for `Other`, both folders are still granted, and they stay two once Margin opens again

### Requirement: LOCALFILES-10.1 An alert before the folder picker

WHEN the owner taps `Allow Access`, the app SHALL show an alert titled `Allow access to “<folder>”?`, with the message `Next, choose the “<folder>” folder, so this page can load its files. A folder that contains it works as well.`, naming the deepest folder that holds the page shown, be it the document or one a link led to, and every file the button is for, or, if that page lies outside the document's location (LOCALFILES-2.3), the deepest that holds those files, and with two buttons: `Cancel`, which leaves the page and the `Allow Access` button as they were, and `Choose Folder`, which opens the system folder picker and asks it to start in that folder, though iOS may start it in another.

#### Scenario: the document's own folder

- **WHEN** `Notes/Trip.md` shows `images/photo.png`, which iOS keeps out of reach, and the owner taps `Allow Access`
- **THEN** the alert asks `Allow access to “Notes”?` and says `Next, choose the “Notes” folder, so this page can load its files. A folder that contains it works as well.`

#### Scenario: a sibling folder

- **WHEN** `Trips/Notes/Trip.md` shows `../Shared/photo.png`, which iOS keeps out of reach, and the owner taps `Allow Access`
- **THEN** the alert names `Trips`, which holds both the document and the image

#### Scenario: Cancel, then Choose Folder

- **WHEN** the owner taps `Cancel` in that alert, then `Allow Access` again, then `Choose Folder`
- **THEN** after `Cancel` the page and the button are as they were, and no folder picker opens; the second time the folder picker opens, in `Trips` where iOS starts it in the folder the app asks for

#### Scenario: a page in another location

- **WHEN** `Trips/Notes/Page.html`, in On My iPhone, links to `Plan.html`, in a folder in iCloud Drive that the owner granted before, and `Plan.html` shows `photos/photo.png` and `maps/map.png` from `Trips/Shared`, which iOS keeps out of reach, and the owner taps the link, then `Allow Access`
- **THEN** the alert names `Shared`, the deepest folder that holds both images, and once the owner has chosen it, `Plan.html` shows them, and the button is gone

### Requirement: LOCALFILES-11.1 Another folder than the one named

WHEN the owner, asked for a folder by the button's alert (LOCALFILES-10.1), chooses another one, the app SHALL keep the grant (LOCALFILES-3.1), the page SHALL load every file the chosen folder holds, and the `Allow Access` button SHALL be gone if that is all of them, as in a folder that contains the one named, and otherwise stay, and ask again when tapped, except for a file that a script or a form's button led to, for which the button comes back only once the page tries to load it again.

#### Scenario: a folder with some of the files, then one that contains them all

- **WHEN** `Trips/Notes/Trip.md` shows `images/photo.png` and `../Shared/map.png`, both out of reach, the alert names `Trips`, and the owner chooses `Notes`; then taps `Allow Access` again, and chooses the folder that contains `Trips`
- **THEN** after `Notes` the page shows the photo but not the map, the button is still there, and its alert names `Trips` again; after the second folder the page shows both, and the button is gone

#### Scenario: a script's link, and a folder without its file

- **WHEN** a script in `Trips/Notes/Page.html` clicks the page's link to `../Days/Day 1.md`, which iOS keeps out of reach, the button's alert names `Trips`, and the owner chooses `Notes`; then the script clicks the link again
- **THEN** after `Notes` the reader still shows `Page.html`, without the button; after the second click the button is back, and its alert names `Trips` again

### Requirement: LOCALFILES-12.1 (ui) No button while finding

WHILE the system find bar is shown (READING-5.1), the app SHALL hide the `Allow Access` button, and SHALL show it again once the find bar closes, if a file is still out of reach.

#### Scenario: Find, then done

- **WHEN** a page shows `Allow Access`, and the owner chooses Find, types a word, and closes the find bar
- **THEN** the button is gone from when the find bar shows until it closes, and is back after that

### Requirement: LOCALFILES-13.1 (manual) The button in Liquid Glass

The app SHALL draw the `Allow Access` button in Liquid Glass, the system's style from iOS 26 on, as iOS draws the toolbar's buttons.

#### Scenario: over a long page

- **WHEN** the owner scrolls a long document that shows `Allow Access`, in light mode and in dark mode
- **THEN** the page's text shows through the button's glass as it passes under it, and `Allow Access` stays readable

### Requirement: LOCALFILES-14.1 (ui) The page's last line clears the button

WHILE a page shows the `Allow Access` button, the app SHALL let the owner scroll the page far enough that its last line stands clear of the button, above it.

#### Scenario: the end of a long page

- **WHEN** a page longer than the screen shows `Allow Access`, and the owner scrolls to its end
- **THEN** the page comes to rest with its last line above the button, also after the owner has opened and closed the find bar

### Requirement: LOCALFILES-15.1 A document in another app's folder

WHILE the document is in another app's folder, one of those that Files and the folder picker list in On My iPhone under an app's name, the document's location (LOCALFILES-2.3) SHALL be that folder, wherever iOS keeps it: the app offers access for a file anywhere in it, as in iCloud Drive, and neither for the folder itself, which is no file, nor for a file outside it that iOS keeps out of the app's reach, be it in the rest of what that app keeps, in another app's folder, or in a folder that holds both, and the reader answers for each of these as if it did not exist (LOCALFILES-8.1), but for a link to the folder itself, which leads where any link to a folder does (LINKS-23.1, LINKS-24.1).

#### Scenario: a sibling folder

- **WHEN** `Trips/Notes/Trip.md` in another app's folder, which iOS keeps as `Documents` beside that app's `Library`, shows `../Shared/photo.png` and links to `../Days/Day 1.md`, iOS keeps both out of reach, and the owner taps `Allow Access`, then `Cancel`, then the link
- **THEN** the button's alert (LOCALFILES-10.1) names `Trips`, and the link's asks `Allow access to “Day 1.md”?` (LINKS-7.3), naming `Trips` too

#### Scenario: what the app keeps for itself, and another app's folder

- **WHEN** `Notes/Page.html` in another app's folder shows `../../Library/photo.png`, from that app's own storage, as such, spelled `..%2F..%2FLibrary%2Fphoto.png`, and through symbolic links in `Notes` that the app can follow, an image from another app's folder, one from the folder that holds both apps' storage, and `../../Documents`, the folder of the document's app itself, and links to `../../Library/Note.md`
- **THEN** no image shows, the page has no `Allow Access` button, and the link leads to a page reading `Margin can’t find “Note.md”.` (LINKS-6.1)

#### Scenario: beside a file it can offer

- **WHEN** `Trips/Notes/Trip.md` in another app's folder shows `../Shared/photo.png` and also `../../../Library/private.png`, from that app's own storage, and `../../../Documents`, that app's folder itself
- **THEN** the button's alert names `Trips`, not the folder that holds both `Documents` and `Library`

#### Scenario: a folder the owner named Documents

- **WHEN** `Trips/Documents/Page.md`, in On My iPhone or in iCloud Drive, not in another app's folder, shows `../Shared/photo.png`, which iOS keeps out of reach
- **THEN** the button's alert names `Trips`: a folder is not another app's for being called `Documents`

### Requirement: LOCALFILES-16.1 (manual) Offers on a device, wherever the document is

WHEN the owner, on a device, opens a document that shows an image iOS keeps out of the app's reach, from a folder beside its own, be it in On My iPhone, in another app's folder there, in iCloud Drive, or in another provider's folder, the app SHALL offer access to the folder that holds both and, once the owner has chosen it, or one that contains it (LOCALFILES-10.1), SHALL show the image, also after Margin is closed and opened again.

#### Scenario: a sibling folder in each place

- **WHEN** `Trips/Notes/Trip.md`, showing `../Shared/photo.png`, is opened from each of On My iPhone, another app's folder there, iCloud Drive, and a provider such as Google Drive, and the owner taps `Allow Access`, `Choose Folder`, and chooses `Trips`
- **THEN** each time the alert names `Trips`, the folder picker lets the owner choose it, and the image shows; opened again after Margin was closed, `Trip.md` shows it with no `Allow Access`

#### Scenario: On My iPhone itself, for another app's folder

- **WHEN** `Trip.md` is in another app's folder of which nothing is granted yet, and the owner chooses On My iPhone itself, which the folder picker shows above that folder, in place of `Trips`
- **THEN** the image shows as well; where it doesn't, the check notes that, and the owner decides what the alert says for such a document in place of `A folder that contains it works as well.` (LOCALFILES-10.1)
