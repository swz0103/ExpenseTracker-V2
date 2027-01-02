#!/usr/bin/env python3
"""Tests of the backup reader, on the backups each version of the app kept:

    python3 tooling/backup_reader/test_read_backup.py
"""

import csv
import json
import pathlib
import struct
import sys
import tempfile
import unittest
from unittest import mock

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import read_backup  # noqa: E402

FIXTURES = (HERE.parent.parent / 'apps' / 'expense_tracker' / 'test'
            / 'fixtures')

# No cryptography package: a reader years from now may have none.
ALONE = {'cryptography.exceptions': None,
         'cryptography.hazmat.primitives.ciphers.aead': None}


def kept():
    """The backups with a recovery code beside them, by version."""
    return {d.name: (d / 'backup.etbk', (d / 'recovery.txt').read_text())
            for d in sorted((FIXTURES / 'books').iterdir())
            if (d / 'recovery.txt').exists()}


def frames(data):
    at, starts = 8, [8]
    while at < len(data):
        at += 4 + struct.unpack('>I', data[at:at + 4])[0]
        starts.append(at)
    return starts


class ReaderTest(unittest.TestCase):
    def setUp(self):
        patch = mock.patch.dict(sys.modules, ALONE)
        patch.start()
        self.addCleanup(patch.stop)

    def test_every_backup_kept_is_read_with_its_recovery_code(self):
        books = kept()
        self.assertGreaterEqual(len(books), 3)
        for version, (path, code) in books.items():
            with self.subTest(version):
                backup = read_backup.Backup(path.read_bytes(), code)
                # The photo in the books kept up to 0.25.0 was a line of text,
                # never sealed as the app seals one: carried, not opened.
                old = 'r1.etr' not in backup.files
                self.assertEqual(backup.lost,
                                 ['照片 r1.etr 打不開'] if old else [])
                self.assertLessEqual(old, version in
                                     ('0.23.0', '0.24.0', '0.25.0'))
                written = json.loads(
                    (path.parent / 'records.json').read_text('utf-8'))
                self.assertEqual(
                    sorted(backup.records['entry']),
                    sorted(json.loads(e)['id'] for e in written['entries']))
                lunch = backup.records['entry']['lunch']
                self.assertEqual(lunch['amount'], 120)
                self.assertEqual(lunch['merchant'], '早餐店')

    def test_photos_after_the_chunks_are_opened(self):
        whole, code, photos = self.parcel()
        backup = read_backup.Backup(whole, code)
        self.assertEqual(sorted(backup.files), sorted(photos))
        self.assertTrue(all(backup.files.values()))
        # One was gone before the backup was delivered: its frame is empty.
        self.assertEqual(backup.lost, ['照片 gone.etr 打不開'])

    def test_a_damaged_header_is_read_from_its_spare_copy(self):
        whole, code, _ = self.parcel()
        at = whole.index(b'"keyring"')
        backup = read_backup.Backup(
            whole[:at] + b'?' + whole[at + 1:], code)
        self.assertEqual(len(backup.files), 2)

    def test_any_one_bit_of_the_first_header_may_be_damaged(self):
        # Whatever it turns into: words that no longer read, a field of
        # another name, a key that is no longer one, a later version.
        whole, code, _ = self.parcel()
        for at in range(frames(whole)[1]):
            data = bytearray(whole)
            data[at] ^= 1 << at % 7
            with self.subTest(at):
                backup = read_backup.Backup(bytes(data), code)
                self.assertEqual(sorted(backup.records['entry']),
                                 ['e1', 'e2', 'e3'])
                self.assertEqual(len(backup.files), 2)
                self.assertEqual(backup.lost, ['照片 gone.etr 打不開'])

    def test_the_start_of_a_backup_with_no_spare_header_is_not_needed(self):
        # Up to version 5: the header itself still says where it ends.
        path, code = kept()['0.25.0']
        for at in range(12):
            data = bytearray(path.read_bytes())
            data[at] ^= 1
            with self.subTest(at):
                backup = read_backup.Backup(bytes(data), code)
                self.assertEqual(backup.records['entry']['lunch']['amount'],
                                 120)

    def test_a_header_of_a_later_version_alone_is_said_to_be_one(self):
        whole, code, _ = self.parcel()
        later = whole.replace(b'"version":6', b'"version":7')
        self.assertNotEqual(later, whole)
        with self.assertRaisesRegex(SystemExit, '較新版本'):
            read_backup.Backup(later, code)

    def test_a_file_of_zeros_from_a_point_on_is_read_up_to_there(self):
        # A copy cut short where the file already had its whole length.
        whole, code, _ = self.parcel()
        starts = frames(whole)
        for kept_frames, left in ((2, ['e1', 'e2']), (3, ['e1', 'e2', 'e3'])):
            data = whole[:starts[kept_frames]] + bytes(8 * 1024 * 1024)
            backup = read_backup.Backup(data, code)
            self.assertEqual(sorted(backup.records['entry']), left)
            self.assertIn(f'第 {kept_frames} 段起都讀不出來', backup.lost)
            self.assertLess(len(backup.lost), 5)

    def test_a_damaged_chunk_costs_its_own_records_alone(self):
        whole, code, _ = self.parcel()
        starts = frames(whole)
        for chunk, left in ((1, ['e3']), (2, ['e1', 'e2'])):
            data = bytearray(whole)
            data[(starts[chunk] + starts[chunk + 1]) // 2] ^= 1
            backup = read_backup.Backup(bytes(data), code)
            self.assertEqual(sorted(backup.records['entry']), left)
            self.assertIn(f'第 {chunk} 段打不開', backup.lost)
            self.assertIn(f'少了 {3 - len(left)} 筆資料', backup.lost)
            self.assertEqual(len(backup.files), 2)

    def test_a_file_cut_short_says_what_is_missing(self):
        whole, code, _ = self.parcel()
        starts = frames(whole)
        backup = read_backup.Backup(whole[:starts[-2] + 9], code)
        self.assertIn('檔案的最後一段不完整', backup.lost)
        self.assertEqual(len(backup.files), 1)

    def test_a_wrong_code_and_a_file_that_is_no_backup_are_refused(self):
        path, code = kept()['0.25.0']
        other = kept()['0.24.0'][1]
        with self.assertRaises(SystemExit):
            read_backup.Backup(path.read_bytes(), other)
        with self.assertRaises(SystemExit):
            read_backup.Backup(path.read_bytes(), code[:-1])
        with self.assertRaises(SystemExit):
            read_backup.Backup(b'not a backup', code)

    def test_a_table_and_the_photos_are_written_inside_the_folder(self):
        path, code = kept()['0.25.0']
        backup = read_backup.Backup(path.read_bytes(), code)
        backup.files = {'../../r1.etr': b'\xff\xd8 a photo'}
        with tempfile.TemporaryDirectory() as folder:
            out = pathlib.Path(folder) / 'out'
            entries = read_backup.write(backup, out)
            self.assertEqual(sorted(p.name for p in out.iterdir()),
                             ['entries.csv', 'r1.jpg', 'records.json'])
            lines = (out / 'entries.csv').read_text('utf-8-sig').splitlines()
            self.assertEqual(len(lines), entries + 1)
            self.assertIn('支出,120,TWD,銀行,,,,早餐,,早餐店',
                          '\n'.join(lines))

    def test_the_table_gives_each_amount_in_its_own_currency(self):
        rows = self.table(*kept()['0.30.0'], more=[
            {'id': 'usd-1', 'date': '2026-10-05', 'type': 'expense',
             'amount': 1234, 'account': 'usd', 'merchant': 'Museum',
             'parts': [{'name': 'Tickets', 'amount': 1204},
                       {'name': 'Cloakroom', 'amount': 30}]},
            {'id': 'usd-2', 'date': '2026-10-06', 'type': 'expense',
             'amount': 5, 'account': 'usd', 'merchant': 'Fee'},
            {'id': 'usd-3', 'date': '2026-10-07', 'type': 'transfer',
             'amount': 250, 'account': 'usd', 'to': 'usd'},
        ])
        # 3,210 New Taiwan dollars sent, 100.00 US dollars received.
        sent = rows['fx']
        self.assertEqual((sent['金額'], sent['幣別']), ('3210', 'TWD'))
        self.assertEqual((sent['轉入金額'], sent['轉入幣別']),
                         ('100.00', 'USD'))
        # The same currency on both sides: what was sent is what arrived.
        self.assertEqual((rows['move']['轉入金額'], rows['move']['轉入幣別']),
                         ('1000', 'TWD'))
        self.assertEqual((rows['usd-3']['轉入金額'], rows['usd-3']['轉入幣別']),
                         ('2.50', 'USD'))
        self.assertEqual((rows['usd-1']['金額'], rows['usd-1']['幣別']),
                         ('12.34', 'USD'))
        self.assertEqual(rows['usd-1']['拆帳'], 'Tickets=12.04;Cloakroom=0.30')
        self.assertEqual(rows['usd-2']['金額'], '0.05')
        # A spending split over two categories, and one that is not.
        self.assertEqual(rows['shoes']['拆帳'], '飲食=600;居家=400')
        self.assertEqual(rows['lunch']['拆帳'], '')
        self.assertEqual((rows['lunch']['轉入金額'], rows['lunch']['轉入幣別']),
                         ('', ''))
        # Trades of before the book have no account of their own in it.
        self.assertEqual((rows['past-0050']['金額'], rows['past-0050']['幣別']),
                         ('27640', 'TWD'))

    def test_an_amount_whose_account_is_lost_is_not_given_a_currency(self):
        rows = self.table(*kept()['0.30.0'], more=[
            {'id': 'astray', 'date': '2026-10-05', 'type': 'transfer',
             'amount': 1234, 'account': 'gone', 'to': 'gone-too'}])
        self.assertEqual((rows['astray']['金額'], rows['astray']['幣別']),
                         ('1234', '不明（最小單位）'))
        self.assertEqual(rows['astray']['轉入金額'], '')

    def test_words_a_spreadsheet_would_run_are_shown_instead(self):
        names = {'=1+1': "'=1+1", '+1+1': "'+1+1", '-1+1': "'-1+1",
                 '@SUM(A1)': "'@SUM(A1)", '\tTab': "'\tTab",
                 "'=1+1": "''=1+1", '-5': '-5', 'A=B': 'A=B'}
        rows = self.table(*kept()['0.30.0'], more=[
            {'id': f'n{i}', 'date': '2026-10-05', 'type': 'expense',
             'amount': -7, 'account': 'bank', 'merchant': name,
             'note': name, 'tags': [name], 'category': name}
            for i, name in enumerate(names)])
        for i, shown in enumerate(names.values()):
            row = rows[f'n{i}']
            with self.subTest(shown):
                self.assertEqual([row['店家'], row['備註'], row['標籤'],
                                  row['分類']], [shown] * 4)
                self.assertEqual(row['金額'], '-7')

    def table(self, path, code, more):
        """entries.csv of the backup at [path] with the entries [more] put
        in: each row by its entry's id, in the table's own order."""
        backup = read_backup.Backup(path.read_bytes(), code)
        entries = backup.records['entry']
        entries.update({e['id']: e for e in more})
        order = [e['id'] for e in
                 sorted(entries.values(), key=lambda e: str(e.get('date')))]
        with tempfile.TemporaryDirectory() as folder:
            out = pathlib.Path(folder)
            self.assertEqual(read_backup.write(backup, out), len(entries))
            with open(out / 'entries.csv', encoding='utf-8-sig',
                      newline='') as f:
                return dict(zip(order, csv.DictReader(f)))

    def parcel(self):
        """The backup with photos the app and Android's job are held to."""
        folder = FIXTURES / 'backup_parcel'
        return ((folder / 'whole.etbk').read_bytes(),
                (folder / 'recovery.txt').read_text().strip(),
                ['p1.etr', 'p2.etr'])


class WithCryptographyTest(unittest.TestCase):
    """The same with the package, where it is installed."""

    def setUp(self):
        try:
            import cryptography.hazmat.primitives.kdf.argon2  # noqa: F401
        except ImportError:
            self.skipTest('no cryptography package')

    def test_it_reads_the_same(self):
        path, code = kept()['0.25.0']
        whole = read_backup.Backup(path.read_bytes(), code)
        with mock.patch.dict(sys.modules, ALONE):
            alone = read_backup.Backup(path.read_bytes(), code)
        self.assertEqual(whole.records, alone.records)
        self.assertEqual(whole.files, alone.files)

    def test_a_passphrase_opens_too(self):
        whole = (FIXTURES / 'backup_parcel' / 'whole.etbk').read_bytes()
        backup = read_backup.Backup(whole, 'fixture passphrase')
        self.assertEqual(len(backup.files), 2)
        with self.assertRaises(SystemExit):
            read_backup.Backup(whole, 'not the passphrase')

    def test_a_passphrase_that_starts_as_a_code_is_still_one(self):
        whole = (FIXTURES / 'backup_parcel' / 'whole.etbk').read_bytes()
        for typed in ('etr1 green lanterns walk', 'ETR1-ABCD'):
            # Tried, and not its passphrase: not told as a code mistyped.
            with self.assertRaisesRegex(SystemExit, '救援碼或密碼不對'):
                read_backup.Backup(whole, typed)
        with self.assertRaisesRegex(SystemExit, '格式不對'):
            read_backup.Backup(whole, 'ETR1' + '-ABCD' * 13)

    def test_a_photo_in_pieces_of_version_5_is_put_together(self):
        path = (HERE.parent.parent / 'infrastructure' / 'vault' / 'test'
                / 'ledger_backup' / 'fixtures' / 'v5-pieces.etbk')
        backup = read_backup.Backup(path.read_bytes(), 'fixture passphrase')
        self.assertEqual(backup.lost, [])
        self.assertEqual(len(backup.files['big.etr']), 5000)


if __name__ == '__main__':
    unittest.main()
