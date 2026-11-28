#!/bin/sh
# Local PDF build with Tectonic: writes build/main.pdf.
#
# Tectonic 0.17's built-in BibTeX drops the spaces inside @string values
# ("Edgar R. Weippl and ..." becomes "EdgarR.Weippland..."), which garbles and
# overflows many references. So Tectonic reads the thesis from build/stage/:
# symlinks to every file in src/, except refs.bib, which is a copy with the
# @string macros expanded (tools/expand_bib_strings.py). src/ is not changed,
# and builds with standard pdflatex + bibtex are unaffected.
set -e
cd "$(dirname "$0")/.."
STAGE=build/stage
mkdir -p "$STAGE"
for f in src/*; do
  name=$(basename "$f")
  [ "$name" = refs.bib ] && continue
  ln -sfn "../../$f" "$STAGE/$name"
done
python3 -I tools/expand_bib_strings.py src/refs.bib "$STAGE/refs.bib"
tectonic -X compile "$STAGE/main.tex" --outdir build --keep-logs --keep-intermediates \
  -Z search-path=. -Z search-path=src
# label numbers for the HTML version (footer.html reads thesis-labels.js)
python3 -I tools/make-label-map.py build/main.aux thesis-labels.js
