# Proposal: App Store release

- Date: 2026-12-28
- Status: Accepted

Merging this file accepts it as a whole: everything outside "Open questions" is decided. Order and timing live in `docs/roadmap.md`, not here.

## Summary

Margin 1.0 on the App Store, so that anyone with an iPhone or iPad can install the reader its owner uses (#169). The app gains what Apple and the bundled libraries' licenses ask for, and one decision about safety; otherwise it reads documents as before.

In the app, each an issue of its own:

- **An icon** (#165) for the Home Screen, Settings, and the share sheet's `View in Margin`, in every look iOS gives an icon: light, dark, tinted, and clear.
- **Privacy manifests** (#166): the app and the extension each declare the interfaces on Apple's list that they use, with Apple's reason for each, and say that Margin collects nothing and tracks nobody.
- **The privacy policy and the third-party notices** (#167), in one place that is reachable without a document open. The app has no such place today: it is a document browser and a reader.
- **What scripts in an HTML document may do** (#168), settled by trying what they really can do. The answer goes into the HTML spec and an ADR.

For the release:

- **The build**: version 1.0 in the app and the extension, with a build number that rises with every upload, and iOS and iPadOS 26 as the minimum, which the daily reader set. `Info.plist` declares that Margin uses no encryption but iOS's own, which answers Apple's [export question](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations) for every upload. The project's scripts build only the Debug configuration, so a Release build is archived and tried early.
- **Public pages** without a login: the privacy policy, and a support page with a way to reach the owner. Apple asks for both addresses.
- **The policy's content**: what Margin keeps on the device, and how to remove it. By the code, that is access to the folders granted to it, what a document's web content leaves in WebKit's storage, such as cookies, and the copies `View in Margin` is handed, which it removes at `Done`, or on a later use once they are a day old. Margin sends nothing itself; a document's web content talks to its own servers.
- **The listing**: name, subtitle, description, keywords, category, copyright, the answers on privacy, age rating, and content rights, and screenshots for each kind of device it is offered for.
- **Notes for App Review**:
  - How to open a document, step by step. A tap on a `.md` file in the Files app shows iOS's own plain-text preview (ADR-0006), so a reviewer starts in Margin's document browser or with `View in Margin`.
  - Which files open (DOCUMENTS-1.2) and which show as unavailable (DOCUMENTS-2.1). The app already declares to iOS what it opens, and that it opens files in place (DOCUMENTS-3.1).
  - Why Margin is more than a web page in an app: Markdown, math, code, contents, find, files beside the document, and the share sheet.
  - Why web content may load without encryption: `NSAllowsArbitraryLoadsInWebContent` is set, and Apple asks for a [justification](https://developer.apple.com/documentation/security/preventing-insecure-network-connections).
- **Checks on real devices**: every requirement marked `(manual)`, and the main ways to open and read a document, on the iOS version Apple ships at that time, which guideline 2.5.1 asks for. CI covers only an iPhone simulator with iOS 26.
- **TestFlight, then the submission.** The owner does what needs their Apple account. Sessions prepare the texts, images, and answers for it.

## Motivation

The roadmap's goal names two audiences: the owner, then anyone on the App Store who wants the same. The daily reader does what the goal asks for by itself, and the later phases can reach people as updates. Someone who installs Margin from the store differs from the owner in two ways that this phase answers: they open files from people they don't know, and they have nobody to ask.

## Validation question

Has someone other than the owner installed Margin from the App Store and read Markdown and HTML files of their own with it without asking for help, and does the released version keep what its privacy policy says, also when it opens an HTML file from a stranger?

## Principles

The daily reader's principles still hold. From this phase on, also:

- Margin collects nothing about the people who read with it, and tracks nobody: no account, analytics, or crash reporter of its own.
- What Margin says about data is true of every version it ships. A change to what the app reads, keeps, or sends brings the privacy manifests, the policy, and the store's privacy answers along.
- The app and the extension each declare what they use, the shared reader's code included.
- A bundled library ships with its notice, and a test fails when one is missing (#167).
- Test hooks, such as launch arguments, exist only in Debug builds. Nothing hidden reaches the store.

## Not doing

- **iPad multiple windows, Share text to Margin, themes, iCloud, source editing**: later phases on the roadmap.
- **An app for the Mac or Apple Vision Pro**: the goal is iPhone and iPad. Whether the iPad app is offered there as it is, is an open question below.
- **A marketing site or a preview video**: Apple asks for neither.

## Open questions

### To answer before the phase starts

- **The name**: `Margin` alone is another developer's app on the US App Store ([a finance app](https://apps.apple.com/us/app/margin/id6761303205)), and Apple gives a name to [one app per language](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app). [`Margin: Markdown Editor`](https://apps.apple.com/us/app/margin-markdown-editor/id6834653642) and [`Margins: Markdown Notes`](https://apps.apple.com/us/app/margins-markdown-notes/id6758924820) are there too, for the same kind of file.
  - Options: `Margin` with words of our own after it, in at most 30 characters; or a new name.
  - The first changes nothing in the app, but people can mistake one Markdown app for the other, and Apple's guideline 4.1 forbids using another developer's product name without approval. The second changes the name on the Home Screen, `View in Margin`, the reader's messages, and the specs and tests that quote them. After the release it would cost far more. The icon, the pages, and the listing wait for the answer, and only App Store Connect confirms that a name is free.
  - Suggested: a new name.
- **The Apple Developer Program**: as an individual or as an organization. It has a yearly fee, and without it the app leaves the store.
  - As an individual, the store shows the owner's [legal name](https://developer.apple.com/help/account/membership/program-enrollment/) as the seller; Apple accepts no alias. An organization shows its own name, but has to be a legal entity.
  - TestFlight, the name, and every upload wait for the membership.
  - Suggested: as an individual, if the owner accepts their name on the store.
- **iPhone and iPad both at 1.0, or iPhone first**: the app is built and specified for both.
  - Once a version on the store runs on iPad, [no update can drop iPad](https://developer.apple.com/library/archive/qa/qa1623/_index.html), while it can be added at any time. An iPhone-only app still runs on an iPad, in an iPhone's size.
  - iPad needs its own screenshots and checks by hand, since CI runs no iPad. The app can already open several windows there, though the phase that makes them work well comes later: they are either checked as they are, or switched off for 1.0.
  - Suggested: both, if the owner can check on an iPad of their own.
- **Scripts in HTML documents**: the options are in #168, which begins with the trial. The answer is measured against the daily reader's principle that keeping the user's files out of reach of what a document runs is Margin's job. The HTML spec, an ADR, the policy's text, and the next question depend on it.
- **Taking back access to a folder**: a granted folder stays granted until Margin is deleted. Options: leave it so, and say so in the policy; or list the granted folders in the app, with a way to remove each. It matters most if scripts can go on reading granted folders, so it is answered together with #168.
- **The price**: free, paid once, or free with a purchase inside.
  - A price needs Apple's agreement for paid apps with bank and tax details, and speaks for being a trader in the EU (below). A purchase inside the app is also a feature to build.
  - Suggested: free.
- **The daily reader's validation question**: whether its two weeks of daily reading without another app have to be over before Margin is submitted, or may follow the release.
  - Suggested: before the submission. The preparation doesn't have to wait for it.

### Can wait, each until the step it names

- **The icon's design**, before #165: the owner chooses from drafts. It depends on the name.
- **Where the policy and the notices show**, before the spec for #167:
  - on the screen behind the document browser, where SwiftUI's [`DocumentGroupLaunchScene`](https://developer.apple.com/documentation/swiftui/documentgrouplaunchscene) puts an app's own buttons; the browser covers them when it is pulled up;
  - in the document browser's own bar, always in sight, reached through UIKit;
  - on Margin's page in iOS Settings, common for notices, but Apple wants the policy [within the app](https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage);
  - in the `More` menu, which shows only with a document open and so can only be a second place.
  - Suggested: the first, if a trial on both devices shows that it is easy to find.
- **The policy in the app: its text, or a link to the public page**, before the spec for #167. The text can be read offline, but an old version keeps an old text. A link is always current, but opens the browser.
  - Suggested: the link for the policy and the text for the notices, which belong to the version.
- **Where the public pages are, and how to reach the owner**, before the spec for #167. The options are GitHub Pages, a site of the owner's, or another host; and an email address, a form, or GitHub issues, which need an account there. The app links to the page, so its address has to last, also if the repository is renamed.
  - Suggested: GitHub Pages, with an email address made for this.
- **A sample document**, before the spec for #167: someone who opens Margin for the first time, a reviewer included, may have no Markdown file and sees an empty browser. Options: sample files on the public page, linked from the notes for App Review; or a sample inside the app, which is a feature of its own.
  - Suggested: on the public page.
- **Languages**, before the listing is written: English only, or Traditional Chinese as well. The listing can have more languages than the app. In the app, the extension's texts and the reader's messages aren't set up for translation yet, and each further language wants its own policy page and screenshots.
  - Suggested: English at 1.0, and others as updates.
- **Which Xcode builds the release**, before the first TestFlight build: Apple's [submission page](https://developer.apple.com/app-store/submitting/) names the month from which it takes only builds made with the iOS 27 SDK, and CI uses Xcode 26. Moving to Xcode 27 first means testing everything again before 1.0; releasing first leaves that to the first update. An app built with the iOS 27.1 SDK or later will also need [screenshots for iPhone Duo](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications).
  - Suggested: move first.
- **The bundle identifier**, before the first upload, which fixes it for good: `io.github.tomchen86.Margin` holds the owner's GitHub name and the name `Margin`. It shows neither in the app nor on the store's page, though anyone can look it up. With another one, the copy on the owner's devices becomes a separate app and has to be granted its folders again.
  - Suggested: keep it.
- **Who tests**, before the first TestFlight build: the owner alone, or others too. Apple reviews a build before testers outside the owner's team get it.
  - Suggested: a few others, as the validation question is about them.
- **The age rating's question on [unrestricted web access](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions)**, before the submission: yes makes the app 16+. Margin has no address field, and a tapped link opens the browser, but a frame in a document shows a web page and stays in Margin (LINKS-2.1).
  - Suggested: no, unless a trial shows that a frame lets someone browse freely.
- **The [accessibility label](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels) on the store's page**, before the submission: Apple leaves it optional for now, and it may claim only what holds for every common task. Two claims look out of reach as Margin is specified: Larger Text, since an HTML document keeps its own sizes (HTML-4.1), and Sufficient Contrast, since the colors of highlighted code go below 4.5:1 in light mode.
  - Suggested: claim VoiceOver and dark mode if the checks on devices bear them out, and nothing else.
- **Countries, and the EU's trader question**, before the submission: Apple asks every developer whether they are a [trader](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements). A trader's address, phone number, and email address show on the store in the EU. For mainland China, some apps need a [filing number](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information). Some US states and countries have [age-check laws](https://developer.apple.com/support/age-assurance/) that can put duties on developers.
  - Suggested: everywhere but mainland China; whether the owner is a trader is theirs to judge, and a free app made as a hobby speaks against it.
- **Macs and Apple Vision Pro**, before the submission: Apple offers an iPad or iPhone app on [both](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon) unless it is switched off. Nobody has tried Margin there.
  - Suggested: off for 1.0; it can be switched on without a new version.
