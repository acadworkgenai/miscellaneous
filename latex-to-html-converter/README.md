# latex-to-html-converter

Ravi's converter: LaTeX notes (.tex) -> one foldable HTML page. Main line always visible,
details behind grey "+" bars, maths rendered by MathJax.

## Which format

| Folder | Use for | How to tell |
|---|---|---|
| `A/` | Article notes: one file, no chapters | `\documentclass{amsart}` (or no `\chapter`) |
| `B/` | Notes in chapters, all in one file | `\documentclass{amsbook}` with `\chapter{..}` |

## Run

```
sh latex-to-html-converter/A/make-html.sh path/to/notes.tex   # article
sh latex-to-html-converter/B/make-html.sh path/to/notes.tex   # chapters
```

Needs pandoc. Format B draws `tikz-cd` diagrams with pdflatex + pdftocairo (or latex + dvisvgm)
and embeds them in the HTML; the `_figures/` folder it creates next to the .tex is only a cache
and is never committed.

The output `notes.html` appears next to `notes.tex`. The .tex is the master; the .html is
regenerated each time and never edited by hand.

On Windows the same `ravinotes.lua` and `ravinotes-style.html` run with `make-html.bat`.
