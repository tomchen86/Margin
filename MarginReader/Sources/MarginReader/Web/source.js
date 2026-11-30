// Shows the source of an HTML document that declares its charset, decoded by WebKit's decoder for
// the charset the reader's prescan found, the one that decodes its rendered page (HTML-6.2).
"use strict";
(() => {
  const source = document.querySelector("pre.text");
  source.textContent = new TextDecoder(source.dataset.encoding).decode(Uint8Array.fromBase64(source.dataset.source));
})();
