"""Write a copy of a .bib file with its @string macros expanded into the fields.

Used only for local Tectonic builds (tools/build-local.sh). Tectonic 0.17's
built-in BibTeX drops every space inside an @string value, so cryptobib venues
and editors come out as "EdgarR.WeipplandStefan..." and overflow the margin.
Literal field values are not affected, so expanding the macros first gives the
same bibliography that standard BibTeX produces from the original file.

Macros the .bib does not define (month names such as `oct`, which come from the
.bst style) are left in place.

usage: python3 -I tools/expand_bib_strings.py src/refs.bib build/stage/refs.bib
"""
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
text = open(src, encoding='utf-8', errors='surrogateescape').read()

macros = {}          # lower-case name -> list of parts: ('lit', s) or ('mac', name)
IDENT = re.compile(r'[^\s"#%\'(),={}]+')


def skip_ws(s, i):
    while i < len(s) and s[i].isspace():
        i += 1
    return i


def balanced(s, i, close):
    """s[i] is just after an opening delimiter; return index of the matching close."""
    depth = 0
    while i < len(s):
        c = s[i]
        if c == '{':
            depth += 1
        elif c == '}':
            if depth == 0 and close == '}':
                return i
            depth -= 1
        elif c == close and depth == 0:
            return i
        i += 1
    raise ValueError('unbalanced')


def parse_value(s, i):
    """Parse `atom # atom # ...` starting at s[i]; return (parts, next index)."""
    parts = []
    while True:
        i = skip_ws(s, i)
        c = s[i]
        if c == '{':
            j = balanced(s, i + 1, '}')
            parts.append(('lit', s[i + 1:j]))
            i = j + 1
        elif c == '"':
            j = i + 1
            depth = 0
            while True:
                if s[j] == '{':
                    depth += 1
                elif s[j] == '}':
                    depth -= 1
                elif s[j] == '"' and depth == 0:
                    break
                j += 1
            parts.append(('lit', s[i + 1:j]))
            i = j + 1
        else:
            m = IDENT.match(s, i)
            word = m.group(0)
            i = m.end()
            if word.isdigit():
                parts.append(('lit', word))
            elif word.lower() in macros:
                parts.extend(macros[word.lower()])
            else:
                parts.append(('mac', word))
        i = skip_ws(s, i)
        if i < len(s) and s[i] == '#':
            i += 1
            continue
        return parts, i


def render(parts):
    """Merge adjacent literals; keep undefined macros as bare names."""
    out, buf = [], None
    for kind, val in parts:
        if kind == 'lit':
            buf = (buf or '') + val
        else:
            if buf is not None:
                out.append('{' + buf + '}')
                buf = None
            out.append(val)
    if buf is not None:
        out.append('{' + buf + '}')
    return ' # '.join(out) if out else '{}'


out = []
pos = 0
while True:
    at = text.find('@', pos)
    if at < 0:
        out.append(text[pos:])
        break
    out.append(text[pos:at])
    m = re.match(r'@\s*([A-Za-z]+)\s*([{(])', text[at:])
    if not m:
        out.append('@')
        pos = at + 1
        continue
    kind = m.group(1).lower()
    open_i = at + m.end()
    close = '}' if m.group(2) == '{' else ')'
    try:
        end = balanced(text, open_i, close)
    except ValueError:
        out.append(text[at:])
        break
    body = text[open_i:end]
    if kind == 'comment' or kind == 'preamble':
        out.append(text[at:end + 1])
    elif kind == 'string':
        nm = IDENT.match(body, skip_ws(body, 0))
        eq = skip_ws(body, nm.end())
        assert body[eq] == '=', body[:60]
        parts, _ = parse_value(body, eq + 1)
        macros[nm.group(0).lower()] = parts
        out.append(text[at:end + 1])          # keep the definition itself
    else:
        comma = body.find(',')
        key = body[:comma].strip()
        fields, i = [], comma + 1
        while True:
            i = skip_ws(body, i)
            if i >= len(body):
                break
            fm = IDENT.match(body, i)
            if not fm:
                break
            fname = fm.group(0)
            i = skip_ws(body, fm.end())
            assert body[i] == '=', (key, fname)
            parts, i = parse_value(body, i + 1)
            fields.append((fname, render(parts)))
            i = skip_ws(body, i)
            if i < len(body) and body[i] == ',':
                i += 1
        out.append('@%s{%s,\n%s\n}' % (m.group(1), key,
                   ',\n'.join('  %s = %s' % f for f in fields)))
    pos = end + 1

open(dst, 'w', encoding='utf-8', errors='surrogateescape').write(''.join(out))
