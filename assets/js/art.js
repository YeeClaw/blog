// Plays an ascii.rest piece in each <pre data-ascii-piece="name">.
//
// Built on its own (the "art" esbuild profile), as an ES module with code
// splitting: every piece becomes its own chunk, so a post downloads this
// file, mount.js and its one piece. Posts without art load none of it.
//
// mount() already pauses off screen and in hidden tabs, and shows one still
// frame to readers who ask for reduced motion.
import { mount } from "../vendor/ascii-rest/mount.js"

const pieceNames = /^[a-z0-9-]+$/

export async function play(el) {
  const name = el.dataset.asciiPiece
  if (!pieceNames.test(name || "")) return () => {}

  const piece = await import(`../vendor/ascii-rest/pieces/${name}.js`)
  return mount(el, piece)
}

// The post page: start every piece once the module runs (it's deferred, so
// the page has already painted). The editor's preview plays its own piece
// through a hook instead, and marks it data-ascii-manual.
for (const el of document.querySelectorAll("[data-ascii-piece]:not([data-ascii-manual])")) {
  play(el)
}
