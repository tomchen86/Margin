# Proposal: App Store release

- Date: 2026-12-28
- Status: Accepted

Merging this file accepts it as a whole: everything outside "Open questions" is decided. Order and timing live in `docs/roadmap.md`, not here.

## Summary

Margin 1.0 on the App Store, so that anyone can install the reader its owner uses (#169). The app gains what Apple and the bundled libraries' licenses ask for, and one decision about safety; otherwise it reads as before. Whether it owes an age check is an open question.

In the app, each an issue of its own:

- **An icon** (#165) for the Home Screen and Settings, in every look iOS gives it (light, dark, tinted, and clear), and one for `View in Margin` in the share sheet.
- **Privacy manifests** (#166): the app and the extension each declare what they use of the interfaces on Apple's list, and why, and say that Margin collects nothing and tracks nobody.
- **The privacy policy and the third-party notices** (#167), in one place that is reachable without a document open.
- **What scripts in an HTML document may do** (#168), an open question below. The answer goes into the HTML spec, its reasons into a decision record (ADR).

For the release:

- **The build**: version 1.0 of the app and the extension, for iOS and iPadOS 26 or later. It declares that Margin uses no encryption but iOS's own, which answers Apple's [export question](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations). The version for the store is built differently from the one the tests use, so it is made and tried early.
- **Public pages** without a login: the privacy policy, and a support page with a way to reach the owner.
- **The policy's content**: what Margin keeps on the device, and how to remove it. By the code, that is the files people put into Margin's own folder (On My iPhone › Margin), which go when the app is deleted; access to the folders granted to it; what a document's web content leaves in WebKit's storage, such as cookies; and the copies `View in Margin` is handed, which it removes at `Done`, or on a later use after a day. Margin sends nothing itself. A document's web content talks to its own servers, and today a script in an HTML document can also send them files from the folders Margin has access to. What the policy says about that follows from #168.
- **The listing**: the texts, category, and copyright, the answers on privacy, age rating, and content rights, and screenshots for each kind of device.
- **Notes for App Review**: how to open a document, starting in Margin's document browser or with `View in Margin`, since a tap on a `.md` file in the Files app shows iOS's own plain-text preview; which files open; why Margin is more than a web page in an app; and why documents may load web content without encryption, which Apple wants [justified](https://developer.apple.com/documentation/security/preventing-insecure-network-connections).
- **Checks on real devices**: every requirement marked `(manual)`, and the main ways to open and read a document, on the iOS version Apple ships then, as guideline 2.5.1 asks. This is the owner's own work: 13 requirements today, two of them on an iPad too. CI covers only an iPhone simulator.
- **TestFlight, then the submission.** The owner does what needs their Apple account.

## Motivation

Margin is for its owner first, then for anyone on the App Store who wants the same. The daily reader, once its milestone is done, does what the roadmap's goal asks for, and the later phases can follow as updates. But someone who installs it from the store opens files from strangers, and has nobody to ask.

## Validation question

Has someone the owner knows of, other than the owner, installed Margin from the App Store and read Markdown and HTML files of their own with it without asking for help, and does the released version keep what its privacy policy says, also when it opens an HTML file from a stranger?

## Principles

The daily reader's principles still hold. From this phase on, also:

- Margin collects nothing about the people who read with it, and tracks nobody: no account, analytics, or crash reporter of its own.
- What Margin says about data is true of every version it ships. A change to what the app reads, keeps, or sends brings the privacy manifests, the policy, and the store's privacy answers along.
- The app and the extension each declare what they use, the shared reader's code included.
- A bundled library ships with its notice, and a test fails when one is missing (#167).
- Test hooks, such as launch arguments, never reach the version for the store.

## Not doing

- **iPad multiple windows, Share text to Margin, themes, iCloud, source editing**: later phases on the roadmap.
- **An app for the Mac or Apple Vision Pro**: the goal is iPhone and iPad. Whether the iPad app is offered there is an open question.
- **A marketing site or a preview video**: Apple asks for neither.

## Open questions

Answer the first five now, and say so now if the app should sell anything inside; the others come up one at a time, each before the step it names.

### To answer before the phase starts

- **The name**: `Margin` alone is another developer's app on the US App Store ([a finance app](https://apps.apple.com/us/app/margin/id6761303205)), and Apple gives a name to [one app per language](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app). [`Margin: Markdown Editor`](https://apps.apple.com/us/app/margin-markdown-editor/id6834653642) and [`Margins: Markdown Notes`](https://apps.apple.com/us/app/margins-markdown-notes/id6758924820) are there too, of the same kind.
  - Options: `Margin` with words of our own after it, in at most 30 characters; or a new name.
  - The first changes nothing in the app, but people can mistake one app for the other, and Apple's guideline 4.1 forbids using another developer's product name without approval. The second changes the app's texts, specs, and tests, and would cost far more after the release. The icon, the pages, and the listing wait for the answer.
  - Suggested: a new name.
- **The Apple Developer Program**, 99 USD a year, as an individual or as an organization. Without it the app leaves the store. Every upload waits for it, and so does the name, which only App Store Connect confirms as free.
  - As an individual, the store shows the owner's [legal name](https://developer.apple.com/help/account/membership/program-enrollment/) as the seller; Apple accepts no alias. An organization shows its own name, but has to be a legal entity.
  - Suggested: as an individual, if the owner accepts their name on the store.
- **Age checks**: Apple says that [in some regions](https://developer.apple.com/support/age-assurance/), such as Texas, a developer must check a user's age category inside the app. Whether these laws reach a free document reader is a legal question, which Apple leaves to the developer.
  - Options: ask for advice, and release without a check if none is owed; build the check for 1.0, a fifth issue, though Apple gives the age categories for Texas only on iOS 27.4 or later; or leave out the countries concerned, which for Texas means the whole US.
  - Suggested: ask for advice first.
- **Who approves specs and merges**: the owner each time (ADR-0001), or the orchestrator again. Its permission (ADR-0005) ends with the daily reader.
  - Suggested: the orchestrator, by a new ADR like that one, with the owner deciding whatever a reader or the store would see.
- **The daily reader's validation question**, two weeks of daily reading without another app: the rule is that it is answered before the next phase starts.
  - Options: keep to the rule; or start now, and have the two weeks over before the submission, or after the release.
  - Suggested: before the submission. That departs from the rule, but the preparation doesn't depend on those weeks.

### Can wait, each until the step it names

- **Scripts in HTML documents**, before the specs of #168 and #167: today they run, and a script can read files in every folder granted to Margin and in Margin's own, and send them to any web address, without asking. That was accepted for the owner's own files; a stranger's file could do it on purpose.
  - Options (#168): as now, which breaks the principle that Margin keeps the user's files out of reach; scripts run, but a page can't reach both the web and other files; scripts run once the user allows them for that document; or no scripts.
  - A trial on the simulator showed what that means: a page that looked like a recipe took a diary, notes, and photos out of a folder chosen for another document, within three seconds and without a sign. Reading files goes through one place in Margin, but there are dozens of ways to send them out, and no single lock closed them all.
  - Suggested: the second, by stopping the reading. Scripts run and use the web, and a page still shows the files beside it, but its script can't read another file (parts of a page, such as styles, aside), as in a browser that opens a page from disk. Stopping the sending instead would mean closing every way out, and new ones come.
  - The one real loss: a page that reads its numbers from a file beside it stays without them. A checklist keeps its ticks after closing only if Margin saves them for it, a small addition.
  - The policy and the next question depend on the answer.
- **Taking back access to a folder**, before the spec of #167: Margin offers no way of its own. iOS has a [switch for each app](https://developer.apple.com/documentation/uikit/providing-access-to-directories), in Settings under Privacy & Security › Files & Folders. Whether it ends the access Margin has saved is to be tried on the owner's iPhone.
  - Options: name that switch in the policy; or list the granted folders in Margin, with a way to remove each. Suggested: the first, if the iPhone bears it out.
- **The icon's design**, before #165: the owner chooses from drafts.
- **Where the policy and the notices show**, before the spec of #167: behind the document browser, in its bar, or on Margin's page in iOS Settings. Apple wants the policy [within the app](https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage), and `More` shows only with a document open.
  - Suggested: [behind the browser](https://developer.apple.com/documentation/swiftui/documentgrouplaunchscene), if a trial shows that it is easy to find.
- **The policy in the app: its text, or a link to the public page**, before the spec of #167. Guideline 5.1.1 asks for a link, so the text alone may not do.
  - Suggested: a link for the policy, and the text for the notices, which belong to the version.
- **Where the public pages are, and how to reach the owner**, before the spec of #167: GitHub Pages or another host; and an email address, a form, or GitHub issues. The page's address has to last, also if the repository is renamed.
  - Suggested: GitHub Pages, with an email address made for this.
- **A sample document**, before the spec of #167: at the first launch, someone without a Markdown file, perhaps Apple's reviewer, sees an empty browser. Suggested: samples on the public page; one inside the app would be a feature of its own.
- **Which Xcode builds the release**, before the first TestFlight build: from April 2027 Apple [takes only builds](https://developer.apple.com/app-store/submitting/) made with the iOS 27 SDK, and wants [iPhone Duo screenshots](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) for those made with iOS 27.1's or later. A release before then needs neither. CI uses Xcode 26, and moving means testing everything again.
  - Suggested: move first, as it is due by April anyway, and the checks by hand are then made once.
- **The bundle identifier**, before the first upload, which fixes it for good: `io.github.tomchen86.Margin` holds the owner's GitHub name and the name `Margin`. Neither the app nor the store shows it, but anyone can look it up.
  - Suggested: keep it.
- **Who tests**, before the first TestFlight build: the owner alone, or others too, for whom Apple reviews the build first.
  - Suggested: a few others, as the validation question is about them.
- **iPhone and iPad both at 1.0, or iPhone first**, before the checks on devices. Once a version on the store runs on iPad, [no update can drop iPad](https://developer.apple.com/library/archive/qa/qa1623/_index.html), while it can be added at any time. iPad needs its own screenshots and checks by hand, also of several windows, which already open there and may be switched off for 1.0.
  - Suggested: both, if the owner can check on an iPad of their own.
- **Languages**, before the listing is written: English only, or Traditional Chinese as well. Not all of the app's texts can be translated yet, and each language wants its own policy page and screenshots.
  - Suggested: English at 1.0, others as updates.
- **Known faults**, before the submission: which open bugs must be mended first. Suggested: every one a new reader meets in the first minutes, among them that `Choose Folder` often opens in another folder (#161).
- **The price**, before the submission: free, paid once, or free with a purchase inside. A price needs a further agreement with Apple, and speaks for being a trader in the EU (below). A purchase inside is a feature to build, so wanting one has to be said at the start.
  - Suggested: free.
- **The age rating's question on [unrestricted web access](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions)**, before the submission: yes makes the app 16+. Apple means that "users can navigate to any webpage within the app or freely browse the web". A tapped link opens the browser, but a web page in a frame of a document stays in Margin, and so do the links in it. How far that leads is still to be tried; the trial for #168 didn't. Of six readers of HTML files it looked up on the store, three are rated 16+ for this.
- **The [accessibility label](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels) on the store's page**, before the submission: optional for now, and it may claim only what holds for every common task.
  - Suggested: claim only VoiceOver and dark mode, if the checks on devices bear them out.
- **Countries, and the EU's trader question**, before the submission: Apple asks every developer whether they are a [trader](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements), whose contact details show on the store in the EU. For mainland China, some apps need a [filing number](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information).
  - Suggested: everywhere but mainland China and wherever Margin lacks an age check it owes. Whether the owner is a trader is theirs to judge; a free hobby app speaks against it.
- **Macs and Apple Vision Pro**, before the submission: Apple offers an iPad or iPhone app on [Macs](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon) and [Vision Pro](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-apple-vision-pro) unless it is switched off. Nobody has tried Margin there.
  - Suggested: off for 1.0; switching it on later needs no new version.
