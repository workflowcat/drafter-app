#!/bin/zsh
# The pages moved over to Soft 2 that hold controls changing settings or stored data keep main's exact click sizes and
# places for them: Words (Dictionary: a word's Learn, Ignore, Edit, Remove, the Add form, Undo), Links & Files (every
# row action), Screen (Resume, Refresh, Show, Copy, the privacy buttons), Settings (every switch, picker, slider,
# field and button, Connect a model included) and the Journal's row actions (copy, insert, delete, forget: the
# right-click menu, the open row's buttons, Save and Cancel, a transcript line's Save and Cancel, the Combine card). The code that sizes and places them is main's: this compares those
# views here and on origin/main after setting aside what only paints: colours (UIInk.x, Native colours, the Soft 2
# palette and S2Ink), drawn backgrounds (.background, shapes only on these pages: no room, no clicks), outlines
# (.overlay with a strokeBorder), the main button's painted face (.overlay holding S2MainFace: no clicks), comments, and the Soft 2 parts that keep main's frame (S2PagePill = PagePillButton,
# S2PageSearchField = PageSearchField, S2PageField = PageField, S2PagePane(padding: 14) = PageCard, S2SectionHead =
# PageSectionHead; their sizes are measured by PREVIEW_ONLY=main). Named rulings (`ruled`): the open row's Copy is the
# main button with Insert beside it (owner, 7 December 2026: the order only; the buttons, their sizes and keys are
# main's). Removed by a ruling (`removed`, owner, 7 December 2026, Soft 2 step 17): controls of the cut features
# (Rework, Pin, Actions, to-dos; AI summaries stay, owner, 8 December 2026), each named, dropped from main's side only
# (a ruling may name the lines that stand in their place here). Any other difference fails.
# Usage: zsh tests/window_controls_vs_main.sh
set -e
root=${0:A:h:h}
ref=${REF:-origin/main}
tmp=$(mktemp -d -t window-controls)
trap 'rm -rf $tmp' EXIT
norm() {   # file, struct names... ("*" = the whole file)
  python3 - "$@" <<'EOF'
import re, sys
text = open(sys.argv[1]).read()
def block(name):
    if name == '*': return text
    m = re.search(r'(?m)^(?:private )?struct ' + re.escape(name) + r'\b[^{]*\{', text)
    if not m: sys.exit('no struct ' + name)
    i, depth = m.end(), 1
    while depth:
        c = text[i]; depth += (c == '{') - (c == '}'); i += 1
    return text[m.start():i]
def close(s, i):   # index after the bracket matching the '(' or '{' at i
    o = s[i]; c = ')' if o == '(' else '}'
    depth = 0
    while True:
        depth += (s[i] == o) - (s[i] == c); i += 1
        if depth == 0: return i
def drop(b, word, only=None):   # removes .word(...) / .word { } / .word(args) { }, when `only` is in it (if given)
    out, k = '', 0
    for m in re.finditer(r'\.' + word + r'\b', b):
        if m.start() < k: continue
        j = m.end()
        while b[j] == ' ': j += 1
        if b[j] not in '({': continue
        e = close(b, j)
        t = e
        while t < len(b) and b[t] == ' ': t += 1
        if b[j] == '(' and t < len(b) and b[t] == '{': e = close(b, t)
        if only and only not in b[m.start():e]: continue
        if not only and ('Button' in b[m.start():e] or 'Keys(' in b[m.start():e]): continue   # a ground holding keys or buttons is compared
        out += b[k:m.start()]; k = e
    return out + b[k:]
# shown-only parts, named here and nowhere else: they hold no control (no click, no field), so they may change look
shown_only = {
    'peoplePills': (r'private var peoplePills: some View', 'a recording\'s people as entity pills, shown only'),
    'projectFact': (r'if !d\.project\.isEmpty', 'a recording\'s project as an entity pill, shown only'),
}
# rulings, named here and nowhere else: a line that differs from main's on purpose, mapped back to main's line
ruled = {
    'copyMain': (r'let raw = m\.actions\(it\), acts = StreamRules\.openRowOrder\(raw\.map\(\\\.word\)\)\.map \{ raw\[\$0\] \}',
                 'let acts = m.actions(it)',
                 "the open row: Copy is the main button, Insert beside it (owner's ruling of 7 December 2026); the same buttons, sizes and keys"),
}
# removed by a ruling, named here and nowhere else: a run of main's lines (one pattern a line) that is gone here on
# purpose. Only main's side drops them, and a ruling that no longer finds its lines in main fails the check.
removed = {
    'reworkSwitch': ([r'"⌥Tab reworks the selected text cloud Claude",'],
                     "Settings > Cloud: the ⌥Tab rework switch's search words (owner, 7 December 2026: Rework cut, step 17)"),
    'reworkRow': ([r'row\("⌥Tab reworks the selected text", s\.rework, sends: true, stat: LogStats\.rework, typing: true\) \{ \$0\.rework = \$1 \}'],
                  "Settings > Cloud: the ⌥Tab rework switch (owner, 7 December 2026: Rework cut, step 17)"),
    'pinMenu': ([r'if it\.doc == nil \{ Button\(\(it\.pinned \? "Unpin" : "Pin"\) \+ "  ⌘P"\) \{ m\.togglePin\(it\) \} \}'],
                "the Journal row's right-click Pin or Unpin (owner, 7 December 2026: Pin cut, step 17)"),
    'pinButton': ([r'if it\.doc == nil \{',
                   r'Button \{ m\.togglePin\(it\) \} label: .*key: "⌘P"\) \} icon: .*',
                   r'\.buttonStyle\(\.bordered\)\.help\(it\.pinned \? "Take it off the top of the Quick panel" : "Keep it on top of the Quick panel"\)',
                   r'\}'],
                  "the open row's Pin or Unpin button, ⌘P (owner, 7 December 2026: Pin cut, step 17)"),
    'promisesLoad': ([
              ([r'@Published private\(set\) var loadingPromises = false'],
               []),
              ([r'@Published private\(set\) var promisesError = ""'],
               []),
              ([r'private var promisesToken = UUID\(\)'],
               []),
              ([r'loadPromises\(\)'],
               []),
              ([r'contextToken = UUID\(\); promisesToken = UUID\(\); buildToken = UUID\(\)'],
               ['contextToken = UUID(); buildToken = UUID()']),
              ([r'loadingContext = false; loadingPromises = false; building = false',
                r'context = ""; shareSummary = ""; promises = \[\]'],
               ['loadingContext = false; building = false', 'context = ""; shareSummary = ""']),
              ([r'private var promises: \[EntityPromise\] = \[\]'],
               []),
              ([r'combined\.promises = promises'],
               []),
              ([r'func loadPromises\(\) \{',
                r'guard active else \{ return \}',
                r'promisesToken = UUID\(\)',
                r'let token = promisesToken, life = lifetime',
                r'promises = \[\]; promisesError = ""; loadingPromises = false; combine\(\)',
                r'guard !entity\.aliases\.isEmpty else \{ return \}',
                r'if preview \{',
                r'promises = EntityWorkspaceRules\.filterPromises\(\[\["id": "sample\-promise", "who": entity\.display,',
                r'"what": "Review the sample outline", "t": 1_800_000_000, "due": 1_800_086_400\]\], aliases: entity\.aliases\)',
                r'combine\(\); return',
                r'\}',
                r'loadingPromises = true',
                r'Engine\.shared\.get\("/promises"\) \{ \[weak self\] response in',
                r'guard let self, self\.active, self\.lifetime == life, self\.promisesToken == token else \{ return \}',
                r'self\.loadingPromises = false',
                r'guard let rows = response\?\["promises"\] as\? \[\[String: Any\]\] else \{ self\.promisesError = "Could not load promises\."; return \}',
                r'self\.promises = EntityWorkspaceRules\.filterPromises\(rows, aliases: self\.entity\.aliases\)',
                r'self\.combine\(\)',
                r'\}',
                r'\}'],
               [])],
                     "the person's workspace: loading the name's open promises (GET /promises), its state and Retry (owner, 7 December 2026: to-dos cut, step 17)"),
    'shareTodos': ([
              ([r'summary: s\.shareSummary, todos: s\.model\.promises\.map\(\\\.what\),',
                r'links: s\.model\.links\.map\(\\\.url\)\)\)',
                r'\}\.controlSize\(\.small\)\.help\("Copy role, facts, open items and links"\)'],
               ['summary: s.shareSummary, links: s.model.links.map(\.url)))', '}.controlSize(.small).help("Copy role, facts and links")'])],
                   "the workspace's Share notes: no open items from promises, its help says so (owner, 7 December 2026: to-dos cut, step 17)"),
    'promisesTab': ([
              ([r'case \.promises:',
                r'if s\.loadingPromises \{ status\("Loading promises…"\) \}',
                r'if !s\.promisesError\.isEmpty \{ retry\(s\.promisesError, action: s\.loadPromises\) \}',
                r'if content\.isEmpty, !s\.loadingPromises, s\.promisesError\.isEmpty \{ status\("No open promises for this name\."\) \}',
                r'LazyVStack\(alignment: \.leading, spacing: 0\) \{',
                r'ForEach\(content\.promises\) \{ promise in',
                r'HStack\(alignment: \.top, spacing: 10\) \{',
                r'Glyph\("check", size: 14\)\.foregroundStyle\(C\)',
                r'VStack\(alignment: \.leading, spacing: 4\) \{',
                r'Text\(promise\.what\)\.font\(NativeFont\.text\(14\)\)\.textSelection\(\.enabled\)',
                r'Text\(\[promise\.who, promise\.app\]\.filter \{ !\$0\.isEmpty \}\.joined\(separator: " · "\)\)',
                r'\.font\(NativeFont\.text\(12\)\)\.foregroundStyle\(C\)',
                r'\}',
                r'Spacer\(\)',
                r'if let due = promise\.due \{ Text\(date\(due\)\)\.font\(NativeFont\.mono\(11\)\)\.foregroundStyle\(C\) \}',
                r'\}\.padding\(\.vertical, 12\)',
                r'\}',
                r'\}',
                r'\}'],
               ['}'])],
                    "the workspace's Promises tab: Loading, Retry, the list (owner, 7 December 2026: to-dos cut, step 17)"),
}
# the unhappy states (hand-over step 18, coordinator's brief of 12 December 2026), named here and nowhere else: lines that
# only show (an empty page, an error's words, the character beside them) and main's lines in their place. Neither side
# may hold a control, and a pair that no longer finds its lines here fails the check.
unhappy = {
    'LinksView.swift': [
        (['if s.extracting { Text("Loading links and files…").font(NativeFont.text(14)).foregroundStyle(p[.g2]).padding(24).allowsHitTesting(false) }',
          'else { S2Empty(title: emptyText, state: none ? .asleep : .idle, size: none ? UnhappyRules.pageSize : UnhappyRules.foundSize, top: 0) }'],
         ['Text(s.extracting ? "Loading links and files…" : emptyText)', '.font(NativeFont.text(14)).foregroundStyle(p[.g2])', '.padding(24).allowsHitTesting(false)']),
        (['private var none: Bool { s.query.isEmpty && s.source == nil && s.host == nil }'], []),
        (['none ? "No links or files yet." : "No matching links or files."'],
         ['s.query.isEmpty && s.source == nil && s.host == nil ? "No links or files yet." : "No matching links or files."'])],
    'Names.swift': [(['.overlay { if s.rows.isEmpty { S2Empty(title: s.entries.isEmpty ? "Nothing here" : "Nothing matches", state: s.entries.isEmpty ? .asleep : .idle, size: UnhappyRules.foundSize, top: 0) } }'], [])],
    'Dictionary.swift': [(['.overlay { if s.shown.isEmpty { S2Empty(title: s.rows.isEmpty ? "Nothing here" : "Nothing matches", state: s.rows.isEmpty ? .asleep : .idle, size: UnhappyRules.foundSize, top: 0) } }'], [])],
    'InspectorView.swift': [
        (['let state = !snapshot.engineReady ? (InspectorRules.engineFailed(snapshot.engineInfo) ? "Not running" : "Loading") : snapshot.modelAsleep ? "Asleep" : "Ready"'], ['let state = !snapshot.engineReady ? "Loading" : snapshot.modelAsleep ? "Asleep" : "Ready"']),
        (['S2StateLight(ok: s.tone != .warn, color: dotColor, side: 10, mark: 32)'], ['Circle()', '.fill(dotColor)', '.frame(width: 10, height: 10)']),
        (['engineReady: !UnhappyPreview.missing,', 'engineInfo: UnhappyPreview.missing ? "engine failed: the model did not load" : "local-3b · 2.1 GB · 412 words",'],   # the preview's sample
         ['engineReady: true,', 'engineInfo: "local-3b · 2.1 GB · 412 words",'])],
    'Recordings.swift': [
        (['Group { if wide { wideLayout(proxy) } else { narrowLayout(proxy) } }', '.overlay(alignment: .bottom) { PageNotice(st: m.stream) }'], ['if wide { wideLayout(proxy) } else { narrowLayout(proxy) }']),   # the notice, 12 December 2026
        (['S2UnhappyMark(state: d.whyEmpty(warnings: m.warnings[d.id] ?? []).contains(where: \\.problem) ? .wrong : .asleep, size: 40)'], [])],
    'SettingsView.swift': [
        (['S2StateLight(ok: attention == 0, color: Color(nsColor: Native.ok))'], ['Circle().fill(Color(nsColor: attention == 0 ? Native.ok : Native.warn)).frame(width: 7, height: 7)']),
        (['let ax = m.preview ? !UnhappyPreview.missing : Focus.trusted()', 'let scr = m.preview ? !UnhappyPreview.missing : Screen.allowed',   # the preview's permissions
          'let cal = m.preview ? !UnhappyPreview.missing : EKEventStore.authorizationStatus(for: .event) == .fullAccess'],
         ['let ax = m.preview ? true : Focus.trusted()', 'let scr = m.preview ? true : Screen.allowed',
          'let cal = m.preview ? true : EKEventStore.authorizationStatus(for: .event) == .fullAccess']),
        (['S2UnhappyMark(state: .idle, size: UnhappyRules.foundSize, calm: false).padding(.bottom, 4)'], []),
        (['init(advanced: Bool = false, search: String = "") {', '_advanced = State(initialValue: advanced); _search = State(initialValue: search)'],   # the preview's search word
         ['init(advanced: Bool = false) {', '_advanced = State(initialValue: advanced)'])],
    'TopicTidyView.swift': [
                            (['LazyVStack(alignment: .leading, spacing: 4) {', 'ForEach(topics) { cluster in'],   # centred on the sheet, 12 December 2026
                             ['LazyVStack(alignment: .leading, spacing: 4) {', 'if topics.isEmpty { empty("No topics to consolidate", glyph: "folder") }', 'ForEach(topics) { cluster in']),
                            (['.overlay(alignment: .top) { if topics.isEmpty { empty("No topics to consolidate", glyph: "folder") } }'], []),
                            (['S2Empty(title: title, state: glyph == "check" ? .done : .asleep, size: UnhappyRules.foundSize, top: 40)'],
                             ['HStack(spacing: 8) {', 'Glyph(glyph, size: 16)', 'Text(title).font(NativeFont.text(13))', '}.foregroundStyle(S2Ink.g2).padding(.vertical, 24)'])],
    'NamesTidyView.swift': [(['Text(s.notice.isEmpty ? "Changes are saved." : s.notice)'],   # words, 12 December 2026
                              ['Text(s.notice.isEmpty ? "Changes save to names-edits.json and survive rebuilds." : s.notice)']),
                             (['S2Empty(title: title, state: glyph == "check" ? .done : .asleep, size: UnhappyRules.foundSize, top: 40)'],
                             ['HStack(spacing: 8) {', 'Glyph(glyph, size: 16)', 'Text(title).font(NativeFont.text(13))', '}', '.foregroundStyle(S2Ink.g2)', '.padding(.vertical, 24)'])],
    'EntityWorkspaceView.swift': [(['.accessibilityLabel("Level \\(level.rawValue), \\(level.label)")'],   # Name, One line, Full
                                   ['.accessibilityLabel("Level \\(level.rawValue), \\(level.label.dropFirst(3))")']),
                                  (['S2ListStatus(text).font(NativeFont.text(13)).foregroundStyle(S2Ink.g2).padding(.vertical, 12)'],
                                   ['Text(text).font(NativeFont.text(13)).foregroundStyle(S2Ink.g2).padding(.vertical, 12)'])],
}
import os
COLOUR = r'Color\(nsColor: Native\.\w+\)|S2Palette\(scheme\)\[\.\w+\]|p\[\.\w+\]|UIInk\.\w+|S2Ink\.\w+'
def calm(lines, name):
    for here, main in unhappy.get(name, []):
        here, main = [[re.sub(COLOUR, 'C', l) for l in side] for side in (here, main)]
        for l in here + main:
            if re.search(r'Button|onTap|Toggle|TextField|Picker|[gG]esture|keyboardShortcut|Pill\(|onSubmit', l): sys.exit('an unhappy pair holds a control: ' + l)
        for i in range(len(lines) - len(here) + 1):
            if lines[i:i + len(here)] == here: lines[i:i + len(here)] = main; break
        else: sys.exit('unhappy pair in ' + name + ' finds nothing here: ' + here[0])
    return lines
def unrule(lines):   # a ruling is one run of main's lines, or a list of (run, the lines here put in its place)
    for key, (spec, _) in removed.items():
        if key not in want: continue
        for pats, here in (spec if spec and isinstance(spec[0], tuple) else [(spec, [])]):
            for i in range(len(lines) - len(pats) + 1):
                if all(re.fullmatch(p, lines[i + k]) for k, p in enumerate(pats)):
                    lines[i:i + len(pats)] = here; break
            else:
                sys.exit('ruling ' + key + ' finds nothing in main')
    return lines
side = os.environ.get('SIDE', '')
want = set(os.environ.get('RULES', '').split())
def cut(b, pat):
    m = re.search(pat, b)
    if not m: return b
    j = b.index('{', m.end())
    return b[:m.start()] + b[close(b, j):]
out = []
for name in sys.argv[2:]:
    b = block(name)
    if name == 'DocView':
        for pat, _ in shown_only.values(): b = cut(b, pat)
    b = '\n'.join(l for l in b.split('\n') if not l.strip().startswith('//'))
    b = drop(b, 'background')
    b = drop(b, 'overlay', 'strokeBorder')
    b = drop(b, 'overlay', 'S2MainFace(')   # the main button's Soft 2 face: paints over main's system button, no clicks
    for line in b.split('\n'):
        t = line.strip()
        if not t: continue
        if re.fullmatch(r'@Environment\(\\\.colorScheme\) (private )?var scheme', t) or t == 'let p = S2Palette(scheme)': continue
        t = re.sub(COLOUR, 'C', t)
        for a, b2 in [('S2PageSearchField(', 'PageSearchField('), ('S2PagePill(', 'PagePillButton('), ('S2PagePane(padding: 14)', 'PageCard'),
                      ('S2SectionHead(', 'PageSectionHead('), ('S2Notice(', 'Text('),   # a message, the character before it when it is an error
                      ('S2PageField(', 'PageField(')]:
            t = t.replace(a, b2)
        t = re.sub(r'S2PagePane\(padding: (\d+)\)', lambda x: 'PageCard(padding: ' + x.group(1) + ')', t)
        t = re.sub(r'^return ', '', t)
        for pat, main_line, _ in ruled.values():
            if re.fullmatch(pat, t): t = main_line
        out.append(t)
if side == 'main': out = unrule(out)
else: out = calm(out, os.path.basename(sys.argv[1]))
print('\n'.join(out))
EOF
}
pages=(
  "app/Dictionary.swift DictionaryView DictRow"
  "app/LinksView.swift LinksView LinksHubRow"
  "app/InspectorView.swift *"
  "app/SettingsView.swift * @reworkSwitch @reworkRow"
  "app/TapeSettings.swift *"
  "app/ModelSettings.swift *"
  "app/ParitySettings.swift *"
  "app/VoiceStyleSettings.swift *"
  "app/Connect.swift ConnectSection"
  "app/Names.swift *"
  "app/NamesTidyView.swift *"
  "app/TopicTidyView.swift *"
  "app/EntityWorkspaceView.swift * @promisesLoad @shareTodos @promisesTab"
  "app/Recordings.swift DocView DetailsSheet PersonSheet"
  "app/Stream.swift RowMenu ActionRow EditorButtons TurnLine CombineCard @pinMenu @pinButton"
)
: > $tmp/main.txt; : > $tmp/here.txt
for spec in $pages; do
  set -- ${=spec}
  f=$1; shift
  names=(); rules=()
  for a in "$@"; do if [[ $a == @* ]]; then rules+=(${a#@}); else names+=($a); fi; done
  git -C $root show ${ref}:$f > $tmp/main.swift
  { echo "== $f"; SIDE=main RULES="$rules" norm $tmp/main.swift $names } >> $tmp/main.txt
  { echo "== $f"; norm $root/$f $names } >> $tmp/here.txt
done
nrules=${#${(M)${(z)${(j: :)pages}}:#@*}}
if diff -u $tmp/main.txt $tmp/here.txt > $tmp/diff.txt; then
  echo "window controls vs $ref: same, $(wc -l < $tmp/main.txt | tr -d ' ') lines (Words, Links, Screen, Settings, Names, the Tidy sheets, the workspace, a recording, the Journal's row actions); rulings (owner, 7 December 2026): the open row's Copy main, Insert beside it; removed with the step 17 cuts: $nrules rulings"
else
  echo "window controls vs $ref: DIFFERENT"; cat $tmp/diff.txt; exit 1
fi
