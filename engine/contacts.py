"""Contacts from vCard files (6 December 2026): the people the user already has, for the `;` mention list, e-mail
typing, autocorrect and voice. Importing this module reads nothing.

    Contacts.app: select the cards (⌘A), File > Export > Export vCard…, save into data/import/
    .venv/bin/python engine/contacts.py import     # data/import/*.vcf -> data/contacts.json, then the stores (counts only)
    .venv/bin/python engine/contacts.py stats      # counts only
    .venv/bin/python engine/contacts.py import --if-any --no-build   # the nightly job: only when an export file is there

Kept per person: name, nickname, e-mails, phones, address, company, role. Photos, notes, birthdays and every other
field are dropped. data/contacts.json is the store; engine/entities.py reads it as the `contacts` slice on its build,
so the people land in data/entities.json (the `;` list, "Ana's email"), data/names.json and known-words.txt
(autocorrect, voice). A card marked private in the user's fixes stays private there; a card the export marks
CLASS:PRIVATE stays in data/contacts.json and reaches no other store. Only plain files of data/import/ itself are read
(never through a symlink), in one pass, under the caps below. Nothing here leaves the Mac, and nothing is printed but
counts.
"""
import hashlib
import io
import json
import os
import quopri
import re
import stat
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

SYSTEM = 'contacts'
EMAIL = re.compile(r'^[^\s@<>(),;]+@[^\s@<>(),;]+\.[^\s@<>(),;]+$')
# the only properties read; every other one (PHOTO, LOGO, SOUND, KEY, NOTE, BDAY…) is dropped line by line, never joined
KEPT = {'BEGIN', 'END', 'FN', 'N', 'NICKNAME', 'EMAIL', 'TEL', 'ORG', 'TITLE', 'ADR', 'UID', 'CLASS', 'X-ABSHOWAS'}
PROP_NAME = re.compile(r'(?:[A-Za-z0-9-]+\.)?([A-Za-z0-9-]+)')
SUFFIXES = ('.vcf', '.vcard')
MAX_FILE = 64 << 20       # one export file, bytes
MAX_TOTAL = 128 << 20     # all the export files of one import, bytes
MAX_LINE = 8192           # one unfolded property, characters; a longer one is dropped
MAX_CARDS = 50000         # cards in one file
MAX_CARD_LINES = 400      # kept properties of one card
MAX_VALUES = 50           # aliases, and handles of one kind, of one merged person
# what unfold yields in place of a CLASS property it had to drop: the card's privacy is then unknown, so parse drops the
# card. Not a kept property name, so a file cannot write it in; if it could, the only effect is a card not imported.
LOST_CLASS = 'X-DRAFTER-LOST:CLASS'
# the text encodings a quoted-printable value may name; anything else (unicode_escape, rot13, zlib…) is not text
CHARSETS = {'utf-8': 'utf-8', 'utf8': 'utf-8', 'us-ascii': 'ascii', 'ascii': 'ascii', 'iso-8859-1': 'latin-1', 'latin-1': 'latin-1',
            'latin1': 'latin-1', 'windows-1252': 'cp1252', 'cp1252': 'cp1252', 'windows-1251': 'cp1251', 'cp1251': 'cp1251',
            'koi8-u': 'koi8-u', 'koi8-r': 'koi8-r', 'iso-8859-5': 'iso-8859-5', 'iso-8859-2': 'iso-8859-2', 'windows-1250': 'cp1250'}


class TooBig(ValueError):
    """A file over a cap: skipped whole and counted, never read further."""


class BadText(ValueError):
    """A card whose text cannot be trusted or stored: an encoding that is not on the list, or a value that is not
    UTF-8 text (an unpaired surrogate). The card is dropped and counted; the import goes on."""


def storable(value):
    """True when the record or string can be written to the UTF-8 store."""
    try: json.dumps(value, ensure_ascii=False).encode('utf-8')
    except (UnicodeError, TypeError, ValueError): return False
    return True


def fold(s): return ' '.join(str(s or '').casefold().split())


def unfold(text):
    """The kept properties of a vCard text as whole lines, in one pass. A line that starts with a space or tab
    continues the one before; a quoted-printable value that ends in `=` continues on the next line. A property that is
    not kept, or that grows past MAX_LINE, is skipped piece by piece, so a photo costs nothing. The one property
    that may not be lost quietly is CLASS: when it goes over the cap, LOST_CLASS is yielded in its place."""
    parts, size, opened, keep, soft, qp, is_class = [], 0, False, False, False, False, False
    for raw in io.StringIO(text, newline=None):
        line = raw[:-1] if raw.endswith('\n') else raw
        if opened and (soft or line[:1] in (' ', '\t')):
            piece = line if soft else line[1:]
            soft = qp and piece.endswith('=')
            if keep:
                if soft: piece = piece[:-1]
                size += len(piece)
                if size > MAX_LINE:
                    keep, parts = False, []
                    if is_class: yield LOST_CLASS
                else: parts.append(piece)
            continue
        if keep and parts: yield ''.join(parts)
        m = PROP_NAME.match(line)
        qp = 'QUOTED-PRINTABLE' in line.split(':', 1)[0][:512].upper()
        soft = qp and line.endswith('=')
        is_class = bool(m) and m.group(1).upper() == 'CLASS'
        keep = bool(m) and m.group(1).upper() in KEPT and len(line) <= MAX_LINE
        if is_class and not keep: yield LOST_CLASS
        opened, size = True, len(line)
        parts = [line[:-1] if soft else line] if keep else []
    if keep and parts: yield ''.join(parts)


def split_escaped(value, sep):
    """"a\\;b;c" -> ["a;b", "c"] for sep ";": a backslash keeps the next character."""
    parts, cur, i = [], '', 0
    while i < len(value):
        c = value[i]
        if c == '\\' and i + 1 < len(value):
            n = value[i + 1]
            cur += '\n' if n in 'nN' else n
            i += 2; continue
        if c == sep: parts.append(cur); cur = ''
        else: cur += c
        i += 1
    parts.append(cur)
    return [' '.join(p.split()) if sep != '\n' else p for p in parts]


def prop(line):
    """One content line -> (NAME, value) with the group ("item1."), the parameters and the encoding taken off."""
    head, sep, value = line.partition(':')
    if not sep: return '', ''
    params = head.split(';')
    name = params[0].rsplit('.', 1)[-1].upper()
    up = [p.upper() for p in params[1:]]
    if any('QUOTED-PRINTABLE' in p for p in up):
        raw = quopri.decodestring(value.encode('latin-1', 'ignore'))
        named = next((p.split('=', 1)[1].strip().strip('"').lower() for p in up if p.startswith('CHARSET=')), 'utf-8')
        if named not in CHARSETS: raise BadText('charset')
        try: value = raw.decode(CHARSETS[named])
        except UnicodeDecodeError: value = raw.decode('utf-8', 'ignore')
    return name, value


def one(value): return ' '.join(split_escaped(value, '\x00')[0].split())


def card(lines):
    """The lines of one VCARD -> a source record, or None when it names no one."""
    fn = org = role = uid = ''
    n, nick, emails, phones, addresses = [], [], [], [], []
    company = private = False
    for line in lines:
        name, value = prop(line)
        if name == 'CLASS':   # anything but a plain PUBLIC is private: an odd, empty or mangled value fails closed
            private = private or value.strip().upper() != 'PUBLIC'
            continue
        if not value.strip(): continue
        if name == 'FN': fn = one(value)
        elif name == 'N': n = split_escaped(value, ';')
        elif name == 'NICKNAME': nick += [x for x in split_escaped(value, ',') if x]
        elif name == 'EMAIL':
            v = one(value)
            if EMAIL.match(v) and v.casefold() not in {e.casefold() for e in emails}: emails.append(v)
        elif name == 'TEL':
            v = one(value)
            if sum(c.isdigit() for c in v) >= 5 and v not in phones: phones.append(v)
        elif name == 'ORG': org = next((x for x in split_escaped(value, ';') if x), '')
        elif name == 'TITLE': role = one(value)
        elif name == 'ADR':
            # box; extended; street; city; region; postal code; country
            a = ', '.join(x for x in split_escaped(value, ';')[2:] if x)
            if a and a not in addresses: addresses.append(a)
        elif name == 'UID': uid = one(value)
        elif name == 'X-ABSHOWAS': company = value.strip().upper() == 'COMPANY'
    given = ' '.join(x for x in ((n[1:2] or ['']) + (n[0:1] or [''])) if x)   # N is family;given;…
    name = given or fn
    kind = 'person'
    if company or not name:
        if not org: return None
        name, kind = org, 'org'
    if not name or EMAIL.match(name) or not re.search(r'[^\W\d_]', name): return None
    aliases = [a for a in ([fn] if fold(fn) != fold(name) and kind == 'person' else []) + nick if a and fold(a) != fold(name)]
    key = uid or fold(name) + '|' + (emails[0].casefold() if emails else re.sub(r'\D', '', phones[0]) if phones else '')
    handles = {k: v for k, v in (('email', emails), ('phone', phones), ('address', addresses)) if v}
    rec = {'system': SYSTEM, 'id': hashlib.sha1(key.encode()).hexdigest()[:12], 'kind': kind, 'name': name,
           'aliases': list(dict.fromkeys(aliases)), 'handles': handles,
           'org': org if kind == 'person' else '', 'role': role if kind == 'person' else '', 'facts': [], 'links': []}
    if private: rec['private'] = True   # CLASS:PRIVATE / CONFIDENTIAL: kept in the store with its flag, never handed on
    if not storable(rec): raise BadText('text')
    return rec


def parse(text, max_cards=MAX_CARDS, counts=None):
    """Every VCARD of a file's text, as source records. Broken cards are skipped; a card with more than MAX_CARD_LINES
    read properties, or whose CLASS property was over the line cap, is dropped whole and counted in counts['overflow']
    (a privacy flag must never be lost to a cap); more than max_cards raises TooBig."""
    out, cur, n, over = [], None, 0, False
    for line in unfold(text):
        u = line.strip().upper()
        if u == 'BEGIN:VCARD':
            n += 1
            if n > max_cards: raise TooBig('cards')
            cur, over = [], False
        elif u == 'END:VCARD':
            if over:
                if counts is not None: counts['overflow'] = counts.get('overflow', 0) + 1
            elif cur is not None:
                try: rec = card(cur)
                except BadText:
                    rec = None
                    if counts is not None: counts['undecodable'] = counts.get('undecodable', 0) + 1
                except Exception: rec = None
                if rec: out.append(rec)
            cur, over = None, False
        elif cur is not None and not over:
            if u == LOST_CLASS or len(cur) >= MAX_CARD_LINES: over, cur = True, []
            else: cur.append(line)
    return out


def name_key(r): return r['kind'] + ':' + ' '.join(sorted(fold(r['name']).split()))


def merged(records):
    """(people, conflicts, trimmed). One record per id (the same card in two export files): handles joined, first spelling
    kept, private when any copy is. Cards that share an id (a UID) but not a name are different people, so they are
    kept apart, each under an id of its own, and the UID is counted as a conflict. One person keeps at most MAX_VALUES
    aliases and MAX_VALUES handles of a kind (the first ones); `trimmed` counts the people who had more."""
    groups = {}
    for r in records: groups.setdefault(r['id'], []).append(r)
    by, seen, conflicts, trimmed = {}, {}, 0, set()
    for gid, group in groups.items():
        apart = len({name_key(r) for r in group}) > 1
        conflicts += apart
        for r in group:
            rid = hashlib.sha1((gid + '|' + name_key(r)).encode()).hexdigest()[:12] if apart else gid
            m = by.get(rid)
            if m is None:
                m = by[rid] = dict(r, id=rid, aliases=[], handles={})
                seen[rid] = {}
            had = seen[rid]            # a set beside each ordered list: one lookup a value, however many copies
            for k, vs in list(r['handles'].items()) + [('aliases', r['aliases'])]:
                have = m['aliases'] if k == 'aliases' else m['handles'].setdefault(k, [])
                known = had.setdefault(k, set())
                for v in vs:
                    if v in known: continue
                    known.add(v)
                    if len(have) < MAX_VALUES: have.append(v)
                    else: trimmed.add(rid)
            m['org'] = m['org'] or r['org']; m['role'] = m['role'] or r['role']
            if r.get('private'): m['private'] = True
    return sorted(by.values(), key=lambda r: (r['kind'], fold(r['name']), r['id'])), conflicts, len(trimmed)


READ = os.O_RDONLY | os.O_NOFOLLOW | getattr(os, 'O_CLOEXEC', 0)


def open_folder(data):
    """A descriptor of data/import/ itself, never of what a link there points to. Every file is then listed and opened
    relative to it, so swapping the folder for a link later changes nothing. OSError when it is a link or not there."""
    return os.open(Path(data) / 'import', READ | getattr(os, 'O_DIRECTORY', 0))


def listing(folder):
    """(names, rejected) of an open import folder: its vCard files by name; a symlink and anything that is not a
    plain file are rejected and counted."""
    names, rejected = [], 0
    with os.scandir(folder) as it:
        for e in it:
            if Path(e.name).suffix.lower() not in SUFFIXES: continue
            if e.is_symlink() or not e.is_file(follow_symlinks=False): rejected += 1
            else: names.append(e.name)
    return sorted(names), rejected


def export_files(data):
    """(files, rejected): the vCard files of data/import/ itself. A linked folder is one rejection and no files."""
    imp = Path(data) / 'import'
    try: folder = open_folder(data)
    except OSError: return [], (1 if imp.is_symlink() else 0)
    try: names, rejected = listing(folder)
    except OSError: names, rejected = [], 0
    finally: os.close(folder)
    return [imp / n for n in names], rejected


def read_bytes(path, limit=MAX_FILE, dir_fd=None):
    """The file's bytes, opened without following a link (relative to the open folder `dir_fd` when given); a plain
    file only. Over the limit raises TooBig before anything is read."""
    fd = os.open(path, READ | getattr(os, 'O_NONBLOCK', 0), dir_fd=dir_fd)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode): raise OSError('not a plain file')
        if st.st_size > limit: raise TooBig('bytes')
        with os.fdopen(fd, 'rb') as f:
            fd = None
            raw = f.read(limit + 1)
    finally:
        if fd is not None: os.close(fd)
    if len(raw) > limit: raise TooBig('bytes')
    return raw


def decoded(raw):
    if raw[:2] in (b'\xff\xfe', b'\xfe\xff'):
        try: return raw.decode('utf-16')
        except UnicodeDecodeError: pass
    try: return raw.decode('utf-8-sig')
    except UnicodeDecodeError: return raw.decode('latin-1')


def read_file(path, limit=MAX_FILE, max_cards=MAX_CARDS):
    """(records, bytes read). Raises TooBig for a file over a cap, OSError for one that may not be read."""
    raw = read_bytes(path, limit)
    return parse(decoded(raw), max_cards), len(raw)


def data_folder(data=None):
    if data is not None: return Path(data)
    from data_dir import data_dir
    return data_dir()


def import_folder(data=None, now=None):
    """data/import/*.vcf -> data/contacts.json (written whole; the export files are the source, so a card the user
    removed from them goes away). Returns counts only: a file over a cap is `skipped`, a symlink is `rejected`, a UID
    shared by two names is one of `conflicts`, a card with too many properties or an over-long CLASS is one of `overflow` and is not kept, a person with more than
    MAX_VALUES aliases or handles of a kind is one of `trimmed`, a card in an encoding that is not on the list or with text that is not UTF-8 is one of
    `undecodable` and is not kept."""
    data = data_folder(data)
    names, rejected, records, failed, skipped, used, counts = [], 0, [], 0, 0, 0, {}
    try: folder = open_folder(data)
    except OSError: folder, rejected = None, (1 if (data / 'import').is_symlink() else 0)
    if folder is not None:
        try:
            names, rejected = listing(folder)
            for name in names:
                try:
                    raw = read_bytes(name, min(MAX_FILE, MAX_TOTAL - used), dir_fd=folder)
                    used += len(raw)             # charged as soon as it is read, whatever the parse then says
                    records += parse(decoded(raw), MAX_CARDS, counts)
                except TooBig: skipped += 1
                except OSError: failed += 1
        finally: os.close(folder)
    people, conflicts, trimmed = merged(records)
    kept = [r for r in people if storable(r)]   # one card must never stop the store being written
    counts['undecodable'] = counts.get('undecodable', 0) + len(people) - len(kept)
    people = kept
    store = {'version': 1, 'built': time.time() if now is None else now, 'files': len(names), 'people': people}
    out = data / 'contacts.json'
    out.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix='.contacts-', suffix='.tmp', dir=out.parent)   # 0600 from its first byte
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as f: f.write(json.dumps(store, ensure_ascii=False, indent=0) + '\n')
        os.replace(tmp, out)
    except BaseException:
        try: os.unlink(tmp)
        except OSError: pass
        raise
    return dict(stats(store), files=len(names), unreadable=failed, skipped=skipped, rejected=rejected, conflicts=conflicts,
                overflow=counts.get('overflow', 0), trimmed=trimmed, undecodable=counts.get('undecodable', 0))


def load(data=None):
    try: store = json.loads((data_folder(data) / 'contacts.json').read_text())
    except (OSError, ValueError): return {}
    return store if isinstance(store, dict) else {}


def records(data=None):
    """The `contacts` slice for entities.build: the stored people as source records. A private card stops here: it
    stays in data/contacts.json with its flag and reaches no other store, list, chip or card."""
    out = []
    for r in load(data).get('people') or []:
        if not isinstance(r, dict) or not r.get('name') or not r.get('id') or r.get('private'): continue
        out.append({'system': SYSTEM, 'id': str(r['id']), 'kind': r.get('kind') if r.get('kind') in ('person', 'org') else 'person',
                    'name': str(r['name']), 'aliases': [a for a in r.get('aliases') or [] if isinstance(a, str)],
                    'handles': {k: [v for v in vs if isinstance(v, str)] for k, vs in (r.get('handles') or {}).items() if isinstance(vs, list)},
                    'org': str(r.get('org') or ''), 'role': str(r.get('role') or ''), 'facts': [], 'links': []})
    return out


def stats(store):
    every = [r for r in store.get('people') or [] if isinstance(r, dict)]
    people = [r for r in every if not r.get('private')]
    has = lambda k: sum(1 for r in people if (r.get('handles') or {}).get(k))
    return {'people': sum(1 for r in people if r.get('kind') == 'person'), 'companies': sum(1 for r in people if r.get('kind') == 'org'),
            'with_email': has('email'), 'with_phone': has('phone'), 'with_company': sum(1 for r in people if r.get('org')),
            'private': len(every) - len(people)}


def rebuild(data=None):
    """The stores that read the contacts, in order: entities, then the names reference and its derived files."""
    import entities, names
    data = data_folder(data)
    store = entities.build(data=data, lines=entities.sent_rows(data / 'typed.jsonl'))
    n = names.build(data)
    return {'entities': len(store['records']), 'names': len(n['entries'])}


if __name__ == '__main__':
    cmd = sys.argv[1:2]
    if cmd == ['import'] and '--if-any' in sys.argv and not export_files(data_folder())[0]:
        print('contacts: no export file, the store is left as it is')
    elif cmd == ['import']:
        got = import_folder()
        print('contacts: ' + ', '.join(f'{v} {k}' for k, v in got.items()))
        if got['files'] == 0: print('no .vcf file in data/import/ (Contacts.app: File > Export > Export vCard…)')
        if '--no-build' not in sys.argv:
            try: print('rebuilt: ' + ', '.join(f'{v} {k}' for k, v in rebuild().items()))
            except Exception as e: print(f'stores not rebuilt ({type(e).__name__}); the nightly job will')
    elif cmd == ['stats']:
        print('contacts: ' + ', '.join(f'{v} {k}' for k, v in stats(load()).items()))
    else:
        print(__doc__)
