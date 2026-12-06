"""Contacts from vCard files (engine/contacts.py) into the entity store, the names reference, autocorrect's known words
and the voice reader's names. Made-up people in a temporary folder only. No personal file, server, app or model.

    .venv/bin/python -B tests/test_contacts.py
"""
import json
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
        (self.data / 'import').mkdir()
        (self.data / 'import' / 'all.vcf').write_text(VCF)
        (self.data / 'import' / 'again.VCF').write_text(VCF.split('END:VCARD')[0].replace('ana@example.test', 'ana.second@example.test') + 'END:VCARD\n')
        (self.data / 'import' / 'notes.txt').write_text('not a card')
        self.counts = contacts.import_folder(self.data, now=1)

    def test_import_counts_and_merge(self):
        self.assertEqual(self.counts, {'people': 3, 'companies': 1, 'with_email': 2, 'with_phone': 3, 'with_company': 1, 'files': 2, 'unreadable': 0})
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
        self.assertEqual(sorted(store['snap']), ['Зразок', 'Квітка', 'Олена', 'Тарас'], 'never an ordinary word ("example")')
        voice_names._CACHE.update(mtime=None)
        terms, _ = voice_names.load_vocab(self.data)
        for w in store['snap']: self.assertIn(w, terms)
        self.assertEqual(voice_names.snap_text('write to тарас зразок and ana example today', terms, fuzzy=False),
                         'write to Тарас Зразок and ana example today')

    def test_snap_leaves_ordinary_words(self):
        store = {'entries': [
            {'kind': 'person', 'latin': 'Grant Harbor', 'uk': 'Роман Зразок', 'common': []},
            {'kind': 'person', 'latin': 'Mila Quillon', 'uk': '', 'common': ['quillon']},
            {'kind': 'person', 'latin': 'Hidden Sentinel', 'uk': '', 'hidden': True},
            {'kind': 'person', 'latin': 'Taras Zrazok', 'uk': 'Тарас Взірець', 'auto': ['latin']},
            {'kind': 'project', 'latin': 'Bramblix', 'uk': ''}]}
        self.assertEqual(names.voice_snap(store, ordinary={'grant', 'harbor'}), ['Зразок', 'Тарас', 'Взірець'])


if __name__ == '__main__':
    unittest.main()
