# Changelog

## 1.2.0 — 2026-12-17

- **Themes while reading.** *Tools → Parergon → Themes* lists the `#themes` of the open
  book; tap a theme to see its sub-themes and passages, tap a passage to go there (*Back*
  returns). It no longer depends on the user patch «Indice tematico».
- **Add theme from the selection.** Select a passage and choose *Add theme*: a screen
  lists the themes already used in the book (with the number of passages) and *New
  theme…*. Parergon saves the highlight and puts `#theme` at the start of its note, as the
  user patch did. In an annotated copy it asks you to add the theme in the original.

## 1.1.0 — 2026-12-05

- **Personal index, separate from themes.** Select a passage and choose *Personal index*
  to add it, with a title, to a table of contents of your own. Entries are listed in
  *Tools → Parergon → Personal index* (go to, edit title, remove) and are saved with the
  book's settings, not as annotations. In the copy they get a page at the end of the book
  and a branch in the table of contents.
- **Thematic index.** The index by `#themes` is now called *Thematic index* and contains
  only annotations with a theme ("Other annotations" and the grouping by chapter are gone,
  and so is the choice All / With a #theme / With a note).
- **Update the copy**, from the open copy: Parergon opens the original and creates the
  copy again with the saved choices. When a copy is replaced, the annotations made on the
  old copy are deleted (after a warning), because their positions no longer match.
- Personal index entries added while reading a copy are saved in the original book and
  appear in the copy at the next update.
- A note line `# Title` no longer gives an index entry its title: it is an ordinary line
  of the comment, without the hash sign.

## 1.0.0 — 2026-11-23

First public release.

- Consolidated copy `Title (annotated).epub` with highlights and underlines: KOReader's
  style or a chosen one (background, solid, dashed, wavy), per color, with an e-ink gray.
- Reader's notes in the text, or as pop-up notes with a `[1]` reference and a
  "Reader's notes" page.
- Personal index by themes (`#theme`, `#theme/sub-theme`), also in the table of contents
  (EPUB 3 nav and EPUB 2 NCX), optionally with sub-themes.
- Reading note on the title page.
- Analysis of annotations without changing anything, with the reason for each skipped one.
- Passages across several paragraphs of the same chapter.
- English interface, Italian translation.
- Requires KOReader 2024.07 or later. EPUB 2 and 3 without DRM.
