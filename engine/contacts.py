"""Contacts from vCard files (6 December 2026): the people the user already has, for the `;` mention list, e-mail
typing, autocorrect and voice. Importing this module reads nothing.

    Contacts.app: select the cards (⌘A), File > Export > Export vCard…, save into data/import/
    .venv/bin/python engine/contacts.py import     # data/import/*.vcf -> data/contacts.json, then the stores (counts only)
    .venv/bin/python engine/contacts.py stats      # counts only
    .venv/bin/python engine/contacts.py import --if-any --no-build   # the nightly job: only when an export file is there

Kept per person: name, nickname, e-mails, phones, address, company, role. Photos, notes, birthdays and every other
field are dropped. data/contacts.json is the store; engine/entities.py reads it as the `contacts` slice on its build,
so the people land in data/entities.json (the `;` list, "Ana's email"), data/names.json and known-words.txt
(autocorrect, voice). A card marked private in the user's fixes stays private there. Nothing here leaves the Mac, and
nothing is printed but counts.
"""
import hashlib
import json
import quopri
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

SYSTEM = 'contacts'
EMAIL = re.compile(r'^[^\s@<>(),;]+@[^\s@<>(),;]+\.[^\s@<>(),;]+$')
MAX_FILE = 64 << 20


def fold(s): return ' '.join(str(s or '').casefold().split())


def unfold(text):
    """vCard lines: a line that starts with a space or tab continues the one before; a quoted-printable value that
    ends in `=` continues on the next line."""
    out = []
    soft = False
    for line in text.replace('\r\n', '\n').replace('\r', '\n').split('\n'):
        if out and (line[:1] in (' ', '\t')): out[-1] += line[1:]; continue
        if out and soft: out[-1] = out[-1][:-1] + line
        else: out.append(line)
        soft = 'QUOTED-PRINTABLE' in out[-1].split(':', 1)[0].upper() and out[-1].endswith('=')
    return out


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
        charset = next((p.split('=', 1)[1] for p in up if p.startswith('CHARSET=')), 'utf-8')
        try: value = raw.decode(charset.lower())
        except (LookupError, UnicodeDecodeError): value = raw.decode('utf-8', 'ignore')
    return name, value


def one(value): return ' '.join(split_escaped(value, '\x00')[0].split())


def card(lines):
    """The lines of one VCARD -> a source record, or None when it names no one."""
    fn = org = role = uid = ''
    n, nick, emails, phones, addresses = [], [], [], [], []
    company = False
    for line in lines:
        name, value = prop(line)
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
    return {'system': SYSTEM, 'id': hashlib.sha1(key.encode()).hexdigest()[:12], 'kind': kind, 'name': name,
            'aliases': list(dict.fromkeys(aliases)), 'handles': handles,
            'org': org if kind == 'person' else '', 'role': role if kind == 'person' else '', 'facts': [], 'links': []}


def parse(text):
    """Every VCARD of a file's text, as source records. Broken cards are skipped."""
    out, cur = [], None
    for line in unfold(text):
        u = line.strip().upper()
        if u == 'BEGIN:VCARD': cur = []
        elif u == 'END:VCARD':
            if cur is not None:
                try: rec = card(cur)
                except Exception: rec = None
                if rec: out.append(rec)
            cur = None
        elif cur is not None: cur.append(line)
    return out


def merged(records):
    """One record per id (the same card in two export files), handles joined, first spelling kept."""
    by = {}
    for r in records:
        m = by.get(r['id'])
        if m is None: by[r['id']] = r; continue
        for k, vs in r['handles'].items():
            have = m['handles'].setdefault(k, [])
            have += [v for v in vs if v not in have]
        m['aliases'] += [a for a in r['aliases'] if a not in m['aliases']]
        m['org'] = m['org'] or r['org']; m['role'] = m['role'] or r['role']
    return sorted(by.values(), key=lambda r: (r['kind'], fold(r['name']), r['id']))


def read_file(path):
    path = Path(path)
    if path.stat().st_size > MAX_FILE: return []
    raw = path.read_bytes()
    for enc in ('utf-8-sig', 'utf-16'):
        try: return parse(raw.decode(enc))
        except UnicodeDecodeError: continue
    return parse(raw.decode('latin-1'))


def data_folder(data=None):
    if data is not None: return Path(data)
    from data_dir import data_dir
    return data_dir()


def import_folder(data=None, now=None):
    """data/import/*.vcf -> data/contacts.json (written whole; the export files are the source, so a card the user
    removed from them goes away). Returns counts only."""
    data = data_folder(data)
    files = sorted(p for p in (data / 'import').glob('*') if p.suffix.lower() in ('.vcf', '.vcard') and p.is_file())
    records, failed = [], 0
    for p in files:
        try: records += read_file(p)
        except OSError: failed += 1
    people = merged(records)
    store = {'version': 1, 'built': time.time() if now is None else now, 'files': len(files), 'people': people}
    out = data / 'contacts.json'
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_suffix('.tmp')
    tmp.write_text(json.dumps(store, ensure_ascii=False, indent=0) + '\n')
    tmp.chmod(0o600); tmp.replace(out)
    return dict(stats(store), files=len(files), unreadable=failed)


def load(data=None):
    try: store = json.loads((data_folder(data) / 'contacts.json').read_text())
    except (OSError, ValueError): return {}
    return store if isinstance(store, dict) else {}


def records(data=None):
    """The `contacts` slice for entities.build: the stored people as source records."""
    out = []
    for r in load(data).get('people') or []:
        if not isinstance(r, dict) or not r.get('name') or not r.get('id'): continue
        out.append({'system': SYSTEM, 'id': str(r['id']), 'kind': r.get('kind') if r.get('kind') in ('person', 'org') else 'person',
                    'name': str(r['name']), 'aliases': [a for a in r.get('aliases') or [] if isinstance(a, str)],
                    'handles': {k: [v for v in vs if isinstance(v, str)] for k, vs in (r.get('handles') or {}).items() if isinstance(vs, list)},
                    'org': str(r.get('org') or ''), 'role': str(r.get('role') or ''), 'facts': [], 'links': []})
    return out


def stats(store):
    people = [r for r in store.get('people') or [] if isinstance(r, dict)]
    has = lambda k: sum(1 for r in people if (r.get('handles') or {}).get(k))
    return {'people': sum(1 for r in people if r.get('kind') == 'person'), 'companies': sum(1 for r in people if r.get('kind') == 'org'),
            'with_email': has('email'), 'with_phone': has('phone'), 'with_company': sum(1 for r in people if r.get('org'))}


def rebuild(data=None):
    """The stores that read the contacts, in order: entities, then the names reference and its derived files."""
    import entities, names
    data = data_folder(data)
    store = entities.build(data=data, lines=entities.sent_rows(data / 'typed.jsonl'))
    n = names.build(data)
    return {'entities': len(store['records']), 'names': len(n['entries'])}


if __name__ == '__main__':
    cmd = sys.argv[1:2]
    if cmd == ['import'] and '--if-any' in sys.argv and not any(
            p.suffix.lower() in ('.vcf', '.vcard') for p in (data_folder() / 'import').glob('*')):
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
