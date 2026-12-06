# ascii.rest (vendored slice)

From the `ascii.rest` npm package, version 0.4.0, MIT licensed (see LICENSE).
Source: https://github.com/bas3line/ascii

Only `dist/mount.js` and the 129 text pieces (`dist/pieces/*.js`, without the
scenes, logos, companies and distros) are here. They import nothing, so
`assets/js/art.js` bundles them with esbuild code splitting: a post loads
`mount.js` plus its own piece and nothing else. `Blog.Art` reads this folder
at compile time for the editor's list of pieces and their sizes.

To update: replace these files from a newer package's `dist/`, keeping the
same selection.
