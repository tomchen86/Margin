# ADR-0006: View documents from other apps with an Action extension, not Quick Look

- Date: 2026-11-30
- Status: Accepted

## Context

The Daily reader proposal planned a Quick Look Preview Extension that shows Markdown files, rendered by the shared reader (ADR-0003), wherever the system previews files. Quick Look never used one:

- On the iOS 26.5 simulator (2026-11-29), Quick Look showed `.md` files with its own plain-text preview, both for a view-based and for a data-based extension, from Files and from a `QLPreviewController` in the app. It used the same extension for a type that does not conform to `public.plain-text`, and iOS declares Markdown as plain text.
- On the owner's iPhone (2026-11-30), Quick Look in Files showed both `.md` and `.markdown` files as plain text.
- A report on Apple's developer forums (thread 843292) says iOS 27.0 does the same.

On the simulator, an Action extension in the share sheet is offered for these files from Files and from the app, and it receives the shared file itself. When it asks the system to open a web address, the system refuses.

## Decision

The extension that shares the reader is an Action extension, `View in Margin`, in the share sheet. It is offered for one file of a kind the app opens and shows it in a sheet over the app that shared it, which `Done` closes. Margin has no Quick Look preview extension. Where ADR-0003 and ADR-0004 say "the Quick Look extension", they now mean this extension.

## Consequences

- Reading a file from Files, Mail, or Messages takes the share sheet and one tap more than a preview would.
- It works for every kind of document the app opens, and in any app with a share sheet.
- The extension cannot open other apps: links to the web or another app do nothing in the sheet, and it has no way to open the file in Margin. The share sheet offers Margin itself beside it for that.
- The extension is given only the shared file. Files next to it stay out of its reach until a folder grant can be shared with it (#22, #24).
