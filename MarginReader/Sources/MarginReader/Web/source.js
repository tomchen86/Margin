// Shows the source of an HTML document that declares its charset, decoded as WebKit decodes its
// rendered page: in the first declared charset it knows, as a browser's prescan picks it, where
// UTF-16 means UTF-8 and x-user-defined means windows-1252; with none it knows, in windows-1252,
// the default for a page that names no charset.
"use strict";
(() => {
  const source = document.querySelector("pre.text");
  let encoding = "windows-1252";
  for (const label of source.dataset.charsets.split(" ")) {
    try {
      encoding = new TextDecoder(label).encoding;
      break;
    } catch {
      // Not a charset WebKit knows; the prescan goes on to the next declaration.
    }
  }
  if (encoding.startsWith("utf-16")) encoding = "utf-8";
  if (encoding === "x-user-defined") encoding = "windows-1252";
  source.textContent = new TextDecoder(encoding).decode(Uint8Array.fromBase64(source.dataset.source));
})();
