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
# The editing marks (editing colors, the box explaining them, the
# title-candidates box) are off in src/ since 2026-12-01, so build/main.pdf has
# none.
# With --clean it writes build/clean/main.pdf: the same thesis with the marks
# forced off, whatever src/ says. This is the PDF version on the website
# (main.pdf at the repository root).
# With --colors it writes build/colors/main.pdf: a review copy with the editing
# colors and the box explaining them turned on.
# Only a staged copy of main.tex changes; the switches in src/ stay as they are.
set -e
cd "$(dirname "$0")/.."
MODE=
case "$1" in --clean) MODE=clean ;; --colors) MODE=colors ;; esac
if [ -n "$MODE" ]; then
  STAGE=build/stage-$MODE OUT=build/$MODE
else
  STAGE=build/stage OUT=build
fi
mkdir -p "$STAGE" "$OUT"
for f in src/*; do
  name=$(basename "$f")
  [ "$name" = refs.bib ] && continue
  [ -n "$MODE" ] && [ "$name" = main.tex ] && continue
  ln -sfn "../../$f" "$STAGE/$name"
done
python3 -I tools/expand_bib_strings.py src/refs.bib "$STAGE/refs.bib"
if [ -n "$MODE" ]; then
  rm -f "$STAGE/main.tex"   # never write through an old symlink into src/
  python3 -I - "$MODE" src/main.tex "$STAGE/main.tex" <<'EOF'
import re, sys
mode, src, dst = sys.argv[1:]
text = open(src, encoding='utf-8').read()

def swap(pattern, replacement):
    global text
    text, n = re.subn(pattern, replacement, text, flags=re.M)
    if n != 1:
        sys.exit(f'build-local.sh --{mode}: {src} should match {pattern!r} once, matched {n} times')

# no title-candidates box, in either mode
swap(r'^\\showtitleoptions(true|false)[ \t\r]*$', r'\\showtitleoptionsfalse')
# editing colors and the box explaining them: override what universalmacro.tex sets
if mode == 'clean':
    marks = r'\\showeditsfalse\\DeclareRobustCommand{\\rvnew}[1]{#1}\\DeclareRobustCommand{\\rvadapt}[1]{#1}'
else:
    marks = (r'\\showeditstrue\\DeclareRobustCommand{\\rvnew}[1]{{\\color{blue}#1}}'
             r'\\DeclareRobustCommand{\\rvadapt}[1]{{\\color{orange!85!black}#1}}')
swap(r'^(\\input\{src/universalmacro\})[ \t\r]*$', r'\1\n' + marks)
open(dst, 'w', encoding='utf-8').write(text)
EOF
fi
tectonic -X compile "$STAGE/main.tex" --outdir "$OUT" --keep-logs --keep-intermediates \
  -Z search-path=. -Z search-path=src
# label numbers for the HTML version (footer.html reads thesis-labels.js)
if [ -z "$MODE" ]; then
  python3 -I tools/make-label-map.py build/main.aux thesis-labels.js
fi
