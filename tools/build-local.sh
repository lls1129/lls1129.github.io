#!/bin/sh
# Local PDF build with Tectonic: writes build/main.pdf.
#
# Tectonic 0.17's built-in BibTeX drops the spaces inside @string values
# ("Edgar R. Weippl and ..." becomes "EdgarR.Weippland..."), which garbles and
# overflows many references. So Tectonic reads the thesis from build/stage/:
# symlinks to every file in src/, except refs.bib, which is a copy with the
# @string macros expanded (tools/expand_bib_strings.py). src/ is not changed,
# and builds with standard pdflatex + bibtex are unaffected.
#
# With --clean it writes build/clean/main.pdf instead: the same thesis without
# editing marks (no editing colors, no box explaining them, no title-candidates
# box). This is the PDF version on the website (main.pdf at the repository
# root). Only a staged copy of main.tex turns the marks off; the switches in
# src/ stay as they are.
set -e
cd "$(dirname "$0")/.."
CLEAN=
[ "$1" = --clean ] && CLEAN=1
if [ -n "$CLEAN" ]; then
  STAGE=build/stage-clean OUT=build/clean
else
  STAGE=build/stage OUT=build
fi
mkdir -p "$STAGE" "$OUT"
for f in src/*; do
  name=$(basename "$f")
  [ "$name" = refs.bib ] && continue
  [ -n "$CLEAN" ] && [ "$name" = main.tex ] && continue
  ln -sfn "../../$f" "$STAGE/$name"
done
python3 -I tools/expand_bib_strings.py src/refs.bib "$STAGE/refs.bib"
if [ -n "$CLEAN" ]; then
  rm -f "$STAGE/main.tex"   # never write through an old symlink into src/
  python3 -I - src/main.tex "$STAGE/main.tex" <<'EOF'
import re, sys
src, dst = sys.argv[1:]
text = open(src, encoding='utf-8').read()

def swap(pattern, replacement):
    global text
    text, n = re.subn(pattern, replacement, text, flags=re.M)
    if n != 1:
        sys.exit(f'build-local.sh --clean: {src} should match {pattern!r} once, matched {n} times')

# no title-candidates box
swap(r'^\\showtitleoptionstrue[ \t\r]*$', r'\\showtitleoptionsfalse')
# no editing colors and no box explaining them: override what universalmacro.tex sets
swap(r'^(\\input\{src/universalmacro\})[ \t\r]*$',
     r'\1\n\\showeditsfalse\\DeclareRobustCommand{\\rvnew}[1]{#1}\\DeclareRobustCommand{\\rvadapt}[1]{#1}')
open(dst, 'w', encoding='utf-8').write(text)
EOF
fi
tectonic -X compile "$STAGE/main.tex" --outdir "$OUT" --keep-logs --keep-intermediates \
  -Z search-path=. -Z search-path=src
# label numbers for the HTML version (footer.html reads thesis-labels.js)
if [ -z "$CLEAN" ]; then
  python3 -I tools/make-label-map.py build/main.aux thesis-labels.js
fi
