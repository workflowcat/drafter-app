#!/bin/zsh
# The Words (Dictionary) and Links & Files pages in Soft 2 keep main's exact click sizes and places for every control
# that changes stored data (a word's Learn, Ignore, Edit, Remove, the Add form, Undo) and every row action: the code
# that sizes and places them is main's. This compares the page and row views here and on origin/main after setting
# aside what only paints: colours (UIInk.x, the Soft 2 palette), drawn backgrounds and focus outlines (no room, no
# clicks), comments, and the Soft 2 parts that keep main's frame (S2PagePill = PagePillButton, S2PageSearchField =
# PageSearchField, S2PagePane(padding: 14) = PageCard; their sizes are measured by PREVIEW_ONLY=main). Any other
# difference fails. Usage: zsh tests/window_controls_vs_main.sh
set -e
root=${0:A:h:h}
ref=${REF:-origin/main}
tmp=$(mktemp -d -t window-controls)
trap 'rm -rf $tmp' EXIT
norm() {   # file, struct names...
  python3 - "$@" <<'EOF'
import re, sys
text = open(sys.argv[1]).read()
def block(name):
    m = re.search(r'(?m)^(?:private )?struct ' + re.escape(name) + r'\b[^{]*\{', text)
    if not m: sys.exit('no struct ' + name)
    i, depth = m.end(), 1
    while depth:
        c = text[i]; depth += (c == '{') - (c == '}'); i += 1
    return text[m.start():i]
def paren(s, start):   # index after the ')' matching the '(' at start
    depth, i = 0, start
    while True:
        c = s[i]; depth += (c == '(') - (c == ')'); i += 1
        if depth == 0: return i
out = []
for name in sys.argv[2:]:
    b = block(name)
    # drawn-only backgrounds: .background(...) with anything inside
    while True:
        k = b.find('.background(')
        if k < 0 or b[k:k + 14] == '.background(_)':
            # find a later one not yet replaced
            k = next((j for j in [m.start() for m in re.finditer(r'\.background\(', b)] if b[j:j + 14] != '.background(_)'), -1)
            if k < 0: break
        e = paren(b, k + len('.background'))
        b = b[:k] + '.background(_)' + b[e:]
    for line in b.split('\n'):
        t = line.strip()
        if not t or t.startswith('//'): continue
        if t in ('@Environment(\\.colorScheme) private var scheme', 'let p = S2Palette(scheme)'): continue
        if re.fullmatch(r'\.overlay \{ RoundedRectangle\(.*\)\.strokeBorder\(.*\) \}', t): continue   # focus outline
        t = re.sub(r'S2Palette\(scheme\)\[\.\w+\]|p\[\.\w+\]|UIInk\.\w+', 'C', t)
        t = t.replace('S2PageSearchField(', 'PageSearchField(').replace('S2PagePill(', 'PagePillButton(').replace('S2PagePane(padding: 14)', 'PageCard')
        t = re.sub(r'^return ', '', t)
        out.append(t)
print('\n'.join(out))
EOF
}
git -C $root show ${ref}:app/Dictionary.swift > $tmp/dict-main.swift
git -C $root show ${ref}:app/LinksView.swift > $tmp/links-main.swift
{ norm $tmp/dict-main.swift DictionaryView DictRow; norm $tmp/links-main.swift LinksView LinksHubRow } > $tmp/main.txt
{ norm $root/app/Dictionary.swift DictionaryView DictRow; norm $root/app/LinksView.swift LinksView LinksHubRow } > $tmp/here.txt
if diff -u $tmp/main.txt $tmp/here.txt > $tmp/diff.txt; then
  echo "window controls vs $ref: same, $(wc -l < $tmp/main.txt | tr -d ' ') lines (Words and Links pages and rows)"
else
  echo "window controls vs $ref: DIFFERENT"; cat $tmp/diff.txt; exit 1
fi
