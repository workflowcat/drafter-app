"""Contacts from vCard files (engine/contacts.py) into the entity store, the names reference, autocorrect's known words
and the voice reader's names. Made-up people in a temporary folder only. No personal file, server, app or model.

    .venv/bin/python -B tests/test_contacts.py
"""
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'engine'))
import contacts
import entities
import names
import voice_names

VCF = """BEGIN:VCARD\r
VERSION:3.0\r
N:Example;Ana;;;\r
FN:Ana Example\r
NICKNAME:Anchik\r
ORG:Sample Studio;Design\r
TITLE:designer\r
item1.EMAIL;type=INTERNET;type=WORK;type=pref:ana@example.test\r
EMAIL;type=HOME:Ana.Home@example.test\r
EMAIL:ana@example.test\r
TEL;type=CELL;type=VOICE;type=pref:+380 44 555 0100\r
item2.ADR;type=WORK:;;Sample st 1\\, office 2;Kyiv;;01001;Ukraine\r
NOTE:a note that must not be kept\r
PHOTO;ENCODING=b;TYPE=JPEG:/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJ\r
 CQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL\r
UID:made-up-1\r
END:VCARD\r
BEGIN:VCARD
VERSION:3.0
N:Зразок;Тарас;;;
FN:Тарас Зразок
TEL:+380 67 000 0000
END:VCARD
BEGIN:VCARD
VERSION:3.0
N:;;;;
FN:Made-up Legal
ORG:Made-up Legal;
X-ABShowAs:COMPANY
EMAIL:office@example.test
END:VCARD
BEGIN:VCARD
VERSION:3.0
FN:nobody@example.test
EMAIL:nobody@example.test
END:VCARD
BEGIN:VCARD
VERSION:2.1
N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=D0=9A=D0=B2=D1=96=D1=82=D0=BA=D0=B0;=D0=9E=D0=BB=D0=B5=D0=BD=
=D0=B0;;;
TEL;CELL:+380 50 000 0001
END:VCARD
BEGIN:VCARD
VERSION:3.0
N:Broken
"""


class Parse(unittest.TestCase):
    def setUp(self):
        self.recs = contacts.parse(VCF)
        self.by = {r['name']: r for r in self.recs}

    def test_people_and_fields(self):
        self.assertEqual(sorted(self.by), ['Ana Example', 'Made-up Legal', 'Олена Квітка', 'Тарас Зразок'])
        a = self.by['Ana Example']
        self.assertEqual(a['kind'], 'person')
        self.assertEqual(a['handles']['email'], ['ana@example.test', 'Ana.Home@example.test'], 'each address once, as written')
        self.assertEqual(a['handles']['phone'], ['+380 44 555 0100'])
        self.assertEqual(a['handles']['address'], ['Sample st 1, office 2, Kyiv, 01001, Ukraine'])
        self.assertEqual((a['org'], a['role'], a['aliases']), ('Sample Studio', 'designer', ['Anchik']))

    def test_nothing_else_is_kept(self):
        text = json.dumps(self.recs, ensure_ascii=False)
        self.assertNotIn('must not be kept', text)
        self.assertNotIn('/9j/', text)
        self.assertEqual(set(self.by['Ana Example']), {'system', 'id', 'kind', 'name', 'aliases', 'handles', 'org', 'role', 'facts', 'links'})

    def test_company_card_and_nameless(self):
        self.assertEqual(self.by['Made-up Legal']['kind'], 'org')
        self.assertNotIn('nobody@example.test', self.by, 'an address is not a name')

    def test_quoted_printable_and_cyrillic(self):
        self.assertEqual(self.by['Олена Квітка']['handles']['phone'], ['+380 50 000 0001'])
        self.assertEqual(self.by['Тарас Зразок']['aliases'], [])

    def test_ids_are_stable(self):
        again = {r['name']: r['id'] for r in contacts.parse(VCF)}
        self.assertEqual(again, {r['name']: r['id'] for r in self.recs})
        self.assertEqual(len(set(again.values())), len(again))

    def test_escapes(self):
        self.assertEqual(contacts.split_escaped(r'a\;b;c\, d;', ';'), ['a;b', 'c, d', ''])
        self.assertEqual(contacts.prop('item3.EMAIL;type=INTERNET:x@example.test'), ('EMAIL', 'x@example.test'))


class Stores(unittest.TestCase):
    """The import folder -> contacts.json -> entities.json -> names.json, known-words.txt and the voice names."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.data = Path(self.tmp.name)
        thes = self.data / 'thesaurus'; thes.mkdir()
        (thes / 'th_uk_UA.dat').write_text('UTF-8\nквітка|1\n(ім.)|цвіт\nзразок|1\n|взірець\n')
        old = os.environ.get('DRAFTER_THESAURUS'); os.environ['DRAFTER_THESAURUS'] = str(thes)
        self.addCleanup(lambda: os.environ.pop('DRAFTER_THESAURUS') if old is None else os.environ.__setitem__('DRAFTER_THESAURUS', old))
        (self.data / 'import').mkdir()
        (self.data / 'import' / 'all.vcf').write_text(VCF)
        (self.data / 'import' / 'again.VCF').write_text(VCF.split('END:VCARD')[0].replace('ana@example.test', 'ana.second@example.test') + 'END:VCARD\n')
        (self.data / 'import' / 'notes.txt').write_text('not a card')
        self.counts = contacts.import_folder(self.data, now=1)

    def test_import_counts_and_merge(self):
        self.assertEqual(self.counts, {'people': 3, 'companies': 1, 'with_email': 2, 'with_phone': 3, 'with_company': 1, 'private': 0,
                                       'files': 2, 'unreadable': 0, 'skipped': 0, 'rejected': 0, 'conflicts': 0, 'overflow': 0, 'trimmed': 0, 'undecodable': 0})
        ana = next(r for r in contacts.load(self.data)['people'] if r['name'] == 'Ana Example')
        self.assertEqual(ana['handles']['email'], ['ana.second@example.test', 'Ana.Home@example.test', 'ana@example.test'], 'one card from two files')
        self.assertEqual((self.data / 'contacts.json').stat().st_mode & 0o777, 0o600)

    def test_a_removed_file_removes_its_people(self):
        for p in (self.data / 'import').glob('*'): p.unlink()
        self.assertEqual(contacts.import_folder(self.data)['people'], 0)
        self.assertEqual(contacts.records(self.data), [])

    def build(self):
        store = entities.build(data=self.data, now=1794000000, ordinary=set())
        return store, {r['name']: r for r in store['records']}

    def test_entities_take_the_contacts(self):
        store, by = self.build()
        a = by['Ana Example']
        self.assertEqual((a['kind'], a['org'], a['who']), ('person', 'Sample Studio', 'designer, at Sample Studio'))
        self.assertEqual(a['targets']['mail'], 'ana.second@example.test')
        self.assertFalse(a.get('cards_only'), 'a contact is a person to name, not a card only')
        self.assertIn([store['records'].index(a), 'name'], store['surfaces']['ana example'])
        self.assertIn('тараса', store['surfaces'], 'a case form of a contact is a surface')
        self.assertEqual(by['Made-up Legal']['kind'], 'org')

    def test_a_callers_slices_are_left_alone(self):
        store = entities.build(data=self.data, now=1794000000, ordinary=set(), slices={}, write=False)
        self.assertEqual(store['records'], [])

    def test_no_contacts_file(self):
        (self.data / 'contacts.json').unlink()
        self.assertEqual(entities.build(data=self.data, now=1794000000, ordinary=set(), write=False)['records'], [])

    def test_names_known_words_and_voice(self):
        self.build()
        store = names.build(self.data)
        known = set((self.data / 'known-words.txt').read_text().split())
        for w in ('Ana', 'Example', 'Anchik', 'Тарас', 'Зразок', 'Тараса', 'Тарасові', 'Олена', 'Квітка', 'Олені'):
            self.assertIn(w, known, w)
        self.assertEqual(sorted(store['snap']), ['Олена', 'Тарас'], 'never an ordinary word: "example", "квітка", "зразок"')
        voice_names._CACHE.update(mtime=None)
        terms, _ = voice_names.load_vocab(self.data)
        for w in store['snap']: self.assertIn(w, terms)
        self.assertEqual(voice_names.snap_text('write to тарас зразок and ana example today', terms, fuzzy=False),
                         'write to Тарас зразок and ana example today', 'the noun keeps its small letter')

    def test_snap_leaves_ordinary_words(self):
        store = {'entries': [
            {'kind': 'person', 'latin': 'Grant Harbor', 'uk': 'Роман Зразок', 'common': []},
            {'kind': 'person', 'latin': 'Mila Quillon', 'uk': '', 'common': ['quillon']},
            {'kind': 'person', 'latin': 'Hidden Sentinel', 'uk': '', 'hidden': True},
            {'kind': 'person', 'latin': 'Taras Zrazok', 'uk': 'Тарас Взірець', 'auto': ['latin']},
            {'kind': 'project', 'latin': 'Bramblix', 'uk': ''}]}
        self.assertEqual(names.voice_snap(store, ordinary={'grant', 'harbor'}, uk=set()), ['Зразок', 'Тарас', 'Взірець'])
        self.assertEqual(names.voice_snap(store, ordinary={'grant', 'harbor'}, uk={'зразок', 'взірець'}), ['Тарас'],
                         'a surname that is a Ukrainian noun is never snapped')
        self.assertEqual(names.voice_snap(store, ordinary={'grant'}, uk=None), ['Harbor'], 'no Ukrainian list: no Cyrillic word')

    def test_a_hint_is_not_a_snap_term(self):
        used = {'lines': 3}
        store = {'entries': [
            {'kind': 'person', 'latin': '', 'uk': 'Квітка', 'common': [], 'context': used},        # a name that is a noun
            {'kind': 'project', 'latin': 'Bramblix', 'uk': '', 'common': [], 'context': used},
            {'kind': 'project', 'latin': 'Harbor', 'uk': '', 'common': [], 'context': used},         # an ordinary English word
            {'kind': 'company', 'latin': 'Sample Studio', 'uk': '', 'common': [], 'context': used},  # two words: a hint only
            {'kind': 'person', 'latin': 'Mila Quillon', 'uk': '', 'common': []}]}
        self.assertEqual(names.voice_hint(store), ['Квітка', 'Bramblix', 'Harbor', 'Sample Studio'])
        snap = names.voice_snap(store, ordinary={'harbor'}, uk={'квітка'})
        self.assertEqual(snap, ['Bramblix', 'Quillon'], 'the guard covers every term, a hint too')
        (self.data / 'names.json').write_text(json.dumps({'voice': names.voice_hint(store), 'snap': snap}, ensure_ascii=False))
        voice_names._CACHE.update(mtime=None)
        terms, _ = voice_names.load_vocab(self.data)
        self.assertEqual(terms, snap, 'the reader takes its names from `snap` alone')
        self.assertEqual(voice_names.snap_text('квітка на столі, bramblix in the harbor', terms, fuzzy=False), 'квітка на столі, Bramblix in the harbor')
        (self.data / 'names.json').write_text(json.dumps({'voice': ['Квітка', 'Bramblix']}, ensure_ascii=False))   # a store from before `snap`
        voice_names._CACHE.update(mtime=None)
        self.assertEqual(voice_names.load_vocab(self.data)[0], [], 'no unguarded fallback')

    def test_no_thesaurus_file(self):
        os.environ['DRAFTER_THESAURUS'] = str(self.data / 'nowhere')
        self.assertIsNone(names._uk_words())
        os.environ['DRAFTER_THESAURUS'] = str(self.data / 'thesaurus')
        self.assertEqual(names._uk_words(), {'квітка', 'зразок'})



def vcard(name, *lines):
    family, _, given = name.partition(' ')
    return '\n'.join(['BEGIN:VCARD', 'VERSION:3.0', f'N:{family};{given};;;', f'FN:{given} {family}'.strip(), *lines, 'END:VCARD']) + '\n'


class Review(unittest.TestCase):
    """What the outside review asked for: private cards, links out of the folder, a shared UID, the temporary file, caps."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.data = self.root / 'data'
        (self.data / 'import').mkdir(parents=True)

    def put(self, name, text): (self.data / 'import' / name).write_text(text)

    def test_a_private_card_stops_at_the_store(self):
        self.put('a.vcf', vcard('Secretov Pavlo', 'CLASS:PRIVATE', 'EMAIL:pavlo@example.test')
                 + vcard('Hushko Mira', 'class:confidential', 'TEL:+380 50 000 0002') + vcard('Openko Ana', 'CLASS:PUBLIC', 'EMAIL:ana@example.test'))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['private'], got['with_email']), (1, 2, 1))
        stored = {r['name']: r.get('private', False) for r in contacts.load(self.data)['people']}
        self.assertEqual(stored, {'Pavlo Secretov': True, 'Mira Hushko': True, 'Ana Openko': False}, 'the flag is kept')
        self.assertEqual([r['name'] for r in contacts.records(self.data)], ['Ana Openko'])
        store = entities.build(data=self.data, now=1794000000, ordinary=set())
        n = names.build(self.data)
        everything = (json.dumps(store, ensure_ascii=False) + json.dumps(n, ensure_ascii=False) + (self.data / 'known-words.txt').read_text()).casefold()
        for w in ('secretov', 'pavlo', 'hushko', 'mira', '0002'): self.assertNotIn(w, everything, w)
        self.assertIn('openko', everything)

    def test_private_wins_when_two_files_hold_the_card(self):
        self.put('a.vcf', vcard('Secretov Pavlo', 'UID:u1', 'EMAIL:pavlo@example.test'))
        self.put('b.vcf', vcard('Secretov Pavlo', 'UID:u1', 'CLASS:PRIVATE'))
        self.assertEqual(contacts.import_folder(self.data, now=1)['private'], 1)
        self.assertEqual(contacts.records(self.data), [])

    def test_links_out_of_the_folder_are_not_read(self):
        outside = self.root / 'outside'; outside.mkdir()
        (outside / 'far.vcf').write_text(vcard('Farko Olha', 'EMAIL:olha@example.test'))
        os.symlink(outside / 'far.vcf', self.data / 'import' / 'link.vcf')
        os.symlink(outside, self.data / 'import' / 'folder.vcf')
        (self.data / 'import' / 'dir.vcf').mkdir()
        self.put('real.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['files'], got['rejected'], got['people']), (1, 3, 1))
        self.assertEqual([r['name'] for r in contacts.load(self.data)['people']], ['Ivan Nearko'])
        with self.assertRaises(OSError): contacts.read_bytes(self.data / 'import' / 'link.vcf')

    def test_a_linked_import_folder_is_not_read(self):
        outside = self.root / 'outside'; outside.mkdir()
        (outside / 'far.vcf').write_text(vcard('Farko Olha', 'EMAIL:olha@example.test'))
        (self.data / 'import').rmdir()
        os.symlink(outside, self.data / 'import')
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['files'], got['rejected'], got['people']), (0, 1, 0))

    def test_a_shared_uid_with_another_name_stays_apart(self):
        self.put('a.vcf', vcard('Goodko Ana', 'UID:same', 'EMAIL:ana@example.test', 'TEL:+380 44 555 0100'))
        self.put('b.vcf', vcard('Badko Borys', 'UID:same', 'EMAIL:borys@example.test') + vcard('Goodko Ana', 'UID:same', 'EMAIL:ana.two@example.test'))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['conflicts']), (2, 1))
        by = {r['name']: r for r in contacts.load(self.data)['people']}
        self.assertEqual(by['Ana Goodko']['handles'], {'email': ['ana@example.test', 'ana.two@example.test'], 'phone': ['+380 44 555 0100']})
        self.assertEqual(by['Borys Badko']['handles'], {'email': ['borys@example.test']}, 'no one else\'s address or phone')
        self.assertNotEqual(by['Ana Goodko']['id'], by['Borys Badko']['id'])
        again = contacts.merged(contacts.parse(vcard('Badko Borys', 'UID:same')) + contacts.parse(vcard('Goodko Ana', 'UID:same')))[0]
        self.assertEqual({r['name']: r['id'] for r in again}, {n: r['id'] for n, r in by.items()}, 'the ids do not depend on the order')

    def test_the_store_is_private_from_its_first_byte(self):
        self.put('a.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        seen = []
        real = os.replace
        def replace(src, dst):
            seen.append((Path(src).name, Path(src).parent, os.stat(src).st_mode & 0o777)); real(src, dst)
        contacts.os.replace = replace; self.addCleanup(setattr, contacts.os, 'replace', real)
        old = os.umask(0); self.addCleanup(os.umask, old)
        contacts.import_folder(self.data, now=1)
        (name, folder, mode), = seen
        self.assertEqual((folder, mode), (self.data, 0o600))
        self.assertNotEqual(name, 'contacts.tmp', 'not a name that can be guessed')
        self.assertEqual(sorted(p.name for p in self.data.iterdir()), ['contacts.json', 'import'], 'nothing left behind')
        self.assertEqual((self.data / 'contacts.json').stat().st_mode & 0o777, 0o600)

    def test_a_failed_write_leaves_no_temporary_file(self):
        self.put('a.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        real = os.replace
        def boom(src, dst): raise OSError('disk')
        contacts.os.replace = boom; self.addCleanup(setattr, contacts.os, 'replace', real)
        with self.assertRaises(OSError): contacts.import_folder(self.data, now=1)
        self.assertEqual([p.name for p in self.data.iterdir()], ['import'])

    def test_dropped_properties_are_never_joined(self):
        photo = 'PHOTO;ENCODING=b;TYPE=JPEG:' + 'A' * 70 + '\n' + ''.join(' ' + 'B' * 74 + '\n' for _ in range(20000))
        text = 'BEGIN:VCARD\nN:Bigko;Ana;;;\n' + photo + 'LOGO:' + 'C' * 300000 + '\nSOUND:x\n y\nKEY:z\nEMAIL:ana@example.test\nEND:VCARD\n'
        lines = list(contacts.unfold(text))
        self.assertEqual(lines, ['BEGIN:VCARD', 'N:Bigko;Ana;;;', 'EMAIL:ana@example.test', 'END:VCARD'])
        self.assertEqual(contacts.parse(text)[0]['handles'], {'email': ['ana@example.test']})

    def test_a_dropped_value_cannot_pose_as_a_property(self):
        text = ('BEGIN:VCARD\nN:Bigko;Ana;;;\nNOTE;ENCODING=QUOTED-PRINTABLE:first=\nEMAIL:planted@example.test=\nTEL:+380 44 555 0199\n'
                'EMAIL:ana@example.test\nEND:VCARD\n')
        self.assertEqual(contacts.parse(text)[0]['handles'], {'email': ['ana@example.test']}, 'the soft lines of a note are the note')

    def test_an_endless_line_is_dropped(self):
        long = 'NICKNAME:' + 'n' * 100 + '\n' + ''.join(' ' + 'n' * 70 + '\n' for _ in range(200))   # 14 100 characters
        text = 'BEGIN:VCARD\nN:Longko;Ana;;;\n' + long + 'EMAIL:ana@example.test\nEND:VCARD\n'
        r, = contacts.parse(text)
        self.assertEqual((r['aliases'], r['handles']), ([], {'email': ['ana@example.test']}))
        many = 'BEGIN:VCARD\nN:Manyko;Ana;;;\n' + ''.join(f'EMAIL:a{i}@example.test\n' for i in range(1000)) + 'END:VCARD\n'
        counts = {}
        self.assertEqual(contacts.parse(many + vcard('Nearko Ivan'), counts=counts)[0]['name'], 'Ivan Nearko', 'the next card is read')
        self.assertEqual(counts, {'overflow': 1}, 'a card over the cap is dropped whole and counted')

    def test_private_is_never_lost(self):
        filler = [f'EMAIL:a{i}@example.test' for i in range(contacts.MAX_CARD_LINES + 50)]
        self.put('a.vcf', vcard('Secretov Pavlo', *filler, 'CLASS:PRIVATE') + vcard('Hushko Mira', 'CLASS:PRIVATE', 'CLASS:PUBLIC', 'EMAIL:mira@example.test')
                 + vcard('Openko Ana', 'CLASS:PUBLIC', 'CLASS:CONFIDENTIAL', 'CLASS:PUBLIC'))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['private'], got['overflow']), (0, 2, 1), 'a later CLASS:PUBLIC does not clear the flag')
        self.assertNotIn('Secretov', (self.data / 'contacts.json').read_text(), 'the card past the cap is not kept at all')
        self.assertEqual(contacts.records(self.data), [])

    def test_the_folder_is_held_open_not_looked_up_again(self):
        outside = self.root / 'outside'; outside.mkdir()
        (outside / 'a.vcf').write_text(vcard('Farko Olha', 'EMAIL:olha@example.test'))
        self.put('a.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        real = contacts.listing
        def swap(folder):       # the folder becomes a link right after it was opened
            got = real(folder)
            (self.data / 'import').rename(self.data / 'was'); os.symlink(outside, self.data / 'import')
            return got
        contacts.listing = swap; self.addCleanup(setattr, contacts, 'listing', real)
        self.assertEqual(contacts.import_folder(self.data, now=1)['people'], 1)
        self.assertEqual([r['name'] for r in contacts.load(self.data)['people']], ['Ivan Nearko'], 'the file of the folder that was opened')
        with self.assertRaises(OSError): contacts.open_folder(self.data)

    def test_bytes_are_charged_when_read(self):
        self.put('a.vcf', ''.join(vcard(f'Manyko Person{i}') for i in range(6)))    # over the card cap: read, then refused
        self.put('b.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        caps = (contacts.MAX_CARDS, contacts.MAX_TOTAL)
        self.addCleanup(lambda: [setattr(contacts, k, v) for k, v in zip(('MAX_CARDS', 'MAX_TOTAL'), caps)])
        contacts.MAX_CARDS, contacts.MAX_TOTAL = 5, (self.data / 'import' / 'a.vcf').stat().st_size + 10
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['skipped'], got['people']), (2, 0), 'the refused file used the budget')

    def test_an_over_long_class_drops_the_card(self):
        pad = 'x' * (contacts.MAX_LINE + 100)
        folded = 'CLASS;X-LABEL=' + 'y' * 60 + '\n' + ''.join(' ' + 'y' * 70 + '\n' for _ in range(130)) + ' :PRIVATE'
        self.put('a.vcf', vcard('Secretov Pavlo', f'CLASS;X-LABEL={pad}:PRIVATE', 'EMAIL:pavlo@example.test')
                 + vcard('Hushko Mira', folded, 'EMAIL:mira@example.test')
                 + vcard('Dvokrapko Oleh', 'item1.CLASS;X-LABEL="a:b":PRIVATE', 'EMAIL:oleh@example.test')
                 + vcard('Pustko Ira', 'CLASS:', 'EMAIL:ira@example.test')
                 + vcard('Openko Ana', 'CLASS:PUBLIC', f'NICKNAME:{pad}', 'EMAIL:ana@example.test'))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['private'], got['overflow']), (1, 2, 2))
        stored = {r['name']: r.get('private', False) for r in contacts.load(self.data)['people']}
        self.assertEqual(stored, {'Oleh Dvokrapko': True, 'Ira Pustko': True, 'Ana Openko': False},
                         'a CLASS that is not a plain PUBLIC is private; one over the cap takes its card with it')
        self.assertEqual([r['name'] for r in contacts.records(self.data)], ['Ana Openko'])
        self.assertEqual(list(contacts.unfold('BEGIN:VCARD\n' + contacts.LOST_CLASS + '\nN:A;B\nEND:VCARD\n')), ['BEGIN:VCARD', 'N:A;B', 'END:VCARD'],
                         'the marker cannot be written into a file')

    def test_many_copies_of_one_card_stay_small_and_fast(self):
        import time
        recs = [{'system': 'contacts', 'id': 'same', 'kind': 'person', 'name': 'Ana Manyko', 'aliases': [f'Alias{i}'],
                 'handles': {'email': [f'a{i}@example.test']}, 'org': '', 'role': '', 'facts': [], 'links': []} for i in range(50000)]
        t0 = time.perf_counter()
        people, conflicts, trimmed = contacts.merged(recs)
        self.assertLess(time.perf_counter() - t0, 5)
        self.assertEqual((len(people), conflicts, trimmed), (1, 0, 1))
        self.assertEqual((len(people[0]['handles']['email']), len(people[0]['aliases'])), (contacts.MAX_VALUES, contacts.MAX_VALUES))
        self.assertEqual(people[0]['handles']['email'][:2], ['a0@example.test', 'a1@example.test'], 'the first ones, in order')
        self.assertEqual(recs[0]['handles']['email'], ['a0@example.test'], 'the input is not changed')

    def test_fifty_thousand_copies_from_import_to_entities(self):
        import time
        self.put('a.vcf', ''.join(vcard('Manyko Ana', 'UID:one', f'NICKNAME:Alias{i}', f'EMAIL:a{i}@example.test', f'TEL:+380 44 5{i:06d}')
                                  for i in range(50000)))
        t0 = time.perf_counter()
        got = contacts.import_folder(self.data, now=1)
        store = entities.build(data=self.data, now=1794000000, ordinary=set())
        names.build(self.data)
        self.assertLess(time.perf_counter() - t0, 30)
        self.assertEqual((got['people'], got['trimmed'], got['with_email']), (1, 1, 1))
        ana, = [r for r in store['records'] if r['name'] == 'Ana Manyko']
        self.assertEqual((len(ana['handles']['email']), len(ana['handles']['phone'])), (contacts.MAX_VALUES, contacts.MAX_VALUES))
        self.assertLessEqual(len(ana['aliases']), contacts.MAX_VALUES)

    def test_a_large_group_makes_one_record_in_linear_time(self):
        import time
        group = [{'system': 'contacts', 'id': f'c{i}', 'kind': 'person', 'name': 'Ana Manyko', 'aliases': [f'Alias Number{i}'],
                  'handles': {'email': [f'a{i}@example.test'], 'phone': [f'+380 44 5{i:06d}']}, 'facts': [], 'links': []} for i in range(50000)]
        t0 = time.perf_counter()
        rec = entities.make_record(group, {})
        self.assertLess(time.perf_counter() - t0, 5)
        cap = entities.HANDLES_MAX
        self.assertEqual((len(rec['handles']['email']), len(rec['handles']['phone']), rec['handles']['email'][1]), (cap, cap, 'a1@example.test'))
        self.assertEqual(rec['targets']['mail'], 'a0@example.test')
        self.assertEqual(rec['aliases'][:2], ['Alias Number0', 'Alias Number1'])

    def test_the_cap_holds_after_entities_merge_two_cards(self):
        mails = lambda tag: [f'EMAIL:{tag}{i}@example.test' for i in range(50)]
        self.put('a.vcf', vcard('Dvichko Ana', 'UID:one', 'TEL:+380 44 555 0100', *mails('a'))
                 + vcard('Dvichko Ana', 'UID:two', 'TEL:+380 44 555 0100', *mails('b')))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['trimmed']), (2, 0), 'two cards, each within the cap')
        store = entities.build(data=self.data, now=1794000000, ordinary=set())
        for r in store['records']:
            for k, vs in r['handles'].items(): self.assertLessEqual(len(vs), entities.HANDLES_MAX, (r['name'], k))
        self.assertEqual(sum(len(r['handles'].get('email', [])) for r in store['records'] if r['name'] == 'Ana Dvichko') % 50, 0)

    def test_a_card_that_is_not_text_is_dropped_not_the_import(self):
        self.put('a.vcf', vcard('Surrogatko Ivan', 'TITLE;CHARSET=unicode_escape;ENCODING=QUOTED-PRINTABLE:\\ud800', 'EMAIL:ivan@example.test')
                 + vcard('Zlibko Oleh', 'NICKNAME;ENCODING=QUOTED-PRINTABLE;CHARSET=rot13:Byru', 'EMAIL:oleh@example.test')
                 + vcard('Kyryliv Taras', 'TITLE;CHARSET=WINDOWS-1251;ENCODING=QUOTED-PRINTABLE:=E4=E8=E7=E0=E9=ED=E5=F0', 'EMAIL:taras@example.test')
                 + vcard('Openko Ana', 'TITLE;ENCODING=QUOTED-PRINTABLE;CHARSET="utf-8":=D1=8E=D1=80=D0=B8=D1=81=D1=82', 'EMAIL:ana@example.test'))
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['undecodable']), (2, 2))
        by = {r['name']: r['role'] for r in contacts.load(self.data)['people']}
        self.assertEqual(by, {'Taras Kyryliv': 'дизайнер', 'Ana Openko': 'юрист'})
        with self.assertRaises(contacts.BadText): contacts.prop('TITLE;CHARSET=unicode_escape;ENCODING=QUOTED-PRINTABLE:\\ud800')

    def test_the_store_write_survives_a_bad_record(self):
        bad = {'system': 'contacts', 'id': 'bad', 'kind': 'person', 'name': 'Bad \ud800 Name', 'aliases': [], 'handles': {}, 'org': '', 'role': '', 'facts': [], 'links': []}
        self.assertFalse(contacts.storable(bad)); self.assertTrue(contacts.storable(dict(bad, name='Good Name')))
        self.put('a.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        real = contacts.parse
        contacts.parse = lambda *a, **k: real(*a, **k) + [bad]; self.addCleanup(setattr, contacts, 'parse', real)
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['people'], got['undecodable']), (1, 1))
        self.assertEqual([r['name'] for r in contacts.load(self.data)['people']], ['Ivan Nearko'])

    def test_a_file_over_a_cap_is_skipped_and_counted(self):
        self.put('ok.vcf', vcard('Nearko Ivan', 'EMAIL:ivan@example.test'))
        self.put('many.vcf', ''.join(vcard(f'Manyko Person{i}') for i in range(6)))
        self.put('wide.vcf', vcard('Wideko Olha', 'EMAIL:olha@example.test') + 'X' * 5000)
        caps = (contacts.MAX_FILE, contacts.MAX_TOTAL)
        self.addCleanup(lambda: [setattr(contacts, k, v) for k, v in zip(('MAX_FILE', 'MAX_TOTAL'), caps)])
        with self.assertRaises(contacts.TooBig): contacts.parse((self.data / 'import' / 'many.vcf').read_text(), max_cards=5)
        with self.assertRaises(contacts.TooBig): contacts.read_bytes(self.data / 'import' / 'wide.vcf', limit=4096)
        contacts.MAX_FILE = 4096
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['files'], got['skipped'], got['unreadable'], got['people']), (3, 1, 0, 7))
        contacts.MAX_FILE, contacts.MAX_TOTAL = caps[0], (self.data / 'import' / 'many.vcf').stat().st_size + 10   # the first file takes the budget
        got = contacts.import_folder(self.data, now=1)
        self.assertEqual((got['skipped'], got['people']), (2, 6))

    def test_a_big_file_parses_in_one_pass(self):
        import time
        photo = 'PHOTO;ENCODING=b:' + 'A' * 60 + '\n' + ''.join(' ' + 'B' * 74 + '\n' for _ in range(120000))   # 9 MB of folded lines
        t0 = time.perf_counter()
        r, = contacts.parse('BEGIN:VCARD\nN:Bigko;Ana;;;\n' + photo + 'END:VCARD\n')
        self.assertEqual(r['name'], 'Ana Bigko')
        self.assertLess(time.perf_counter() - t0, 5)


if __name__ == '__main__':
    unittest.main()
